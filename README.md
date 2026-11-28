# Lab 01 – Java Spring MVC + PostgreSQL trên AWS EC2

Ứng dụng web CRUD quản lý sinh viên (Spring Boot 3 / Spring MVC / Thymeleaf / Spring Data JPA) chạy trên **EC2 app-server**, kết nối tới **PostgreSQL trên EC2 db-server** qua **biến môi trường**.

```
Browser ──HTTP:8080──▶ [EC2 app-server: Spring Boot] ──TCP:5432──▶ [EC2 db-server: PostgreSQL]
```

## 1. Cấu trúc project

```
pom.xml
.env.example                     # mẫu biến môi trường
scripts/
  setup-server.sh                # cài Java 17 + Maven + Git
  start.sh / stop.sh             # build + chạy / dừng app (nền)
  student-app.service            # (tuỳ chọn) systemd unit
  userdata-db.sh                 # EC2 User Data cho db-server (PostgreSQL)
  userdata-app.sh                # EC2 User Data cho app-server (Spring Boot)
src/main/java/com/lab/app/       # controller, model, repository
src/main/resources/
  application.properties         # đọc cấu hình DB từ env
  templates/students/*.html      # giao diện
```

## 2. Biến môi trường

| Biến | Bắt buộc | Mặc định | Ý nghĩa |
|------|----------|----------|---------|
| `DB_HOST` | ✅ | – | **Private IP** của EC2 db-server |
| `DB_USER` | ✅ | – | User PostgreSQL |
| `DB_PASSWORD` | ✅ | – | Mật khẩu |
| `DB_PORT` | | `5432` | Port PostgreSQL |
| `DB_NAME` | ✅ | – | Tên database |
| `SERVER_PORT` | | `8080` | Port web |
| `LOG_LEVEL` | | `INFO` | Mức log của app |

---

## 3. Chuẩn bị Security Group (AWS Console)

| SG | Inbound rule |
|----|--------------|
| **app-server-sg** | TCP **22** từ IP của bạn (SSH); TCP **8080** từ `0.0.0.0/0` (hoặc IP của bạn) |
| **db-server-sg** | TCP **5432** từ **app-server-sg** (hoặc private IP app-server). **Không** mở ra internet |

## 4. Chuẩn bị DB (trên EC2 db-server) – kiểm tra 1 lần

```bash
sudo -u postgres psql <<'SQL'
CREATE USER <db_user> WITH PASSWORD '<db_password>';
CREATE DATABASE <db_name> OWNER <db_user>;
SQL
```

Cho phép kết nối từ xa:

```bash
# tìm đường dẫn file cấu hình
sudo -u postgres psql -c "SHOW config_file;" -c "SHOW hba_file;"

# 1) postgresql.conf  ->  listen_addresses = '*'
sudo sed -i "s/^#\?listen_addresses.*/listen_addresses = '*'/" /var/lib/pgsql/data/postgresql.conf

# 2) pg_hba.conf  ->  cho phép app-server (thay <app_subnet_cidr> bằng subnet/IP app-server, vd x.x.x.0/24)
echo "host  <db_name>  <db_user>  <app_subnet_cidr>  scram-sha-256" | sudo tee -a /var/lib/pgsql/data/pg_hba.conf

sudo systemctl restart postgresql
```
> Đường dẫn trên là của Amazon Linux/RHEL. Ubuntu: `/etc/postgresql/<ver>/main/`.

## 5. Setup app-server (server trống) từ đầu

SSH vào app-server:

```bash
ssh -i your-key.pem ec2-user@<APP_SERVER_PUBLIC_IP>     # Ubuntu: user là "ubuntu"
```

### 5.1 Cài môi trường (Java 17, Maven, Git)

```bash
# Amazon Linux 2023
sudo dnf update -y
sudo dnf install -y git maven java-17-amazon-corretto-devel

# Ubuntu: sudo apt update && sudo apt install -y git maven openjdk-17-jdk

java -version && mvn -version && git --version
```

Hoặc dùng script có sẵn sau khi clone: `bash scripts/setup-server.sh`.

