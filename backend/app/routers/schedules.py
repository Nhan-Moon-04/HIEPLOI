from typing import List, Optional
from datetime import date, timedelta
import calendar
import re
from io import BytesIO
from fastapi import APIRouter, Depends, HTTPException, Query, UploadFile, File, Form
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, and_, or_, delete, cast, Integer, update
from app.database import get_db
from app.models.schedule import WorkSchedule
from app.models.employee import Employee
from app.models.shift import ShiftTemplate
from app.models.x_overtime import XOvertimeConfig
from app.models.user import AppUser, UserRole
from app.middleware.auth import get_current_user, require_roles
from pydantic import BaseModel
from decimal import Decimal
from app.utils.lock_helper import check_month_locked, check_date_locked
from app.models.salary import MonthlyWorkdayConfig

router = APIRouter(prefix="/schedules", tags=["Schedules"])

DOW_VN = ["T2", "T3", "T4", "T5", "T6", "T7", "CN"]


class ScheduleCell(BaseModel):
    employee_id: int
    employee_code: str
    full_name: str
    department: Optional[str] = None
    default_shift_code: Optional[str] = None
    days: dict


class ScheduleMonthResponse(BaseModel):
    month_key: str
    year: int
    month: int
    days_in_month: int
    weekdays: dict
    is_locked: bool = False
    rows: List[ScheduleCell]


class ScheduleUpdateRequest(BaseModel):
    employee_id: int
    day: int
    shift_code: Optional[str] = None


@router.get("")
async def get_schedule(
    month_key: str = Query(...),
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(get_current_user),
):
    try:
        year, month = map(int, month_key.split("-"))
    except ValueError:
        raise HTTPException(400, "month_key phai la YYYY-MM")

    dim = calendar.monthrange(year, month)[1]
    weekdays = {}
    for d in range(1, dim + 1):
        weekdays[str(d)] = DOW_VN[date(year, month, d).weekday()]

    first_day = date(year, month, 1)
    last_day = date(year, month, dim)

    emp_q = select(Employee).where(
        and_(
            or_(Employee.join_date.is_(None), Employee.join_date <= last_day),
            or_(Employee.leave_date.is_(None), Employee.leave_date >= first_day),
            or_(Employee.is_active == True, Employee.leave_date.is_not(None)),
        )
    )
    if current_user.role == UserRole.WORKER:
        emp_q = emp_q.where(Employee.id == current_user.employee_id)
    emp_q = emp_q.order_by(Employee.employee_code)
    emps = (await db.execute(emp_q)).scalars().all()

    sched_q = select(WorkSchedule).where(WorkSchedule.month_key == month_key)
    if current_user.role == UserRole.WORKER:
        sched_q = sched_q.where(WorkSchedule.employee_id == current_user.employee_id)
    scheds = (await db.execute(sched_q)).scalars().all()

    shift_q = select(ShiftTemplate)
    shifts = {s.id: s.code for s in (await db.execute(shift_q)).scalars().all()}

    omap = {}
    for ws in scheds:
        omap[(ws.employee_id, ws.work_date.day)] = shifts.get(ws.shift_id, "?")

    rows = []
    for emp in emps:
        days = {}
        for d in range(1, dim + 1):
            key = (emp.id, d)
            days[str(d)] = omap.get(key, None)
        rows.append(ScheduleCell(
            employee_id=emp.id,
            employee_code=emp.employee_code,
            full_name=emp.full_name,
            department=emp.department,
            default_shift_code=emp.default_shift_code,
            days=days,
        ))

    config_res = await db.execute(select(MonthlyWorkdayConfig).where(MonthlyWorkdayConfig.month_key == month_key))
    config = config_res.scalar_one_or_none()
    is_locked = bool(config.is_locked) if config else False

    return ScheduleMonthResponse(
        month_key=month_key, year=year, month=month,
        days_in_month=dim, weekdays=weekdays, is_locked=is_locked, rows=rows,
    )


