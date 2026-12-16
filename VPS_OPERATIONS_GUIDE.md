# Sổ Tay Vận Hành Toàn Bộ Hệ Thống Oracle VPS (`oracle-a1-vnic`)

> Tài liệu tổng hợp kiến trúc, cấu hình, lịch tự động hóa, quy trình cập nhật và khôi phục thảm họa (DR) cho toàn bộ các hệ thống đang vận hành trên máy chủ Oracle Cloud VPS.
> **Bảo mật:** Tài liệu này không lưu mật khẩu, token, private key hay file `.env`.

---

## 1. Tổng Quan Hạ Tầng & Quy Tắc Truy Cập

| Thông số | Giá trị |
|---|---|
| **Hostname / OS** | `oracle-a1-vnic` · Ubuntu 24.04.5 LTS (ARM64 `aarch64`) |
| **Tài nguyên** | 4 OCPU (Ampere A1) · ~20 GiB RAM · ~193–200 GB SSD · 2 GB Swap |
| **Region & Gói** | Oracle Cloud `ap-singapore-1` · PAYG (Always Free Tier) |
| **Ngân sách an toàn** | OCI Budget Alert **1.00 SGD** · Quota cứng Object Storage **20 GB** · Băng thông tham chiếu **10 TB/tháng** |
| **Tên miền chính** | `hieploivn.duckdns.org` |
| **SSH quản trị** | **Đã đóng cổng 22 public** · Chỉ truy cập nội bộ qua **Tailscale** |

### Kết nối quản trị từ máy Windows
```powershell
ssh ubuntu@oracle-a1-vnic.tail91b795.ts.net
# Sau khi đăng nhập:
sudo -i
```

### Sơ đồ kiến trúc tổng thể
```mermaid
flowchart TB
    User["Người dùng (Web / Windows EXE / Android APK / Telegram)"]

    subgraph Edge["Nginx HTTPS & Tailscale Mesh"]
        Nginx["Nginx Reverse Proxy (SSL/TLS)"]
        TS["Tailscale VPN (SSH / Admin nội bộ)"]
    end

    subgraph Apps["Ứng Dụng Trên Oracle VPS (4 OCPU / 20GB RAM)"]
        XNK["IMEX N - XNK (:443)\nimex-n.service (.NET 8)"]
        HR["Hiệp Lợi HR (:444)\nhieploi.service"]
        Nerion["Nerion Mail (:8445)\nDocker: FE + BE + PG + Redis"]
        Rel["Nerion Auto-Update (:8446)\n/opt/nerion-releases"]
        PDF["Stirling-PDF (:8447)\nDocker"]
        Kuma["Uptime Kuma\nkuma.db (Giám sát Web)"]
        Clam["ClamAV Daemon (:3310)\nQuét virus tệp đính kèm"]
        Bot["Oracle Telegram Bot\noracle-telegram.service (oraclebot)"]
        PGHost["PostgreSQL 16 Host (:5432)"]
    end

    subgraph Storage["3 Kho Lưu Trữ Đám Mây (0 Đồng / Free Tier)"]
        R2["Cloudflare R2 (r2:xnk)\n10 GB Free · 0 Egress"]
        OCIStd["Oracle Standard (xnk-standard)\n10 GB Free · Mirror R2"]
        OCIArc["Oracle Archive (xnk-archive)\n10 GB Free · Lưu lạnh >=90 ngày"]
        MEGA["MEGA Crypt (mega-crypt)\n20 GiB Free · Mã hóa 3-2-1"]
    end

    User --> Nginx
    User --> TS
    User <--> Bot

    Nginx --> XNK
    Nginx --> HR
    Nginx --> Nerion
    Nginx --> Rel
    Nginx --> PDF

    XNK --> PGHost
    XNK --> R2
    Nerion --> Clam
    Bot -.->|"Chỉ đọc kuma.db"| Kuma
    Bot -.->|"Cache 5 kho"| Storage

    R2 -->|"Mirror 02:00"| OCIStd
    Apps -->|"Backup 02:00 mã hóa"| MEGA
    XNK -.->|"Hồ sơ năm cũ"| OCIArc
```

---

## 2. Bản Đồ Toàn Bộ Dịch Vụ, Cổng & Thư Mục

### 2.1. Dịch vụ Public HTTPS (qua Nginx / Oracle Security List)

