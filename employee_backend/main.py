# employee_backend/main.py
#
# Single-file FastAPI application for ChakoraHub Employee Portal.
# Start with: python -m uvicorn main:app --host 0.0.0.0 --port 8040 --reload

import base64
from contextlib import asynccontextmanager
from datetime import date, datetime, timedelta, timezone
import hashlib
import hmac
import html
import json
import logging
import os
import pathlib
import threading
import time
from typing import Any, Dict, Optional
import urllib.request

import bcrypt
try:
    import boto3
except ImportError:
    boto3 = None
from dotenv import load_dotenv
from fastapi import APIRouter, Depends, FastAPI, File, HTTPException, Query, UploadFile, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from fastapi.staticfiles import StaticFiles
import jwt
import oracledb
from pydantic import BaseModel, Field, field_validator
from werkzeug.security import check_password_hash

# ---------------------------------------------------------------------------
# Environment & Logging
# ---------------------------------------------------------------------------

_BASE_DIR = pathlib.Path(__file__).resolve().parent
load_dotenv(dotenv_path=_BASE_DIR / ".env")

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(name)s - %(message)s",
)
logger = logging.getLogger("chakorahub.employee_api")

_ORACLE_USER = os.getenv("ORACLE_USER", "")
_ORACLE_PASSWORD = os.getenv("ORACLE_PASSWORD", "")
_ORACLE_DSN = os.getenv("ORACLE_DSN", "")
_ORACLE_SCHEMA = os.getenv("ORACLE_SCHEMA", "")

_JWT_SECRET = os.getenv("JWT_SECRET", "")
_JWT_ALGORITHM = os.getenv("JWT_ALGORITHM", "HS256")
_JWT_EXPIRE_MINS = int(os.getenv("JWT_EXPIRE_MINUTES", "525600"))

_AWS_REGION = os.getenv("AWS_REGION", "eu-north-1")
_AWS_SES_ACCESS_KEY_ID = os.getenv("AWS_SES_ACCESS_KEY_ID", "").strip()
_AWS_SES_SECRET_ACCESS_KEY = os.getenv("AWS_SES_SECRET_ACCESS_KEY", "").strip()
_ADMIN_EMAIL = os.getenv("ADMIN_EMAIL", "admin@chakorahub.com").strip() or "admin@chakorahub.com"
_SES_SENDER_EMAIL = os.getenv("SES_SENDER_EMAIL", "").strip() or _ADMIN_EMAIL
_PUBLIC_APP_URL = os.getenv("PUBLIC_APP_URL", "https://www.chakorahub.com").strip().rstrip("/")
_LEAVE_SIGNING_SECRET = os.getenv("LEAVE_SIGNING_SECRET", "chakorahub-leave-secret-change-me")
_REDIS_SERVICE_URL = os.getenv("REDIS_SERVICE_URL", "http://127.0.0.1:6380").strip().rstrip("/")
_REDIS_EMPLOYEE_DB = int(os.getenv("REDIS_EMPLOYEE_DB", "11"))

_pool: Optional[oracledb.ConnectionPool] = None
_bearer = HTTPBearer()


# ---------------------------------------------------------------------------
# Oracle Connection Pool & Schema Helpers
# ---------------------------------------------------------------------------

def _get_pool() -> oracledb.ConnectionPool:
    global _pool
    if _pool is None:
        if not all([_ORACLE_USER, _ORACLE_PASSWORD, _ORACLE_DSN]):
            raise RuntimeError(
                "Oracle credentials missing. "
                "Set ORACLE_USER, ORACLE_PASSWORD, ORACLE_DSN in .env"
            )
        _pool = oracledb.create_pool(
            user=_ORACLE_USER,
            password=_ORACLE_PASSWORD,
            dsn=_ORACLE_DSN,
            min=2,
            max=10,
            increment=1,
        )
    return _pool


def get_connection() -> oracledb.Connection:
    """Acquire a connection and switch to CHAKORA schema if configured."""
    conn = _get_pool().acquire()
    if _ORACLE_SCHEMA:
        with conn.cursor() as cur:
            cur.execute(f"ALTER SESSION SET CURRENT_SCHEMA = {_ORACLE_SCHEMA}")
    return conn


def get_schema_prefix() -> str:
    """Return 'SCHEMA.' prefix for explicit table qualification."""
    return f"{_ORACLE_SCHEMA}." if _ORACLE_SCHEMA else ""


def close_pool() -> None:
    global _pool
    if _pool is not None:
        _pool.close()
        _pool = None


def ensure_pin_table() -> None:
    """Ensure CHAKORA.EMP_NRM_DEVICE_PIN exists for employee device Secure PINs."""
    prefix = get_schema_prefix()
    owner = (_ORACLE_SCHEMA or _ORACLE_USER).strip().upper()
    conn = get_connection()
    try:
        with conn.cursor() as cur:
            cur.execute(
                """
                SELECT COUNT(*)
                FROM ALL_TABLES
                WHERE OWNER = :owner AND TABLE_NAME = 'EMP_NRM_DEVICE_PIN'
                """,
                {"owner": owner},
            )
            exists = cur.fetchone()[0] > 0
            if not exists:
                cur.execute(
                    f"""
                    CREATE TABLE {prefix}EMP_NRM_DEVICE_PIN (
                        EMPLOYEE_ID VARCHAR2(30) NOT NULL,
                        DEVICE_ID VARCHAR2(120) NOT NULL,
                        DEVICE_NAME VARCHAR2(120),
                        PLATFORM VARCHAR2(40),
                        PIN_HASH VARCHAR2(255) NOT NULL,
                        CREATED_AT TIMESTAMP DEFAULT SYSTIMESTAMP,
                        UPDATED_AT TIMESTAMP DEFAULT SYSTIMESTAMP,
                        LAST_USED TIMESTAMP,
                        FAILED_ATTEMPTS NUMBER DEFAULT 0,
                        IS_ACTIVE CHAR(1) DEFAULT 'Y'
                    )
                    """
                )
                conn.commit()
                logger.info("Created %sEMP_NRM_DEVICE_PIN table", prefix)
    finally:
        conn.close()


# ---------------------------------------------------------------------------
# Security & JWT Helpers
# ---------------------------------------------------------------------------

def hash_pin(plain_pin: str) -> str:
    return bcrypt.hashpw(plain_pin.encode(), bcrypt.gensalt()).decode()


def verify_pin(plain_pin: str, hashed: str) -> bool:
    try:
        return bcrypt.checkpw(plain_pin.encode(), hashed.encode())
    except Exception:
        return False


def create_access_token(employee_id: str) -> str:
    if not _JWT_SECRET:
        raise RuntimeError("JWT_SECRET is not configured.")
    payload = {
        "sub": employee_id,
        "iat": datetime.now(timezone.utc),
        "exp": datetime.now(timezone.utc) + timedelta(minutes=_JWT_EXPIRE_MINS),
    }
    return jwt.encode(payload, _JWT_SECRET, algorithm=_JWT_ALGORITHM)


def decode_access_token(token: str) -> dict:
    if not _JWT_SECRET:
        raise RuntimeError("JWT_SECRET is not configured.")
    return jwt.decode(token, _JWT_SECRET, algorithms=[_JWT_ALGORITHM])


def get_current_employee_id(
    credentials: HTTPAuthorizationCredentials = Depends(_bearer),
) -> str:
    token = credentials.credentials
    try:
        payload = decode_access_token(token)
        employee_id: str = payload.get("sub", "")
        if not employee_id:
            raise ValueError("Missing subject in token")
        return employee_id
    except (jwt.InvalidTokenError, ValueError) as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired token.",
            headers={"WWW-Authenticate": "Bearer"},
        ) from exc


# ---------------------------------------------------------------------------
# Common Formatting Helpers
# ---------------------------------------------------------------------------

def _to_str(val: Any) -> str:
    if val is None:
        return ""
    if hasattr(val, "read"):
        try:
            return val.read() or ""
        except Exception:
            return str(val)
    return str(val).strip()


def _format_date(val: Any) -> str:
    if val is None:
        return ""
    if isinstance(val, (datetime, date)):
        return val.strftime("%Y-%m-%d")
    return str(val)[:10]


# ---------------------------------------------------------------------------
# Request / Response Schemas
# ---------------------------------------------------------------------------

class LoginRequest(BaseModel):
    employee_id: str = Field(..., min_length=1, max_length=150)
    pin: str = Field(..., min_length=4, max_length=128)

    @field_validator("employee_id")
    @classmethod
    def normalize_identifier(cls, v: str) -> str:
        val = v.strip()
        if not val:
            raise ValueError("Employee ID or email cannot be empty")
        return val

    @field_validator("pin")
    @classmethod
    def validate_password(cls, v: str) -> str:
        v = v.strip()
        if not v:
            raise ValueError("Password cannot be empty")
        return v


class EmployeeOut(BaseModel):
    employee_id: str
    name: str
    department: str
    designation: str


class LoginResponse(BaseModel):
    success: bool
    message: str
    employee: Optional[EmployeeOut] = None
    access_token: Optional[str] = None


class PinStatusRequest(BaseModel):
    identifier: str = ""
    device_id: str = Field(..., min_length=3, max_length=120)


class PinSetupRequest(BaseModel):
    device_id: str = Field(..., min_length=3, max_length=120)
    device_name: str = ""
    platform: str = ""
    pin: str = Field(..., min_length=6, max_length=6)

    @field_validator("pin")
    @classmethod
    def validate_six_digit_pin(cls, v: str) -> str:
        val = v.strip()
        if len(val) != 6 or not val.isdigit():
            raise ValueError("Secure PIN must be exactly 6 digits.")
        return val


class PinLoginRequest(BaseModel):
    identifier: str = ""
    device_id: str = Field(..., min_length=3, max_length=120)
    pin: str = Field(..., min_length=6, max_length=6)

    @field_validator("pin")
    @classmethod
    def validate_six_digit_pin(cls, v: str) -> str:
        val = v.strip()
        if len(val) != 6 or not val.isdigit():
            raise ValueError("Secure PIN must be exactly 6 digits.")
        return val


class TimesheetSaveRequest(BaseModel):
    work_date: str
    login_time: str = ""
    logout_time: str = ""
    notes: str = ""


class LeaveApplyRequest(BaseModel):
    leave_type: str = "Casual"
    start_date: str
    end_date: str
    total_days: float = 1.0
    reason: str = ""


class ProfileUpdateRequest(BaseModel):
    first_name: str = Field(..., min_length=1, max_length=100)
    last_name: str = Field(..., min_length=1, max_length=100)
    email: str = Field(..., min_length=3, max_length=150)
    phone: str = Field(..., min_length=6, max_length=30)
    dob: str = ""
    address: str = ""
    gender: Optional[str] = None
    emergency_contact_name: Optional[str] = None
    emergency_contact_phone: Optional[str] = None


class ProfilePhotoUrlRequest(BaseModel):
    photo_url: str = ""


# ---------------------------------------------------------------------------
# Auth Service Logic
# ---------------------------------------------------------------------------

class AuthError(Exception):
    def __init__(self, message: str, status_code: int = 401):
        super().__init__(message)
        self.status_code = status_code