@router.put("/cell")
async def update_schedule_cell(
    request: ScheduleUpdateRequest,
    month_key: str = Query(...),
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN, UserRole.ACCOUNTANT)),
):
    await check_month_locked(db, month_key)
    try:
        year, month = map(int, month_key.split("-"))
    except ValueError:
        raise HTTPException(400, "Invalid month_key")

    work_date = date(year, month, request.day)

    if request.shift_code is None:
        await db.execute(delete(WorkSchedule).where(and_(
            WorkSchedule.employee_id == request.employee_id,
            WorkSchedule.work_date == work_date,
        )))
        await db.commit()
        return {"message": "Reverted to default"}

    shift_r = await db.execute(select(ShiftTemplate).where(ShiftTemplate.code == request.shift_code))
    shift = shift_r.scalar_one_or_none()
    if not shift:
        raise HTTPException(400, f"Shift '{request.shift_code}' not found")

    existing = await db.execute(select(WorkSchedule).where(and_(
        WorkSchedule.employee_id == request.employee_id,
        WorkSchedule.work_date == work_date,
    )))
    ws = existing.scalar_one_or_none()
    if ws:
        ws.shift_id = shift.id
    else:
        ws = WorkSchedule(
            employee_id=request.employee_id,
            work_date=work_date,
            month_key=month_key,
            shift_id=shift.id,
        )
        db.add(ws)
    await db.commit()
    return {"message": "Updated"}


@router.post("/import")
async def import_schedule(
    file: UploadFile = File(...),
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN, UserRole.ACCOUNTANT)),
):
    import openpyxl

    content = await file.read()
    from app.utils.security_guards import validate_upload_bytes, EXCEL_ONLY_EXTENSIONS, MAX_EXCEL_UPLOAD_BYTES
    validate_upload_bytes(content, file.filename, EXCEL_ONLY_EXTENSIONS, MAX_EXCEL_UPLOAD_BYTES)
    wb = openpyxl.load_workbook(BytesIO(content), data_only=True)

    target_sheet = None
    for name in wb.sheetnames:
        if "lich" in name.lower() or "schedule" in name.lower():
            target_sheet = name
            break
    if not target_sheet:
        target_sheet = wb.sheetnames[0]

    ws = wb[target_sheet]

    title = str(ws.cell(1, 1).value or "")
    month_key = None
    m = re.search(r"(\d{1,2})\s*/\s*(\d{4})", title)
    if m:
        month_key = f"{int(m.group(2))}-{int(m.group(1)):02d}"
    if not month_key:
        raise HTTPException(400, "Khong tim thay thang/nam trong tieu de. Format: 'LICH LAM VIEC THANG MM/YYYY'")

    await check_month_locked(db, month_key)

    year, month = map(int, month_key.split("-"))
    dim = calendar.monthrange(year, month)[1]

    day_cols = {}
    for c in range(4, ws.max_column + 1):
        dv = ws.cell(2, c).value
        if dv is not None:
            try:
                d = int(dv)
                if 1 <= d <= dim:
                    day_cols[c] = d
            except (ValueError, TypeError):
                pass

    shift_r = await db.execute(select(ShiftTemplate))
    shift_map = {}
    for s in shift_r.scalars().all():
        shift_map[s.code.upper()] = s.id
        shift_map[s.code.lower()] = s.id

    emp_r = await db.execute(select(Employee))
    emp_map = {e.employee_code: e.id for e in emp_r.scalars().all()}

    created = 0
    updated = 0
    skipped = 0
    unknown_shifts = set()

    for r in range(4, ws.max_row + 1):
        emp_code = ws.cell(r, 2).value
        if emp_code is None:
            continue
        emp_code = str(int(emp_code) if isinstance(emp_code, float) else emp_code).strip()
        if emp_code not in emp_map:
            continue

        emp_id = emp_map[emp_code]

        for col, day in day_cols.items():
            cell_val = ws.cell(r, col).value
            if cell_val is None or str(cell_val).strip() == "":
                continue

            sc = str(cell_val).strip().upper()
            if sc in ("O", "OFF"):
                sc = "OFF"

            if sc not in shift_map:
                unknown_shifts.add(sc)
                skipped += 1
                continue

            shift_id = shift_map[sc]
            wd = date(year, month, day)

            ex = await db.execute(select(WorkSchedule).where(and_(
                WorkSchedule.employee_id == emp_id,
                WorkSchedule.work_date == wd,
            )))
            rec = ex.scalar_one_or_none()
            if rec:
                rec.shift_id = shift_id
                updated += 1
            else:
                db.add(WorkSchedule(
                    employee_id=emp_id, work_date=wd,
                    month_key=month_key, shift_id=shift_id,
                ))
                created += 1

    await db.commit()

    return {
        "message": f"Import xong! Tao {created}, cap nhat {updated}, bo qua {skipped}",
        "month_key": month_key,
        "sheet": target_sheet,
        "created": created,
        "updated": updated,
        "skipped": skipped,
        "unknown_shifts": list(unknown_shifts),
    }


