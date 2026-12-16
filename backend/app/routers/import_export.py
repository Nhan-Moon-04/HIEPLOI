from collections import defaultdict
from typing import Optional, List, Tuple
from datetime import datetime, date, time, timedelta
from decimal import Decimal
import calendar
import json
import uuid
from io import BytesIO
from fastapi import APIRouter, Depends, HTTPException, UploadFile, File, Form, Query, Response
from fastapi.responses import StreamingResponse
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, and_, or_, text, delete, func, cast, Date
from app.database import get_db
from app.models.attendance import AttendanceLog, AttendanceDaily
from app.models.employee import Employee
from app.models.shift import ShiftTemplate
from app.models.schedule import WorkSchedule
from app.models.salary import MonthlyWorkdayConfig
from app.models.user import AppUser, UserRole
from app.middleware.auth import require_roles
from app.utils.audit_helper import log_audit
from app.utils.lock_helper import check_month_locked
from app.utils.security_guards import (
    validate_upload_bytes, compute_backup_checksum, verify_backup_checksum,
    EXCEL_IMPORT_EXTENSIONS, JSON_BACKUP_EXTENSIONS,
    MAX_EXCEL_UPLOAD_BYTES, MAX_BACKUP_UPLOAD_BYTES,
)
from app.services.nu_shift import is_nu_dynamic_shift_code, build_nu_shift_day_results

router = APIRouter(prefix="/import-export", tags=["Import/Export"])

NIGHT_SHIFT_CUTOFF = time(6, 0)  # Gio truoc 6h sang tinh la ca dem hom truoc
DUPLICATE_SCAN_WINDOW_SECONDS = 180  # Quẹt trùng trong vòng 3 phút chỉ tính 1 lần quẹt

DATETIME_FORMATS = (
    "%Y-%m-%d %H:%M:%S",
    "%Y-%m-%d %H:%M",
    "%d/%m/%Y %H:%M:%S",
    "%d/%m/%Y %H:%M",
    "%Y/%m/%d %H:%M:%S",
    "%Y/%m/%d %H:%M",
)


def _normalize_emp_code(raw) -> str:
    if raw is None:
        return ""
    if isinstance(raw, (int, float)):
        return str(int(raw)).strip()
    s = str(raw).strip().lstrip("'").strip()
    if "." in s:
        head, tail = s.split(".", 1)
        if head.isdigit() and tail.isdigit() and int(tail) == 0:
            s = head
    return s


def _parse_scan_datetime(raw) -> Optional[datetime]:
    if raw is None:
        return None
    if isinstance(raw, datetime):
        return raw.replace(tzinfo=None)
    if isinstance(raw, str):
        s = raw.strip()
        if not s:
            return None
        for fmt in DATETIME_FORMATS:
            try:
                return datetime.strptime(s, fmt)
            except ValueError:
                continue
        try:
            return datetime.fromisoformat(s).replace(tzinfo=None)
        except ValueError:
            return None
    return None


def _parse_attendance_file(content: bytes, filename: str) -> List[Tuple[str, str, Optional[str], datetime]]:
    """Đọc file chấm công (.xlsx, .xls, .csv) -> danh sách (emp_code, emp_name, dept, scan_dt)."""
    lower_name = (filename or "").lower()
    raw_rows = []

    if lower_name.endswith(".xlsx") or lower_name.endswith(".xls"):
        parsed_excel = False
        if lower_name.endswith(".xlsx"):
            import openpyxl
            try:
                wb = openpyxl.load_workbook(BytesIO(content), data_only=True)
                ws = wb[wb.sheetnames[0]]
                for r in range(2, ws.max_row + 1):
                    c1 = ws.cell(r, 1).value
                    c2 = ws.cell(r, 2).value
                    c3 = ws.cell(r, 3).value
                    c4 = ws.cell(r, 4).value
                    if c1 is not None:
                        raw_rows.append((c1, c2, c3, c4))
                parsed_excel = True
            except Exception as exc:
                raise HTTPException(400, f"Không thể đọc file Excel (.xlsx): {exc}")
        else:
            # .xls: thử openpyxl trước (nhiều máy xuất .xls thực chất là xlsx), fallback xlrd
            try:
                import openpyxl
                wb = openpyxl.load_workbook(BytesIO(content), data_only=True)
                ws = wb[wb.sheetnames[0]]
                for r in range(2, ws.max_row + 1):
                    c1 = ws.cell(r, 1).value
                    c2 = ws.cell(r, 2).value
                    c3 = ws.cell(r, 3).value
                    c4 = ws.cell(r, 4).value
                    if c1 is not None:
                        raw_rows.append((c1, c2, c3, c4))
                parsed_excel = True
            except Exception:
                try:
                    import xlrd
                    wb = xlrd.open_workbook(file_contents=content)
                    ws = wb.sheet_by_index(0)
                    for r in range(1, ws.nrows):
                        c1 = ws.cell_value(r, 0) if ws.ncols > 0 else None
                        c2 = ws.cell_value(r, 1) if ws.ncols > 1 else None
                        c3 = ws.cell_value(r, 2) if ws.ncols > 2 else None
                        c4_val = ws.cell_value(r, 3) if ws.ncols > 3 else None
                        if ws.ncols > 3 and ws.cell_type(r, 3) == xlrd.XL_CELL_DATE:
                            c4_val = xlrd.xldate_as_datetime(c4_val, wb.datemode)
                        if c1 is not None and str(c1).strip() != "":
                            raw_rows.append((c1, c2, c3, c4_val))
                    parsed_excel = True
                except Exception as exc:
                    raise HTTPException(400, f"Không thể đọc file Excel (.xls): {exc}")
        if not parsed_excel:
            raise HTTPException(400, "Không thể đọc nội dung file Excel")
    elif lower_name.endswith(".csv"):
        import csv
        import io
        text_content = ""
        for encoding in ("utf-8-sig", "utf-8", "utf-16", "latin1", "cp1252"):
            try:
                text_content = content.decode(encoding)
                break
            except UnicodeDecodeError:
                continue

        if not text_content:
            raise HTTPException(400, "Không thể đọc file CSV (sai bảng mã ký tự)")

        dialect = None
        try:
            dialect = csv.Sniffer().sniff(text_content[:4096], delimiters=",;\t")
        except Exception:
            pass

        reader = csv.reader(io.StringIO(text_content), dialect=dialect or "excel")
        rows = list(reader)
        start_idx = 0
        if rows and len(rows[0]) > 0:
            first_cell = str(rows[0][0]).strip().lstrip("'").strip()
            if not first_cell.isdigit():
                start_idx = 1

        for r in rows[start_idx:]:
            if not r:
                continue
            if len(r) >= 4:
                raw_rows.append((r[0], r[1], r[2], r[3]))
            elif len(r) >= 3:
                raw_rows.append((r[0], r[1], None, r[2]))
    else:
        raise HTTPException(400, "Định dạng file không được hỗ trợ. Vui lòng dùng .xlsx, .xls hoặc .csv")

    parsed = []
    for c_raw, n_raw, d_raw, t_raw in raw_rows:
        code = _normalize_emp_code(c_raw)
        scan_dt = _parse_scan_datetime(t_raw)
        if not code or scan_dt is None:
            continue
        name = str(n_raw).strip() if n_raw is not None else ""
        dept = str(d_raw).strip() if d_raw is not None else None
        parsed.append((code, name, dept, scan_dt))

    if not parsed:
        raise HTTPException(400, "File không có dữ liệu quẹt thẻ hợp lệ (thiếu mã NV hoặc thời gian đúng định dạng).")

    return parsed


