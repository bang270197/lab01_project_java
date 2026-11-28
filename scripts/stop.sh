#!/usr/bin/env bash
cd "$(dirname "$0")/.."
if [ -f app.pid ] && kill -0 "$(cat app.pid)" 2>/dev/null; then
  kill "$(cat app.pid)" && echo "Da dung PID $(cat app.pid)"
  rm -f app.pid
else
  echo "App khong chay"
  rm -f app.pid
fi