# ─── X Overtime Config ────────────────────────────────────────────────────────

class XOvertimeConfigRequest(BaseModel):
    employee_id: int
    work_date: date
    ot_end_time: Optional[str] = None
    ot_hours: Optional[Decimal] = None
    meal_count: Optional[int] = None


@router.get("/x-overtime")
async def get_x_overtime_config(
    month_key: str,
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(get_current_user),
):
    year, month = map(int, month_key.split("-"))
    start_date = date(year, month, 1)
    end_date = date(year, month, calendar.monthrange(year, month)[1])
    
    result = await db.execute(
        select(XOvertimeConfig).where(
            XOvertimeConfig.work_date >= start_date,
            XOvertimeConfig.work_date <= end_date,
        )
    )
    cfgs = result.scalars().all()
    return [
        {
            "employee_id": c.employee_id,
            "work_date": c.work_date,
            "ot_end_time": c.ot_end_time.strftime("%H:%M") if c.ot_end_time else None,
            "ot_hours": c.ot_hours,
            "meal_count": c.meal_count,
        } for c in cfgs
    ]


@router.put("/x-overtime")
async def upsert_x_overtime_config(
    request: XOvertimeConfigRequest,
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN, UserRole.ACCOUNTANT)),
):
    await check_date_locked(db, request.work_date)
    from datetime import time as dt_time

    result = await db.execute(
        select(XOvertimeConfig).where(
            XOvertimeConfig.employee_id == request.employee_id,
            XOvertimeConfig.work_date == request.work_date,
        )
    )
    cfg = result.scalar_one_or_none()

    parsed_end_time = None
    if request.ot_end_time:
        parts = request.ot_end_time.split(":")
        parsed_end_time = dt_time(int(parts[0]), int(parts[1]))

    if cfg:
        cfg.ot_end_time = parsed_end_time
        cfg.ot_hours = request.ot_hours
        cfg.meal_count = request.meal_count or 0
    else:
        cfg = XOvertimeConfig(
            employee_id=request.employee_id,
            work_date=request.work_date,
            ot_end_time=parsed_end_time,
            ot_hours=request.ot_hours,
            meal_count=request.meal_count or 0,
        )
        db.add(cfg)

    await db.commit()
    return {"message": "Da luu config tang ca X", "employee_id": request.employee_id, "work_date": request.work_date}


@router.delete("/x-overtime")
async def delete_x_overtime_config(
    employee_id: int = Query(...),
    work_date: date = Query(...),
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN, UserRole.ACCOUNTANT)),
):
    await check_date_locked(db, work_date)
    """Xóa config tăng ca X của nhân viên theo ngày"""
    result = await db.execute(
        select(XOvertimeConfig).where(
            XOvertimeConfig.employee_id == employee_id,
            XOvertimeConfig.work_date == work_date,
        )
    )
    cfg = result.scalar_one_or_none()
    if cfg:
        await db.delete(cfg)
        await db.commit()
    return {"message": "Da xoa"}


