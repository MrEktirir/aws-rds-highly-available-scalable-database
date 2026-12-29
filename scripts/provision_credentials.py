import json
import os
import secrets

import boto3
import psycopg
from psycopg import sql


REGION = os.getenv("AWS_REGION", "eu-central-1")
PROJECT = os.getenv("JLIS_PROJECT", "rds-ha-scalable")

CA_FILE = os.getenv(
    "JLIS_CA_FILE",
    "/opt/jlis/certs/global-bundle.pem"
)

session = boto3.Session(region_name=REGION)

rds = session.client("rds")
sm = session.client("secretsmanager")


def get_secret(secret_id):
    response = sm.get_secret_value(
        SecretId=secret_id
    )

    return json.loads(response["SecretString"])


def get_database():
    response = rds.describe_db_instances(
        DBInstanceIdentifier=f"{PROJECT}-primary"
    )

    return response["DBInstances"][0]


def connect(host, port, database, username, password):
    return psycopg.connect(
        host=host,
        port=port,
        dbname=database,
        user=username,
        password=password,
        sslmode="verify-full",
        sslrootcert=CA_FILE,
        connect_timeout=10
    )


def provision_role(conn, username, password):
    with conn.cursor() as cur:
        cur.execute(
            "SELECT EXISTS ("
            "SELECT 1 FROM pg_roles WHERE rolname = %s"
            ")",
            (username,)
        )

        exists = cur.fetchone()[0]

        # Avoid logging password-bearing SQL statements
        # where session-level settings permit it.

        for setting in (
            "SET LOCAL log_statement = 'none'",
            "SET LOCAL log_min_duration_statement = -1",
            "SET LOCAL log_duration = off"
        ):
            try:
                with conn.transaction():
                    cur.execute(setting)
            except psycopg.errors.InsufficientPrivilege:
                print("Optional logging setting unavailable")

        if exists:
            statement = sql.SQL(
                "ALTER ROLE {} WITH LOGIN PASSWORD {} "
                "NOSUPERUSER NOCREATEDB NOCREATEROLE "
                "NOREPLICATION"
            )
        else:
            statement = sql.SQL(
                "CREATE ROLE {} WITH LOGIN PASSWORD {} "
                "NOSUPERUSER NOCREATEDB NOCREATEROLE "
                "NOREPLICATION"
            )

        cur.execute(
            statement.format(
                sql.Identifier(username),
                sql.Literal(
                    conn.pgconn.encrypt_password(
                        password.encode(),
                        username.encode(),
                        b"scram-sha-256"
                    ).decode()
                )
            )
        )


def main():
    db = get_database()

    host = db["Endpoint"]["Address"]
    port = db["Endpoint"]["Port"]
    database = db["DBName"]

    master = get_secret(
        db["MasterUserSecret"]["SecretArn"]
    )

    users = {
        "app_user": f"{PROJECT}/app",
        "readonly_user": f"{PROJECT}/readonly"
    }

    for username, secret_id in users.items():

        password = secrets.token_urlsafe(36)

        with connect(
            host,
            port,
            database,
            master["username"],
            master["password"]
        ) as conn:

            provision_role(conn, username, password)

        payload = {
            "username": username,
            "password": password,
            "engine": "postgres",
            "host": host,
            "port": port,
            "dbname": database
        }

        sm.put_secret_value(
            SecretId=secret_id,
            SecretString=json.dumps(payload)
        )

        with connect(
            host,
            port,
            database,
            username,
            password
        ) as conn:

            with conn.cursor() as cur:
                cur.execute("SELECT current_user")
                actual_user = cur.fetchone()[0]

                assert actual_user == username

        print(f"{username}: PROVISIONED")

    print("CREDENTIAL_PROVISIONING_PASS")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        # Do not print exception details that might
        # contain credential-bearing SQL statements.
        print(f"PROVISIONING_FAILED: {type(exc).__name__}")
        raise SystemExit(1) from None
