#!/bin/bash
# ============================================================
# USER DATA cho APP-SERVER (Amazon Linux 2023) - Spring Boot
# Dan toan bo file nay vao o "User data" khi launch EC2 app-server.
# SUA CAC BIEN ben duoi truoc khi Launch (DB_* phai trung voi userdata-db.sh).
# Xem log: sudo tail -f /var/log/userdata-app.log
# ============================================================
set -e
exec > >(tee -a /var/log/userdata-app.log) 2>&1

# ----------- BIEN CAN SUA -----------
DB_HOST="<private-ip-db-server>"
DB_PORT="5432"
DB_NAME="<ten-database>"
DB_USER="<ten-user>"
DB_PASSWORD="<mat-khau>"
SERVER_PORT="8080"
# ------------------------------------

# 1. Update system
dnf update -y

# 2. Cai Java 17, Maven, Git
dnf install -y java-17-amazon-corretto-devel maven git

# 3. Them swap 1GB (tranh Maven het RAM tren t2/t3.micro)
dd if=/dev/zero of=/swapfile bs=1M count=1024
chmod 600 /swapfile
mkswap /swapfile
swapon /swapfile

# 4. Clone application
cd /home/ec2-user
git clone https://github.com/bang270197/lab01_project_java.git
cd lab01_project_java

# 5. Tao file .env (bien moi truong ket noi DB)
cat > .env <<EOF
DB_HOST=${DB_HOST}
DB_PORT=${DB_PORT}
DB_NAME=${DB_NAME}
DB_USER=${DB_USER}
DB_PASSWORD=${DB_PASSWORD}
SERVER_PORT=${SERVER_PORT}
LOG_LEVEL=INFO
EOF
chmod 600 .env

# 6. Cap quyen cho ec2-user roi build
chown -R ec2-user:ec2-user /home/ec2-user/lab01_project_java
sudo -u ec2-user mvn -q clean package -DskipTests

# 7. Doi DB san sang (toi da ~10 phut)
for i in $(seq 1 60); do
  (echo > /dev/tcp/${DB_HOST}/${DB_PORT}) 2>/dev/null && break
  echo "Doi DB ${DB_HOST}:${DB_PORT} ... (${i}/60)"
  sleep 10
done

# 8. Tao service systemd (doc bien tu .env, tu chay lai khi reboot/loi)
cat > /etc/systemd/system/student-app.service <<EOF
[Unit]
Description=Student App (Spring Boot)
After=network-online.target

[Service]
User=ec2-user
WorkingDirectory=/home/ec2-user/lab01_project_java
EnvironmentFile=/home/ec2-user/lab01_project_java/.env
ExecStart=/usr/bin/java -jar /home/ec2-user/lab01_project_java/target/student-app.jar
SuccessExitStatus=143
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF

# 9. Start app
systemctl daemon-reload
systemctl enable --now student-app

# 10. Kiem tra
systemctl status student-app --no-pager

echo "=== HOAN TAT APP-SERVER: http://<PUBLIC_IP>:${SERVER_PORT} ==="
echo "Xem log app: sudo journalctl -u student-app -f"