@router.get("/x-overtime/range-preview")
async def preview_x_overtime_range(
    start_date: date = Query(...),
    end_date: date = Query(...),
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN, UserRole.ACCOUNTANT)),
):
    """Xem trước số lượng config tăng ca X trong khoảng ngày"""
    result = await db.execute(
        select(XOvertimeConfig).where(
            XOvertimeConfig.work_date >= start_date,
            XOvertimeConfig.work_date <= end_date,
        )
    )
    cfgs = result.scalars().all()
    return {
        "count": len(cfgs),
        "start_date": start_date,
        "end_date": end_date,
        "items": [
            {
                "employee_id": c.employee_id,
                "work_date": str(c.work_date),
                "ot_hours": float(c.ot_hours) if c.ot_hours else 0,
                "meal_count": c.meal_count,
            } for c in cfgs
        ]
    }


@router.delete("/x-overtime/range")
async def delete_x_overtime_range(
    start_date: date = Query(...),
    end_date: date = Query(...),
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN, UserRole.ACCOUNTANT)),
):
    curr = start_date.replace(day=1)
    while curr <= end_date:
        await check_month_locked(db, curr.strftime("%Y-%m"))
        if curr.month == 12:
            curr = curr.replace(year=curr.year + 1, month=1)
        else:
            curr = curr.replace(month=curr.month + 1)
    """Xóa tất cả config tăng ca X trong khoảng ngày"""
    from sqlalchemy import delete as sa_delete
    result = await db.execute(
        sa_delete(XOvertimeConfig).where(
            XOvertimeConfig.work_date >= start_date,
            XOvertimeConfig.work_date <= end_date,
        )
    )
    await db.commit()
    return {
        "message": f"Da xoa {result.rowcount} config tang ca X",
        "deleted_count": result.rowcount,
        "start_date": str(start_date),
        "end_date": str(end_date),
    }


class XOvertimeBatchItem(BaseModel):
    employee_id: int
    work_date: date
    ot_hours: Optional[Decimal] = None
    meal_count: Optional[int] = None
    ot_end_time: Optional[str] = None


@router.put("/x-overtime/batch")
async def batch_upsert_x_overtime_config(
    request: List[XOvertimeBatchItem],
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN, UserRole.ACCOUNTANT)),
):
    from datetime import time as dt_time

    for item in request:
        await check_date_locked(db, item.work_date)
        
        result = await db.execute(
            select(XOvertimeConfig).where(
                and_(
                    XOvertimeConfig.employee_id == item.employee_id,
                    XOvertimeConfig.work_date == item.work_date,
                )
            )
        )
        cfg = result.scalar_one_or_none()
        
        parsed_end_time = None
        if item.ot_end_time:
            parts = item.ot_end_time.split(":")
            parsed_end_time = dt_time(int(parts[0]), int(parts[1]))
        
        if item.ot_hours is None or item.ot_hours <= 0:
            if cfg:
                await db.delete(cfg)
        else:
            if cfg:
                cfg.ot_end_time = parsed_end_time
                cfg.ot_hours = item.ot_hours
                cfg.meal_count = item.meal_count or 0
            else:
                cfg = XOvertimeConfig(
                    employee_id=item.employee_id,
                    work_date=item.work_date,
                    ot_end_time=parsed_end_time,
                    ot_hours=item.ot_hours,
                    meal_count=item.meal_count or 0,
                )
                db.add(cfg)
    
    await db.commit()
    return {"message": "Đã lưu phê duyệt tăng ca hàng loạt"}