def _build_employee_out(cur: Any, prefix: str, db_emp_id: str, emp_name: str) -> EmployeeOut:
    department = ""
    designation = ""
    try:
        cur.execute(
            f"""
            SELECT FULL_NAME, DEPARTMENT_NAME, DESIGNATION_TITLE
            FROM {prefix}EMPLOYEE_REGISTRATIONS
            WHERE UPPER(EMPLOYEE_ID) = :emp_id
            FETCH FIRST 1 ROWS ONLY
            """,
            {"emp_id": db_emp_id.upper()},
        )
        r = cur.fetchone()
        if r:
            if r[0] and not emp_name.strip():
                emp_name = _to_str(r[0])
            department = _to_str(r[1])
            designation = _to_str(r[2])
    except Exception as exc:
        logger.warning("Could not enrich registration details: %s", exc)

    return EmployeeOut(
        employee_id=db_emp_id,
        name=emp_name,
        department=department,
        designation=designation,
    )


def _fetch_employee_by_identifier(cur: Any, prefix: str, identifier: str):
    ident_upper = identifier.strip().upper()
    cur.execute(
        f"""
        SELECT
            e.EMPLOYEE_ID,
            e.EMPLOYEE_NAME,
            e.EMAIL,
            e.STATUS,
            l.PASSWORD
        FROM {prefix}EMP_NRM_EMPLOYEES e
        LEFT JOIN {prefix}EMP_NRM_LOGINS l
            ON UPPER(l.EMPLOYEE_ID) = UPPER(e.EMPLOYEE_ID)
        WHERE UPPER(e.EMPLOYEE_ID) = :ident
           OR UPPER(TRIM(e.EMAIL)) = :ident
        FETCH FIRST 1 ROWS ONLY
        """,
        {"ident": ident_upper},
    )
    row = cur.fetchone()
    if row is not None:
        return row

    # Fallback lookup by email in EMPLOYEE_REGISTRATIONS if EMP_NRM_EMPLOYEES.EMAIL differs
    cur.execute(
        f"""
        SELECT
            e.EMPLOYEE_ID,
            e.EMPLOYEE_NAME,
            e.EMAIL,
            e.STATUS,
            l.PASSWORD
        FROM {prefix}EMPLOYEE_REGISTRATIONS r
        JOIN {prefix}EMP_NRM_EMPLOYEES e
            ON UPPER(e.EMPLOYEE_ID) = UPPER(r.EMPLOYEE_ID)
        LEFT JOIN {prefix}EMP_NRM_LOGINS l
            ON UPPER(l.EMPLOYEE_ID) = UPPER(e.EMPLOYEE_ID)
        WHERE UPPER(TRIM(r.EMAIL)) = :ident
        FETCH FIRST 1 ROWS ONLY
        """,
        {"ident": ident_upper},
    )
    return cur.fetchone()


def authenticate_employee(identifier: str, password: str) -> LoginResponse:
    """Authenticate using Employee ID or Email + password (werkzeug scrypt)."""
    prefix = get_schema_prefix()
    try:
        conn = get_connection()
    except Exception as exc:
        logger.error("Cannot acquire Oracle connection")
        raise RuntimeError("Database unavailable. Please try again later.") from exc

    try:
        with conn:
            with conn.cursor() as cur:
                row = _fetch_employee_by_identifier(cur, prefix, identifier)
                if row is None:
                    raise AuthError("Invalid Employee ID/Email or password.", status_code=401)

                db_emp_id = _to_str(row[0])
                emp_name = _to_str(row[1])
                emp_status = _to_str(row[3]).upper()
                stored_hash = _to_str(row[4])

                if emp_status != "ACTIVE":
                    raise AuthError(
                        "Your account is not active. Please contact HR.",
                        status_code=403,
                    )

                if not stored_hash:
                    raise AuthError(
                        "No login credentials set. Contact HR.",
                        status_code=401,
                    )

                if stored_hash.startswith(("scrypt:", "pbkdf2:")):
                    try:
                        pwd_valid = check_password_hash(stored_hash, password)
                    except Exception:
                        logger.error("check_password_hash error for employee (hash format)")
                        pwd_valid = False
                elif stored_hash.startswith(("$2a$", "$2b$", "$2y$")):
                    try:
                        pwd_valid = bcrypt.checkpw(password.encode(), stored_hash.encode())
                    except Exception:
                        pwd_valid = False
                else:
                    pwd_valid = hmac.compare_digest(stored_hash, password)

                if not pwd_valid:
                    raise AuthError("Invalid Employee ID/Email or password.", status_code=401)

                emp_out = _build_employee_out(cur, prefix, db_emp_id, emp_name)
                token = create_access_token(db_emp_id)
                return LoginResponse(
                    success=True,
                    message="Login successful",
                    employee=emp_out,
                    access_token=token,
                )
    except AuthError:
        raise
    except oracledb.Error as exc:
        logger.error("Oracle error during authentication")
        raise RuntimeError("Database error. Please try again later.") from exc


def get_pin_status(identifier: str, device_id: str) -> Dict[str, Any]:
    prefix = get_schema_prefix()
    ensure_pin_table()
    conn = get_connection()
    try:
        with conn.cursor() as cur:
            emp_id_resolved = ""
            emp_name = ""
            if identifier.strip():
                emp_row = _fetch_employee_by_identifier(cur, prefix, identifier)
                if emp_row is None:
                    return {"pin_exists": False, "employee_id": None, "name": None}
                emp_id_resolved = _to_str(emp_row[0])
                emp_name = _to_str(emp_row[1])
                cur.execute(
                    f"""
                    SELECT EMPLOYEE_ID
                    FROM {prefix}EMP_NRM_DEVICE_PIN
                    WHERE UPPER(EMPLOYEE_ID) = :emp_id
                      AND DEVICE_ID = :device_id
                      AND IS_ACTIVE = 'Y'
                    FETCH FIRST 1 ROWS ONLY
                    """,
                    {"emp_id": emp_id_resolved.upper(), "device_id": device_id.strip()},
                )
                pin_row = cur.fetchone()
                return {
                    "pin_exists": pin_row is not None,
                    "employee_id": emp_id_resolved,
                    "name": emp_name,
                }

            # No identifier provided: look up most recently updated active PIN on this device
            cur.execute(
                f"""
                SELECT p.EMPLOYEE_ID, e.EMPLOYEE_NAME
                FROM {prefix}EMP_NRM_DEVICE_PIN p
                JOIN {prefix}EMP_NRM_EMPLOYEES e
                    ON UPPER(e.EMPLOYEE_ID) = UPPER(p.EMPLOYEE_ID)
                WHERE p.DEVICE_ID = :device_id
                  AND p.IS_ACTIVE = 'Y'
                  AND UPPER(e.STATUS) = 'ACTIVE'
                ORDER BY p.UPDATED_AT DESC
                FETCH FIRST 1 ROWS ONLY
                """,
                {"device_id": device_id.strip()},
            )
            pin_row = cur.fetchone()
            if pin_row:
                return {
                    "pin_exists": True,
                    "employee_id": _to_str(pin_row[0]),
                    "name": _to_str(pin_row[1]),
                }
            return {"pin_exists": False, "employee_id": None, "name": None}
    finally:
        conn.close()


def setup_employee_pin(
    employee_id: str,
    device_id: str,
    device_name: str,
    platform: str,
    pin: str,
) -> Dict[str, Any]:
    prefix = get_schema_prefix()
    ensure_pin_table()
    emp_id = employee_id.strip().upper()
    dev_id = device_id.strip()
    pin_hashed = hash_pin(pin)

    conn = get_connection()
    try:
        with conn.cursor() as cur:
            cur.execute(
                f"""
                SELECT COUNT(*)
                FROM {prefix}EMP_NRM_DEVICE_PIN
                WHERE UPPER(EMPLOYEE_ID) = :emp_id AND DEVICE_ID = :dev_id
                """,
                {"emp_id": emp_id, "dev_id": dev_id},
            )
            exists = cur.fetchone()[0] > 0

            if exists:
                cur.execute(
                    f"""
                    UPDATE {prefix}EMP_NRM_DEVICE_PIN
                    SET PIN_HASH = :pin_hash,
                        DEVICE_NAME = :dev_name,
                        PLATFORM = :platform,
                        FAILED_ATTEMPTS = 0,
                        IS_ACTIVE = 'Y',
                        UPDATED_AT = SYSTIMESTAMP
                    WHERE UPPER(EMPLOYEE_ID) = :emp_id AND DEVICE_ID = :dev_id
                    """,
                    {
                        "pin_hash": pin_hashed,
                        "dev_name": device_name[:120],
                        "platform": platform[:40],
                        "emp_id": emp_id,
                        "dev_id": dev_id,
                    },
                )
            else:
                cur.execute(
                    f"""
                    INSERT INTO {prefix}EMP_NRM_DEVICE_PIN
                        (EMPLOYEE_ID, DEVICE_ID, DEVICE_NAME, PLATFORM, PIN_HASH, CREATED_AT, UPDATED_AT, FAILED_ATTEMPTS, IS_ACTIVE)
                    VALUES
                        (:emp_id, :dev_id, :dev_name, :platform, :pin_hash, SYSTIMESTAMP, SYSTIMESTAMP, 0, 'Y')
                    """,
                    {
                        "emp_id": emp_id,
                        "dev_id": dev_id,
                        "dev_name": device_name[:120],
                        "platform": platform[:40],
                        "pin_hash": pin_hashed,
                    },
                )
        conn.commit()
        return {"success": True, "message": "Secure PIN saved successfully."}
    finally:
        conn.close()