def _build_contiguous_date_ranges(dates: List[date]) -> List[Tuple[date, date]]:
    if not dates:
        return []
    ordered = sorted(set(dates))
    ranges = []
    start = ordered[0]
    prev = ordered[0]
    for cur in ordered[1:]:
        if cur == prev + timedelta(days=1):
            prev = cur
        else:
            ranges.append((start, prev))
            start = cur
            prev = cur
    ranges.append((start, prev))
    return ranges


async def _analyze_parsed_attendance(
    db: AsyncSession,
    parsed_rows: List[Tuple[str, str, Optional[str], datetime]],
    filename: str,
) -> dict:
    """Phân tích dữ liệu chấm công trong file (chỉ đọc DB): tháng, ngày, trùng lặp và tháng chốt sổ."""
    file_employees = {}
    emp_min_date = {}
    scans_by_calendar_date = defaultdict(list)

    for code, name, _, scan_dt in parsed_rows:
        if code not in file_employees or (name and not file_employees[code]):
            file_employees[code] = name
        d = scan_dt.date()
        scans_by_calendar_date[d].append(scan_dt)
        if code not in emp_min_date or d < emp_min_date[code]:
            emp_min_date[code] = d

    scan_calendar_dates = sorted(scans_by_calendar_date.keys())
    spillover_tail_date: Optional[date] = None

    # Nếu ngày cuối cùng CHỈ có lượt quẹt trước 6h sáng và ngày liền trước cũng nằm trong file,
    # đó là giờ ra ca đêm của ngày trước — không tính là 1 ngày làm việc mới của ngày cuối.
    if len(scan_calendar_dates) >= 2:
        last_d = scan_calendar_dates[-1]
        prev_d = scan_calendar_dates[-2]
        if prev_d == last_d - timedelta(days=1) and all(
            dt.time() < NIGHT_SHIFT_CUTOFF for dt in scans_by_calendar_date[last_d]
        ):
            spillover_tail_date = last_d

    detected_dates = [d for d in scan_calendar_dates if d != spillover_tail_date]
    if not detected_dates:
        detected_dates = scan_calendar_dates
        spillover_tail_date = None

    # Nhóm các ngày theo tháng
    dates_by_month = defaultdict(list)
    for d in detected_dates:
        dates_by_month[d.strftime("%Y-%m")].append(d)
    month_keys = sorted(dates_by_month.keys())

    # Kiểm tra tháng chốt sổ
    lock_res = await db.execute(
        select(MonthlyWorkdayConfig.month_key, MonthlyWorkdayConfig.is_locked).where(
            MonthlyWorkdayConfig.month_key.in_(month_keys)
        )
    )
    locked_map = {mk: bool(is_locked) for mk, is_locked in lock_res.all()}
    locked_months = [mk for mk in month_keys if locked_map.get(mk)]

    # Kiểm tra dữ liệu trùng trong AttendanceDaily
    daily_res = await db.execute(
        select(AttendanceDaily.work_date, func.count(AttendanceDaily.id))
        .where(AttendanceDaily.work_date.in_(detected_dates))
        .group_by(AttendanceDaily.work_date)
    )
    daily_counts = {w_date: int(cnt) for w_date, cnt in daily_res.all()}

    # Kiểm tra thêm dữ liệu trùng ở AttendanceLog (trường hợp có raw log nhưng chưa có daily)
    date_spans = _build_contiguous_date_ranges(detected_dates)
    log_conditions = [
        and_(
            AttendanceLog.event_time >= datetime.combine(s_d, time(0, 0)),
            AttendanceLog.event_time <= datetime.combine(e_d, time(23, 59, 59, 999999)),
        )
        for s_d, e_d in date_spans
    ]
    existing_log_dates = set()
    if log_conditions:
        log_date_res = await db.execute(
            select(cast(AttendanceLog.event_time, Date)).where(or_(*log_conditions)).distinct()
        )
        detected_set = set(detected_dates)
        for (ld,) in log_date_res.all():
            if ld in detected_set:
                existing_log_dates.add(ld)

    # Kiểm tra nhân viên mới chưa có trong hệ thống
    emp_res = await db.execute(select(Employee.employee_code))
    existing_codes = {str(c).lstrip("'").strip() for (c,) in emp_res.all() if c is not None}
    new_employees = [
        {"employee_code": code, "full_name": name}
        for code, name in sorted(file_employees.items())
        if code not in existing_codes
    ]

    months_summary = []
    all_duplicate_dates = []
    total_duplicate_records = 0

    for mk in month_keys:
        m_dates = sorted(dates_by_month[mk])
        m_existing_dates = [d for d in m_dates if daily_counts.get(d, 0) > 0 or d in existing_log_dates]
        m_existing_records = sum(daily_counts.get(d, 0) for d in m_dates)
        all_duplicate_dates.extend(m_existing_dates)
        total_duplicate_records += m_existing_records

        months_summary.append({
            "month_key": mk,
            "days_count": len(m_dates),
            "date_from": m_dates[0].isoformat(),
            "date_to": m_dates[-1].isoformat(),
            "dates": [d.isoformat() for d in m_dates],
            "date_ranges": [
                {"from": s_d.isoformat(), "to": e_d.isoformat()}
                for s_d, e_d in _build_contiguous_date_ranges(m_dates)
            ],
            "is_locked": bool(locked_map.get(mk, False)),
            "existing_days_count": len(m_existing_dates),
            "existing_dates": [d.isoformat() for d in m_existing_dates],
            "existing_date_ranges": [
                {"from": s_d.isoformat(), "to": e_d.isoformat()}
                for s_d, e_d in _build_contiguous_date_ranges(m_existing_dates)
            ],
            "existing_records_count": m_existing_records,
            "new_days_count": len(m_dates) - len(m_existing_dates),
        })

    return {
        "filename": filename,
        "total_raw_rows": len(parsed_rows),
        "employees_count": len(file_employees),
        "new_employees": new_employees,
        "date_from": detected_dates[0].isoformat(),
        "date_to": detected_dates[-1].isoformat(),
        "total_days": len(detected_dates),
        "months": months_summary,
        "has_duplicates": len(all_duplicate_dates) > 0,
        "duplicate_dates": [d.isoformat() for d in sorted(all_duplicate_dates)],
        "duplicate_date_ranges": [
            {"from": s_d.isoformat(), "to": e_d.isoformat()}
            for s_d, e_d in _build_contiguous_date_ranges(all_duplicate_dates)
        ],
        "duplicate_records_count": total_duplicate_records,
        "locked_months": locked_months,
        # Internal helper fields (not exposed in preview JSON)
        "_detected_dates": detected_dates,
        "_spillover_tail_date": spillover_tail_date,
        "_file_employees": file_employees,
        "_emp_min_date": emp_min_date,
    }


