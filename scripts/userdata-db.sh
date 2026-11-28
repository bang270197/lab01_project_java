#!/bin/bash
# ============================================================
# USER DATA cho DB-SERVER (Amazon Linux 2023) - PostgreSQL
# Dan toan bo file nay vao o "User data" khi launch EC2 db-server.
# SUA 4 BIEN ben duoi truoc khi Launch.
# Xem log: sudo tail -f /var/log/userdata-db.log
# ============================================================
set -e
exec > >(tee -a /var/log/userdata-db.log) 2>&1

# ----------- BIEN CAN SUA -----------
DB_NAME="<ten-database>"
DB_USER="<ten-user>"
DB_PASSWORD="<mat-khau>"          # khong dung dau ' trong mat khau
ALLOWED_CIDR="<vpc-cidr>"         # vd: 10.0.0.0/16 (CIDR cua VPC/subnet app-server)
# ------------------------------------

# 1. Update system
dnf update -y

# 2. Cai PostgreSQL 15 server
dnf install -y postgresql15-server

# 3. Khoi tao database cluster
postgresql-setup --initdb

# 4. Cho phep ket noi tu xa
sed -i "s/^#\?listen_addresses.*/listen_addresses = '*'/" /var/lib/pgsql/data/postgresql.conf
echo "host  ${DB_NAME}  ${DB_USER}  ${ALLOWED_CIDR}  scram-sha-256" >> /var/lib/pgsql/data/pg_hba.conf

# 5. Bat va start PostgreSQL
systemctl enable --now postgresql

# 6. Tao user va database
sudo -u postgres psql <<SQL
CREATE USER ${DB_USER} WITH PASSWORD '${DB_PASSWORD}';
CREATE DATABASE ${DB_NAME} OWNER ${DB_USER};
SQL

# 7. Kiem tra
systemctl status postgresql --no-pager
sudo -u postgres psql -c '\l'

echo "=== HOAN TAT DB-SERVER: port 5432, db=${DB_NAME}, user=${DB_USER} ==="
