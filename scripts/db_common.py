import json
import os

import boto3
import psycopg


REGION = os.getenv("AWS_REGION", "eu-central-1")
PROJECT = os.getenv("JLIS_PROJECT", "rds-ha-scalable")

RDS_CA = os.getenv(
    "JLIS_CA_FILE",
    "/opt/jlis/certs/global-bundle.pem"
)

SYSTEM_CA = "/etc/pki/tls/certs/ca-bundle.crt"


def connection_config(target="primary", role="app"):
    session = boto3.Session(region_name=REGION)

    rds = session.client("rds")
    sm = session.client("secretsmanager")

    if role == "master":
        db = rds.describe_db_instances(
            DBInstanceIdentifier=f"{PROJECT}-primary"
        )["DBInstances"][0]

        secret_id = db["MasterUserSecret"]["SecretArn"]
    else:
        secret_id = f"{PROJECT}/{role}"

    secret = json.loads(
        sm.get_secret_value(
            SecretId=secret_id
        )["SecretString"]
    )

    if target == "proxy":
        proxy = rds.describe_db_proxies(
            DBProxyName=f"{PROJECT}-proxy"
        )["DBProxies"][0]

        host = proxy["Endpoint"]
        ca_file = SYSTEM_CA
    else:
        db = rds.describe_db_instances(
            DBInstanceIdentifier=f"{PROJECT}-{target}"
        )["DBInstances"][0]

        host = db["Endpoint"]["Address"]
        ca_file = RDS_CA

    return {
        "host": host,
        "port": 5432,
        "dbname": "jlis",
        "user": secret["username"],
        "password": secret["password"],
        "sslmode": "verify-full",
        "sslrootcert": ca_file,
        "connect_timeout": 10,
        "application_name": "jlis-benchmark"
    }


def connect(config):
    return psycopg.connect(**config)