@router.post("/attendance/preview")
async def preview_import_attendance(
    file: UploadFile = File(...),
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN, UserRole.ACCOUNTANT)),
):
    """Đọc trước file chấm công: tự động nhận diện tháng/ngày, kiểm tra trùng lặp & khóa sổ (không ghi DB)."""
    content = await file.read()
    safe_name, _ = validate_upload_bytes(content, file.filename, EXCEL_IMPORT_EXTENSIONS, MAX_EXCEL_UPLOAD_BYTES)
    parsed_rows = _parse_attendance_file(content, safe_name)
    analysis = await _analyze_parsed_attendance(db, parsed_rows, safe_name)
    return {k: v for k, v in analysis.items() if not k.startswith("_")}


@router.post("/attendance")
async def import_attendance(
    file: UploadFile = File(...),
    month_key: Optional[str] = Form(None),
    confirm_overwrite: bool = Form(False),
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN, UserRole.ACCOUNTANT)),
):
    """Import file chấm công tự động nhận diện nhiều tháng/ngày.
    Chỉ cập nhật AttendanceLog & AttendanceDaily cho đúng các ngày có trong file;
    KHÔNG ảnh hưởng WorkSchedule (ca làm), XOvertimeConfig (tăng ca), MealApproval hay dữ liệu ngày khác."""
    try:
        content = await file.read()
        safe_name, _ = validate_upload_bytes(content, file.filename, EXCEL_IMPORT_EXTENSIONS, MAX_EXCEL_UPLOAD_BYTES)
        parsed_rows = _parse_attendance_file(content, safe_name)
        analysis = await _analyze_parsed_attendance(db, parsed_rows, safe_name)

        if analysis["locked_months"]:
            locked_str = ", ".join(analysis["locked_months"])
            raise HTTPException(
                status_code=400,
                detail=f"Dữ liệu tháng {locked_str} đã bị chốt (khóa), không thể import.",
            )

        if analysis["has_duplicates"] and not confirm_overwrite:
            raise HTTPException(
                status_code=409,
                detail=f"Phát hiện trùng dữ liệu chấm công ở {len(analysis['duplicate_dates'])} ngày. Vui lòng xác nhận ghi đè trước khi import.",
            )

        detected_dates: List[date] = analysis["_detected_dates"]
        detected_dates_set = set(detected_dates)
        spillover_tail_date: Optional[date] = analysis["_spillover_tail_date"]
        file_employees: dict = analysis["_file_employees"]
        emp_min_date: dict = analysis["_emp_min_date"]
        min_detected_date = detected_dates[0]
        max_detected_date = detected_dates[-1]

        batch_id = str(uuid.uuid4())[:8]

        # 1. Đồng bộ danh sách nhân viên (CHỈ thêm mới/cập nhật họ tên & join_date, KHÔNG đụng ca mặc định/bộ phận)
        all_emps = (await db.execute(select(Employee))).scalars().all()
        emp_by_code = {str(e.employee_code).lstrip("'").strip(): e for e in all_emps}

        for code, name in file_employees.items():
            ref_date = emp_min_date.get(code, min_detected_date)
            emp = emp_by_code.get(code)
            if emp:
                if name and emp.full_name != name:
                    emp.full_name = name
                if emp.join_date is None or emp.join_date > ref_date:
                    emp.join_date = ref_date
            else:
                new_emp = Employee(
                    employee_code=code,
                    full_name=name or code,
                    is_active=True,
                    join_date=ref_date,
                )
                db.add(new_emp)

        await db.flush()

        # 2. Ghi nhận các cặp (employee_id, work_date) đã có trước khi ghi đè để đếm chính xác mới / ghi đè
        existing_daily_res = await db.execute(
            select(AttendanceDaily.employee_id, AttendanceDaily.work_date).where(
                AttendanceDaily.work_date.in_(detected_dates)
            )
        )
        existing_daily_pairs = {(eid, wd) for eid, wd in existing_daily_res.all()}

        # 3. Xóa dữ liệu chấm công cũ CHỈ cho đúng các ngày có trong file (giữ nguyên mọi ngày khác,
        #    và KHÔNG chạm tới WorkSchedule, XOvertimeConfig, MealApproval, CompanyHoliday)
        await db.execute(
            delete(AttendanceDaily).where(AttendanceDaily.work_date.in_(detected_dates))
        )

        date_spans = _build_contiguous_date_ranges(detected_dates)
        log_delete_conditions = [
            and_(
                AttendanceLog.event_time >= datetime.combine(s_d, time(0, 0)),
                AttendanceLog.event_time <= datetime.combine(e_d, time(23, 59, 59, 999999)),
            )
            for s_d, e_d in date_spans
        ]
        if spillover_tail_date is not None:
            log_delete_conditions.append(
                and_(
                    AttendanceLog.event_time >= datetime.combine(spillover_tail_date, time(0, 0)),
                    AttendanceLog.event_time < datetime.combine(spillover_tail_date, NIGHT_SHIFT_CUTOFF),
                )
            )
        if log_delete_conditions:
            await db.execute(delete(AttendanceLog).where(or_(*log_delete_conditions)))

        await db.flush()

        # 4. Nạp lại employee mapping cho toàn bộ khoảng ngày của file
        emp_result = await db.execute(
            select(Employee).where(
                and_(
                    or_(Employee.join_date.is_(None), Employee.join_date <= max_detected_date),
                    or_(Employee.leave_date.is_(None), Employee.leave_date >= min_detected_date),
                )
            )
        )
        emp_map = {str(e.employee_code).lstrip("'").strip(): e for e in emp_result.scalars().all()}

        # Nạp danh mục ca (chỉ đọc)
        shift_result = await db.execute(select(ShiftTemplate))
        shifts_list = shift_result.scalars().all()
        shifts_by_code = {s.code: s for s in shifts_list}
        shifts_by_id = {s.id: s for s in shifts_list}

        # 5. Lưu raw logs & nhóm scan theo nhân viên
        raw_scans = {}
        skipped_employees = set()
        total_rows = 0

        for emp_code, emp_name, _, scan_dt in parsed_rows:
            if emp_code not in emp_map:
                skipped_employees.add(emp_code)
                continue

            emp = emp_map[emp_code]
            total_rows += 1
            if emp_code not in raw_scans:
                raw_scans[emp_code] = set()
            raw_scans[emp_code].add(scan_dt)

            db.add(
                AttendanceLog(
                    employee_code=emp_code,
                    employee_name=emp_name,
                    department=emp.department,
                    event_time=scan_dt,
                    source_file=file.filename,
                    import_batch=batch_id,
                )
            )

        # 6. Đọc WorkSchedule hiện có (KHÔNG sửa đổi) để phân ca đêm / ca NU chính xác
        schedule_result = await db.execute(
            select(WorkSchedule).where(
                and_(
                    WorkSchedule.work_date >= min_detected_date - timedelta(days=7),
                    WorkSchedule.work_date <= max_detected_date + timedelta(days=1),
                )
            )
        )
        schedule_map = {}
        for ws_rec in schedule_result.scalars().all():
            schedule_map[(ws_rec.employee_id, ws_rec.work_date)] = ws_rec.shift_id

        nu_emp_ids = []
        for emp_code in raw_scans:
            emp = emp_map[emp_code]
            if is_nu_dynamic_shift_code(emp.default_shift_code):
                nu_emp_ids.append(emp.id)
            else:
                has_nu_sched = any(
                    is_nu_dynamic_shift_code(shifts_by_id[sid].code if sid in shifts_by_id else "")
                    for (eid, _), sid in schedule_map.items()
                    if eid == emp.id
                )
                if has_nu_sched:
                    nu_emp_ids.append(emp.id)

        nu_results_all = {}
        nu_code_map = {}
        if nu_emp_ids:
            nu_logs = []
            for emp_code, scans in raw_scans.items():
                emp = emp_map[emp_code]
                if emp.id not in nu_emp_ids:
                    continue

                for s_dt in scans:
                    nu_logs.append(type("Log", (), {"employee_id": emp.id, "event_time": s_dt}))

                emp_dates = {s_dt.date() for s_dt in scans}
                all_dates = set()
                for d in emp_dates:
                    all_dates.add(d)
                    all_dates.add(d - timedelta(days=1))
                    all_dates.add(d + timedelta(days=1))

                for d in all_dates:
                    sid = schedule_map.get((emp.id, d))
                    s_code = emp.default_shift_code
                    if sid and sid in shifts_by_id:
                        s_code = shifts_by_id[sid].code
                    if is_nu_dynamic_shift_code(s_code):
                        nu_code_map[(emp.id, d)] = s_code

            nu_results_all = build_nu_shift_day_results(nu_code_map, nu_emp_ids, nu_logs)

        # 7. Tổng hợp & lưu AttendanceDaily chỉ cho các ngày thuộc file
        processed = 0
        updated = 0

        for emp_code, scans in raw_scans.items():
            emp = emp_map[emp_code]
            daily_data = {}

            # Các ngày dùng ca NU động: lấy giờ vào/ra từ nu_results_all
            emp_nu_dates = set()
            if emp.id in nu_emp_ids:
                for (eid, w_date) in nu_code_map:
                    if eid == emp.id:
                        emp_nu_dates.add(w_date)
                for (eid, w_date), res in nu_results_all.items():
                    if eid == emp.id and w_date in detected_dates_set and (res.check_in or res.check_out):
                        daily_data[w_date] = (res.check_in, res.check_out)

            # Các ngày không phải ca NU động (kể cả khi NV ca NU được xếp ca thường theo WorkSchedule): dùng mốc 6h sáng
            daily_scans = defaultdict(list)
            for scan_dt in scans:
                work_date = scan_dt.date()
                if scan_dt.time() < NIGHT_SHIFT_CUTOFF:
                    prev_date = work_date - timedelta(days=1)
                    sid = schedule_map.get((emp.id, prev_date))
                    shift = shifts_by_id.get(sid) if sid else shifts_by_code.get(emp.default_shift_code)
                    if shift and shift.is_night_shift:
                        work_date = prev_date
                if work_date in detected_dates_set and work_date not in emp_nu_dates:
                    daily_scans[work_date].append(scan_dt)

            for w_date, d_scans in daily_scans.items():
                d_scans.sort()
                first_in = d_scans[0]
                last_out = d_scans[-1] if len(d_scans) > 1 else None
                if last_out is not None and (last_out - first_in).total_seconds() <= DUPLICATE_SCAN_WINDOW_SECONDS:
                    last_out = None
                daily_data[w_date] = (first_in, last_out)

            for work_date, (first_in, last_out) in daily_data.items():
                total_hours = 0.0
                if first_in and last_out and last_out > first_in:
                    total_hours = round((last_out - first_in).total_seconds() / 3600.0, 2)

                db.add(
                    AttendanceDaily(
                        employee_id=emp.id,
                        work_date=work_date,
                        first_check_in=first_in,
                        last_check_out=last_out,
                        total_hours=total_hours,
                        import_batch=batch_id,
                    )
                )
                if (emp.id, work_date) in existing_daily_pairs:
                    updated += 1
                else:
                    processed += 1

        month_list = [m["month_key"] for m in analysis["months"]]
        await log_audit(
            db,
            "attendance",
            batch_id,
            "IMPORT",
            current_user.username,
            notes=(
                f"Import {file.filename} ({analysis['date_from']} -> {analysis['date_to']}, "
                f"thang {', '.join(month_list)}). {processed} moi, {updated} ghi de. {len(raw_scans)} NV."
            ),
        )
        await db.commit()

        return {
            "message": f"Import thành công! {processed} bản ghi mới, {updated} bản ghi ghi đè.",
            "batch_id": batch_id,
            "total_raw_rows": total_rows,
            "employees_processed": len(raw_scans),
            "days_created": processed,
            "days_updated": updated,
            "date_from": analysis["date_from"],
            "date_to": analysis["date_to"],
            "total_days": analysis["total_days"],
            "months": analysis["months"],
            "skipped_employees": list(skipped_employees)[:10] if skipped_employees else [],
            "filename": file.filename,
        }
    except HTTPException:
        await db.rollback()
        raise
    except Exception as e:
        await db.rollback()
        import traceback
        print(traceback.format_exc())
        raise HTTPException(status_code=500, detail=f"Internal Server Error during import: {str(e)}")


