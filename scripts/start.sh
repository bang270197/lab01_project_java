#!/usr/bin/env bash
# Build + chay app o background, doc bien moi truong tu file .env
set -euo pipefail
cd "$(dirname "$0")/.."

if [ ! -f .env ]; then
  echo "Thieu file .env. Chay: cp .env.example .env && nano .env" >&2
  exit 1
fi

# Nap bien moi truong tu .env (export tat ca)
set -a
# shellcheck disable=SC1091
source .env
set +a

: "${DB_HOST:?Thieu DB_HOST}" "${DB_USER:?Thieu DB_USER}" "${DB_PASSWORD:?Thieu DB_PASSWORD}"

# Dung tien trinh cu neu dang chay
./scripts/stop.sh || true

echo ">>> Build..."
mvn -q clean package -DskipTests

mkdir -p logs
echo ">>> Start app..."
nohup java -jar target/student-app.jar > logs/console.log 2>&1 &
echo $! > app.pid
echo "PID $(cat app.pid) - xem log: tail -f logs/console.log"
