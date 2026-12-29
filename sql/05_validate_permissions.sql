\set ON_ERROR_STOP on

WITH roles AS (
    SELECT unnest(
        ARRAY['app_user', 'readonly_user']
    ) AS role_name
),
privileges AS (
    SELECT unnest(
        ARRAY[
            'SELECT',
            'INSERT',
            'UPDATE',
            'DELETE',
            'TRUNCATE'
        ]
    ) AS privilege
)
SELECT
    role_name,
    privilege,
    has_table_privilege(
        role_name,
        'jlis.inventory',
        privilege
    ) AS actual,
    CASE
        WHEN privilege = 'SELECT' THEN true
        WHEN role_name = 'app_user'
            AND privilege IN (
                'INSERT', 'UPDATE', 'DELETE'
            )
            THEN true
        ELSE false
    END AS expected
FROM roles
CROSS JOIN privileges
ORDER BY role_name, privilege;

SELECT
    rolname,
    rolcanlogin,
    rolsuper,
    rolcreatedb,
    rolcreaterole,
    rolreplication
FROM pg_roles
WHERE rolname IN (
    'app_user',
    'readonly_user'
);

SELECT
    role_name,
    has_schema_privilege(
        role_name, 'jlis', 'USAGE'
    ) AS schema_usage,
    has_schema_privilege(
        role_name, 'jlis', 'CREATE'
    ) AS schema_create
FROM (
    VALUES
        ('app_user'),
        ('readonly_user')
) AS roles(role_name);
