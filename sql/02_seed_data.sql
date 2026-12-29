\set ON_ERROR_STOP on
\timing on

BEGIN;

SET LOCAL search_path TO jlis, public;

SELECT setseed(0.42);

-- Refuse to seed a non-empty database.

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM jlis.service_branches) THEN
        RAISE EXCEPTION 'Database already seeded';
    END IF;
END;
$$;

-- ============================================
-- SERVICE BRANCHES: 3
-- ============================================

INSERT INTO service_branches (
    branch_code,
    branch_name
)
VALUES
    ('LAND', 'Land Forces'),
    ('AIR', 'Air Forces'),
    ('NAVAL', 'Naval Forces');

-- ============================================
-- ORGANIZATIONAL UNITS: 300
-- ============================================

INSERT INTO organizational_units (
    branch_id,
    unit_code,
    unit_name,
    created_at
)
SELECT
    ((g - 1) % 3 + 1)::smallint,
    'UNIT-' || lpad(g::text, 4, '0'),
    'Administrative Unit ' || g,
    TIMESTAMPTZ '2020-01-01 00:00:00+00'
FROM generate_series(1, 300) AS g;

-- ============================================
-- ASSET CATEGORIES: 30
-- ============================================

INSERT INTO asset_categories (
    category_code,
    category_name,
    description
)
SELECT
    'CAT-' || lpad(ord::text, 3, '0'),
    category_name,
    'Synthetic administrative asset category'
FROM unnest(ARRAY[
    'Office Equipment',
    'IT Equipment',
    'Communication Equipment',
    'Transport Equipment',
    'Medical Supplies',
    'Electrical Equipment',
    'Mechanical Tools',
    'Safety Equipment',
    'Storage Equipment',
    'Cleaning Supplies',
    'Furniture',
    'Power Systems',
    'Water Systems',
    'Heating Equipment',
    'Cooling Equipment',
    'Maintenance Tools',
    'Laboratory Equipment',
    'Training Materials',
    'Protective Clothing',
    'Documentation Supplies',
    'Network Equipment',
    'Lighting Equipment',
    'Packaging Materials',
    'Food Service Equipment',
    'Inspection Equipment',
    'Measurement Instruments',
    'Facility Equipment',
    'Spare Parts',
    'General Consumables',
    'Administrative Supplies'
]) WITH ORDINALITY AS c(category_name, ord);

-- ============================================
-- ASSETS: 49,667
-- ============================================

INSERT INTO assets (
    unit_id,
    category_id,
    asset_code,
    asset_name,
    status,
    acquisition_date,
    acquisition_cost,
    created_at,
    updated_at
)
SELECT
    ((g - 1) % 300) + 1,
    (((g - 1) / 300) % 30 + 1)::smallint,
    'AST-' || lpad(g::text, 8, '0'),
    'Administrative Asset ' || g,
    CASE
        WHEN g % 100 < 70 THEN 'ACTIVE'
        WHEN g % 100 < 85 THEN 'MAINTENANCE'
        WHEN g % 100 < 95 THEN 'INACTIVE'
        ELSE 'RETIRED'
    END,
    DATE '2020-01-01' + (g % 1800),
    round((100 + random() * 49900)::numeric, 2),
    TIMESTAMPTZ '2025-01-01 00:00:00+00',
    TIMESTAMPTZ '2026-12-29 00:00:00+00'
FROM generate_series(1, 49667) AS g;

-- ============================================
-- INVENTORY: 100,000
-- ============================================

INSERT INTO inventory (
    unit_id,
    category_id,
    item_code,
    item_name,
    quantity,
    reorder_level,
    unit_cost,
    updated_at
)
SELECT
    ((g - 1) % 300) + 1,
    (((g - 1) / 300) % 30 + 1)::smallint,
    'ITM-' || lpad(g::text, 8, '0'),
    'Inventory Item ' || g,
    100 + floor(random() * 4901)::integer,
    20 + floor(random() * 181)::integer,
    round((1 + random() * 999)::numeric, 2),
    TIMESTAMPTZ '2026-12-29 00:00:00+00'
