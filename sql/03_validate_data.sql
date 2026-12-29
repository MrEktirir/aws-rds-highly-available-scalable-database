\set ON_ERROR_STOP on
\timing on

SET search_path TO jlis, public;

-- ============================================
-- ROW COUNT VALIDATION
-- ============================================

WITH counts AS (
    SELECT 'service_branches' AS table_name,
           3 AS expected, count(*) AS actual
    FROM service_branches

    UNION ALL
    SELECT 'organizational_units', 300, count(*)
    FROM organizational_units

    UNION ALL
    SELECT 'asset_categories', 30, count(*)
    FROM asset_categories

    UNION ALL
    SELECT 'assets', 49667, count(*)
    FROM assets

    UNION ALL
    SELECT 'inventory', 100000, count(*)
    FROM inventory

    UNION ALL
    SELECT 'maintenance_records', 200000, count(*)
    FROM maintenance_records

    UNION ALL
    SELECT 'asset_status_history', 250000, count(*)
    FROM asset_status_history

    UNION ALL
    SELECT 'logistics_transactions', 400000, count(*)
    FROM logistics_transactions
)
SELECT
    table_name,
    expected,
    actual,
    CASE
        WHEN expected = actual THEN 'PASS'
        ELSE 'FAIL'
    END AS result
FROM counts

UNION ALL

SELECT
    'TOTAL',
    sum(expected),
    sum(actual),
    CASE
        WHEN bool_and(expected = actual) THEN 'PASS'
        ELSE 'FAIL'
    END
FROM counts;

-- ============================================
-- DATA CONSISTENCY VALIDATION
-- ============================================

SELECT
    'Negative inventory' AS validation,
    count(*) AS violations
FROM inventory
WHERE quantity < 0;

SELECT
    'Unbalanced logistics history' AS validation,
    count(*) AS violations
FROM (
    SELECT inventory_id
    FROM logistics_transactions
    GROUP BY inventory_id
    HAVING sum(quantity) <> 0
) AS violations;

SELECT
    'Asset status mismatch' AS validation,
    count(*) AS violations
FROM assets AS a
LEFT JOIN (
    SELECT DISTINCT ON (asset_id)
        asset_id,
        status
    FROM asset_status_history
    ORDER BY asset_id, recorded_at DESC, history_id DESC
) AS h ON h.asset_id = a.asset_id
WHERE a.status IS DISTINCT FROM h.status;

-- ============================================
-- STORAGE SIZE
-- ============================================

SELECT
    relname AS table_name,
    pg_size_pretty(pg_relation_size(relid)) AS table_size,
    pg_size_pretty(pg_indexes_size(relid)) AS index_size,
    pg_size_pretty(pg_total_relation_size(relid)) AS total_size
FROM pg_catalog.pg_statio_user_tables
WHERE schemaname = 'jlis'
ORDER BY pg_total_relation_size(relid) DESC;

SELECT
    current_database() AS database_name,
    pg_size_pretty(
        pg_database_size(current_database())
    ) AS database_size;