BACKUP_EXCLUDED_TABLES = {
    "user_sessions",
    "password_reset_tokens",
    "otp_codes",
    "alembic_version",
}

BACKUP_TABLE_ORDER = [
    "departments",
    "shift_templates",
    "company_holidays",
    "tax_brackets",
    "employees",
    "app_users",
    "holiday_exceptions",
    "holiday_target_employees",
    "work_schedules",
    "attendance_logs",
    "attendance_daily",
    "attendance_details",
    "meal_approvals",
    "x_overtime_configs",
    "monthly_workday_configs",
    "monthly_salaries",
    "payroll_payment_statuses",
    "advance_loans",
    "advance_payments",
    "union_members",
    "union_transactions",
    "union_events",
    "union_event_members",
    "conversations",
    "conversation_members",
    "messages",
    "message_read_receipts",
    "audit_logs",
]

# Thứ tự xóa ngược theo khóa ngoại (không xóa app_users để giữ nguyên phiên đăng nhập hiện tại)
RESTORE_DELETE_ORDER = [
    "message_read_receipts",
    "messages",
    "conversation_members",
    "conversations",
    "audit_logs",
    "union_event_members",
    "union_events",
    "union_transactions",
    "union_members",
    "advance_payments",
    "advance_loans",
    "payroll_payment_statuses",
    "monthly_salaries",
    "monthly_workday_configs",
    "x_overtime_configs",
    "meal_approvals",
    "attendance_details",
    "attendance_daily",
    "attendance_logs",
    "work_schedules",
    "holiday_target_employees",
    "holiday_exceptions",
    "employees",
    "company_holidays",
    "shift_templates",
    "departments",
    "tax_brackets",
]


