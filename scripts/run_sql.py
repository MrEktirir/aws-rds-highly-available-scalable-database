import argparse
import os
import subprocess
from pathlib import Path

from db_common import connection_config


def main():
    parser = argparse.ArgumentParser()

    parser.add_argument("file", type=Path)

    parser.add_argument(
        "--role",
        choices=["master", "app", "readonly"],
        default="master"
    )

    parser.add_argument(
        "--target",
        choices=["primary", "replica", "proxy"],
        default="primary"
    )

    args = parser.parse_args()

    if not args.file.is_file():
        parser.error("SQL file does not exist")

    config = connection_config(
        args.target,
        args.role
    )

    env = os.environ.copy()

    env.update({
        "PGHOST": config["host"],
        "PGPORT": str(config["port"]),
        "PGDATABASE": config["dbname"],
        "PGUSER": config["user"],
        "PGPASSWORD": config["password"],
        "PGSSLMODE": config["sslmode"],
        "PGSSLROOTCERT": config["sslrootcert"],
        "PGCONNECT_TIMEOUT": "10"
    })

    subprocess.run(
        [
            "psql",
            "-X",
            "--no-password",
            "--set", "ON_ERROR_STOP=1",
            "--file", str(args.file)
        ],
        env=env,
        check=True
    )


if __name__ == "__main__":
    main()