| Cổng | URL / Chức năng | Loại triển khai | Thư mục / Service |
|---:|---|---|---|
| **443** | `https://hieploivn.duckdns.org` — Hệ thống **IMEX N (XNK)** | Systemd (.NET 8) + Nginx | `imex-n.service` · Nguồn: `D:\CODE\XNK` |
| **444** | `https://hieploivn.duckdns.org:444` — **Hiệp Lợi HR** | Systemd + Nginx | `hieploi.service` |
| **8445** | `https://hieploivn.duckdns.org:8445` — **Nerion Mail** (Web/EXE/APK) | Docker Compose + Nginx | `/opt/nerion` · Nguồn: `D:\CODE\Nerion` |
| **8446** | `https://hieploivn.duckdns.org:8446/latest.json` — **Nerion Updates** | Static Nginx HTTPS | `/opt/nerion-releases` (tối đa 3 EXE + 3 APK) |
| **8447** | `https://hieploivn.duckdns.org:8447` — **Stirling-PDF** | Docker + Nginx | `/opt/stirling-pdf` |
| **52455** | X-UI Panel | Systemd | `x-ui.service` |
| **2096** | X-UI Subscription | Systemd | `x-ui.service` |

### 2.2. Dịch vụ Nội Bộ (Chỉ Localhost / Docker Bridge / Tailscale)

| Thành phần | Địa chỉ / Đường dẫn | Vai trò |
|---|---|---|
| **PostgreSQL 16 (Host)** | `127.0.0.1:5432` · `postgresql@16-main.service` | Database chính của XNK / HR |
| **Nerion DB & Redis** | Mạng nội bộ `nerion_mailflow` (`nerion-postgres`, `nerion-redis`) | Lưu toàn bộ email, thư mục, rules, lịch, danh bạ Nerion |
| **ClamAV Antivirus** | `0.0.0.0:3310` (chỉ mở iptables cho `172.16.0.0/12`) · `clamav-daemon` | Quét virus tự động trước khi mở/tải mọi tệp đính kèm trên Nerion |
| **Uptime Kuma** | `/opt/oracle-apps/uptime-kuma-data/kuma.db` | Theo dõi uptime/ping toàn bộ web & DB; làm nguồn tự động cho Telegram Bot |
| **Oracle Telegram Bot** | `/opt/oracle-telegram` · `oracle-telegram.service` (user `oraclebot`) | Giám sát 24/7, cảnh báo tức thời, chạy backup/restart/update có mã xác nhận 60s |
| **Vaultwarden / AdGuard Home** | Chạy nội bộ qua Tailscale (`100.73.13.17`) | Quản lý mật khẩu & lọc DNS nội bộ |

---

## 3. Quy Trình Vận Hành Từng Hệ Thống

### 3.1. Hệ Thống Email Nerion (`D:\CODE\Nerion` → `/opt/nerion`)

**Đặc điểm nghiệp vụ đã triển khai:**
- **Chế độ Local-First POP3 (cho tài khoản công ty):** Mail mới đồng bộ nhanh qua IMAP IDLE nhưng lưu trữ độc lập trên PostgreSQL của VPS (không bị server công ty tự xóa sau 15 ngày), giữ nguyên cây thư mục Outlook Archive (`INBOX/*`), đọc nội dung & tệp đính kèm từ `INBOX` gốc rồi lưu cứng trên VPS.
- **Tự động phân loại (Inbox Rules):** Đã nạp bộ rule từ Outlook (`.rwz`), hỗ trợ tìm kiếm rule, chạy ngay khi lưu, xuất rule `.json` và xuất mail `.zip`, cập nhật số lượng chưa đọc theo thời gian thực trên từng thư mục con.
- **Bảo mật tệp đính kèm:** Mọi thao tác mở/tải file đều quét qua **ClamAV (`host.docker.internal:3310`)**; chặn mở/tải nếu phát hiện mã độc.
- **Đa nền tảng & Đa người dùng:** Web, Windows EXE (Electron thin client ~90 MB tải giao diện live từ VPS), Android APK (FCM Push Notification, bấm thông báo mở thẳng chi tiết mail, bấm file tự lưu cache tạm và mở trực tiếp); Admin quản trị tài khoản & link mời (Invite-only).