@router.get("/backup")
async def backup_database(
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN)),
):
    """Backup toàn bộ bảng dữ liệu trong database (tự động quét tất cả bảng trong schema public,
    trừ bảng phiên/OTP tạm thời)."""
    existing_tables_res = await db.execute(
        text("SELECT tablename FROM pg_tables WHERE schemaname = 'public' ORDER BY tablename")
    )
    all_public_tables = [r[0] for r in existing_tables_res.all() if r[0] not in BACKUP_EXCLUDED_TABLES]

    ordered_tables = [t for t in BACKUP_TABLE_ORDER if t in all_public_tables]
    extra_tables = [t for t in all_public_tables if t not in ordered_tables]
    tables_to_backup = ordered_tables + extra_tables

    def _serialize(val):
        if isinstance(val, (datetime, date)):
            return val.isoformat()
        if isinstance(val, time):
            return val.isoformat()
        if isinstance(val, Decimal):
            return float(val)
        if isinstance(val, (dict, list)):
            return val
        if not isinstance(val, (str, int, float, bool, type(None))):
            return str(val)
        return val

    tables_data = {}
    for table_name in tables_to_backup:
        try:
            result = await db.execute(text(f'SELECT * FROM "{table_name}"'))
            columns = list(result.keys())
            rows = result.fetchall()
            tables_data[table_name] = [
                {col: _serialize(row[i]) for i, col in enumerate(columns)}
                for row in rows
            ]
        except Exception as e:
            import traceback
            print(f"BACKUP ERROR ON TABLE {table_name}: {e}")
            traceback.print_exc()
            tables_data[table_name] = []

    now_str = datetime.utcnow().strftime('%Y%m%d_%H%M%S')
    filename = f"hieploi_backup_{now_str}.json"

    meta = {
        "version": "3.1",
        "created_at": datetime.utcnow().isoformat(),
        "created_by": current_user.username,
        "table_count": len(tables_to_backup),
        "integrity_sha256": compute_backup_checksum(tables_data),
        "tables": tables_data,
    }

    await log_audit(
        db, "database", filename, "BACKUP", current_user.username,
        notes=f"Sao lưu dữ liệu ({len(tables_to_backup)} bảng)"
    )
    await db.commit()

    json_bytes = json.dumps(meta, ensure_ascii=False).encode('utf-8')
    return Response(
        content=json_bytes,
        media_type="application/json",
        headers={"Content-Disposition": f"attachment; filename={filename}"},
    )