def authenticate_with_pin(identifier: str, device_id: str, pin: str) -> LoginResponse:
    prefix = get_schema_prefix()
    ensure_pin_table()
    dev_id = device_id.strip()

    try:
        conn = get_connection()
    except Exception as exc:
        logger.error("Cannot acquire Oracle connection")
        raise RuntimeError("Database unavailable. Please try again later.") from exc

    try:
        with conn:
            with conn.cursor() as cur:
                emp_id_target = ""
                if identifier.strip():
                    emp_row = _fetch_employee_by_identifier(cur, prefix, identifier)
                    if emp_row is None:
                        raise AuthError("Employee not found. Check your Employee ID or Email.", status_code=404)
                    emp_id_target = _to_str(emp_row[0]).upper()
                    emp_name = _to_str(emp_row[1])
                    emp_status = _to_str(emp_row[3]).upper()
                else:
                    cur.execute(
                        f"""
                        SELECT p.EMPLOYEE_ID, e.EMPLOYEE_NAME, e.STATUS
                        FROM {prefix}EMP_NRM_DEVICE_PIN p
                        JOIN {prefix}EMP_NRM_EMPLOYEES e
                            ON UPPER(e.EMPLOYEE_ID) = UPPER(p.EMPLOYEE_ID)
                        WHERE p.DEVICE_ID = :dev_id AND p.IS_ACTIVE = 'Y'
                        ORDER BY p.UPDATED_AT DESC
                        FETCH FIRST 1 ROWS ONLY
                        """,
                        {"dev_id": dev_id},
                    )
                    r = cur.fetchone()
                    if r is None:
                        raise AuthError(
                            "No Secure PIN set on this device. Please login with Email/ID & Password to create one.",
                            status_code=404,
                        )
                    emp_id_target = _to_str(r[0]).upper()
                    emp_name = _to_str(r[1])
                    emp_status = _to_str(r[2]).upper()

                if emp_status != "ACTIVE":
                    raise AuthError("Your account is not active. Please contact HR.", status_code=403)

                cur.execute(
                    f"""
                    SELECT PIN_HASH, NVL(FAILED_ATTEMPTS, 0)
                    FROM {prefix}EMP_NRM_DEVICE_PIN
                    WHERE UPPER(EMPLOYEE_ID) = :emp_id
                      AND DEVICE_ID = :dev_id
                      AND IS_ACTIVE = 'Y'
                    FETCH FIRST 1 ROWS ONLY
                    """,
                    {"emp_id": emp_id_target, "dev_id": dev_id},
                )
                pin_row = cur.fetchone()
                if pin_row is None:
                    raise AuthError(
                        "No Secure PIN created yet for this device. Login with Password to create a Secure PIN.",
                        status_code=404,
                    )

                pin_hash = _to_str(pin_row[0])
                failed_attempts = int(pin_row[1] or 0)
                if failed_attempts >= 5:
                    raise AuthError(
                        "Too many failed PIN attempts. Please login with Password to reset your PIN.",
                        status_code=403,
                    )

                if not verify_pin(pin, pin_hash):
                    cur.execute(
                        f"""
                        UPDATE {prefix}EMP_NRM_DEVICE_PIN
                        SET FAILED_ATTEMPTS = NVL(FAILED_ATTEMPTS, 0) + 1,
                            UPDATED_AT = SYSTIMESTAMP
                        WHERE UPPER(EMPLOYEE_ID) = :emp_id AND DEVICE_ID = :dev_id
                        """,
                        {"emp_id": emp_id_target, "dev_id": dev_id},
                    )
                    conn.commit()
                    remaining = max(0, 4 - failed_attempts)
                    msg = (
                        f"Invalid Secure PIN. {remaining} attempt(s) remaining."
                        if remaining > 0
                        else "Invalid Secure PIN. Too many attempts—please login with Password to reset your PIN."
                    )
                    raise AuthError(msg, status_code=401)

                cur.execute(
                    f"""
                    UPDATE {prefix}EMP_NRM_DEVICE_PIN
                    SET FAILED_ATTEMPTS = 0,
                        LAST_USED = SYSTIMESTAMP,
                        UPDATED_AT = SYSTIMESTAMP
                    WHERE UPPER(EMPLOYEE_ID) = :emp_id AND DEVICE_ID = :dev_id
                    """,
                    {"emp_id": emp_id_target, "dev_id": dev_id},
                )
                conn.commit()

                emp_out = _build_employee_out(cur, prefix, emp_id_target, emp_name)
                token = create_access_token(emp_id_target)
                return LoginResponse(
                    success=True,
                    message="PIN login successful",
                    employee=emp_out,
                    access_token=token,
                )
    except AuthError:
        raise
    except oracledb.Error:
        logger.error("Oracle error during PIN authentication")
        raise RuntimeError("Database error. Please try again later.")


# ---------------------------------------------------------------------------
# Employee Data Services
# ---------------------------------------------------------------------------

def get_employee_profile(employee_id: str) -> dict:
    prefix = get_schema_prefix()
    emp_id = employee_id.strip().upper()
    conn = get_connection()
    try:
        with conn.cursor() as cur:
            cur.execute(
                f"""
                SELECT
                    r.EMPLOYEE_ID,
                    r.FIRST_NAME,
                    r.LAST_NAME,
                    r.FULL_NAME,
                    r.EMAIL,
                    r.PHONE,
                    r.DEPARTMENT_NAME,
                    r.DESIGNATION_TITLE,
                    r.JOINING_DATE,
                    r.STATUS,
                    r.ADDRESS,
                    r.DATE_OF_BIRTH,
                    r.GENDER,
                    r.EMERGENCY_CONTACT_NAME,
                    r.EMERGENCY_CONTACT_PHONE,
                    COALESCE(p.PROFILE_PIC, p.PHOTO_URL)
                FROM {prefix}EMPLOYEE_REGISTRATIONS r
                LEFT JOIN {prefix}EMP_NRM_PERSONAL p
                    ON UPPER(p.EMPLOYEE_ID) = UPPER(r.EMPLOYEE_ID)
                WHERE UPPER(r.EMPLOYEE_ID) = :emp_id
                FETCH FIRST 1 ROWS ONLY
                """,
                {"emp_id": emp_id},
            )
            row = cur.fetchone()
            if not row:
                cur.execute(
                    f"""
                    SELECT EMPLOYEE_ID, EMPLOYEE_NAME, EMAIL, STATUS, APPLIED_DATE
                    FROM {prefix}EMP_NRM_EMPLOYEES
                    WHERE UPPER(EMPLOYEE_ID) = :emp_id
                    FETCH FIRST 1 ROWS ONLY
                    """,
                    {"emp_id": emp_id},
                )
                fb = cur.fetchone()
                if not fb:
                    return {"employee_id": emp_id, "full_name": emp_id}
                return {
                    "employee_id": _to_str(fb[0]),
                    "first_name": "",
                    "last_name": "",
                    "full_name": _to_str(fb[1]),
                    "email": _to_str(fb[2]),
                    "phone": "",
                    "department": "DEVELOPMENT",
                    "designation": "Employee",
                    "join_date": _format_date(fb[4]),
                    "employment_status": _to_str(fb[3]) or "ACTIVE",
                    "address": "",
                    "dob": "",
                    "gender": "",
                    "emergency_contact_name": "",
                    "emergency_contact_phone": "",
                    "profile_pic": None,
                }

            return {
                "employee_id": _to_str(row[0]),
                "first_name": _to_str(row[1]),
                "last_name": _to_str(row[2]),
                "full_name": _to_str(row[3]) or f"{_to_str(row[1])} {_to_str(row[2])}".strip(),
                "email": _to_str(row[4]),
                "phone": _to_str(row[5]),
                "department": _to_str(row[6]),
                "designation": _to_str(row[7]),
                "join_date": _format_date(row[8]),
                "employment_status": _to_str(row[9]) or "ACTIVE",
                "address": _to_str(row[10]),
                "dob": _format_date(row[11]),
                "gender": _to_str(row[12]),
                "emergency_contact_name": _to_str(row[13]),
                "emergency_contact_phone": _to_str(row[14]),
                "profile_pic": _to_str(row[15]) if row[15] else None,
            }
    finally:
        conn.close()


def update_employee_profile(employee_id: str, data: dict) -> dict:
    """Persist employee personal details into Oracle and return refreshed profile."""
    prefix = get_schema_prefix()
    emp_id = employee_id.strip().upper()

    first_name = str(data.get("first_name") or "").strip()
    last_name = str(data.get("last_name") or "").strip()
    email = str(data.get("email") or "").strip()
    phone = str(data.get("phone") or "").strip()
    dob = str(data.get("dob") or "").strip()
    address = str(data.get("address") or "").strip()
    gender = data.get("gender")
    ec_name = data.get("emergency_contact_name")
    ec_phone = data.get("emergency_contact_phone")

    if not first_name or not last_name or not email or not phone:
        raise ValueError("First name, last name, email, and phone are required.")

    if dob:
        try:
            datetime.strptime(dob, "%Y-%m-%d")
        except Exception as exc:
            raise ValueError("Invalid date of birth format. Expected YYYY-MM-DD.") from exc

    full_name = f"{first_name} {last_name}".strip()
    conn = get_connection()
    try:
        with conn.cursor() as cur:
            cur.execute(
                f"""
                SELECT COUNT(*)
                FROM {prefix}EMPLOYEE_REGISTRATIONS
                WHERE UPPER(EMPLOYEE_ID) = :emp_id
                """,
                {"emp_id": emp_id},
            )
            reg_exists = cur.fetchone()[0] > 0

            if reg_exists:
                set_clauses = [
                    "FIRST_NAME = :first_name",
                    "LAST_NAME = :last_name",
                    "FULL_NAME = :full_name",
                    "EMAIL = :email",
                    "PHONE = :phone",
                    "ADDRESS = :address",
                    "UPDATED_AT = SYSTIMESTAMP",
                ]
                binds: Dict[str, Any] = {
                    "first_name": first_name,
                    "last_name": last_name,
                    "full_name": full_name,
                    "email": email,
                    "phone": phone,
                    "address": address,
                    "emp_id": emp_id,
                }
                if dob:
                    set_clauses.append("DATE_OF_BIRTH = TO_DATE(:dob, 'YYYY-MM-DD')")
                    binds["dob"] = dob
                if gender is not None:
                    set_clauses.append("GENDER = :gender")
                    binds["gender"] = str(gender).strip()
                if ec_name is not None:
                    set_clauses.append("EMERGENCY_CONTACT_NAME = :ec_name")
                    binds["ec_name"] = str(ec_name).strip()
                if ec_phone is not None:
                    set_clauses.append("EMERGENCY_CONTACT_PHONE = :ec_phone")
                    binds["ec_phone"] = str(ec_phone).strip()

                cur.execute(
                    f"""
                    UPDATE {prefix}EMPLOYEE_REGISTRATIONS
                    SET {", ".join(set_clauses)}
                    WHERE UPPER(EMPLOYEE_ID) = :emp_id
                    """,
                    binds,
                )

            cur.execute(
                f"""
                UPDATE {prefix}EMP_NRM_EMPLOYEES
                SET EMPLOYEE_NAME = :full_name,
                    EMAIL = :email
                WHERE UPPER(EMPLOYEE_ID) = :emp_id
                """,
                {"full_name": full_name, "email": email, "emp_id": emp_id},
            )
        conn.commit()
    finally:
        conn.close()

    return get_employee_profile(emp_id)


def update_employee_photo(employee_id: str, photo_value: Optional[str]) -> dict:
    """Persist employee profile/ID card photo path or URL into EMP_NRM_PERSONAL."""
    prefix = get_schema_prefix()
    emp_id = employee_id.strip().upper()
    clean_val = photo_value.strip() if photo_value else None

    conn = get_connection()
    try:
        with conn.cursor() as cur:
            cur.execute(
                f"""
                SELECT COUNT(*)
                FROM {prefix}EMP_NRM_PERSONAL
                WHERE UPPER(EMPLOYEE_ID) = :emp_id
                """,
                {"emp_id": emp_id},
            )
            exists = cur.fetchone()[0] > 0

            if exists:
                cur.execute(
                    f"""
                    UPDATE {prefix}EMP_NRM_PERSONAL
                    SET PROFILE_PIC = :pic,
                        PHOTO_URL = :pic
                    WHERE UPPER(EMPLOYEE_ID) = :emp_id
                    """,
                    {"pic": clean_val, "emp_id": emp_id},
                )
            else:
                cur.execute(
                    f"""
                    SELECT FIRST_NAME, LAST_NAME, EMAIL, PHONE
                    FROM {prefix}EMPLOYEE_REGISTRATIONS
                    WHERE UPPER(EMPLOYEE_ID) = :emp_id
                    FETCH FIRST 1 ROWS ONLY
                    """,
                    {"emp_id": emp_id},
                )
                reg = cur.fetchone()
                fname = _to_str(reg[0]) if reg else emp_id
                lname = _to_str(reg[1]) if reg else ""
                email = _to_str(reg[2]) if reg else ""
                phone = _to_str(reg[3]) if reg else ""
                cur.execute(
                    f"""
                    INSERT INTO {prefix}EMP_NRM_PERSONAL
                        (EMPLOYEE_ID, FIRST_NAME, LAST_NAME, EMAIL, PHONE, PROFILE_PIC, PHOTO_URL, EFFECTIVE_FROM, IS_CURRENT, VERSION_NO, ACTIVE_FLAG)
                    VALUES
                        (:emp_id, :fname, :lname, :email, :phone, :pic, :pic, SYSTIMESTAMP, 1, 1, 'Y')
                    """,
                    {
                        "emp_id": emp_id,
                        "fname": fname,
                        "lname": lname,
                        "email": email,
                        "phone": phone,
                        "pic": clean_val,
                    },
                )
        conn.commit()
    finally:
        conn.close()

    return get_employee_profile(emp_id)