#### Cập nhật Web / Backend / Frontend Nerion (không cần build lại EXE/APK)
```powershell
# Trên Windows:
cd D:\CODE\Nerion
git add -A
git commit -m "Mo ta thay doi"
git push
```
```bash
# Trên VPS (root):
cd /opt/nerion
git pull
docker compose -f docker-compose.yml -f docker-compose.vps.yml up -d --build
```
*(Nếu chỉ sửa Backend thì thêm `backend` ở cuối lệnh để build trong ~10 giây.)*

#### Phát hành phiên bản mới Windows EXE & Android APK (lên cổng `:8446`)
```powershell
# Trên Windows:
powershell -ExecutionPolicy Bypass -File D:\CODE\Nerion\publish-release.ps1 `
  -Version 5.0.4 `
  -Notes "Mo ta ban cap nhat" `
  -VpsHost "ubuntu@oracle-a1-vnic.tail91b795.ts.net"
```
- Script tự tăng version, build EXE + APK, tạo `latest.json` kèm mã **SHA-256**, tải lên `/opt/nerion-releases/files/` và chạy `prune-releases.sh` để **chỉ giữ tối đa 3 bản EXE + 3 bản APK** (tự xóa bản cũ nhất).
- App EXE/APK khi mở lên sẽ kiểm tra `https://hieploivn.duckdns.org:8446/latest.json` và yêu cầu cập nhật nếu có bản mới (`force: true`).

#### Nhập dữ liệu Outlook (`.pst` / `.rwz`) & Kiểm tra ClamAV
```bash
# Nhập file PST đã copy lên /tmp/:
bash /opt/nerion/import-pst-vps.sh /tmp/ten-file.pst hieploiwu@hieploivn.com

# Nhập file Rule Outlook (.rwz):
bash /opt/nerion/import-rwz-vps.sh /tmp/Untitled.rwz hieploiwu@hieploivn.com

# Kiểm tra ClamAV kết nối được từ container backend:
docker exec nerion-backend node -e "const s=require('net').connect(3310,'host.docker.internal',()=>s.write('zPING\0')); s.on('data',d=>{console.log('ClamAV:',d.toString());s.end();})"
# Kỳ vọng: ClamAV: PONG
```

---

### 3.2. Bot Giám Sát Telegram (`D:\CODE\BOT_TELE` → `/opt/BOT_TELE` → `/opt/oracle-telegram`)

**Kiến trúc:**
- Viết bằng **thuần Python 3 stdlib** (0 thư viện pip ngoài, tốn ~13 MB RAM), chia thành các module: `bot.py`, `config.py`, `utils.py`, `keyboards.py`, `panels.py`, `handlers.py` và thư mục `monitors/` (`system.py`, `bandwidth.py`, `uptime_kuma.py`, `storage.py`).
- Chạy dưới user bảo mật **`oraclebot`** (`ProtectSystem=full`, `ProtectHome=true`), chỉ phản hồi chat riêng của đúng `user_id`/`chat_id` trong `/etc/oracle-telegram/config.json`.
- **Tự động phát hiện web từ Uptime Kuma:** Đọc chỉ-đọc `kuma.db` (`mode=ro&immutable=1`). Cứ thêm monitor mới trên giao diện web Uptime Kuma là tự xuất hiện trong `/web`, `/health`, `/ssl` và cảnh báo tự động mỗi 5 phút.
- **Tự động hiển thị 5 kho lưu trữ:** Đọc file cache do `root` xuất sẵn tại `/var/cache/vps-tools/storage-stats.txt` (không cần cấp quyền `rclone` hay `root` cho `oraclebot`).

#### Bảng lệnh Telegram chính

| Lệnh | Chức năng |
|---|---|
| `/status` hoặc `/menu` | Bảng điều khiển tổng quan: CPU/RAM/SSD, Uptime Kuma, Ngân sách OCI, Băng thông, Systemd/Docker |
| `/web` | Danh sách toàn bộ website/service tự động lấy từ Uptime Kuma (ping ms, uptime 24h) |
| `/storage` | Dung lượng & hạn mức Free Tier của **5 kho** (VPS SSD, MEGA, OCI Standard/Archive, R2), API tháng & bản backup gần nhất |
| `/services` · `/health` · `/ssl` | Trạng thái systemd & Docker, kiểm tra HTTPS/TCP trực tiếp, hạn chứng chỉ SSL các cổng |
| `/bandwidth` · `/top` · `/logs <svc>` | Băng thông vnStat (mốc 10 TB), top 5 tiến trình CPU/RAM, 25 dòng log gần nhất (`xnk\|hr\|nginx\|xui\|postgres\|bill`) |
| `/budget [USD]` · `/cost` | Ngưỡng cảnh báo OCI PAYG và báo cáo chi phí chi tiết |
| `/backup` · `/update <xnk\|hr>` · `/restart <svc>` · `/reboot` | Thao tác quản trị — bắt buộc xác nhận bằng mã 6 số `/confirm <code>` trong 60 giây (hoặc `/cancel`) |
| `/alerts on\|off` · `/report on\|off` | Bật/tắt cảnh báo tự động mỗi 5 phút và báo cáo sáng 07:00 VN |