@router.post("/restore")
async def restore_database(
    file: UploadFile = File(...),
    mode: str = Form("replace"),
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN)),
):
    """Restore toàn bộ dữ liệu từ file backup JSON.
    - mode='replace' (mặc định): Xóa sạch dữ liệu cũ tất cả bảng dữ liệu và khôi phục 100% theo file backup (atomic).
      Riêng app_users được cập nhật/thêm mới để giữ nguyên phiên đăng nhập hiện tại.
    - mode='merge': Chỉ thêm bản ghi chưa tồn tại, bỏ qua bản ghi trùng.
    """
    from sqlalchemy.sql.sqltypes import (
        DateTime as SADateTime,
        Date as SADate,
        Time as SATime,
        Boolean as SABoolean,
        Integer as SAInteger,
        Numeric as SANumeric,
        Float as SAFloat,
        JSON as SAJSON,
    )
    from app.database import Base

    restore_mode = (mode or "replace").strip().lower()
    if restore_mode not in ("replace", "merge"):
        raise HTTPException(400, "Chế độ restore không hợp lệ (chỉ hỗ trợ 'replace' hoặc 'merge').")

    content = await file.read()
    validate_upload_bytes(content, file.filename, JSON_BACKUP_EXTENSIONS, MAX_BACKUP_UPLOAD_BYTES)
    try:
        backup = json.loads(content.decode("utf-8"))
    except Exception:
        raise HTTPException(400, "File không hợp lệ. Phải là file JSON backup.")

    if not isinstance(backup, dict) or "tables" not in backup or not isinstance(backup["tables"], dict):
        raise HTTPException(400, "File backup không có dữ liệu bảng hợp lệ (tables).")

    if not verify_backup_checksum(backup):
        raise HTTPException(
            400,
            "Chữ ký toàn vẹn SHA-256 của file backup không khớp! File có thể đã bị chỉnh sửa hoặc hỏng dữ liệu.",
        )

    tables_data = backup["tables"]
    restored = {}

    def _coerce_value(col_type, val):
        if val is None or col_type is None:
            return val
        if isinstance(col_type, SADateTime):
            if isinstance(val, datetime):
                return val if getattr(col_type, "timezone", False) else val.replace(tzinfo=None)
            if isinstance(val, str):
                s = val.strip()
                if not s:
                    return None
                dt = datetime.fromisoformat(s.replace("Z", "+00:00"))
                return dt if getattr(col_type, "timezone", False) else dt.replace(tzinfo=None)
        elif isinstance(col_type, SADate):
            if isinstance(val, datetime):
                return val.date()
            if isinstance(val, date):
                return val
            if isinstance(val, str):
                s = val.strip()
                return date.fromisoformat(s[:10]) if s else None
        elif isinstance(col_type, SATime):
            if isinstance(val, time):
                return val
            if isinstance(val, str):
                s = val.strip()
                return time.fromisoformat(s) if s else None
        elif isinstance(col_type, SABoolean):
            if isinstance(val, bool):
                return val
            if isinstance(val, (int, float)):
                return bool(val)
            if isinstance(val, str):
                return val.strip().lower() in ("true", "1", "yes", "t")
        elif isinstance(col_type, SAInteger):
            if isinstance(val, bool):
                return int(val)
            if not isinstance(val, int):
                return int(val)
        elif isinstance(col_type, SANumeric):
            if not isinstance(val, Decimal):
                return Decimal(str(val))
        elif isinstance(col_type, SAFloat):
            if not isinstance(val, float):
                return float(val)
        elif isinstance(col_type, SAJSON):
            if isinstance(val, (dict, list)):
                return json.dumps(val, ensure_ascii=False)
            if isinstance(val, str):
                try:
                    json.loads(val)
                    return val
                except Exception:
                    import ast
                    try:
                        parsed = ast.literal_eval(val)
                        return json.dumps(parsed, ensure_ascii=False, default=str)
                    except Exception:
                        return json.dumps(val, ensure_ascii=False)
            return json.dumps(val, ensure_ascii=False, default=str)
        return val

    CHUNK_SIZE = 500
    USER_FK_COLS = {
        "meal_approvals": ("approved_by", True),          # (col_name, nullable)
        "conversations": ("created_by", False),
        "conversation_members": ("user_id", False),
        "messages": ("sender_id", False),
        "message_read_receipts": ("user_id", False),
    }

    try:
        existing_tables_res = await db.execute(
            text("SELECT tablename FROM pg_tables WHERE schemaname = 'public'")
        )
        existing_tables = {r[0] for r in existing_tables_res.all()}

        # Tự động gộp các bảng chuẩn + mọi bảng bổ sung có trong file backup
        extra_backup_tables = [
            t for t in tables_data.keys()
            if t in existing_tables and t not in BACKUP_TABLE_ORDER and t not in BACKUP_EXCLUDED_TABLES
        ]
        table_order = [t for t in BACKUP_TABLE_ORDER if t in existing_tables] + extra_backup_tables
        delete_order = [t for t in extra_backup_tables if t != "app_users"] + [
            t for t in RESTORE_DELETE_ORDER if t in existing_tables
        ]

        # Bước 1 (Replace mode): Xóa toàn bộ dữ liệu cũ các bảng dữ liệu theo thứ tự ngược FK
        if restore_mode == "replace":
            for tbl_del in delete_order:
                await db.execute(text(f'DELETE FROM "{tbl_del}"'))

        user_id_map = {}
        valid_user_ids = None

        # Bước 2: Khôi phục từng bảng theo thứ tự FK
        for table_name in table_order:
            rows = tables_data.get(table_name)
            if not isinstance(rows, list) or len(rows) == 0:
                continue

            sample_res = await db.execute(text(f'SELECT * FROM "{table_name}" LIMIT 0'))
            valid_cols = set(sample_res.keys())
            sa_table = Base.metadata.tables.get(table_name)
            col_types = {c.name: c.type for c in sa_table.columns} if sa_table is not None else {}

            # Xử lý riêng app_users để không phá vỡ user_sessions của phiên đang đăng nhập
            if table_name == "app_users":
                existing_users_res = await db.execute(text("SELECT id, username FROM app_users"))
                existing_by_id = {}
                existing_by_username = {}
                for uid, uname in existing_users_res.all():
                    existing_by_id[uid] = uname
                    existing_by_username[uname] = uid

                count = 0
                for row in rows:
                    if not isinstance(row, dict) or "error" in row:
                        continue
                    old_uid = row.get("id")
                    row_data = {
                        k: _coerce_value(col_types.get(k), v)
                        for k, v in row.items()
                        if k in valid_cols and v is not None
                    }
                    if not row_data or not row_data.get("username"):
                        continue

                    uname = row_data["username"]
                    if uname in existing_by_username:
                        actual_uid = existing_by_username[uname]
                        if old_uid is not None:
                            user_id_map[old_uid] = actual_uid
                        if restore_mode == "replace":
                            update_data = {k: v for k, v in row_data.items() if k not in ("id", "username")}
                            if update_data:
                                set_clause = ", ".join([f'"{k}" = :{k}' for k in update_data.keys()])
                                update_data["_target_id"] = actual_uid
                                async with db.begin_nested():
                                    await db.execute(
                                        text(f"UPDATE app_users SET {set_clause} WHERE id = :_target_id"),
                                        update_data,
                                    )
                                count += 1
                        continue

                    if "id" in row_data and row_data["id"] in existing_by_id:
                        row_data.pop("id", None)

                    cols = list(row_data.keys())
                    quoted_cols = ", ".join(f'"{c}"' for c in cols)
                    stmt = f"INSERT INTO app_users ({quoted_cols}) VALUES ({', '.join(f':{c}' for c in cols)}) RETURNING id"
                    try:
                        async with db.begin_nested():
                            ins_res = await db.execute(text(stmt), row_data)
                            new_uid = ins_res.scalar_one()
                            if old_uid is not None:
                                user_id_map[old_uid] = new_uid
                            existing_by_id[new_uid] = uname
                            existing_by_username[uname] = new_uid
                        count += 1
                    except Exception:
                        pass

                if count > 0:
                    restored[table_name] = count
                valid_user_ids = set(existing_by_id.keys())
                continue

            if table_name in USER_FK_COLS and valid_user_ids is None:
                valid_user_ids = {
                    r[0] for r in (await db.execute(text("SELECT id FROM app_users"))).all()
                }

            # Trong merge mode, nạp trước các khóa hiện có (1 query thay vì N query)
            existing_ids = set()
            existing_unique = set()
            if restore_mode == "merge":
                if "id" in valid_cols:
                    existing_ids = {r[0] for r in (await db.execute(text(f'SELECT id FROM "{table_name}"'))).all()}
                if table_name == "departments":
                    existing_unique = {r[0] for r in (await db.execute(text("SELECT code FROM departments"))).all()}
                elif table_name == "shift_templates":
                    existing_unique = {r[0] for r in (await db.execute(text("SELECT code FROM shift_templates"))).all()}
                elif table_name == "employees":
                    existing_unique = {r[0] for r in (await db.execute(text("SELECT employee_code FROM employees"))).all()}
                elif table_name == "company_holidays":
                    existing_unique = {r[0] for r in (await db.execute(text("SELECT holiday_date FROM company_holidays"))).all()}

            # Chuẩn bị dữ liệu đã ép kiểu & gom nhóm theo tập cột non-null để bulk insert
            grouped_rows = defaultdict(list)
            for row in rows:
                if not isinstance(row, dict) or "error" in row:
                    continue

                row_data = {
                    k: _coerce_value(col_types.get(k), v)
                    for k, v in row.items()
                    if k in valid_cols and v is not None
                }
                if not row_data:
                    continue

                # Remap user_id nếu bảng tham chiếu app_users.id
                if table_name in USER_FK_COLS:
                    fk_col, is_nullable = USER_FK_COLS[table_name]
                    if fk_col in row_data:
                        mapped_uid = user_id_map.get(row_data[fk_col], row_data[fk_col])
                        if mapped_uid in valid_user_ids:
                            row_data[fk_col] = mapped_uid
                        elif is_nullable:
                            row_data.pop(fk_col, None)
                        else:
                            row_data[fk_col] = current_user.id

                if restore_mode == "merge":
                    if "id" in row_data and row_data["id"] in existing_ids:
                        continue
                    if table_name == "departments" and row_data.get("code") in existing_unique:
                        continue
                    if table_name == "shift_templates" and row_data.get("code") in existing_unique:
                        continue
                    if table_name == "employees" and row_data.get("employee_code") in existing_unique:
                        continue
                    if table_name == "company_holidays" and row_data.get("holiday_date") in existing_unique:
                        continue

                col_key = tuple(sorted(row_data.keys()))
                grouped_rows[col_key].append(row_data)

            count = 0
            for col_key, batch_rows in grouped_rows.items():
                col_names = ", ".join(f'"{c}"' for c in col_key)
                placeholders = ", ".join([f":{c}" for c in col_key])
                stmt = text(f'INSERT INTO "{table_name}" ({col_names}) VALUES ({placeholders})')

                for i in range(0, len(batch_rows), CHUNK_SIZE):
                    chunk = batch_rows[i : i + CHUNK_SIZE]
                    if restore_mode == "replace":
                        await db.execute(stmt, chunk)
                        count += len(chunk)
                    else:
                        try:
                            async with db.begin_nested():
                                await db.execute(stmt, chunk)
                            count += len(chunk)
                        except Exception:
                            for single_row in chunk:
                                try:
                                    async with db.begin_nested():
                                        await db.execute(stmt, single_row)
                                    count += 1
                                except Exception:
                                    pass

            if count > 0:
                restored[table_name] = count

        # Bước 3: Reset PostgreSQL serial sequences (dùng savepoint để không làm lỗi transaction)
        for table_name in table_order:
            try:
                async with db.begin_nested():
                    await db.execute(text(f"""
                        SELECT setval(
                            pg_get_serial_sequence('{table_name}', 'id'),
                            COALESCE((SELECT MAX(id) FROM "{table_name}"), 1),
                            (SELECT MAX(id) FROM "{table_name}") IS NOT NULL
                        );
                    """))
            except Exception:
                pass

        await log_audit(
            db, "database", file.filename or "backup.json", "RESTORE", current_user.username,
            after_data={"mode": restore_mode, "total_records": sum(restored.values())},
            notes=f"Khôi phục dữ liệu (mode={restore_mode}, {sum(restored.values())} bản ghi)"
        )
        await db.commit()

        return {
            "message": "Restore thành công!" if restore_mode == "replace" else "Restore (thêm dữ liệu mới) thành công!",
            "mode": restore_mode,
            "restored": restored,
            "backup_version": backup.get("version", "1.0"),
            "backup_date": backup.get("created_at"),
            "total_records": sum(restored.values()),
        }
    except HTTPException:
        await db.rollback()
        raise
    except Exception:
        await db.rollback()
        import traceback
        print("RESTORE ERROR:", traceback.format_exc())
        raise HTTPException(status_code=500, detail="Lỗi khi khôi phục dữ liệu từ file backup. Vui lòng kiểm tra file hoặc nhật ký máy chủ.")