def get_employee_hierarchy(employee_id: str) -> dict:
    prefix = get_schema_prefix()
    emp_id = employee_id.strip().upper()
    conn = get_connection()
    try:
        with conn.cursor() as cur:
            cur.execute(
                f"""
                SELECT
                    EMPLOYEE_ID,
                    FULL_NAME,
                    DEPARTMENT_NAME,
                    DESIGNATION_TITLE,
                    MANAGER_ID,
                    MANAGER_NAME
                FROM {prefix}EMPLOYEE_REGISTRATIONS
                WHERE UPPER(EMPLOYEE_ID) = :emp_id
                FETCH FIRST 1 ROWS ONLY
                """,
                {"emp_id": emp_id},
            )
            emp_row = cur.fetchone()
            if not emp_row:
                return {
                    "employee": {
                        "employee_id": emp_id,
                        "employee_name": emp_id,
                        "department": "",
                        "designation": "",
                    },
                    "supervisors": [],
                    "team_members": [],
                }

            emp_data = {
                "employee_id": _to_str(emp_row[0]),
                "employee_name": _to_str(emp_row[1]),
                "department": _to_str(emp_row[2]),
                "designation": _to_str(emp_row[3]),
            }
            mgr_id = _to_str(emp_row[4])
            mgr_name = _to_str(emp_row[5])
            supervisors = []
            team_members = []

            if mgr_id or mgr_name:
                mgr_email = ""
                mgr_phone = ""
                mgr_dept = emp_data["department"]
                mgr_desig = "Manager"

                if mgr_id:
                    cur.execute(
                        f"""
                        SELECT MANAGER_NAME, EMAIL, PHONE, DEPARTMENT_ID
                        FROM {prefix}EMP_NRM_MANAGERS
                        WHERE UPPER(MANAGER_ID) = :mgr_id
                        FETCH FIRST 1 ROWS ONLY
                        """,
                        {"mgr_id": mgr_id.upper()},
                    )
                    mrow = cur.fetchone()
                    if mrow:
                        if mrow[0]:
                            mgr_name = _to_str(mrow[0])
                        if mrow[1]:
                            mgr_email = _to_str(mrow[1])
                        if mrow[2]:
                            mgr_phone = _to_str(mrow[2])

                    cur.execute(
                        f"""
                        SELECT FULL_NAME, EMAIL, PHONE, DEPARTMENT_NAME, DESIGNATION_TITLE
                        FROM {prefix}EMPLOYEE_REGISTRATIONS
                        WHERE UPPER(EMPLOYEE_ID) = :mgr_id
                        FETCH FIRST 1 ROWS ONLY
                        """,
                        {"mgr_id": mgr_id.upper()},
                    )
                    reg_mrow = cur.fetchone()
                    if reg_mrow:
                        if reg_mrow[0]:
                            mgr_name = _to_str(reg_mrow[0])
                        if reg_mrow[1]:
                            mgr_email = _to_str(reg_mrow[1])
                        if reg_mrow[2]:
                            mgr_phone = _to_str(reg_mrow[2])
                        if reg_mrow[3]:
                            mgr_dept = _to_str(reg_mrow[3])
                        if reg_mrow[4]:
                            mgr_desig = _to_str(reg_mrow[4])

                supervisors.append(
                    {
                        "employee_id": mgr_id or "MGR",
                        "employee_name": mgr_name or "Manager",
                        "department": mgr_dept or "Management",
                        "designation": mgr_desig or "Senior Manager",
                        "email": mgr_email,
                        "phone": mgr_phone,
                    }
                )

                cur.execute(
                    f"""
                    SELECT
                        EMPLOYEE_ID,
                        FULL_NAME,
                        DEPARTMENT_NAME,
                        DESIGNATION_TITLE,
                        EMAIL,
                        PHONE
                    FROM {prefix}EMPLOYEE_REGISTRATIONS
                    WHERE UPPER(MANAGER_ID) = :mgr_id
                      AND UPPER(EMPLOYEE_ID) != :emp_id
                      AND STATUS = 'ACTIVE'
                    ORDER BY FULL_NAME ASC
                    """,
                    {"mgr_id": mgr_id.upper(), "emp_id": emp_id},
                )
                for t in cur.fetchall():
                    team_members.append(
                        {
                            "employee_id": _to_str(t[0]),
                            "employee_name": _to_str(t[1]),
                            "department": _to_str(t[2]),
                            "designation": _to_str(t[3]),
                            "email": _to_str(t[4]),
                            "phone": _to_str(t[5]),
                        }
                    )

            return {
                "employee": emp_data,
                "supervisors": supervisors,
                "team_members": team_members,
            }
    finally:
        conn.close()


def _parse_date_obj(value: Any) -> Optional[date]:
    if value is None:
        return None
    if isinstance(value, datetime):
        return value.date()
    if isinstance(value, date):
        return value
    raw = str(value).strip()
    if not raw:
        return None
    for fmt in ("%Y-%m-%d", "%Y-%m-%d %H:%M:%S", "%d-%b-%y", "%d-%b-%Y"):
        try:
            return datetime.strptime(raw[:19], fmt).date()
        except Exception:
            continue
    try:
        return datetime.fromisoformat(raw.replace("Z", "")).date()
    except Exception:
        return None


def _get_leave_date_map(
    cur: Any,
    prefix: str,
    emp_id: str,
    target_date: Optional[str] = None,
) -> Dict[str, Dict[str, str]]:
    """Build {YYYY-MM-DD: leave metadata} for active (Approved/Pending) leaves."""
    sql = f"""
        SELECT LEAVE_ID, LEAVE_TYPE, START_DATE, END_DATE, STATUS, REASON
        FROM {prefix}EMP_NRM_LEAVE
        WHERE UPPER(EMPLOYEE_ID) = :emp_id
          AND UPPER(NVL(STATUS, 'Pending')) NOT IN ('REJECTED', 'CANCELLED')
    """
    binds: Dict[str, Any] = {"emp_id": emp_id}
    if target_date:
        sql += " AND TO_DATE(:target_date, 'YYYY-MM-DD') BETWEEN TRUNC(START_DATE) AND TRUNC(END_DATE)"
        binds["target_date"] = target_date
    sql += " ORDER BY CASE WHEN UPPER(STATUS) = 'APPROVED' THEN 0 ELSE 1 END, APPLIED_AT DESC"

    cur.execute(sql, binds)
    leave_map: Dict[str, Dict[str, str]] = {}
    for row in cur.fetchall():
        lid = _to_str(row[0])
        ltype = _to_str(row[1]) or "Casual"
        s_dt = _parse_date_obj(row[2])
        e_dt = _parse_date_obj(row[3]) or s_dt
        lstatus = _to_str(row[4]) or "Pending"
        reason = _to_str(row[5])
        if not s_dt or not e_dt:
            continue
        if target_date:
            d_obj = _parse_date_obj(target_date)
            if d_obj and s_dt <= d_obj <= e_dt and target_date not in leave_map:
                leave_map[target_date] = {
                    "leave_id": lid,
                    "leave_type": ltype,
                    "leave_status": lstatus,
                    "reason": reason,
                }
            continue
        day_cursor = s_dt
        while day_cursor <= e_dt:
            d_str = day_cursor.strftime("%Y-%m-%d")
            if d_str not in leave_map or lstatus.strip().lower() == "approved":
                leave_map[d_str] = {
                    "leave_id": lid,
                    "leave_type": ltype,
                    "leave_status": lstatus,
                    "reason": reason,
                }
            day_cursor += timedelta(days=1)
    return leave_map


def _build_leave_note(leave_info: Dict[str, str]) -> str:
    ltype = leave_info.get("leave_type") or "Leave"
    lstatus = leave_info.get("leave_status") or "Pending"
    reason = leave_info.get("reason") or ""
    base = f"On Leave ({ltype} - {lstatus})"
    return f"{base}: {reason}" if reason else base


def _ses_client():
    if boto3 is None:
        raise RuntimeError("boto3 is not installed")
    kwargs: Dict[str, Any] = {"region_name": _AWS_REGION}
    if _AWS_SES_ACCESS_KEY_ID and _AWS_SES_SECRET_ACCESS_KEY:
        kwargs["aws_access_key_id"] = _AWS_SES_ACCESS_KEY_ID
        kwargs["aws_secret_access_key"] = _AWS_SES_SECRET_ACCESS_KEY
    return boto3.client("ses", **kwargs)


def _sign_leave_token(leave_id: str, action: str) -> str:
    payload = f"{leave_id}|{action}"
    sig = hmac.new(
        _LEAVE_SIGNING_SECRET.encode("utf-8"),
        payload.encode("utf-8"),
        hashlib.sha256,
    ).hexdigest()
    return base64.urlsafe_b64encode(f"{payload}|{sig}".encode("utf-8")).decode("utf-8")


def _email_shell_html(
    icon: str,
    heading: str,
    subheading: str,
    rows_html: str,
    footer_note: str = "",
    action_html: str = "",
) -> str:
    safe_heading = html.escape(heading)
    safe_subheading = html.escape(subheading)
    safe_admin = html.escape(_ADMIN_EMAIL)
    return f"""<!DOCTYPE html>
<html lang="en">
<head><meta charset="UTF-8"><meta name="viewport" content="width=device-width,initial-scale=1.0">
<title>{safe_heading} – ChakoraHub</title></head>
<body style="margin:0;padding:0;background-color:#eef2f7;font-family:Arial,Helvetica,sans-serif;">
  <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background-color:#eef2f7;padding:32px 0;">
    <tr><td align="center">
      <table role="presentation" width="600" cellpadding="0" cellspacing="0" border="0" style="max-width:600px;width:100%;background-color:#ffffff;border-radius:12px;overflow:hidden;box-shadow:0 4px 24px rgba(0,0,0,0.08);">
        <tr><td align="center" style="padding:36px 32px 24px;">
          <div style="font-size:48px;line-height:1;margin-bottom:8px;">{icon}</div>
          <div style="font-size:18px;font-weight:700;color:#1a2340;letter-spacing:0.04em;margin-bottom:10px;">ChakoraHub</div>
          <div style="font-size:15px;color:#5b9bd5;font-weight:500;">{safe_subheading}</div>
        </td></tr>
        <tr><td style="padding:0 32px 32px;">
          <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0" style="background-color:#f0f5fb;border-radius:10px;border-left:4px solid #4a90d9;overflow:hidden;">
            <tr><td style="padding:20px 24px;">
              <table role="presentation" width="100%" cellpadding="0" cellspacing="0" border="0">{rows_html}</table>
            </td></tr>
          </table>
          {action_html}
        </td></tr>
        <tr><td align="center" style="padding:20px 32px 36px;border-top:1px solid #edf2f7;">
          <p style="margin:0;font-size:13px;color:#a0aec0;line-height:1.7;">
            {html.escape(footer_note)}Questions? Write to
            <a href="mailto:{safe_admin}" style="color:#5b9bd5;text-decoration:none;font-weight:600;">{safe_admin}</a>
          </p>
        </td></tr>
      </table>
    </td></tr>
  </table>
</body></html>"""