### 5.2 Test kết nối tới DB (tuỳ chọn nhưng nên làm)

```bash
nc -zv <DB_PRIVATE_IP> 5432            # phải báo "succeeded"
# hoặc: sudo dnf install -y postgresql15 && psql -h <DB_PRIVATE_IP> -U <db_user> -d <db_name>
```

### 5.3 Clone code từ GitHub

```bash
cd ~
git clone https://github.com/<your-username>/lab01_project_java.git
cd lab01_project_java
```
(Repo private: dùng Personal Access Token làm mật khẩu khi clone, hoặc cấu hình SSH key.)

### 5.4 Cấu hình biến môi trường

```bash
cp .env.example .env
nano .env          # điền DB_HOST (private IP db-server), DB_NAME, DB_USER, DB_PASSWORD thật. File .env chỉ tồn tại trên server, không lên Git
chmod 600 .env     # chỉ owner đọc được
```

### 5.5 Build & chạy

```bash
chmod +x scripts/*.sh
./scripts/start.sh
```

Script sẽ nạp `.env`, chạy `mvn clean package`, rồi chạy `java -jar` ở nền (PID lưu ở `app.pid`).

Chạy tay (không dùng script):

```bash
set -a; source .env; set +a
mvn clean package -DskipTests
java -jar target/student-app.jar
```

Hoặc truyền biến trực tiếp:

```bash
DB_HOST=<ip> DB_NAME=<db> DB_USER=<user> DB_PASSWORD=<pass> java -jar target/student-app.jar
```

### 5.6 (Khuyến nghị) Chạy bằng systemd – tự khởi động lại khi reboot

```bash
# sửa User / đường dẫn trong file nếu khác ec2-user
sudo cp scripts/student-app.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now student-app
sudo systemctl status student-app
```
Nếu dùng systemd thì **không** chạy `start.sh` cùng lúc (trùng port).

## 6. Xem log

```bash
# Chạy bằng start.sh
tail -f logs/console.log          # console, theo dõi realtime
tail -f logs/app.log              # file log của Spring
tail -n 200 logs/console.log
grep -i error logs/console.log

# Chạy bằng systemd
sudo journalctl -u student-app -f             # realtime
sudo journalctl -u student-app -n 200 --no-pager
sudo journalctl -u student-app --since "10 min ago"

# Kiểm tra tiến trình / port
ps -ef | grep student-app
sudo ss -tlnp | grep 8080
curl -I http://localhost:8080/students
```

Log thành công sẽ có dòng: `Started StudentApplication in x seconds`.

## 7. Truy cập từ browser & thao tác CRUD

Mở: **`http://<APP_SERVER_PUBLIC_IP>:8080`** → tự chuyển tới `/students`.

| Thao tác | Cách làm |
|----------|----------|
| **Create** | Nhấn *+ Thêm sinh viên* → nhập tên, email, ngành → *Lưu* |
| **Read** | Trang danh sách `/students` |
| **Update** | Nhấn *Sửa* ở dòng cần sửa → chỉnh → *Lưu* |
| **Delete** | Nhấn *Xoá* → xác nhận |

Kiểm tra dữ liệu thực sự nằm trong DB (trên db-server):

```bash
sudo -u postgres psql -d <db_name> -c "SELECT * FROM students;"
```

## 8. Cập nhật code khi có thay đổi

```bash
cd ~/lab01_project_java
git pull
./scripts/start.sh                     # hoặc: mvn clean package -DskipTests && sudo systemctl restart student-app
```

Dừng app: `./scripts/stop.sh` (hoặc `sudo systemctl stop student-app`).

## 9. Đẩy code từ máy local lên GitHub

```bash
cd lab01_project_java
git init
git add .
git commit -m "Initial commit: Spring MVC + PostgreSQL student app"
git branch -M main
git remote add origin https://github.com/<your-username>/lab01_project_java.git
git push -u origin main
```
`.env` đã nằm trong `.gitignore` nên **mật khẩu không bị đẩy lên GitHub**.

## 10. Troubleshooting

