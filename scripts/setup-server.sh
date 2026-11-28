#!/usr/bin/env bash
# Cai moi truong cho 1 EC2 trong: Java 17 + Maven + Git
# Ho tro Amazon Linux 2023 / Amazon Linux 2 (dnf/yum) va Ubuntu/Debian (apt)
set -euo pipefail

if command -v dnf >/dev/null 2>&1; then
  sudo dnf update -y
  sudo dnf install -y git maven java-17-amazon-corretto-devel
elif command -v yum >/dev/null 2>&1; then
  sudo yum update -y
  sudo yum install -y git maven java-17-amazon-corretto-devel
elif command -v apt-get >/dev/null 2>&1; then
  sudo apt-get update -y
  sudo apt-get install -y git maven openjdk-17-jdk
else
  echo "Khong nhan dien duoc package manager" >&2
  exit 1
fi

echo "=== Kiem tra phien ban ==="
java -version
mvn -version
git --version