def _email_row_html(icon: str, label: str, value: str) -> str:
    return (
        f'<tr><td width="36" valign="middle" style="padding:10px 8px 10px 0;font-size:18px;">{icon}</td>'
        f'<td width="160" valign="middle" style="padding:10px 8px;font-size:14px;font-weight:700;color:#2d3748;">{html.escape(label)}</td>'
        f'<td valign="middle" style="padding:10px 8px;font-size:14px;color:#2d3748;">{html.escape(value or "—")}</td></tr>'
    )


def _resolve_employee_and_manager_contacts(cur: Any, prefix: str, emp_id: str) -> Dict[str, str]:
    emp_name = emp_id
    emp_email = ""
    mgr_id = ""
    mgr_email = ""

    cur.execute(
        f"""
        SELECT FULL_NAME, EMAIL, MANAGER_ID
        FROM {prefix}EMPLOYEE_REGISTRATIONS
        WHERE UPPER(EMPLOYEE_ID) = :emp_id
        FETCH FIRST 1 ROWS ONLY
        """,
        {"emp_id": emp_id},
    )
    reg_row = cur.fetchone()
    if reg_row:
        emp_name = _to_str(reg_row[0]) or emp_name
        emp_email = _to_str(reg_row[1]) or emp_email
        mgr_id = _to_str(reg_row[2]) or mgr_id

    cur.execute(
        f"""
        SELECT EMPLOYEE_NAME, EMAIL
        FROM {prefix}EMP_NRM_EMPLOYEES
        WHERE UPPER(EMPLOYEE_ID) = :emp_id
        FETCH FIRST 1 ROWS ONLY
        """,
        {"emp_id": emp_id},
    )
    emp_row = cur.fetchone()
    if emp_row:
        emp_name = _to_str(emp_row[0]) or emp_name
        emp_email = emp_email or _to_str(emp_row[1])

    if not mgr_id:
        try:
            cur.execute(
                f"""
                SELECT MANAGER_ID
                FROM {prefix}EMP_NRM_JOB_WORK
                WHERE UPPER(EMPLOYEE_ID) = :emp_id
                FETCH FIRST 1 ROWS ONLY
                """,
                {"emp_id": emp_id},
            )
            jw_row = cur.fetchone()
            if jw_row and jw_row[0]:
                mgr_id = _to_str(jw_row[0])
        except Exception:
            pass

    if mgr_id:
        mgr_upper = mgr_id.strip().upper()
        cur.execute(
            f"""
            SELECT EMAIL
            FROM {prefix}EMP_NRM_MANAGERS
            WHERE UPPER(MANAGER_ID) = :mgr_id
            FETCH FIRST 1 ROWS ONLY
            """,
            {"mgr_id": mgr_upper},
        )
        m_row = cur.fetchone()
        if m_row and m_row[0]:
            mgr_email = _to_str(m_row[0])

        if not mgr_email:
            cur.execute(
                f"""
                SELECT EMAIL
                FROM {prefix}EMPLOYEE_REGISTRATIONS
                WHERE UPPER(EMPLOYEE_ID) = :mgr_id
                FETCH FIRST 1 ROWS ONLY
                """,
                {"mgr_id": mgr_upper},
            )
            mr_row = cur.fetchone()
            if mr_row and mr_row[0]:
                mgr_email = _to_str(mr_row[0])

        if not mgr_email:
            cur.execute(
                f"""
                SELECT EMAIL
                FROM {prefix}EMP_NRM_EMPLOYEES
                WHERE UPPER(EMPLOYEE_ID) = :mgr_id
                FETCH FIRST 1 ROWS ONLY
                """,
                {"mgr_id": mgr_upper},
            )
            me_row = cur.fetchone()
            if me_row and me_row[0]:
                mgr_email = _to_str(me_row[0])

    return {
        "employee_name": emp_name,
        "employee_email": emp_email,
        "manager_id": mgr_id.upper() if mgr_id else "",
        "manager_email": mgr_email,
    }


def _invalidate_portal_leave_cache(employee_id: str, manager_id: str = "") -> bool:
    """Clear employee-service Redis leave caches so Portal reflects mobile changes immediately."""
    emp_clean = employee_id.strip().upper()
    keys = [
        f"leave:{emp_clean}",
        f"emp_service:leave_history:{emp_clean}",
    ]
    if manager_id:
        keys.append(f"emp_service:manager_pending_leaves:{manager_id.strip().upper()}")

    payload = json.dumps({"keys": keys, "db": _REDIS_EMPLOYEE_DB}).encode("utf-8")
    req = urllib.request.Request(
        url=f"{_REDIS_SERVICE_URL}/redis/delete",
        data=payload,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=1.5) as resp:
            raw = resp.read().decode("utf-8")
            logger.info("Portal Redis leave cache invalidated for %s: %s", emp_clean, raw)
            return True
    except Exception as exc:
        logger.warning("Portal Redis leave cache invalidation skipped (%s): %s", emp_clean, exc)
        return False


def _send_leave_emails_async(
    *,
    employee_id: str,
    employee_name: str,
    employee_email: str,
    manager_email: str,
    leave_id: str,
    leave_type: str,
    start_date: str,
    end_date: str,
    total_days: float,
    reason: str,
) -> None:
    """Send leave confirmation email to employee and approval request to manager/admin."""
    def _worker() -> None:
        try:
            ses = _ses_client()
            sender = _SES_SENDER_EMAIL
            days_label = f"{int(total_days) if total_days == int(total_days) else total_days} day(s)"
            common_rows = (
                _email_row_html("📋", "Leave Type", leave_type or "Casual")
                + _email_row_html("📅", "From", start_date)
                + _email_row_html("📅", "To", end_date)
                + _email_row_html("⏱️", "Duration", days_label)
                + _email_row_html("📝", "Reason", reason or "—")
            )

            if employee_email:
                emp_rows = (
                    _email_row_html("🔖", "Leave ID", leave_id or "—")
                    + common_rows
                    + _email_row_html("📊", "Status", "Pending — awaiting manager approval")
                )
                emp_html = _email_shell_html(
                    icon="📅",
                    heading="Leave Application Received",
                    subheading="Your leave request has been submitted from the ChakoraHub mobile app",
                    rows_html=emp_rows,
                    footer_note="You will be notified once your manager reviews the request. ",
                )
                emp_text = (
                    f"Hi {employee_name},\n\n"
                    f"Your leave application has been submitted.\n\n"
                    f"Leave ID  : {leave_id}\n"
                    f"Type      : {leave_type}\n"
                    f"From      : {start_date}  To: {end_date} ({days_label})\n"
                    f"Reason    : {reason or '—'}\n"
                    f"Status    : Pending\n\n"
                    f"Regards,\nChakoraHub Team"
                )
                ses.send_email(
                    Source=sender,
                    Destination={"ToAddresses": [employee_email]},
                    Message={
                        "Subject": {"Data": f"Leave Application Submitted – {leave_type} ({start_date} to {end_date})"},
                        "Body": {"Html": {"Data": emp_html}, "Text": {"Data": emp_text}},
                    },
                )
                logger.info("Leave confirmation email sent to employee %s (%s)", employee_id, employee_email)

            approver_email = manager_email or _ADMIN_EMAIL
            if approver_email:
                approve_token = _sign_leave_token(leave_id, "approve") if leave_id else ""
                reject_token = _sign_leave_token(leave_id, "reject") if leave_id else ""
                action_base = f"{_PUBLIC_APP_URL}/manager/leave-action"
                action_html = ""
                if leave_id:
                    action_html = f"""
                    <div style="margin-top:24px;text-align:center;">
                      <a href="{action_base}?token={approve_token}"
                         style="display:inline-block;padding:12px 28px;background:#22c55e;color:#fff;font-weight:700;font-size:14px;border-radius:8px;text-decoration:none;margin-right:12px;">
                        ✅ Approve
                      </a>
                      <a href="{action_base}?token={reject_token}"
                         style="display:inline-block;padding:12px 28px;background:#ef4444;color:#fff;font-weight:700;font-size:14px;border-radius:8px;text-decoration:none;">
                        ❌ Reject
                      </a>
                    </div>"""
                mgr_rows = (
                    _email_row_html("👤", "Employee", f"{employee_name} ({employee_id})")
                    + common_rows
                )
                mgr_html = _email_shell_html(
                    icon="📋",
                    heading="Leave Request",
                    subheading=f"New Leave Request from {employee_name}",
                    rows_html=mgr_rows,
                    action_html=action_html,
                )
                mgr_text = (
                    f"Leave Request from {employee_name} ({employee_id})\n"
                    f"Type: {leave_type}  From: {start_date}  To: {end_date} ({days_label})\n"
                    f"Reason: {reason or '—'}\n\n"
                    f"Approve: {action_base}?token={approve_token}\n"
                    f"Reject:  {action_base}?token={reject_token}\n"
                )
                ses.send_email(
                    Source=sender,
                    Destination={"ToAddresses": [approver_email]},
                    Message={
                        "Subject": {"Data": f"Leave Request from {employee_name} ({leave_type})"},
                        "Body": {"Html": {"Data": mgr_html}, "Text": {"Data": mgr_text}},
                    },
                )
                logger.info("Leave approval email sent to %s for leave %s", approver_email, leave_id)
        except Exception as exc:
            logger.warning("Leave email send failed (non-fatal) for %s leave %s: %s", employee_id, leave_id, exc)

    threading.Thread(target=_worker, daemon=True).start()


