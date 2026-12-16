# Kế Hoạch Đại Tu Toàn Diện Giao Diện, Trải Nghiệm & Kết Nối VPS — Hiệp Lợi HR

> Saved project copy of the approved implementation plan (`2026-12-16`).
> Reference: `D:\CODE\HIEPLOI\VPS_OPERATIONS_GUIDE.md` & `D:\CODE\XNK`.

## Phạm Vi & Nguyên Tắc Bảo Toàn Nghiệp Vụ
- Tuyệt đối không thay đổi logic tính công, quy tắc mã ca, tính OT, tiền ăn, bảng lương, BHXH, thuế TNCN, hay schema/migrations PostgreSQL (`backend/app/models/`, `backend/app/services/`, `backend/alembic/`).
- Chỉ cải tiến kết nối VPS, ràng buộc/thông báo xác thực, hệ thống giao diện thống nhất Light/Dark, tiện ích lọc/tìm kiếm/thao tác nhanh phía UI, debug thực tế trên Chrome và build lại Android APK trỏ VPS.

## Các Giai Đoạn Triển Khai
1. **Giai đoạn 1 — Trỏ dữ liệu về VPS (`https://hieploivn.duckdns.org:444`)**: `frontend/vite.config.js`, `hieploi_android/lib/core/config/server_config.dart`, `backend/app/config.py`.
2. **Giai đoạn 2 — Sửa triệt để Login, Auth Interceptor & Ảnh nền**: sửa bug 401 hard-reload trong `client.js`, chuẩn hóa lỗi chi tiết trong `authStore.js`, tái thiết kế `Login.jsx` + ảnh nền `login-bg.jpg` + Caps Lock + Alert lỗi rõ ràng + sửa Dark Mode/validation ở `SetupWizard.jsx` & `ResetPassword.jsx`.
3. **Giai đoạn 3 — Hệ thống Design System & Component chung (`PageShell`)**: sửa toàn bộ biến màu Dark Mode trong `xnk-tokens.css` / `xnk-enterprise.css` / `index.css`, xây `PageHeader`, `FilterToolbar`, `KpiGrid`, `normalizeSearchText`, gỡ bỏ CSS rò rỉ trong `AttendanceDetailModal.jsx` và class chết `.ant-theme-dark` trong `PayrollOvertime.css`.
4. **Giai đoạn 4 — Đại tu 4 màn hình trọng tâm**:
   - `MealAllowance.jsx`: thiết kế lại trang + đại tu Modal `Quản lý tăng ca` (tìm kiếm, lọc bộ phận/ca/loại OT, nút **Ẩn tạm nhân viên** kèm chip khôi phục nhanh, gom nhóm theo người, sửa & xóa trực tiếp từng dòng trong tab `Đã thêm`).
   - `MealAllowanceDetail.jsx` + `MealAllowanceDetail.css`: thiết kế lại đồng bộ 100% toàn app (full-width, Light/Dark chuẩn, chuyển nhanh nhân viên Trước/Sau, chọn kỳ nhanh, lọc trạng thái ngày, giữ nguyên chất lượng chụp ảnh bảng).
   - `Employees.jsx` + `EmployeeDetail.jsx`: lọc bộ phận/trạng thái/ca, KPI 4 thẻ, sửa bug Rules of Hooks & nút `.mad-back-btn`, liên kết nhanh sang chi tiết tiền ăn.
   - `Overtime.jsx`: sửa vỡ Dark Mode & chồng cột sticky `STT`, thêm tìm kiếm & lọc bộ phận đồng bộ cho cả bảng `OT Thực Tế`.
5. **Giai đoạn 5 — Đồng bộ toàn bộ 17 trang & modal còn lại**: `Attendance` (+ 3 modals), `Schedules`, `Shifts` (bổ sung dấu tiếng Việt đầy đủ), `Holidays` (+ 2 modals), `LeaveBalance`, `Departments`, `BaseSalary`, `PayrollTable`, `Advances`, `Union`, `Chat`, `UserManagement`, `ImportExport`, `Audit`, `Settings`.
6. **Giai đoạn 6 — Debug trực tiếp trên Chrome (local `localhost:5173` proxy VPS)** cho cả Light & Dark Mode.
7. **Giai đoạn 7 — Kiểm chứng tổng thể & đóng gói lại `HiepLoiHR.apk` trỏ VPS**.