@router.post("/x-overtime/import-actual")
async def import_actual_overtime(
    month_key: str = Form(...),
    file: UploadFile = File(...),
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN, UserRole.ACCOUNTANT)),
):
    await check_month_locked(db, month_key)
    
    content = await file.read()
    from app.utils.security_guards import validate_upload_bytes, EXCEL_ONLY_EXTENSIONS, MAX_EXCEL_UPLOAD_BYTES
    validate_upload_bytes(content, file.filename, EXCEL_ONLY_EXTENSIONS, MAX_EXCEL_UPLOAD_BYTES)
    try:
        import openpyxl
        wb = openpyxl.load_workbook(BytesIO(content), data_only=True)
    except Exception:
        raise HTTPException(400, "File không hợp lệ. Vui lòng upload file Excel (.xlsx)")
    
    ws = wb.active
    headers = [str(ws.cell(1, col).value or "").strip() for col in range(1, ws.max_column + 1)]
    
    try:
        col_emp_code = headers.index("Mã NV") + 1
        col_date = headers.index("Ngày") + 1
        col_ot_actual = headers.index("OT (giờ)") + 1
    except ValueError:
        raise HTTPException(400, "File Excel thiếu các cột bắt buộc: 'Mã NV', 'Ngày', 'OT (giờ)'")
        
    col_approve = None
    for col_idx, h in enumerate(headers, 1):
        if "chap nhan" in h.lower().replace("ấ", "a").replace("ậ", "a"):
            col_approve = col_idx
            break
    
    if not col_approve:
        raise HTTPException(400, "File Excel thiếu cột 'Chấp Nhận'")
        
    emp_r = await db.execute(select(Employee))
    emp_map = {str(e.employee_code).lstrip("'"): e.id for e in emp_r.scalars().all()}
    
    created = 0
    updated = 0
    deleted = 0
    
    from datetime import datetime as dt_datetime
    
    for r in range(2, ws.max_row + 1):
        emp_code = ws.cell(r, col_emp_code).value
        if emp_code is None:
            continue
        emp_code = str(int(emp_code) if isinstance(emp_code, float) else emp_code).strip().lstrip("'")
        if emp_code not in emp_map:
            continue
        emp_id = emp_map[emp_code]
        
        date_val = ws.cell(r, col_date).value
        if not date_val:
            continue
            
        if isinstance(date_val, (date, dt_datetime)):
            work_date = date_val.date() if isinstance(date_val, dt_datetime) else date_val
        else:
            try:
                parts = str(date_val).strip().split("/")
                work_date = date(int(parts[2]), int(parts[1]), int(parts[0]))
            except Exception:
                continue
        
        if work_date.strftime("%Y-%m") != month_key:
            continue
            
        approve_val = ws.cell(r, col_approve).value
        ot_actual_val = ws.cell(r, col_ot_actual).value
        
        ot_hours = None
        if approve_val is not None:
            approve_str = str(approve_val).strip().lower()
            if approve_str == "x":
                try:
                    ot_hours = Decimal(str(ot_actual_val or 0))
                except Exception:
                    ot_hours = Decimal(0)
            else:
                try:
                    ot_hours = Decimal(approve_str)
                except Exception:
                    pass
        
        ex_q = await db.execute(
            select(XOvertimeConfig).where(
                and_(XOvertimeConfig.employee_id == emp_id, XOvertimeConfig.work_date == work_date)
            )
        )
        cfg = ex_q.scalar_one_or_none()
        
        if ot_hours is not None and ot_hours > 0:
            if cfg:
                cfg.ot_hours = ot_hours
                updated += 1
            else:
                cfg = XOvertimeConfig(
                    employee_id=emp_id,
                    work_date=work_date,
                    ot_hours=ot_hours,
                    meal_count=0
                )
                db.add(cfg)
                created += 1
        else:
            if cfg:
                await db.delete(cfg)
                deleted += 1
                
    await db.commit()
    return {
        "message": f"Import thành công! Đã duyệt mới {created}, cập nhật {updated}, xóa {deleted} dòng tăng ca.",
        "created": created,
        "updated": updated,
        "deleted": deleted
    }


