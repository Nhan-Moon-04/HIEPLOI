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
from app.services.nu_shift import is_nu_dynamic_shift_code, build_nu_shift_day_results

router = APIRouter(prefix="/import-export", tags=["Import/Export"])

NIGHT_SHIFT_CUTOFF = time(6, 0)  # Gio truoc 6h sang tinh la ca dem hom truoc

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
    parsed_rows = _parse_attendance_file(content, file.filename or "")
    analysis = await _analyze_parsed_attendance(db, parsed_rows, file.filename or "")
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
        parsed_rows = _parse_attendance_file(content, file.filename or "")
        analysis = await _analyze_parsed_attendance(db, parsed_rows, file.filename or "")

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
                daily_data[w_date] = (d_scans[0], d_scans[-1] if len(d_scans) > 1 else None)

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


@router.get("/backup")
async def backup_database(
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN)),
):
    """Backup toàn bộ 22 bảng dữ liệu hệ thống thành file JSON chuẩn 100%"""
    tables = [
        ("departments",             "SELECT * FROM departments"),
        ("shift_templates",         "SELECT * FROM shift_templates"),
        ("company_holidays",        "SELECT * FROM company_holidays"),
        ("employees",               "SELECT * FROM employees"),
        ("app_users",               "SELECT id, username, role, full_name, email, is_active, employee_id, password_hash FROM app_users"),
        ("holiday_exceptions",      "SELECT * FROM holiday_exceptions"),
        ("holiday_target_employees","SELECT * FROM holiday_target_employees"),
        ("work_schedules",          "SELECT * FROM work_schedules"),
        ("attendance_logs",         "SELECT * FROM attendance_logs"),
        ("attendance_daily",        "SELECT * FROM attendance_daily"),
        ("meal_approvals",          "SELECT * FROM meal_approvals"),
        ("x_overtime_configs",      "SELECT * FROM x_overtime_configs"),
        ("monthly_workday_configs", "SELECT * FROM monthly_workday_configs"),
        ("monthly_salaries",        "SELECT * FROM monthly_salaries"),
        ("payroll_payment_statuses","SELECT * FROM payroll_payment_statuses"),
        ("advance_loans",           "SELECT * FROM advance_loans"),
        ("advance_payments",        "SELECT * FROM advance_payments"),
        ("union_members",           "SELECT * FROM union_members"),
        ("union_transactions",      "SELECT * FROM union_transactions"),
        ("union_events",            "SELECT * FROM union_events"),
        ("union_event_members",     "SELECT * FROM union_event_members"),
        ("audit_logs",              "SELECT * FROM audit_logs"),
    ]

    def _serialize(val):
        if isinstance(val, (datetime, date)):
            return val.isoformat()
        if isinstance(val, time):
            return val.isoformat()
        if isinstance(val, Decimal):
            return float(val)
        if not isinstance(val, (str, int, float, bool, type(None))):
            return str(val)
        return val

    tables_data = {}
    for table_name, query in tables:
        try:
            result = await db.execute(text(query))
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
        "version": "2.0",
        "created_at": datetime.utcnow().isoformat(),
        "created_by": current_user.username,
        "tables": tables_data,
    }

    json_bytes = json.dumps(meta, ensure_ascii=False).encode('utf-8')
    return Response(
        content=json_bytes,
        media_type="application/json",
        headers={"Content-Disposition": f"attachment; filename={filename}"},
    )


@router.post("/restore")
async def restore_database(
    file: UploadFile = File(...),
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN)),
):
    """Restore toàn bộ dữ liệu từ file backup JSON. Tự động tương thích phiên bản & reset sequence."""
    content = await file.read()
    try:
        backup = json.loads(content.decode("utf-8"))
    except Exception:
        raise HTTPException(400, "File không hợp lệ. Phải là file JSON backup.")

    if "tables" not in backup or not isinstance(backup["tables"], dict):
        raise HTTPException(400, "File backup không có dữ liệu bảng hợp lệ (tables).")

    tables_data = backup["tables"]
    restored = {}

    TABLE_ORDER = [
        "departments",
        "shift_templates",
        "company_holidays",
        "employees",
        "app_users",
        "holiday_exceptions",
        "holiday_target_employees",
        "work_schedules",
        "attendance_logs",
        "attendance_daily",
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
        "audit_logs",
    ]

    for table_name in TABLE_ORDER:
        rows = tables_data.get(table_name)
        if not isinstance(rows, list) or len(rows) == 0:
            continue

        try:
            sample_res = await db.execute(text(f"SELECT * FROM {table_name} LIMIT 0"))
            valid_cols = set(sample_res.keys())
        except Exception:
            continue

        count = 0
        for row in rows:
            if not isinstance(row, dict) or "error" in row:
                continue

            already_exists = False
            if "id" in row and row["id"] is not None:
                r = await db.execute(text(f"SELECT 1 FROM {table_name} WHERE id = :id"), {"id": row["id"]})
                if r.scalar_one_or_none():
                    already_exists = True

            if not already_exists:
                if table_name == "departments" and row.get("code"):
                    r = await db.execute(text("SELECT 1 FROM departments WHERE code = :c"), {"c": row["code"]})
                    if r.scalar_one_or_none(): already_exists = True
                elif table_name == "shift_templates" and row.get("code"):
                    r = await db.execute(text("SELECT 1 FROM shift_templates WHERE code = :c"), {"c": row["code"]})
                    if r.scalar_one_or_none(): already_exists = True
                elif table_name == "employees" and row.get("employee_code"):
                    r = await db.execute(text("SELECT 1 FROM employees WHERE employee_code = :c"), {"c": row["employee_code"]})
                    if r.scalar_one_or_none(): already_exists = True
                elif table_name == "app_users" and row.get("username"):
                    r = await db.execute(text("SELECT 1 FROM app_users WHERE username = :u"), {"u": row["username"]})
                    if r.scalar_one_or_none(): already_exists = True
                elif table_name == "company_holidays" and row.get("holiday_date"):
                    r = await db.execute(text("SELECT 1 FROM company_holidays WHERE holiday_date = :d"), {"d": str(row["holiday_date"])[:10]})
                    if r.scalar_one_or_none(): already_exists = True

            if already_exists:
                continue

            row_data = {k: v for k, v in row.items() if k in valid_cols and v is not None}
            if not row_data:
                continue

            cols = list(row_data.keys())
            col_names = ", ".join(cols)
            placeholders = ", ".join([f":{c}" for c in cols])
            stmt = f"INSERT INTO {table_name} ({col_names}) VALUES ({placeholders})"

            try:
                await db.execute(text(stmt), row_data)
                count += 1
            except Exception:
                pass

        if count > 0:
            restored[table_name] = count
            await db.commit()

    for table_name in TABLE_ORDER:
        try:
            await db.execute(text(f"""
                SELECT setval(
                    pg_get_serial_sequence('{table_name}', 'id'),
                    COALESCE((SELECT MAX(id) FROM {table_name}), 1),
                    (SELECT MAX(id) FROM {table_name}) IS NOT NULL
                );
            """))
        except Exception:
            pass

    await db.commit()

    return {
        "message": "Restore thành công!",
        "restored": restored,
        "backup_version": backup.get("version", "1.0"),
        "backup_date": backup.get("created_at"),
        "total_records": sum(restored.values()),
    }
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