@router.get("/export-meal-allowance")
async def export_meal_allowance(
    start_date: date = Query(...),
    end_date: date = Query(...),
    night_allowance: float = Query(100000),
    department: Optional[str] = None,
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN, UserRole.ACCOUNTANT)),
):
    """Xuat file Excel tien com + boi duong ca dem theo format mau"""
    import openpyxl
    from openpyxl.styles import Border, Side, Alignment, Font, PatternFill
    from calendar import monthrange

    # 1. Lay du lieu tu cham cong de dong bo voi man hinh
    from app.routers.attendance import get_attendance

    def iter_month_starts(start: date, end: date):
        year, month = start.year, start.month
        while (year, month) <= (end.year, end.month):
            yield date(year, month, 1)
            if month == 12:
                year += 1
                month = 1
            else:
                month += 1

    row_map = {}
    for month_start in iter_month_starts(start_date, end_date):
        month_end = date(month_start.year, month_start.month, monthrange(month_start.year, month_start.month)[1])
        seg_start = start_date if start_date > month_start else month_start
        seg_end = end_date if end_date < month_end else month_end
        month_key = month_start.strftime('%Y-%m')

        res = await get_attendance(
            month_key=month_key,
            employee_id=None,
            department=department,
            start_date=seg_start.isoformat(),
            end_date=seg_end.isoformat(),
            night_allowance_rate=night_allowance,
            db=db,
            current_user=current_user,
        )

        for row in res.rows:
            night_days = sum(1 for c in row.days if (c.night_allowance or 0) > 0)
            entry = row_map.get(row.employee_id)
            if not entry:
                entry = {
                    "employee_id": row.employee_id,
                    "employee_code": row.employee_code,
                    "full_name": row.full_name,
                    "department": row.department,
                    "meal_count": 0,
                    "total_meal_allowance": 0.0,
                    "total_night_allowance": 0.0,
                    "night_shifts": 0,
                }
                row_map[row.employee_id] = entry

            entry["meal_count"] += row.summary.get("total_meal_count", 0) or 0
            entry["total_meal_allowance"] += row.summary.get("total_meal_allowance", 0) or 0.0
            entry["total_night_allowance"] += row.summary.get("total_night_allowance", 0) or 0.0
            entry["night_shifts"] += night_days
    
    # 2. Tao Workbook
    wb = openpyxl.Workbook()
    ws = wb.active
    ws.title = "Tien Com - Boi Duong"

    # Style
    thin = Side(border_style="thin", color="000000")
    border = Border(top=thin, left=thin, right=thin, bottom=thin)
    header_font = Font(name="Times New Roman", bold=True, size=11)
    title_font = Font(name="Times New Roman", bold=True, size=14)
    normal_font = Font(name="Times New Roman", size=11)
    center = Alignment(horizontal="center", vertical="center", wrap_text=True)
    right = Alignment(horizontal="right", vertical="center")
    gray_fill = PatternFill(start_color="D9D9D9", end_color="D9D9D9", fill_type="solid")
    dash_number_format = "#,##0;-#,##0;-;@"

    # Row 1-3: Headers
    ws.merge_cells("A1:Q1")
    ws["A1"] = "CÔNG TY TNHH HIỆP LỢI"
    ws["A1"].font = Font(name="Times New Roman", bold=True, size=12)

    ws.merge_cells("A2:Q2")
    ws["A2"] = "MST: 3701609885"
    ws["A2"].font = Font(name="Times New Roman", size=11)

    ws.merge_cells("A3:Q3")
    date_str = f"TỪ NGÀY {start_date.strftime('%d/%m/%Y')} - {end_date.strftime('%d/%m/%Y')}"
    ws["A3"] = f"TIỀN CƠM VÀ TIỀN BỒI DƯỠNG TĂNG CA ĐÊM {date_str}"
    ws["A3"].font = title_font
    ws["A3"].alignment = center

    ws.merge_cells("A4:Q4")
    zh_date_str = f"由 {start_date.year}年 {start_date.month}月 {start_date.day} 日 至 {end_date.year}年 {end_date.month}月 {end_date.day}日"
    ws["A4"] = f"廠房員工伙食費與晚班補貼費{zh_date_str}"
    ws["A4"].font = Font(name="Times New Roman", bold=True, size=12)
    ws["A4"].alignment = center

    # Row 6: Vietnamese Header
    headers_vn = [
        "STT", "MSNV", "HỌ VÀ TÊN", "Số Bữa", "Tiền Cơm", "Cộng Tiền cơm",
        "Số Đêm", "Bồi Dưỡng Ca Đêm", "Cộng tiền bồi dưỡng Đêm", "Số Bữa",
        "Tiền BD Đi Phụ Xe Tải 30.000đ /Bửa- Đi nối sợi 70.000đ /ngày", "Cộng tiền bồi dưỡng", "TIỀN ĐIỆN", "TIỀN THỰC LÃNH",
        "SỐ TIỀN THIẾU", "SỐ TIỀN DƯ", "KÍ NHẬN"
    ]
    # Row 7: Chinese Header
    headers_zh = [
        "次序", "MSNV", "姓名", "餐數", "每餐,餐費", "小計", 
        "晚數", "大晚班補貼", "小計", "餐數", 
        "補貼跟車 / 穿扣", "小計", "NaN", "合計",
        "NaN", "NaN", "簽名"
    ]
    
    for col_idx, header in enumerate(headers_vn, 1):
        cell = ws.cell(row=6, column=col_idx)
        cell.value = header
        cell.font = header_font
        cell.alignment = center
        cell.border = border
        cell.fill = gray_fill
        
    for col_idx, header in enumerate(headers_zh, 1):
        cell = ws.cell(row=7, column=col_idx)
        if header != "NaN" and header != "MSNV":
            cell.value = header
        cell.font = header_font
        cell.alignment = center
        cell.border = border
        cell.fill = gray_fill

    # Row 8+: Data
    current_row = 8
    
    # Sắp xếp theo thứ tự bộ phận và thứ tự nhân viên tương tự trên giao diện web
    from app.models.department import Department
    dept_order_q = await db.execute(select(Department.name, Department.sort_order))
    dept_order_map = {row[0]: row[1] for row in dept_order_q.all() if row[0]}

    emp_order_q = await db.execute(select(Employee.employee_code, Employee.department, Employee.sort_order))
    emp_data_map = {}  # employee_code -> (dept_name, employee_sort_order)
    for e_code, e_dept, e_sort in emp_order_q.all():
        emp_data_map[str(e_code).lstrip("'")] = (e_dept, e_sort)

    def get_export_sort_key(item):
        code = str(item["employee_code"]).lstrip("'")
        d_name, e_order = emp_data_map.get(code, (None, 9999))
        d_order = dept_order_map.get(d_name, 9999) if d_name else 9999
        e_order_val = e_order if e_order is not None else 9999
        try:
            code_num = int(code)
        except ValueError:
            code_num = 999999
        return (d_order, d_name or "", e_order_val, code_num)

    sorted_rows = [
        r for r in sorted(row_map.values(), key=get_export_sort_key)
        if (r.get("meal_count") or 0) > 0 or (r.get("night_shifts") or 0) > 0
    ]

    for idx, item in enumerate(sorted_rows, 1):
        # STT, MSNV, Name
        ws.cell(current_row, 1, idx).font = normal_font
        ws.cell(current_row, 2, item["employee_code"]).font = normal_font
        ws.cell(current_row, 3, item["full_name"]).font = normal_font

        meal_count = int(item["meal_count"] or 0)
        total_meal_allowance = float(item["total_meal_allowance"] or 0.0)
        meal_rate = round(total_meal_allowance / meal_count, 2) if meal_count > 0 else 0.0
        night_shifts = int(item["night_shifts"] or 0)
        
        # Meal
        ws.cell(current_row, 4, meal_count).font = normal_font
        ws.cell(current_row, 5, meal_rate).font = normal_font
        # Formula: Cell F = D * E
        ws.cell(current_row, 6, f"=D{current_row}*E{current_row}").font = normal_font
        
        # Night
        ws.cell(current_row, 7, night_shifts).font = normal_font
        if night_shifts > 0:
            ws.cell(current_row, 8, night_allowance).font = normal_font
        else:
            ws.cell(current_row, 8, "-").font = normal_font
            
        # Formula: Cell I = G * H
        # Since H might be "-", we use a formula that treats non-numeric as 0
        ws.cell(current_row, 9, f"=G{current_row}*IF(ISNUMBER(H{current_row}),H{current_row},0)").font = normal_font
        
        # Phụ xe (Empty with formula)
        ws.cell(current_row, 10, None).font = normal_font
        ws.cell(current_row, 11, None).font = normal_font
        # Formula: Cell L = J * K
        ws.cell(current_row, 12, f"=J{current_row}*K{current_row}").font = normal_font
        
        # Tiền điện (Empty)
        ws.cell(current_row, 13, None).font = normal_font
        
        # Thực lãnh
        # Formula: Cell N = F + I + L - M + O - P
        ws.cell(current_row, 14, f"=F{current_row}+I{current_row}+L{current_row}-M{current_row}+O{current_row}-P{current_row}").font = Font(name="Times New Roman", bold=True)
        
        # Thiếu, Dư, Kí nhận
        ws.cell(current_row, 15, None).font = normal_font
        ws.cell(current_row, 16, None).font = normal_font
        ws.cell(current_row, 17, None).font = normal_font

        # Borders for all cells in row
        numeric_cols = {4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16}
        right_align_cols = {5, 6, 8, 9, 11, 12, 13, 14, 15, 16}
        for c in range(1, 18):
            cell = ws.cell(current_row, c)
            cell.border = border
            if c in numeric_cols:
                cell.number_format = dash_number_format
            if c in right_align_cols:
                cell.alignment = right
            else:
                cell.alignment = center

        current_row += 1

    # Column widths
    ws.column_dimensions["A"].width = 5
    ws.column_dimensions["B"].width = 10
    ws.column_dimensions["C"].width = 25
    for c in "DEFGHIJKLM":
        ws.column_dimensions[c].width = 12
    ws.column_dimensions["N"].width = 15
    ws.column_dimensions["Q"].width = 15

    # Export
    output = BytesIO()
    wb.save(output)
    output.seek(0)

    filename = f"TienAn_BoiDuong_{start_date}_{end_date}.xlsx"
    return StreamingResponse(
        output,
        media_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        headers={"Content-Disposition": f"attachment; filename={filename}"},
    )
