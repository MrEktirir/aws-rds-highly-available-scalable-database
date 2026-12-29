\set ON_ERROR_STOP on

BEGIN;

-- Restrict default public access.

REVOKE ALL ON DATABASE jlis FROM PUBLIC;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
REVOKE ALL ON SCHEMA jlis FROM PUBLIC;

-- Database access.

GRANT CONNECT ON DATABASE jlis
TO app_user, readonly_user;

GRANT USAGE ON SCHEMA jlis
TO app_user, readonly_user;

-- Transactional application permissions.

GRANT SELECT, INSERT, UPDATE, DELETE
ON ALL TABLES IN SCHEMA jlis
TO app_user;

GRANT USAGE, SELECT
ON ALL SEQUENCES IN SCHEMA jlis
TO app_user;

-- Analytical workload permissions.

GRANT SELECT
ON ALL TABLES IN SCHEMA jlis
TO readonly_user;

-- Permissions for future objects created by dbadmin.

ALTER DEFAULT PRIVILEGES
FOR ROLE dbadmin IN SCHEMA jlis
GRANT SELECT, INSERT, UPDATE, DELETE
ON TABLES TO app_user;

ALTER DEFAULT PRIVILEGES
FOR ROLE dbadmin IN SCHEMA jlis
GRANT USAGE, SELECT
ON SEQUENCES TO app_user;

ALTER DEFAULT PRIVILEGES
FOR ROLE dbadmin IN SCHEMA jlis
GRANT SELECT
ON TABLES TO readonly_user;

-- Default search paths.

ALTER ROLE app_user
IN DATABASE jlis
SET search_path TO jlis, public;

ALTER ROLE readonly_user
IN DATABASE jlis
SET search_path TO jlis, public;

COMMIT;