# --- BATCH OVERRIDES ---

class BatchOverrideCreateRequest(BaseModel):
    month_key: str
    start_date: date
    end_date: date
    employee_ids: List[int]
    shift_code: str
    batch_name: Optional[str] = None


class BatchOverrideUpdateRequest(BaseModel):
    ids: List[int]
    shift_code: str
    month_key: str


class BatchOverrideDeleteRequest(BaseModel):
    ids: List[int]
    month_key: str


@router.post("/batch-override")
async def create_batch_overrides(
    request: BatchOverrideCreateRequest,
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN, UserRole.ACCOUNTANT)),
):
    await check_month_locked(db, request.month_key)
    from datetime import datetime as dt_datetime
    
    # 1. Look up shift by code
    shift_r = await db.execute(select(ShiftTemplate).where(ShiftTemplate.code == request.shift_code))
    shift = shift_r.scalar_one_or_none()
    if not shift:
        raise HTTPException(400, f"Shift '{request.shift_code}' not found")
        
    # 2. Iterate dates and employees
    curr_date = request.start_date
    dates = []
    while curr_date <= request.end_date:
        dates.append(curr_date)
        curr_date += timedelta(days=1)
        
    now_str = dt_datetime.now().strftime("%d/%m %H:%M")
    if request.batch_name and request.batch_name.strip():
        batch_code = f"{request.batch_name.strip()} ({now_str})"
    else:
        s_date_str = request.start_date.strftime("%d/%m")
        e_date_str = request.end_date.strftime("%d/%m")
        date_range_str = s_date_str if s_date_str == e_date_str else f"{s_date_str}-{e_date_str}"
        batch_code = f"Đợt {now_str} — Ca {request.shift_code} ({len(request.employee_ids)} NV, {date_range_str})"

    for emp_id in request.employee_ids:
        for d in dates:
            # Check existing override
            existing = await db.execute(
                select(WorkSchedule).where(
                    and_(WorkSchedule.employee_id == emp_id, WorkSchedule.work_date == d)
                )
            )
            ws = existing.scalar_one_or_none()
            if ws:
                ws.shift_id = shift.id
                ws.batch_code = batch_code
            else:
                ws = WorkSchedule(
                    employee_id=emp_id,
                    work_date=d,
                    month_key=request.month_key,
                    shift_id=shift.id,
                    batch_code=batch_code,
                )
                db.add(ws)
                
    await db.commit()
    return {
        "message": f"Áp dụng thành công ca {request.shift_code} cho {len(request.employee_ids)} nhân viên ({len(dates)} ngày).",
        "batch_code": batch_code,
    }


@router.get("/batch-override")
async def get_batch_overrides(
    month_key: str = Query(...),
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN, UserRole.ACCOUNTANT)),
):
    # Returns all work schedules overrides in the month, with employee info and shift code
    q = (
        select(WorkSchedule, Employee, ShiftTemplate)
        .join(Employee, WorkSchedule.employee_id == Employee.id)
        .join(ShiftTemplate, WorkSchedule.shift_id == ShiftTemplate.id)
        .where(WorkSchedule.month_key == month_key)
        .order_by(WorkSchedule.work_date, Employee.employee_code)
    )
    res = await db.execute(q)
    rows = res.all()
    
    items = []
    for ws, emp, s in rows:
        items.append({
            "id": ws.id,
            "employee_id": ws.employee_id,
            "employee_code": emp.employee_code,
            "full_name": emp.full_name,
            "department": emp.department,
            "work_date": ws.work_date.strftime("%Y-%m-%d"),
            "shift_code": s.code,
            "batch_code": ws.batch_code,
        })
    return items


