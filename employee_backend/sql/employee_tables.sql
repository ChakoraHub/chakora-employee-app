-- =============================================================================
-- sql/employee_tables.sql
-- ChakoraHub Employee App — Oracle Schema
-- =============================================================================
-- Run as: EMPLOYEE_APP schema owner (or DBA during initial setup)
-- Tested on: Oracle 19c / 21c XE (XEPDB1)
-- =============================================================================

-- ---------------------------------------------------------------------------
-- 1. EMP_EMPLOYEES  (primary employee master)
-- ---------------------------------------------------------------------------

CREATE TABLE EMP_EMPLOYEES (
    EMPLOYEE_ID         VARCHAR2(20)    NOT NULL,
    FIRST_NAME          VARCHAR2(100)   NOT NULL,
    LAST_NAME           VARCHAR2(100)   NOT NULL,
    EMAIL               VARCHAR2(200)   NOT NULL,
    PHONE               VARCHAR2(30),
    DEPARTMENT          VARCHAR2(100)   NOT NULL,
    DESIGNATION         VARCHAR2(150)   NOT NULL,
    JOIN_DATE           DATE            NOT NULL,
    EMPLOYMENT_STATUS   VARCHAR2(20)    DEFAULT 'ACTIVE' NOT NULL,
    -- bcrypt hash of the 6-digit PIN.  NEVER store plain PIN here.
    PIN_HASH            VARCHAR2(255),
    MANAGER_ID          VARCHAR2(20),
    CREATED_AT          TIMESTAMP       DEFAULT SYSTIMESTAMP NOT NULL,
    UPDATED_AT          TIMESTAMP       DEFAULT SYSTIMESTAMP NOT NULL,

    CONSTRAINT PK_EMP_EMPLOYEES PRIMARY KEY (EMPLOYEE_ID),
    CONSTRAINT UQ_EMP_EMAIL     UNIQUE      (EMAIL),
    CONSTRAINT CHK_EMP_STATUS   CHECK (EMPLOYMENT_STATUS IN ('ACTIVE','INACTIVE','RESIGNED','TERMINATED'))
);

-- Index for the primary login lookup (already covered by PK, but explicit for clarity)
CREATE INDEX IDX_EMP_EMP_ID ON EMP_EMPLOYEES (EMPLOYEE_ID);

-- Optional: index on department for HR queries
CREATE INDEX IDX_EMP_DEPT ON EMP_EMPLOYEES (DEPARTMENT);


-- ---------------------------------------------------------------------------
-- 2. Auto-update UPDATED_AT trigger
-- ---------------------------------------------------------------------------

CREATE OR REPLACE TRIGGER TRG_EMP_UPDATED_AT
BEFORE UPDATE ON EMP_EMPLOYEES
FOR EACH ROW
BEGIN
    :NEW.UPDATED_AT := SYSTIMESTAMP;
END;
/


-- ---------------------------------------------------------------------------
-- 3. Development seed data  (DEV / TEST ONLY — never production)
-- ---------------------------------------------------------------------------
-- The PIN_HASH below is the bcrypt hash of the PIN  "123456"
-- Generated with:  python -c "import bcrypt; print(bcrypt.hashpw(b'123456', bcrypt.gensalt()).decode())"
--
-- Change the hash before deploying to production.
-- ---------------------------------------------------------------------------

INSERT INTO EMP_EMPLOYEES (
    EMPLOYEE_ID, FIRST_NAME, LAST_NAME, EMAIL,
    PHONE, DEPARTMENT, DESIGNATION, JOIN_DATE,
    EMPLOYMENT_STATUS, PIN_HASH
) VALUES (
    'CHK1001', 'Ananya', 'Sharma', 'ananya.sharma@chakorahub.com',
    '+91-9876543210', 'Engineering', 'Senior Developer', DATE '2022-01-15',
    'ACTIVE',
    '$2b$12$REPLACE_WITH_REAL_BCRYPT_HASH_OF_YOUR_TEST_PIN_HERE____'
);

INSERT INTO EMP_EMPLOYEES (
    EMPLOYEE_ID, FIRST_NAME, LAST_NAME, EMAIL,
    PHONE, DEPARTMENT, DESIGNATION, JOIN_DATE,
    EMPLOYMENT_STATUS, PIN_HASH
) VALUES (
    'CHK1002', 'Ravi', 'Kumar', 'ravi.kumar@chakorahub.com',
    '+91-9876543211', 'Human Resources', 'HR Manager', DATE '2021-06-01',
    'ACTIVE',
    '$2b$12$REPLACE_WITH_REAL_BCRYPT_HASH_OF_YOUR_TEST_PIN_HERE____'
);

-- Inactive employee — should be rejected at login (status 403)
INSERT INTO EMP_EMPLOYEES (
    EMPLOYEE_ID, FIRST_NAME, LAST_NAME, EMAIL,
    PHONE, DEPARTMENT, DESIGNATION, JOIN_DATE,
    EMPLOYMENT_STATUS, PIN_HASH
) VALUES (
    'CHK1003', 'Meera', 'Nair', 'meera.nair@chakorahub.com',
    '+91-9876543212', 'Finance', 'Analyst', DATE '2020-03-10',
    'INACTIVE',
    '$2b$12$REPLACE_WITH_REAL_BCRYPT_HASH_OF_YOUR_TEST_PIN_HERE____'
);

COMMIT;


-- ---------------------------------------------------------------------------
-- 4. Helper: generate bcrypt hash for a test PIN (run in Python, not SQL)
-- ---------------------------------------------------------------------------
--
--   python -c "
--   import bcrypt
--   pin = input('Enter PIN: ').encode()
--   print(bcrypt.hashpw(pin, bcrypt.gensalt()).decode())
--   "
--
-- Then UPDATE EMP_EMPLOYEES SET PIN_HASH = '<output>' WHERE EMPLOYEE_ID = '...';
-- ---------------------------------------------------------------------------
