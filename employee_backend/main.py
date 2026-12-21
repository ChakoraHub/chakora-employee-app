# employee_backend/main.py
#
# Single-file FastAPI application for ChakoraHub Employee Portal.
# Start with: python -m uvicorn main:app --host 0.0.0.0 --port 8040 --reload

from contextlib import asynccontextmanager
from datetime import date, datetime, timedelta, timezone
import logging
import os
import pathlib
from typing import Any, Dict, Optional

import bcrypt
from dotenv import load_dotenv
from fastapi import APIRouter, Depends, FastAPI, HTTPException, Query, status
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

                try:
                    pwd_valid = check_password_hash(stored_hash, password)
                except Exception:
                    logger.error("check_password_hash error for employee (hash format)")
                    pwd_valid = False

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
                    p.PROFILE_PIC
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


def get_employee_timesheet(employee_id: str) -> list[dict]:
    prefix = get_schema_prefix()
    emp_id = employee_id.strip().upper()
    conn = get_connection()
    try:
        with conn.cursor() as cur:
            cur.execute(
                f"""
                SELECT WORK_DATE, LOGIN_TIME, LOGOUT_TIME, NOTES
                FROM {prefix}EMP_NRM_TIMESHEETS
                WHERE UPPER(EMPLOYEE_ID) = :emp_id
                ORDER BY WORK_DATE DESC
                """,
                {"emp_id": emp_id},
            )
            return [
                {
                    "date": _format_date(r[0]),
                    "login_time": _to_str(r[1]),
                    "logout_time": _to_str(r[2]),
                    "notes": _to_str(r[3]),
                }
                for r in cur.fetchall()
            ]
    finally:
        conn.close()


def get_employee_timesheet_by_date(employee_id: str, work_date: str) -> Optional[dict]:
    prefix = get_schema_prefix()
    emp_id = employee_id.strip().upper()
    conn = get_connection()
    try:
        with conn.cursor() as cur:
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
                return None
            return {
                "date": _format_date(r[0]),
                "login_time": _to_str(r[1]),
                "logout_time": _to_str(r[2]),
                "notes": _to_str(r[3]),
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
        conn.commit()
        return {
            "success": True,
            "message": "Leave application submitted successfully",
            "leave_id": next_id,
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