#### Cập nhật Bot Telegram qua GitHub Deploy Key riêng (`github-bot-tele`)
```powershell
# Trên Windows:
cd D:\CODE\BOT_TELE
git add -A
git commit -m "Cap nhat bot"
git push
```
```bash
# Trên VPS (root):
cd /opt/BOT_TELE
git pull
bash deploy-vps.sh
```
*(Script `deploy-vps.sh` giữ nguyên `ui.py` và `/etc/oracle-telegram/config.json`, kiểm tra cú pháp Python, cấp quyền đọc `kuma.db` + cập nhật cache lưu trữ, rồi restart `oracle-telegram.service`.)*

---

### 3.3. Hệ Thống IMEX N (XNK) & HR

- **Backend XNK:** ASP.NET Core (.NET 8) + EF Core + Npgsql chạy qua `imex-n.service`, lưu trữ tệp hoạt động trên Cloudflare R2 (`r2:xnk`) và giới hạn bản sao lưu đám mây trong `BackupManagerService.cs` (`MaxCloudBackups = 3`, `MaxTotalBackups = 13`).
- **Tài liệu lưu trữ chi tiết của XNK:** Xem thêm `D:\CODE\XNK\STORAGE_ARCHITECTURE.md`.
- **Cập nhật nhanh:** Dùng trực tiếp lệnh Telegram `/update xnk` hoặc `/update hr` (tự động build FE/BE từ GitHub qua `oracle-vps-task@update-xnk.service` / `oracle-vps-task@update-hr.service`).

---

## 4. Kiến Trúc 3 Kho Lưu Trữ Đám Mây & Kiểm Soát Chi Phí 0 Đồng

| Kho | Remote Rclone | Free Tier | Khóa an toàn | Dữ liệu lưu trữ |
|---|---|---:|---:|---|
| **Cloudflare R2** | `r2:xnk` | 10 GB · 0 Egress | **9.0 GB** | Chứng từ XNK đang dùng trên web + 3 bản backup DB XNK gần nhất |
| **Oracle Standard** | `oci-native:xnk-standard` | 10 GB *(Instance Principal)* | **9.0 GB** | Bản sao dự phòng (`r2-mirror/`) đồng bộ tự động từ R2 lúc 02:00 hằng ngày |
| **Oracle Archive** | `oci-native:xnk-archive` | 10 GB *(giữ >= 90 ngày)* | **9.0 GB** | Hồ sơ/chứng từ XNK các năm cũ đã quyết toán (`2024/`, `2025/`, `2026/...`) |
| **MEGA Crypt** | `mega-crypt:vps-backups` | 20 GiB *(mã hóa Rclone Crypt)* | **18.0 GiB** | Backup toàn VPS 3-2-1 (`daily/` giữ 7 bản, `weekly/` giữ 4 bản, `nerion/`) |

### Bộ công cụ quản trị lưu trữ tại `/opt/vps-tools/`
- **`/opt/vps-tools/storage-stats.py`**: Đo dung lượng 5 kho + đếm OCI/R2 API request hàng tháng (khóa mềm OCI ở **40.000 / 50.000 req/tháng**).
  ```bash
  /opt/vps-tools/storage-stats.py --fresh
  ```
- **`/opt/vps-tools/safe-upload.sh`**: Chặn upload nếu vượt Soft Cap 9 GB hoặc vượt giới hạn API OCI; cảnh báo chống xóa sớm dữ liệu Archive trước 90 ngày.
- **`/opt/vps-tools/backup-all-vps.sh`**: Script sao lưu toàn hệ thống 3-2-1.

---

## 5. Lịch Tự Động Hóa (Cron) & Khôi Phục Thảm Họa (DR)

### 5.1. Các tác vụ tự động đang chạy trên VPS