@router.get("/batch-override/groups")
async def get_batch_override_groups(
    month_key: str = Query(...),
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN, UserRole.ACCOUNTANT)),
):
    """Lấy danh sách lịch sử tùy chỉnh gộp theo từng đợt thêm (batch)"""
    q = (
        select(WorkSchedule, Employee, ShiftTemplate)
        .join(Employee, WorkSchedule.employee_id == Employee.id)
        .join(ShiftTemplate, WorkSchedule.shift_id == ShiftTemplate.id)
        .where(WorkSchedule.month_key == month_key)
        .order_by(WorkSchedule.created_at.desc(), WorkSchedule.id.desc())
    )
    res = await db.execute(q)
    rows = res.all()

    from collections import defaultdict
    groups_map = defaultdict(list)

    for ws, emp, s in rows:
        if ws.batch_code:
            key = ws.batch_code
        else:
            time_key = ws.created_at.strftime("%Y-%m-%d %H:%M") if ws.created_at else "Khác"
            key = f"Đợt cũ {time_key} — Ca {s.code}"
        groups_map[key].append((ws, emp, s))

    result_groups = []
    for key, item_list in groups_map.items():
        first_ws, first_emp, first_shift = item_list[0]
        shift_code = first_shift.code
        
        dates = {ws.work_date for ws, emp, s in item_list}
        emps_map = {emp.id: emp for ws, emp, s in item_list}
        min_date = min(dates)
        max_date = max(dates)
        created_at_val = max((ws.created_at for ws, emp, s in item_list if ws.created_at), default=None)

        emp_list = [
            {
                "employee_id": e.id,
                "employee_code": e.employee_code,
                "full_name": e.full_name,
                "department": e.department,
            }
            for e in sorted(emps_map.values(), key=lambda x: x.employee_code)
        ]

        result_groups.append({
            "key": key,
            "batch_code": key,
            "batch_name": key,
            "shift_code": shift_code,
            "created_at": created_at_val.strftime("%d/%m/%Y %H:%M") if created_at_val else "",
            "start_date": min_date.strftime("%Y-%m-%d"),
            "end_date": max_date.strftime("%Y-%m-%d"),
            "start_date_fmt": min_date.strftime("%d/%m/%Y"),
            "end_date_fmt": max_date.strftime("%d/%m/%Y"),
            "days_count": len(dates),
            "employee_count": len(emps_map),
            "record_count": len(item_list),
            "ids": [ws.id for ws, emp, s in item_list],
            "employee_ids": list(emps_map.keys()),
            "employees": emp_list,
        })

    result_groups.sort(key=lambda g: g["batch_code"], reverse=True)
    return result_groups


@router.put("/batch-override")
async def update_batch_overrides(
    request: BatchOverrideUpdateRequest,
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN, UserRole.ACCOUNTANT)),
):
    await check_month_locked(db, request.month_key)
    
    # Look up shift
    shift_r = await db.execute(select(ShiftTemplate).where(ShiftTemplate.code == request.shift_code))
    shift = shift_r.scalar_one_or_none()
    if not shift:
        raise HTTPException(400, f"Shift '{request.shift_code}' not found")
        
    if request.ids:
        await db.execute(
            update(WorkSchedule)
            .where(WorkSchedule.id.in_(request.ids))
            .values(shift_id=shift.id)
        )
        await db.commit()
    return {"message": f"Đã cập nhật ca thành {request.shift_code} cho {len(request.ids)} bản ghi."}


@router.delete("/batch-override")
async def delete_batch_overrides(
    request: BatchOverrideDeleteRequest,
    db: AsyncSession = Depends(get_db),
    current_user: AppUser = Depends(require_roles(UserRole.ADMIN, UserRole.ACCOUNTANT)),
):
    await check_month_locked(db, request.month_key)
    
    if request.ids:
        await db.execute(
            delete(WorkSchedule)
            .where(WorkSchedule.id.in_(request.ids))
        )
        await db.commit()
    return {"message": f"Đã xóa {len(request.ids)} ca tùy chỉnh."}


