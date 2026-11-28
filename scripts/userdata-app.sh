#!/bin/bash
# ============================================================
# EC2 User Data cho APP-SERVER (Spring Boot) - chay 1 lan luc boot dau, quyen root
# Tu dong: cai Java 17/Maven/Git -> clone repo -> tao .env -> build -> chay bang systemd
# Ho tro: Amazon Linux 2023 (user ec2-user) va Ubuntu (user ubuntu)
#
# CACH DUNG: copy toan bo file nay vao o "User data" luc launch EC2,
#            SUA CAC BIEN trong phan CAU HINH ben duoi (KHONG commit gia tri that len Git).
#            DB_NAME / DB_USER / DB_PASSWORD phai TRUNG voi userdata-db.sh. Nen launch EC2 DB truoc.
# Xem log chay userdata:  sudo tail -f /var/log/userdata-app.log
# ============================================================

# ---------------- CAU HINH (sua truoc khi dung) ----------------
REPO_URL="https://github.com/bang270197/lab01_project_java.git"
DB_HOST="<private-ip-cua-db-server>"
DB_NAME="<ten-database>"
DB_USER="<ten-user>"
DB_PASSWORD="<mat-khau>"
# Tuy chon
DB_PORT="5432"
SERVER_PORT="8080"
LOG_LEVEL="INFO"
# ----------------------------------------------------------------

set -euo pipefail
exec > >(tee -a /var/log/userdata-app.log) 2>&1
echo "=== [$(date)] Bat dau userdata ==="

# --- Xac dinh OS, user, package manager ---
if command -v dnf >/dev/null 2>&1; then
  APP_USER="ec2-user"
  dnf install -y git maven java-17-amazon-corretto-devel
elif command -v apt-get >/dev/null 2>&1; then
  APP_USER="ubuntu"
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y
  apt-get install -y git maven openjdk-17-jdk
else
  echo "OS khong duoc ho tro"; exit 1
fi
APP_HOME="/home/${APP_USER}/lab01_project_java"
JAVA_BIN="$(readlink -f "$(command -v java)")"

# --- Them swap neu RAM < 2GB (tranh Maven bi OOM tren t2/t3.micro) ---
if [ "$(awk '/MemTotal/{print int($2/1024)}' /proc/meminfo)" -lt 2000 ] && [ ! -f /swapfile ]; then
  dd if=/dev/zero of=/swapfile bs=1M count=1024
  chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
  echo "/swapfile none swap sw 0 0" >> /etc/fstab
fi

# --- Clone code ---
if [ -d "${APP_HOME}/.git" ]; then
  sudo -u "${APP_USER}" git -C "${APP_HOME}" pull
else
  sudo -u "${APP_USER}" git clone "${REPO_URL}" "${APP_HOME}"
fi

# --- Tao file .env tren server (chi owner doc duoc) ---
cat > "${APP_HOME}/.env" <<EOF
DB_HOST=${DB_HOST}
DB_PORT=${DB_PORT}
DB_NAME=${DB_NAME}
DB_USER=${DB_USER}
DB_PASSWORD=${DB_PASSWORD}
SERVER_PORT=${SERVER_PORT}
LOG_LEVEL=${LOG_LEVEL}
EOF
chown "${APP_USER}:${APP_USER}" "${APP_HOME}/.env"
chmod 600 "${APP_HOME}/.env"

# --- Build ---
sudo -u "${APP_USER}" bash -c "cd '${APP_HOME}' && mvn -q clean package -DskipTests"

# --- Tao service systemd (doc bien tu .env, tu restart neu DB chua san sang) ---
cat > /etc/systemd/system/student-app.service <<EOF
[Unit]
Description=Student App (Spring Boot)
After=network-online.target
Wants=network-online.target

[Service]
User=${APP_USER}
WorkingDirectory=${APP_HOME}
EnvironmentFile=${APP_HOME}/.env
ExecStart=${JAVA_BIN} -jar ${APP_HOME}/target/student-app.jar
SuccessExitStatus=143
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF

# --- Doi DB san sang toi da ~10 phut (neu EC2 DB dang khoi dong cung luc) ---
for i in $(seq 1 60); do
  (exec 3<>"/dev/tcp/${DB_HOST}/${DB_PORT}") 2>/dev/null && { echo "DB san sang"; break; }
  echo "Doi DB ${DB_HOST}:${DB_PORT} ... (${i}/60)"; sleep 10
done

systemctl daemon-reload
systemctl enable --now student-app

echo "=== [$(date)] Hoan tat. Truy cap: http://<PUBLIC_IP>:${SERVER_PORT} ==="
echo "Log app: sudo journalctl -u student-app -f"