def get_employee_timesheet(employee_id: str) -> list[dict]:
    prefix = get_schema_prefix()
    emp_id = employee_id.strip().upper()
    conn = get_connection()
    try:
        with conn.cursor() as cur:
            leave_map = _get_leave_date_map(cur, prefix, emp_id)
            cur.execute(
                f"""
                SELECT WORK_DATE, LOGIN_TIME, LOGOUT_TIME, NOTES
                FROM {prefix}EMP_NRM_TIMESHEETS
                WHERE UPPER(EMPLOYEE_ID) = :emp_id
                ORDER BY WORK_DATE DESC
                """,
                {"emp_id": emp_id},
            )
            entries: list[dict] = []
            seen_dates: set[str] = set()
            for r in cur.fetchall():
                d_str = _format_date(r[0])
                if not d_str:
                    continue
                seen_dates.add(d_str)
                linfo = leave_map.get(d_str)
                note_val = _to_str(r[3])
                if linfo and not note_val:
                    note_val = _build_leave_note(linfo)
                entries.append(
                    {
                        "date": d_str,
                        "login_time": _to_str(r[1]),
                        "logout_time": _to_str(r[2]),
                        "notes": note_val,
                        "leave_status": linfo["leave_status"] if linfo else None,
                        "leave_type": linfo["leave_type"] if linfo else None,
                        "leave_id": linfo["leave_id"] if linfo else None,
                        "is_on_leave": bool(linfo),
                    }
                )

            for d_str, linfo in leave_map.items():
                if d_str not in seen_dates:
                    entries.append(
                        {
                            "date": d_str,
                            "login_time": "",
                            "logout_time": "",
                            "notes": _build_leave_note(linfo),
                            "leave_status": linfo["leave_status"],
                            "leave_type": linfo["leave_type"],
                            "leave_id": linfo["leave_id"],
                            "is_on_leave": True,
                        }
                    )

            entries.sort(key=lambda item: item.get("date") or "", reverse=True)
            return entries
    finally:
        conn.close()


def get_employee_timesheet_by_date(employee_id: str, work_date: str) -> Optional[dict]:
    prefix = get_schema_prefix()
    emp_id = employee_id.strip().upper()
    conn = get_connection()
    try:
        with conn.cursor() as cur:
            leave_map = _get_leave_date_map(cur, prefix, emp_id, target_date=work_date)
            linfo = leave_map.get(work_date)
            cur.execute(
                f"""
                SELECT WORK_DATE, LOGIN_TIME, LOGOUT_TIME, NOTES
                FROM {prefix}EMP_NRM_TIMESHEETS
                WHERE UPPER(EMPLOYEE_ID) = :emp_id
                  AND TRUNC(WORK_DATE) = TO_DATE(:work_date, 'YYYY-MM-DD')
                FETCH FIRST 1 ROWS ONLY
                """,
                {"emp_id": emp_id, "work_date": work_date},
            )
            r = cur.fetchone()
            if not r:
                if linfo:
                    return {
                        "date": work_date,
                        "login_time": "",
                        "logout_time": "",
                        "notes": _build_leave_note(linfo),
                        "leave_status": linfo["leave_status"],
                        "leave_type": linfo["leave_type"],
                        "leave_id": linfo["leave_id"],
                        "is_on_leave": True,
                    }
                return None
            note_val = _to_str(r[3])
            if linfo and not note_val:
                note_val = _build_leave_note(linfo)
            return {
                "date": _format_date(r[0]),
                "login_time": _to_str(r[1]),
                "logout_time": _to_str(r[2]),
                "notes": note_val,
                "leave_status": linfo["leave_status"] if linfo else None,
                "leave_type": linfo["leave_type"] if linfo else None,
                "leave_id": linfo["leave_id"] if linfo else None,
                "is_on_leave": bool(linfo),
            }
    finally:
        conn.close()


def save_employee_timesheet(employee_id: str, data: dict) -> dict:
    prefix = get_schema_prefix()
    emp_id = employee_id.strip().upper()
    work_date = data.get("work_date", "").strip()
    login_time = data.get("login_time", "").strip()
    logout_time = data.get("logout_time", "").strip()
    notes = data.get("notes", "").strip()

    if not work_date:
        raise ValueError("work_date is required (YYYY-MM-DD)")

    try:
        submitted_date = datetime.strptime(work_date, "%Y-%m-%d").date()
    except Exception:
        raise ValueError("Invalid date format. Expected YYYY-MM-DD")

    server_today = date.today()
    if submitted_date < server_today:
        raise ValueError("Past dates are locked and cannot be modified.")
    if submitted_date > server_today:
        raise ValueError("Cannot submit timesheet for future dates.")

    conn = get_connection()
    try:
        with conn.cursor() as cur:
            leave_map = _get_leave_date_map(cur, prefix, emp_id, target_date=work_date)
            linfo = leave_map.get(work_date)
            if linfo and linfo.get("leave_status", "").strip().lower() == "approved":
                raise ValueError(
                    f"Cannot save timesheet for {work_date}: you have an Approved {linfo.get('leave_type', 'Leave')} leave on this date."
                )

            cur.execute(
                f"""
                SELECT COUNT(*)
                FROM {prefix}EMP_NRM_TIMESHEETS
                WHERE UPPER(EMPLOYEE_ID) = :emp_id
                  AND TRUNC(WORK_DATE) = TO_DATE(:work_date, 'YYYY-MM-DD')
                """,
                {"emp_id": emp_id, "work_date": work_date},
            )
            cnt = cur.fetchone()[0]

            if cnt > 0:
                cur.execute(
                    f"""
                    UPDATE {prefix}EMP_NRM_TIMESHEETS
                    SET LOGIN_TIME = :login_time,
                        LOGOUT_TIME = :logout_time,
                        NOTES = :notes,
                        UPDATED_AT = SYSTIMESTAMP
                    WHERE UPPER(EMPLOYEE_ID) = :emp_id
                      AND TRUNC(WORK_DATE) = TO_DATE(:work_date, 'YYYY-MM-DD')
                    """,
                    {
                        "login_time": login_time,
                        "logout_time": logout_time,
                        "notes": notes,
                        "emp_id": emp_id,
                        "work_date": work_date,
                    },
                )
            else:
                cur.execute(
                    f"""
                    INSERT INTO {prefix}EMP_NRM_TIMESHEETS
                        (EMPLOYEE_ID, WORK_DATE, LOGIN_TIME, LOGOUT_TIME, NOTES, CREATED_AT, UPDATED_AT)
                    VALUES
                        (:emp_id, TO_DATE(:work_date, 'YYYY-MM-DD'), :login_time, :logout_time, :notes, SYSTIMESTAMP, SYSTIMESTAMP)
                    """,
                    {
                        "emp_id": emp_id,
                        "work_date": work_date,
                        "login_time": login_time,
                        "logout_time": logout_time,
                        "notes": notes,
                    },
                )
        conn.commit()
        return {"success": True, "message": "Timesheet saved successfully"}
    finally:
        conn.close()


def get_employee_leave(employee_id: str) -> dict:
    prefix = get_schema_prefix()
    emp_id = employee_id.strip().upper()
    conn = get_connection()
    try:
        with conn.cursor() as cur:
            cur.execute(
                f"""
                SELECT LEAVE_TYPE, AVAILABLE
                FROM {prefix}EMP_NRM_LEAVE_BALANCE
                WHERE UPPER(EMPLOYEE_ID) = :emp_id
                """,
                {"emp_id": emp_id},
            )
            casual = 12.0
            sick = 10.0
            privilege = 15.0
            for b in cur.fetchall():
                ltype = str(b[0] or "").lower()
                avail = float(b[1] or 0)
                if "casual" in ltype:
                    casual = avail
                elif "sick" in ltype:
                    sick = avail
                elif "privilege" in ltype or "annual" in ltype or "earned" in ltype:
                    privilege = avail

            cur.execute(
                f"""
                SELECT
                    LEAVE_ID,
                    LEAVE_TYPE,
                    START_DATE,
                    END_DATE,
                    TOTAL_DAYS,
                    REASON,
                    STATUS,
                    APPLIED_AT
                FROM {prefix}EMP_NRM_LEAVE
                WHERE UPPER(EMPLOYEE_ID) = :emp_id
                ORDER BY APPLIED_AT DESC
                """,
                {"emp_id": emp_id},
            )
            hist = [
                {
                    "leave_id": _to_str(row[0]),
                    "employee_id": emp_id,
                    "leave_type": _to_str(row[1]),
                    "start_date": _format_date(row[2]),
                    "end_date": _format_date(row[3]),
                    "total_days": float(row[4] or 1),
                    "reason": _to_str(row[5]),
                    "status": _to_str(row[6]) or "Pending",
                    "applied_on": _format_date(row[7]),
                }
                for row in cur.fetchall()
            ]
            return {
                "balance": {
                    "casualLeave": casual,
                    "sickLeave": sick,
                    "privilegeLeave": privilege,
                },
                "applications": hist,
            }
    finally:
        conn.close()


def apply_employee_leave(employee_id: str, data: dict) -> dict:
    prefix = get_schema_prefix()
    emp_id = employee_id.strip().upper()
    leave_type = data.get("leave_type", "Casual").strip()
    start_date = data.get("start_date", "").strip()
    end_date = data.get("end_date", "").strip()
    reason = data.get("reason", "").strip()

    if not start_date or not end_date:
        raise ValueError("Start date and End date are required")

    try:
        s_date = datetime.strptime(start_date, "%Y-%m-%d").date()
        e_date = datetime.strptime(end_date, "%Y-%m-%d").date()
    except Exception:
        raise ValueError("Invalid date format. Expected YYYY-MM-DD")

    server_today = date.today()
    if s_date < server_today:
        raise ValueError("Leave cannot be applied for past dates.")
    if e_date < s_date:
        raise ValueError("End date cannot be before start date.")

    calc_days = float((e_date - s_date).days + 1)
    total_days = float(data.get("total_days", calc_days))
    if total_days <= 0:
        total_days = calc_days

    conn = get_connection()
    try:
        with conn.cursor() as cur:
            cur.execute(
                f"""
                SELECT LEAVE_TYPE, AVAILABLE
                FROM {prefix}EMP_NRM_LEAVE_BALANCE
                WHERE UPPER(EMPLOYEE_ID) = :emp_id
                """,
                {"emp_id": emp_id},
            )
            avail = 0.0
            found_type = False
            for b in cur.fetchall():
                db_ltype = str(b[0] or "").strip()
                if db_ltype.lower() == leave_type.lower() or (leave_type.lower() in db_ltype.lower()):
                    avail = float(b[1] or 0)
                    found_type = True
                    break

            if not found_type:
                avail = 12.0 if "casual" in leave_type.lower() else (10.0 if "sick" in leave_type.lower() else 15.0)

            if total_days > avail:
                raise ValueError(
                    f"Insufficient {leave_type} leave balance. Available: {int(avail)}, Requested: {int(total_days)}."
                )

            cur.execute(
                f"""
                SELECT COUNT(*)
                FROM {prefix}EMP_NRM_LEAVE
                WHERE UPPER(EMPLOYEE_ID) = :emp_id
                  AND STATUS NOT IN ('Rejected', 'Cancelled')
                  AND START_DATE <= TO_DATE(:edate, 'YYYY-MM-DD')
                  AND END_DATE >= TO_DATE(:sdate, 'YYYY-MM-DD')
                """,
                {"emp_id": emp_id, "sdate": start_date, "edate": end_date},
            )
            if cur.fetchone()[0] > 0:
                raise ValueError("You already have an active leave application covering these dates.")

            cur.execute(
                f"SELECT NVL(MAX(TO_NUMBER(REGEXP_SUBSTR(LEAVE_ID, '^[0-9]+'))), 0) + 1 FROM {prefix}EMP_NRM_LEAVE"
            )
            next_id = str(cur.fetchone()[0])

            cur.execute(
                f"""
                INSERT INTO {prefix}EMP_NRM_LEAVE
                    (LEAVE_ID, EMPLOYEE_ID, LEAVE_TYPE, START_DATE, END_DATE, DURATION_TYPE, TOTAL_DAYS, REASON, STATUS, APPLIED_AT, CREATED_AT, UPDATED_AT)
                VALUES
                    (:lid, :emp_id, :ltype, TO_DATE(:sdate, 'YYYY-MM-DD'), TO_DATE(:edate, 'YYYY-MM-DD'), 'FULL_DAY', :tdays, :reason, 'Pending', SYSTIMESTAMP, SYSTIMESTAMP, SYSTIMESTAMP)
                """,
                {
                    "lid": next_id,
                    "emp_id": emp_id,
                    "ltype": leave_type,
                    "sdate": start_date,
                    "edate": end_date,
                    "tdays": total_days,
                    "reason": reason,
                },
            )
            contacts = _resolve_employee_and_manager_contacts(cur, prefix, emp_id)
        conn.commit()
        cache_cleared = _invalidate_portal_leave_cache(emp_id, contacts.get("manager_id", ""))
        _send_leave_emails_async(
            employee_id=emp_id,
            employee_name=contacts["employee_name"],
            employee_email=contacts["employee_email"],
            manager_email=contacts["manager_email"],
            leave_id=next_id,
            leave_type=leave_type,
            start_date=start_date,
            end_date=end_date,
            total_days=total_days,
            reason=reason,
        )
        return {
            "success": True,
            "message": "Leave application submitted successfully",
            "leave_id": next_id,
            "portal_cache_invalidated": cache_cleared,
            "email_queued": bool(contacts["employee_email"] or contacts["manager_email"] or _ADMIN_EMAIL),
        }
    finally:
        conn.close()