| Lịch chạy | Nơi cấu hình | Hành động |
|---|---|---|
| **Mỗi 5 phút** | `oracle-telegram.service` | Kiểm tra CPU/RAM/SSD (>90%), systemd down/up, **Uptime Kuma web down/up**, băng thông (70/90/95%) |
| **Mỗi 30 phút** | `/etc/cron.d/vps-storage-cache` | Chạy `storage-stats.py --fresh` xuất cache ra `/var/cache/vps-tools/storage-stats.txt` (~2.800 OCI API req/tháng ≈ 5,6% Free Tier) |
| **Hằng ngày `02:00`** | Cron `root` (`backup-all-vps.sh`) | Dump DB XNK + Nerion + Nginx/Compose → nén `/opt/vps-backups/daily/` (giữ 7 bản) → đẩy mã hóa lên `mega-crypt:vps-backups/` (Chủ nhật thêm vào `weekly/` giữ 4 bản) → mirror `r2:xnk` sang `oci-native:xnk-standard` |
| **Hằng ngày `07:00`** | `oracle-telegram.service` | Gửi Báo Cáo Sáng tổng quan lên Telegram + cảnh báo chứng chỉ SSL còn ≤ 14 ngày |
| **Định kỳ** | `clamav-freshclam.service` | Tự động cập nhật cơ sở dữ liệu mẫu virus ClamAV |

### 5.2. Quy trình khôi phục nhanh (Disaster Recovery)

**1. Khôi phục Nerion từ bản backup cục bộ:**
```bash
ls -lh /opt/nerion-backups/nerion-backup-*.tar.gz
sudo bash /opt/nerion/restore-backup-vps.sh /opt/nerion-backups/nerion-backup-YYYYMMDD-HHMMSS.tar.gz
```

**2. Kéo bản backup mã hóa từ MEGA về VPS (khi mất ổ cứng / chuyển VPS mới):**
```bash
# Liệt kê các bản backup đã mã hóa trên MEGA:
rclone lsl mega-crypt:vps-backups/daily/
rclone lsl mega-crypt:vps-backups/weekly/

# Tải 1 bản về giải nén kiểm tra:
rclone copy "mega-crypt:vps-backups/daily/vps-full-YYYYMMDD-HHMMSS.tar.gz" /tmp/
tar -tzf /tmp/vps-full-YYYYMMDD-HHMMSS.tar.gz
```

**3. 3 tệp cấu hình quan trọng BẮT BUỘC lưu dự phòng ngoại tuyến (Vaultwarden / USB):**
1. `/root/.config/rclone/rclone.conf` — chứa mật khẩu giải mã `mega-crypt` (mất file này sẽ không giải mã được backup trên MEGA).
2. `/opt/nerion/.env` — chứa khóa mã hóa mật khẩu IMAP/SMTP và cấu hình Firebase/VAPID của Nerion.
3. `/etc/oracle-telegram/config.json` — chứa Bot Token và `user_id`/`chat_id` của Telegram Bot.

---

## 6. Xử Lý Sự Cố Nhanh (Troubleshooting Cheat Sheet)

```bash
# 1. Xem trạng thái nhanh toàn bộ dịch vụ chính
systemctl is-active nginx postgresql@16-main imex-n hieploi x-ui clamav-daemon oracle-telegram
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"

# 2. Xem log khi Nerion lỗi gửi/nhận mail hoặc lỗi tải file
docker logs nerion-backend --tail 60

# 3. Xem log Bot Telegram nếu không phản hồi
journalctl -u oracle-telegram.service -n 40 --no-pager

# 4. Nếu ClamAV báo 503 khi mở tệp đính kèm trên Nerion
systemctl restart clamav-daemon.socket clamav-daemon
ss -tlnp | grep 3310

# 5. Làm mới ngay bảng thống kê 5 kho lưu trữ cho Bot Telegram
/opt/vps-tools/storage-stats.py --fresh > /var/cache/vps-tools/storage-stats.txt.tmp \
  && mv /var/cache/vps-tools/storage-stats.txt.tmp /var/cache/vps-tools/storage-stats.txt \
  && chmod 644 /var/cache/vps-tools/storage-stats.txt

# 6. Chạy backup toàn hệ thống 3-2-1 thủ công ngay lập tức
bash /opt/vps-tools/backup-all-vps.sh

# 7. Dọn rác Docker build cache khi SSD tăng cao (KHÔNG đụng volume database)
docker image prune -f && docker builder prune -f
```
