\set ON_ERROR_STOP on
\timing on

BEGIN;

LOCK TABLE jlis.inventory,
           jlis.logistics_transactions
IN SHARE ROW EXCLUSIVE MODE;

WITH removed AS (
    DELETE FROM jlis.logistics_transactions
    WHERE reference_code = 'BENCHMARK'
    RETURNING inventory_id, quantity
),
changes AS (
    SELECT
        inventory_id,
        sum(quantity) AS quantity_delta
    FROM removed
    GROUP BY inventory_id
)
UPDATE jlis.inventory AS i
SET
    quantity = i.quantity - c.quantity_delta,
    updated_at = TIMESTAMPTZ '2026-12-29 00:00:00+00'
FROM changes AS c
WHERE i.inventory_id = c.inventory_id;

COMMIT;

VACUUM ANALYZE jlis.inventory;
VACUUM ANALYZE jlis.logistics_transactions;

SELECT count(*) AS remaining_benchmark_records
FROM jlis.logistics_transactions
WHERE reference_code = 'BENCHMARK';

SELECT count(*) AS logistics_transaction_count
FROM jlis.logistics_transactions;