FROM generate_series(1, 100000) AS g;

-- ============================================
-- MAINTENANCE RECORDS: 200,000
-- ============================================

INSERT INTO maintenance_records (
    asset_id,
    maintenance_type,
    status,
    maintenance_cost,
    duration_minutes,
    notes,
    recorded_at
)
SELECT
    floor(random() * 49667)::bigint + 1,
    CASE
        WHEN g % 100 < 60 THEN 'PREVENTIVE'
        WHEN g % 100 < 85 THEN 'CORRECTIVE'
        ELSE 'INSPECTION'
    END,
    CASE
        WHEN g % 100 < 80 THEN 'COMPLETED'
        WHEN g % 100 < 90 THEN 'SCHEDULED'
        WHEN g % 100 < 98 THEN 'IN_PROGRESS'
        ELSE 'CANCELLED'
    END,
    round((50 + random() * 4950)::numeric, 2),
    15 + floor(random() * 1426)::integer,
    'Synthetic maintenance record ' || g,
    TIMESTAMPTZ '2026-12-29 00:00:00+00'
        - random() * INTERVAL '730 days'
FROM generate_series(1, 200000) AS g;

-- ============================================
-- ASSET STATUS HISTORY: 250,000
-- ============================================

WITH events AS (
    SELECT
        a.asset_id,
        a.status AS current_status,
        n AS event_number,
        CASE
            WHEN a.asset_id <= 1665 THEN 6
            ELSE 5
        END AS event_count
    FROM assets AS a
    CROSS JOIN LATERAL generate_series(
        1,
        CASE
            WHEN a.asset_id <= 1665 THEN 6
            ELSE 5
        END
    ) AS n
),
states AS (
    SELECT
        *,
        CASE
            WHEN event_number = event_count
                THEN current_status
            WHEN event_number % 2 = 1
                THEN 'ACTIVE'
            ELSE 'MAINTENANCE'
        END AS event_status
    FROM events
),
history AS (
    SELECT
        *,
        lag(event_status) OVER (
            PARTITION BY asset_id
            ORDER BY event_number
        ) AS prior_status
    FROM states
)
INSERT INTO asset_status_history (
    asset_id,
    previous_status,
    status,
    reason,
    recorded_at
)
SELECT
    asset_id,
    prior_status,
    event_status,
    'Synthetic lifecycle event ' || event_number,
    TIMESTAMPTZ '2026-12-29 00:00:00+00'
        - (event_count - event_number)
          * INTERVAL '90 days'
FROM history
ORDER BY asset_id, event_number;

-- ============================================
-- LOGISTICS TRANSACTIONS: 400,000
-- ============================================

INSERT INTO logistics_transactions (
    inventory_id,
    transaction_type,
    quantity,
    transaction_value,
    reference_code,
    recorded_at
)
SELECT
    i.inventory_id,
    t.transaction_type,
    t.quantity,
    abs(t.quantity) * i.unit_cost,
    'TX-' || i.inventory_id || '-' || t.event_number,
    TIMESTAMPTZ '2026-12-29 00:00:00+00'
        - (5 - t.event_number) * INTERVAL '30 days'
        - (i.inventory_id % 30) * INTERVAL '1 day'
FROM inventory AS i
CROSS JOIN (
    VALUES
        (1, 'RECEIPT', 100),
        (2, 'ISSUE',   -50),
        (3, 'RECEIPT',  50),
        (4, 'ISSUE',  -100)
) AS t(event_number, transaction_type, quantity);

COMMIT;

-- ============================================
-- UPDATE QUERY PLANNER STATISTICS
-- ============================================

ANALYZE jlis.service_branches;
ANALYZE jlis.organizational_units;
ANALYZE jlis.asset_categories;
ANALYZE jlis.assets;
ANALYZE jlis.inventory;
ANALYZE jlis.maintenance_records;
ANALYZE jlis.asset_status_history;
ANALYZE jlis.logistics_transactions;