def get_employee_salary(employee_id: str) -> dict:
    prefix = get_schema_prefix()
    emp_id = employee_id.strip().upper()
    conn = get_connection()
    try:
        with conn.cursor() as cur:
            cur.execute(
                f"""
                SELECT FULL_NAME, DEPARTMENT_NAME, STATUS
                FROM {prefix}EMPLOYEE_REGISTRATIONS
                WHERE UPPER(EMPLOYEE_ID) = :emp_id
                FETCH FIRST 1 ROWS ONLY
                """,
                {"emp_id": emp_id},
            )
            erow = cur.fetchone()
            emp_name = _to_str(erow[0]) if erow else emp_id
            emp_dept = _to_str(erow[1]) if erow else "DEVELOPMENT"
            emp_stat = _to_str(erow[2]) if erow else "Active"

            cur.execute(
                f"""
                SELECT BASIC, HRA, ALLOWANCES, DEDUCTIONS, NET_SALARY
                FROM {prefix}EMP_NRM_SALARY
                WHERE UPPER(EMPLOYEE_ID) = :emp_id
                FETCH FIRST 1 ROWS ONLY
                """,
                {"emp_id": emp_id},
            )
            srow = cur.fetchone()
            basic = float(srow[0] or 0) if srow else 25000.0
            hra = float(srow[1] or 0) if srow else 0.0
            allowances = float(srow[2] or 0) if srow else 0.0
            deductions = float(srow[3] or 0) if srow else 0.0
            net = float(srow[4] or 0) if srow else (basic + hra + allowances - deductions)

            cur.execute(
                f"""
                SELECT SLIP_ID, MONTH, YEAR, FILE_PATH, GENERATED_AT
                FROM {prefix}EMP_NRM_SALARY_SLIPS
                WHERE UPPER(EMP_ID) = :emp_id
                ORDER BY YEAR DESC, TO_NUMBER(REGEXP_SUBSTR(MONTH, '^[0-9]+')) DESC
                """,
                {"emp_id": emp_id},
            )
            month_names = {
                "1": "January", "2": "February", "3": "March", "4": "April",
                "5": "May", "6": "June", "7": "July", "8": "August",
                "9": "September", "10": "October", "11": "November", "12": "December",
            }
            slips = []
            for sl in cur.fetchall():
                raw_month = _to_str(sl[1])
                slips.append(
                    {
                        "slipId": _to_str(sl[0]),
                        "month": month_names.get(raw_month, raw_month),
                        "year": int(sl[2] or 2026),
                        "downloadUrl": _to_str(sl[3]),
                        "generatedDate": _format_date(sl[4]),
                    }
                )

            return {
                "employeeInfo": {
                    "employeeId": emp_id,
                    "name": emp_name,
                    "department": emp_dept,
                    "status": emp_stat,
                },
                "salaryBreakdown": {
                    "basic": basic,
                    "hra": hra,
                    "allowances": allowances,
                    "deductions": deductions,
                    "netSalary": net,
                },
                "salarySlips": slips,
            }
    finally:
        conn.close()


def get_employee_id_card(employee_id: str) -> dict:
    prefix = get_schema_prefix()
    emp_id = employee_id.strip().upper()
    conn = get_connection()
    try:
        with conn.cursor() as cur:
            cur.execute(
                f"""
                SELECT
                    i.ID_NUMBER,
                    i.ISSUE_DATE,
                    i.EXPIRY_DATE,
                    r.JOINING_DATE,
                    r.STATUS,
                    r.FULL_NAME,
                    r.DEPARTMENT_NAME,
                    r.DESIGNATION_TITLE,
                    COALESCE(p.PHOTO_URL, p.PROFILE_PIC) AS PHOTO_URL
                FROM {prefix}EMPLOYEE_REGISTRATIONS r
                LEFT JOIN {prefix}EMP_NRM_IDCARD i
                    ON UPPER(i.EMPLOYEE_ID) = UPPER(r.EMPLOYEE_ID)
                LEFT JOIN {prefix}EMP_NRM_PERSONAL p
                    ON UPPER(p.EMPLOYEE_ID) = UPPER(r.EMPLOYEE_ID)
                WHERE UPPER(r.EMPLOYEE_ID) = :emp_id
                FETCH FIRST 1 ROWS ONLY
                """,
                {"emp_id": emp_id},
            )
            row = cur.fetchone()
            if not row:
                return {
                    "employee_id": emp_id,
                    "name": emp_id,
                    "department": "DEVELOPMENT",
                    "designation": "Developer",
                    "id_number": f"ID-{emp_id}",
                    "issue_date": None,
                    "expiry_date": None,
                    "join_date": None,
                    "employment_status": "ACTIVE",
                    "photo_url": None,
                    "employeeId": emp_id,
                    "employeeName": emp_id,
                    "idNumber": f"ID-{emp_id}",
                    "issueDate": None,
                    "expiryDate": None,
                    "joinDate": None,
                    "employmentStatus": "ACTIVE",
                    "profileImage": None,
                    "photoUrl": None,
                }

            photo = _to_str(row[8]) if row[8] else None
            emp_name = _to_str(row[5]) or emp_id
            dept = _to_str(row[6]) or "DEVELOPMENT"
            desig = _to_str(row[7]) or "Developer"
            id_num = _to_str(row[0]) or f"ID-{emp_id}"
            issue = _format_date(row[1])
            expiry = _format_date(row[2])
            join = _format_date(row[3])
            emp_status = _to_str(row[4]) or "ACTIVE"
            return {
                "employee_id": emp_id,
                "name": emp_name,
                "department": dept,
                "designation": desig,
                "id_number": id_num,
                "issue_date": issue,
                "expiry_date": expiry,
                "join_date": join,
                "employment_status": emp_status,
                "photo_url": photo,
                "employeeId": emp_id,
                "employeeName": emp_name,
                "idNumber": id_num,
                "issueDate": issue,
                "expiryDate": expiry,
                "joinDate": join,
                "employmentStatus": emp_status,
                "profileImage": photo,
                "photoUrl": photo,
            }
    finally:
        conn.close()


def get_employee_appraisal(employee_id: str) -> dict:
    prefix = get_schema_prefix()
    emp_id = employee_id.strip().upper()
    conn = get_connection()
    try:
        with conn.cursor() as cur:
            cur.execute(
                f"""
                SELECT SUMMARY_ID, FINAL_RATING, COMMENTS, APPRAISAL_DATE, SUBMITTED_BY
                FROM {prefix}EMP_NRM_APPRAISAL_SUMMARY
                WHERE UPPER(EMPLOYEE_ID) = :emp_id
                FETCH FIRST 1 ROWS ONLY
                """,
                {"emp_id": emp_id},
            )
            srow = cur.fetchone()
            summary = {
                "finalRating": float(srow[1] or 4.5) if srow else 4.5,
                "comments": _to_str(srow[2]) if srow else "Consistently meets and exceeds performance objectives.",
                "appraisalDate": _format_date(srow[3]) if srow else "2026-06-30",
                "submittedBy": _to_str(srow[4]) if srow else "Manager",
            }

            cur.execute(
                f"""
                SELECT GOAL_DESCRIPTION, TARGET_DATE, STATUS
                FROM {prefix}EMP_NRM_APPRAISAL_GOALS
                WHERE UPPER(EMPLOYEE_ID) = :emp_id
                """,
                {"emp_id": emp_id},
            )
            goals = [
                {
                    "description": _to_str(g[0]),
                    "targetDate": _format_date(g[1]),
                    "status": _to_str(g[2]) or "In Progress",
                }
                for g in cur.fetchall()
            ]

            cur.execute(
                f"""
                SELECT COMPETENCY_NAME, RATING, COMMENTS
                FROM {prefix}EMP_NRM_APPRAISAL_COMPETENCIES
                WHERE UPPER(EMPLOYEE_ID) = :emp_id
                """,
                {"emp_id": emp_id},
            )
            competencies = [
                {
                    "name": _to_str(c[0]),
                    "rating": float(c[1] or 4.0),
                    "comments": _to_str(c[2]),
                }
                for c in cur.fetchall()
            ]

            cur.execute(
                f"""
                SELECT SKILL_NAME, PROFICIENCY_LEVEL, YEARS_OF_EXPERIENCE
                FROM {prefix}EMP_NRM_APPRAISAL_SKILLS
                WHERE UPPER(EMPLOYEE_ID) = :emp_id
                """,
                {"emp_id": emp_id},
            )
            skills = [
                {
                    "skill": _to_str(sk[0]),
                    "level": _to_str(sk[1]),
                    "years": float(sk[2] or 1),
                }
                for sk in cur.fetchall()
            ]

            return {
                "employeeId": emp_id,
                "summary": summary,
                "goals": goals,
                "competencies": competencies,
                "skills": skills,
            }
    finally:
        conn.close()


# ---------------------------------------------------------------------------
# FastAPI App, Lifespan & Routers
# ---------------------------------------------------------------------------

@asynccontextmanager
async def lifespan(app: FastAPI):
    logger.info("ChakoraHub Employee Backend starting...")
    try:
        ensure_pin_table()
    except Exception as exc:
        logger.warning("Could not ensure EMP_NRM_DEVICE_PIN table on startup: %s", exc)
    yield
    logger.info("ChakoraHub Employee Backend shutting down...")
    close_pool()


app = FastAPI(
    title="ChakoraHub Employee API",
    version="1.0.0",
    description="Employee authentication and management API backed by Oracle.",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)