| Lỗi | Nguyên nhân / Cách xử lý |
|-----|--------------------------|
| `Could not resolve placeholder 'DB_HOST'` | Chưa nạp biến môi trường. Dùng `source .env` hoặc `start.sh`/systemd |
| `Connection refused` / `timed out` tới DB | SG db-server chưa mở 5432 cho app-server; `listen_addresses` chưa là `*`; dùng nhầm IP (phải là **private IP**) |
| `no pg_hba.conf entry for host` | Thiếu dòng `host <db_name> <db_user> <cidr> scram-sha-256` trong `pg_hba.conf`, quên restart postgresql |
| `password authentication failed` | Sai `DB_USER`/`DB_PASSWORD` |
| Browser không vào được | SG app-server chưa mở 8080; app chưa chạy (`ss -tlnp \| grep 8080`) |
| `Port 8080 already in use` | Đang chạy 2 bản (start.sh + systemd). Dừng bớt hoặc đổi `SERVER_PORT` |
| `release version 17 not supported` | Sai phiên bản Java. Kiểm tra `java -version` phải là 17+ |

## 11. Tự động hoá bằng EC2 User Data (cả 2 máy)

Thay cho việc gõ tay các bước 4 và 5, dùng 2 script, mỗi script dán vào ô **User data** của 1 EC2:

| Script | Dán vào EC2 | Tự làm gì |
|--------|-------------|-----------|
| `scripts/userdata-db.sh` | **db-server** | Cài PostgreSQL, bật remote (`listen_addresses`, `pg_hba.conf`), tạo user + database, start service |
| `scripts/userdata-app.sh` | **app-server** | Cài Java 17/Maven/Git, clone repo, tạo `.env`, build, tạo service systemd, chờ DB rồi chạy app |

### Các bước

1. **Tạo Security Group** (mục 3): app-sg mở 22, 8080; db-sg mở 5432 từ app-sg.
2. **Launch db-server trước**: mở `scripts/userdata-db.sh`, sửa phần CẤU HÌNH ở đầu file:
   `DB_NAME`, `DB_USER`, `DB_PASSWORD`, `ALLOWED_CIDR` (CIDR của VPC/subnet app-server, vd `10.0.0.0/16`).
   Dán toàn bộ vào *Advanced details → User data*. Launch xong, ghi lại **Private IP** của db-server.
3. **Launch app-server**: mở `scripts/userdata-app.sh`, sửa phần CẤU HÌNH:
   `DB_HOST` (private IP db-server), `DB_NAME`, `DB_USER`, `DB_PASSWORD` (**trùng** với script DB), `REPO_URL`.
   Dán vào User data rồi Launch.
4. Đợi vài phút rồi vào `http://<APP_SERVER_PUBLIC_IP>:8080`.

> Sửa các biến ngay trong ô User data của Console (hoặc file local), **đừng commit giá trị thật lên Git**.
> Script app-server sẽ tự chờ tối đa ~10 phút cho DB sẵn sàng nên launch 2 máy gần nhau cũng được.

### Theo dõi / kiểm tra

```bash
# Trên db-server
sudo tail -f /var/log/userdata-db.log
sudo systemctl status postgresql
sudo -u postgres psql -c '\l'

# Trên app-server
sudo tail -f /var/log/userdata-app.log     # log cài đặt + build
sudo cloud-init status --long              # "done" là xong
sudo journalctl -u student-app -f          # log ứng dụng
sudo systemctl status student-app
```

### Lưu ý
- User data chỉ chạy **lần boot đầu**. Chạy lại: `sudo bash` với nội dung script (script đã viết idempotent), hoặc tạo instance mới.
- Script viết cho **Amazon Linux 2023** (user `ec2-user`), chạy tuần tự từng bước, dễ đọc và dễ sửa.
- Nội dung User data có thể bị xem qua `ec2:DescribeInstanceAttribute` và lưu trong `/var/lib/cloud/`. Với lab thì chấp nhận; môi trường thật nên lấy mật khẩu từ **SSM Parameter Store / Secrets Manager**.
- Instance RAM < 2GB (t2/t3.micro) sẽ được tự thêm swap 1GB để Maven không hết bộ nhớ.
