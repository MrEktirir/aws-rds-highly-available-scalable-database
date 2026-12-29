#!/bin/bash

set -Eeuo pipefail

exec > >(tee -a /var/log/jlis-bootstrap.log) 2>&1

trap 'echo "BOOTSTRAP_FAILED at line $LINENO"' ERR

echo "=== JLIS EXPERIMENT RUNNER BOOTSTRAP ==="
date -u

echo "=== INSTALL SYSTEM PACKAGES ==="

dnf install -y \
    python3 \
    python3-pip \
    postgresql16 \
    git \
    jq \
    curl-minimal

echo "=== CREATE WORKSPACE ==="

mkdir -p /opt/jlis/{scripts,sql,experiments,tests,reports,certs}

echo "=== CREATE PYTHON ENVIRONMENT ==="

python3 -m venv /opt/jlis/.venv

/opt/jlis/.venv/bin/python -m pip install --upgrade pip

/opt/jlis/.venv/bin/python -m pip install \
    "psycopg[binary]" \
    psycopg_pool \
    boto3 \
    psutil

echo "=== DOWNLOAD RDS CA BUNDLE ==="

curl --fail --silent --show-error \
    --retry 3 \
    https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem \
    -o /opt/jlis/certs/global-bundle.pem

echo "=== VERIFY SSM AGENT ==="

systemctl enable --now amazon-ssm-agent
systemctl is-active amazon-ssm-agent

echo "=== VERIFY SOFTWARE ==="

python3 --version
psql --version
if ! command -v pgbench >/dev/null 2>&1; then
    dnf install -y postgresql16-contrib || true
fi

if command -v pgbench >/dev/null 2>&1; then
    pgbench --version
else
    echo "WARNING: pgbench unavailable"
fi
aws --version
git --version
jq --version

/opt/jlis/.venv/bin/python -c \
    "import psycopg, psycopg_pool, boto3, psutil; print('PYTHON_DEPENDENCIES_OK')"

chown -R ec2-user:ec2-user /opt/jlis

touch /opt/jlis/BOOTSTRAP_COMPLETE

echo "=== BOOTSTRAP_COMPLETE ==="
date -u
