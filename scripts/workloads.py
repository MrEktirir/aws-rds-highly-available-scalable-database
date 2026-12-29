def read_workload(conn, rng):
    asset_id = rng.randint(1, 49667)

    with conn.cursor() as cur:
        cur.execute(
            """
            SELECT asset_id, asset_name, status,
                   acquisition_cost
            FROM jlis.assets
            WHERE asset_id = %s
            """,
            (asset_id,)
        )

        cur.fetchone()


def write_workload(conn, rng):
    inventory_id = rng.randint(1, 100000)

    with conn.cursor() as cur:
        cur.execute(
            """
            UPDATE jlis.inventory
            SET quantity = quantity + 1,
                updated_at = CURRENT_TIMESTAMP
            WHERE inventory_id = %s
            RETURNING unit_cost
            """,
            (inventory_id,)
        )

        unit_cost = cur.fetchone()[0]

        cur.execute(
            """
            INSERT INTO jlis.logistics_transactions (
                inventory_id,
                transaction_type,
                quantity,
                transaction_value,
                reference_code
            )
            VALUES (%s, 'RECEIPT', 1, %s, 'BENCHMARK')
            """,
            (inventory_id, unit_cost)
        )


def analytical_workload(conn, rng):
    branch_id = rng.randint(1, 3)

    with conn.cursor() as cur:
        cur.execute(
            """
            SELECT
                c.category_name,
                count(*) AS maintenance_count,
                sum(m.maintenance_cost) AS total_cost,
                avg(m.duration_minutes) AS avg_duration
            FROM jlis.maintenance_records AS m
            JOIN jlis.assets AS a
                ON a.asset_id = m.asset_id
            JOIN jlis.organizational_units AS u
                ON u.unit_id = a.unit_id
            JOIN jlis.asset_categories AS c
                ON c.category_id = a.category_id
            WHERE u.branch_id = %s
            GROUP BY c.category_name
            ORDER BY total_cost DESC
            """,
            (branch_id,)
        )

        cur.fetchall()


def execute_workload(conn, workload, rng):
    if workload == "mixed":
        workload = (
            "read" if rng.random() < 0.8 else "write"
        )

    handlers = {
        "read": read_workload,
        "write": write_workload,
        "analytical": analytical_workload
    }

    handlers[workload](conn, rng)