auth_router = APIRouter(prefix="/api/auth", tags=["auth"])
employee_router = APIRouter(prefix="/api/employee", tags=["employee"])
appraisal_router = APIRouter(prefix="/api/appraisal", tags=["appraisal"])


@auth_router.post("/login", response_model=LoginResponse)
def login(request: LoginRequest) -> LoginResponse:
    try:
        return authenticate_employee(identifier=request.employee_id, password=request.pin)
    except AuthError as exc:
        raise HTTPException(status_code=exc.status_code, detail=str(exc)) from exc
    except RuntimeError as exc:
        logger.exception("Server error during login for identifier=%s", request.employee_id)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=(
                str(exc)
                if "Database" in str(exc)
                else "Cannot connect to Oracle Database (Network Timeout). Please verify your internet or mobile hotspot."
            ),
        ) from exc


@auth_router.post("/pin/status")
def pin_status(request: PinStatusRequest) -> Dict[str, Any]:
    try:
        return get_pin_status(request.identifier, request.device_id)
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to check PIN status: {str(exc)}",
        ) from exc


@auth_router.post("/pin/setup")
def pin_setup(
    request: PinSetupRequest,
    employee_id: str = Depends(get_current_employee_id),
) -> Dict[str, Any]:
    try:
        return setup_employee_pin(
            employee_id=employee_id,
            device_id=request.device_id,
            device_name=request.device_name,
            platform=request.platform,
            pin=request.pin,
        )
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to save Secure PIN: {str(exc)}",
        ) from exc


@auth_router.post("/pin/login", response_model=LoginResponse)
def pin_login(request: PinLoginRequest) -> LoginResponse:
    try:
        return authenticate_with_pin(
            identifier=request.identifier,
            device_id=request.device_id,
            pin=request.pin,
        )
    except AuthError as exc:
        raise HTTPException(status_code=exc.status_code, detail=str(exc)) from exc
    except RuntimeError as exc:
        raise HTTPException(status_code=status.HTTP_500_INTERNAL_SERVER_ERROR, detail=str(exc)) from exc


@auth_router.get("/me")
def get_auth_me(employee_id: str = Depends(get_current_employee_id)) -> Dict[str, Any]:
    profile = get_employee_profile(employee_id)
    return {
        "employee_id": profile.get("employee_id", employee_id),
        "name": profile.get("full_name", employee_id),
        "department": profile.get("department", ""),
        "designation": profile.get("designation", ""),
    }


@employee_router.get("/profile/me")
def get_my_profile(employee_id: str = Depends(get_current_employee_id)) -> Dict[str, Any]:
    try:
        return get_employee_profile(employee_id)
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to fetch profile: {str(exc)}",
        ) from exc


@employee_router.post("/profile/me")
@employee_router.put("/profile/me")
@employee_router.post("/profile/update")
def update_my_profile(
    data: ProfileUpdateRequest,
    employee_id: str = Depends(get_current_employee_id),
) -> Dict[str, Any]:
    try:
        updated = update_employee_profile(employee_id, data.model_dump())
        return {
            "success": True,
            "message": "Profile updated successfully",
            "profile": updated,
        }
    except ValueError as ve:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(ve)) from ve
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to update profile: {str(exc)}",
        ) from exc


_ALLOWED_IMAGE_EXTS = {".jpg", ".jpeg", ".png", ".gif", ".webp"}
_CONTENT_TYPE_EXT_MAP = {
    "image/jpeg": ".jpg",
    "image/jpg": ".jpg",
    "image/png": ".png",
    "image/gif": ".gif",
    "image/webp": ".webp",
}
_MAX_PHOTO_BYTES = 5 * 1024 * 1024


@employee_router.post("/profile/photo")
async def upload_my_profile_photo(
    file: UploadFile = File(...),
    employee_id: str = Depends(get_current_employee_id),
) -> Dict[str, Any]:
    raw_name = os.path.basename(file.filename or "photo.jpg")
    ext = os.path.splitext(raw_name)[1].lower()
    if ext not in _ALLOWED_IMAGE_EXTS:
        ext = _CONTENT_TYPE_EXT_MAP.get((file.content_type or "").lower().strip(), "")
    if ext not in _ALLOWED_IMAGE_EXTS:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Only JPG, PNG, GIF, and WEBP images are supported.",
        )

    content = await file.read()
    if not content:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Uploaded file is empty.",
        )
    if len(content) > _MAX_PHOTO_BYTES:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Profile photo must be 5 MB or smaller.",
        )

    clean_emp = "".join(ch for ch in employee_id.strip().upper() if ch.isalnum() or ch in ("_", "-")) or "EMP"
    filename = f"emp_{clean_emp}_{int(time.time())}{ext}"
    photo_dir = _BASE_DIR / "static" / "profile_photo"
    photo_dir.mkdir(parents=True, exist_ok=True)
    save_path = photo_dir / filename
    save_path.write_bytes(content)

    rel_path = f"profile_photo/{filename}"
    try:
        updated = update_employee_photo(employee_id, rel_path)
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to save profile photo: {str(exc)}",
        ) from exc

    return {
        "success": True,
        "message": "Profile photo uploaded successfully",
        "profile_pic": f"/static/{rel_path}",
        "photo_url": f"/static/{rel_path}",
        "profile": updated,
    }


@employee_router.post("/profile/photo-url")
def update_my_profile_photo_url(
    data: ProfilePhotoUrlRequest,
    employee_id: str = Depends(get_current_employee_id),
) -> Dict[str, Any]:
    try:
        clean_url = data.photo_url.strip()
        updated = update_employee_photo(employee_id, clean_url or None)
        return {
            "success": True,
            "message": "Profile photo updated successfully" if clean_url else "Profile photo reset to avatar.",
            "profile_pic": updated.get("profile_pic"),
            "photo_url": updated.get("profile_pic"),
            "profile": updated,
        }
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to update profile photo URL: {str(exc)}",
        ) from exc


@employee_router.delete("/profile/photo")
def delete_my_profile_photo(
    employee_id: str = Depends(get_current_employee_id),
) -> Dict[str, Any]:
    try:
        updated = update_employee_photo(employee_id, None)
        return {
            "success": True,
            "message": "Profile photo removed.",
            "profile_pic": None,
            "photo_url": None,
            "profile": updated,
        }
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to remove profile photo: {str(exc)}",
        ) from exc


@employee_router.get("/hierarchy/me")
def get_my_hierarchy(employee_id: str = Depends(get_current_employee_id)) -> Dict[str, Any]:
    try:
        return get_employee_hierarchy(employee_id)
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to fetch hierarchy: {str(exc)}",
        ) from exc


@employee_router.get("/timesheet/me")
def get_my_timesheet(
    date_param: Optional[str] = Query(None, alias="date", description="Optional single date filter (YYYY-MM-DD)"),
    employee_id: str = Depends(get_current_employee_id),
) -> Any:
    try:
        if date_param:
            entry = get_employee_timesheet_by_date(employee_id, date_param.strip())
            if not entry:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="No timesheet record found for this date.")
            return entry
        return get_employee_timesheet(employee_id)
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to fetch timesheet: {str(exc)}",
        ) from exc


@employee_router.post("/timesheet/save")
@employee_router.post("/timesheet/me")
def save_my_timesheet(
    data: TimesheetSaveRequest,
    employee_id: str = Depends(get_current_employee_id),
) -> Dict[str, Any]:
    try:
        return save_employee_timesheet(employee_id, data.model_dump())
    except ValueError as ve:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(ve)) from ve
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to save timesheet: {str(exc)}",
        ) from exc


@employee_router.get("/leave/me")
def get_my_leave(employee_id: str = Depends(get_current_employee_id)) -> Dict[str, Any]:
    try:
        return get_employee_leave(employee_id)
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to fetch leave data: {str(exc)}",
        ) from exc


@employee_router.get("/leave/balance/me")
def get_my_leave_balance(employee_id: str = Depends(get_current_employee_id)) -> Dict[str, Any]:
    try:
        return get_employee_leave(employee_id).get("balance", {})
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to fetch leave balance: {str(exc)}",
        ) from exc


@employee_router.post("/leave/apply")
@employee_router.post("/leave/me")
def apply_my_leave(
    data: LeaveApplyRequest,
    employee_id: str = Depends(get_current_employee_id),
) -> Dict[str, Any]:
    try:
        return apply_employee_leave(employee_id, data.model_dump())
    except ValueError as ve:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(ve)) from ve
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to submit leave: {str(exc)}",
        ) from exc


@employee_router.get("/salary/me")
def get_my_salary(employee_id: str = Depends(get_current_employee_id)) -> Dict[str, Any]:
    try:
        return get_employee_salary(employee_id)
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to fetch salary: {str(exc)}",
        ) from exc


@employee_router.get("/id-card/me")
def get_my_id_card(employee_id: str = Depends(get_current_employee_id)) -> Dict[str, Any]:
    try:
        data = get_employee_id_card(employee_id)
        photo_url = data.get("photo_url") or data.get("profileImage")
        emp_id = data.get("employee_id") or data.get("employeeId") or employee_id
        emp_name = data.get("name") or data.get("employeeName") or emp_id
        desig = data.get("designation") or "Developer"
        dept = data.get("department") or "DEVELOPMENT"
        id_num = data.get("id_number") or data.get("idNumber") or f"ID-{emp_id}"
        issue = data.get("issue_date") or data.get("issueDate")
        expiry = data.get("expiry_date") or data.get("expiryDate")
        join = data.get("join_date") or data.get("joinDate")
        status_val = data.get("employment_status") or data.get("employmentStatus") or "ACTIVE"

        return {
            "success": True,
            "employee": {
                "employee_id": emp_id,
                "name": emp_name,
                "designation": desig,
                "department": dept,
                "photo_url": photo_url,
                "id_number": id_num,
                "issue_date": issue,
                "expiry_date": expiry,
                "join_date": join,
                "employment_status": status_val,
            },
            "employeeId": emp_id,
            "employeeName": emp_name,
            "department": dept,
            "designation": desig,
            "idNumber": id_num,
            "issueDate": issue,
            "expiryDate": expiry,
            "joinDate": join,
            "employmentStatus": status_val,
            "profileImage": photo_url,
            "photoUrl": photo_url,
            "photo_url": photo_url,
        }
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to fetch ID card: {str(exc)}",
        ) from exc


@employee_router.get("/appraisal/me")
def get_my_appraisal(employee_id: str = Depends(get_current_employee_id)) -> Dict[str, Any]:
    try:
        return get_employee_appraisal(employee_id)
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to fetch appraisal: {str(exc)}",
        ) from exc


@appraisal_router.get("/me")
def get_appraisal_alias(employee_id: str = Depends(get_current_employee_id)) -> Dict[str, Any]:
    return get_employee_appraisal(employee_id)


app.include_router(auth_router)
app.include_router(employee_router)
app.include_router(appraisal_router)

static_dir = os.path.join(os.path.dirname(__file__), "static")
os.makedirs(os.path.join(static_dir, "profile_photo"), exist_ok=True)
app.mount("/static", StaticFiles(directory=static_dir), name="static")


@app.get("/health", tags=["health"])
def health_check() -> Dict[str, str]:
    return {"status": "ok", "service": "ChakoraHub Employee API"}
