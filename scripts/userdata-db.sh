#!/bin/bash
# ============================================================
# EC2 User Data cho DB-SERVER (PostgreSQL) - chay 1 lan luc boot dau, quyen root
# Tu dong: cai PostgreSQL -> cho phep ket noi tu xa -> tao user + database -> start
# Ho tro: Amazon Linux 2023 va Ubuntu 22.04/24.04
#
# CACH DUNG: copy toan bo file vao o "User data" khi launch EC2 DB,
#            SUA CAC BIEN trong phan CAU HINH roi moi Launch.
#            Cac gia tri nay phai TRUNG voi DB_NAME / DB_USER / DB_PASSWORD o userdata-app.sh
# Xem log:   sudo tail -f /var/log/userdata-db.log
# ============================================================

# ---------------- CAU HINH (sua truoc khi dung) ----------------
DB_NAME="<ten-database>"
DB_USER="<ten-user>"
DB_PASSWORD="<mat-khau>"
# CIDR duoc phep ket noi toi DB (VPC CIDR hoac subnet cua app-server), vd: 10.0.0.0/16
ALLOWED_CIDR="<vpc-hoac-subnet-cidr>"
# ----------------------------------------------------------------

set -euo pipefail
exec > >(tee -a /var/log/userdata-db.log) 2>&1
echo "=== [$(date)] Bat dau userdata DB ==="

# --- Cai PostgreSQL + xac dinh duong dan config ---
if command -v dnf >/dev/null 2>&1; then
  dnf install -y postgresql15-server
  PGDATA="/var/lib/pgsql/data"
  if [ ! -f "${PGDATA}/PG_VERSION" ]; then
    postgresql-setup --initdb
  fi
  SERVICE="postgresql"
elif command -v apt-get >/dev/null 2>&1; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y
  apt-get install -y postgresql postgresql-contrib
  PGVER="$(ls /etc/postgresql | sort -V | tail -1)"
  PGDATA="/etc/postgresql/${PGVER}/main"
  SERVICE="postgresql"
else
  echo "OS khong duoc ho tro"; exit 1
fi

CONF="${PGDATA}/postgresql.conf"
HBA="${PGDATA}/pg_hba.conf"

# --- Cho phep ket noi tu xa ---
sed -i "s/^#\?listen_addresses.*/listen_addresses = '*'/" "${CONF}"
if ! grep -q "userdata-lab" "${HBA}"; then
  echo "host  ${DB_NAME}  ${DB_USER}  ${ALLOWED_CIDR}  scram-sha-256  # userdata-lab" >> "${HBA}"
fi

systemctl enable --now "${SERVICE}"
systemctl restart "${SERVICE}"

# Doi PostgreSQL san sang
for i in $(seq 1 30); do
  sudo -u postgres psql -tAc "SELECT 1" >/dev/null 2>&1 && break
  sleep 2
done

# --- Tao user + database (idempotent, an toan voi ky tu dac biet trong mat khau) ---
sudo -u postgres psql -v ON_ERROR_STOP=1 -v u="${DB_USER}" -v p="${DB_PASSWORD}" -v d="${DB_NAME}" <<'SQL'
SELECT format('CREATE ROLE %I LOGIN', :'u')
 WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'u') \gexec
SELECT format('ALTER ROLE %I WITH PASSWORD %L', :'u', :'p') \gexec
SELECT format('CREATE DATABASE %I OWNER %I', :'d', :'u')
 WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = :'d') \gexec
SQL

echo "=== [$(date)] Hoan tat DB. Port 5432, db=${DB_NAME}, user=${DB_USER} ==="
echo "Kiem tra: sudo -u postgres psql -c '\\l'  |  sudo systemctl status ${SERVICE}"
