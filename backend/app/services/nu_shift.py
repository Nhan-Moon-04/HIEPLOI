import math
from collections import Counter, defaultdict
from dataclasses import dataclass
from datetime import datetime, date, timedelta, time
from typing import Optional


NU_SHIFT_CODE = "NU"
XNU_SHIFT_CODE = "XNU"
TD_SHIFT_CODE = "TD"
TXTD_SHIFT_CODE = "TXTD"

NU_MORNING_MODE = "morning"
NU_NIGHT_MODE = "night"

XNU_MODE_1 = "xnu_shift1"
XNU_MODE_2 = "xnu_shift2"
XNU_MODE_3 = "xnu_shift3"
XNU_MODE_1_2 = "xnu_shift1_2"
XNU_MODE_2_3 = "xnu_shift2_3"
XNU_MODE_3_1 = "xnu_shift3_1"
TD_MODE_X = "td_x"

TD_DYNAMIC_SHIFT_CODES = {TD_SHIFT_CODE, TXTD_SHIFT_CODE}
NU_DYNAMIC_SHIFT_CODES = {"NU", "NUT1", "NUT2", "NU1", "NU2", "NU3", "NUN", "XNU", TD_SHIFT_CODE, TXTD_SHIFT_CODE}

NU_STANDARD_HOURS = 8.0
NU_MAX_OT_HOURS = 4.0  # Ca NU tối đa 12h = 8h standard + 4h OT
NU_MORNING_DEFAULT_OT_HOURS = 3.0
NU_NIGHT_DEFAULT_OT_HOURS = 4.0

NU_MORNING_MEAL_ALLOWANCE = 35000.0
NU_MORNING_MEAL_ALLOWANCE_OT_BONUS = 35000.0
NU_NIGHT_MEAL_ALLOWANCE = 35000.0
NU_NIGHT_PCCD = 100000.0  # Phụ cấp ca đêm

NU_OT_HALF_HOUR_FROM_MINUTES = 20.0
NU_OT_FULL_HOUR_FROM_MINUTES = 40.0


NU_EXTRA_OT_BY_CODE = {
    "NUT1": 1.0,
    "NUT2": 2.0,
}

NU_STANDARD_HOURS_DEDUCTION_BY_CODE = {
    "NU1": 1.0,
    "NU2": 2.0,
    "NU3": 3.0,
    "NUN": 4.0,
}

NU_WARNING_NOTE_PREFIX = "Canh bao NU:"


@dataclass
class NuShiftDayResult:
    mode: str
    week_mode: str
    shift_code: str
    has_midday_check: bool
    warning_note: Optional[str]
    check_in: Optional[datetime]
    check_out: Optional[datetime]
    standard_hours: float
    total_ot_hours: float
    meal_allowance: float
    meal_count: int
    night_allowance: float
    shift_name: str
    is_irregular: bool = False  # True = giờ làm bất thường, cần duyệt
    is_double_shift: bool = False  # True = làm 2 ca liên tục (XNU)
    double_shift_desc: Optional[str] = None  # Chi tiết 2 ca liên tục
    resolved_shift_code: Optional[str] = None  # Ca thực tế nhận diện cho TD/TXTD: X, TX2, XNU, NU


def is_nu_dynamic_shift_code(code):
    return str(code or "").strip().upper() in NU_DYNAMIC_SHIFT_CODES


def is_td_dynamic_shift_code(code):
    return str(code or "").strip().upper() in TD_DYNAMIC_SHIFT_CODES


def is_txtd_shift_code(code):
    return str(code or "").strip().upper() == TXTD_SHIFT_CODE


def _is_midday_check(event_time):
    # Support both datetime and time objects
    hour = event_time.hour if hasattr(event_time, 'hour') else event_time.hour
    return 10 <= hour <= 13


def _is_evening_check(event_time):
    hour = event_time.hour if hasattr(event_time, 'hour') else event_time.hour
    return hour >= 17


def _is_morning_check(event_time):
    hour = event_time.hour if hasattr(event_time, 'hour') else event_time.hour
    return hour <= 8


def _round_ot_minutes_td(raw_minutes: float) -> float:
    """Quy tắc làm tròn OT chuẩn: <= 15p → 0h, sau đó làm tròn lên mỗi 0.5h."""
    if raw_minutes <= 15:
        return 0.0
    return math.ceil((raw_minutes - 15) / 30.0) * 0.5


def _detect_daily_mode(today_events, next_day_events, is_sunday=False, shift_code=None):
    code_upper = str(shift_code or "").strip().upper()
    is_td = code_upper in TD_DYNAMIC_SHIFT_CODES
    is_xnu = (code_upper == XNU_SHIFT_CODE)

    if is_td:
        if not today_events:
            return None, False

        first_t = today_events[0]
        last_t = today_events[-1]
        first_min = first_t.hour * 60 + first_t.minute
        last_min = last_t.hour * 60 + last_t.minute
        span_hours = (last_t - first_t).total_seconds() / 3600.0
        has_midday = any(10 <= item.hour <= 13 for item in today_events)
        has_lunch_x = any(10 * 60 + 45 <= (item.hour * 60 + item.minute) <= 12 * 60 + 30 for item in today_events)
        has_xnu_mid_change = any(13 * 60 + 15 <= (item.hour * 60 + item.minute) <= 15 * 60 + 15 for item in today_events)
        has_a_next = any(item.hour < 8 for item in next_day_events)

        # 1. Ca đêm: tất cả quẹt trong ngày đều >= 17:00
        if first_min >= 17 * 60:
            if first_min >= 20 * 60:
                return XNU_MODE_3, False
            # 17:00 - 19:59: nếu ra sáng hôm sau (< 8h) hoặc không có quẹt >= 20h cùng ngày → Ca NU tối (18:00-06:00)
            if has_a_next or not any(item.hour >= 20 for item in today_events):
                return NU_NIGHT_MODE, False
            return XNU_MODE_2, False

        # 2. Làm 2 ca liên tục XNU (Ca 1 & Ca 2: 06:00 - 22:00)
        if first_min < 10 * 60 and last_min >= 20 * 60 and span_hours >= 13.0:
            if first_min < 6 * 60 + 25 or has_xnu_mid_change or not has_lunch_x:
                return XNU_MODE_1_2, has_midday

        # 3. Bắt đầu từ trưa/chiều (>= 10:00)
        if first_min >= 10 * 60:
            if first_min >= 12 * 60 + 30 or last_min >= 19 * 60:
                return XNU_MODE_2, False
            return TD_MODE_X, has_midday

        # 4. Bắt đầu buổi sáng (< 10:00): phân biệt Ca X (07:00-16:00), Ca NU sáng (06:00-18:00), Ca XNU Ca 1 (06:00-14:00)
        # Vào từ 06:25 trở đi (quanh 7h) → Ca X (hoặc TX2 trong TXTD), dù ra 16h hay 18h+ (sau 16h tính OT)
        if first_min >= 6 * 60 + 25:
            return TD_MODE_X, has_midday

        # Vào sớm trước 06:25 (quanh 6h):
        # - Ra >= 17:30 → Ca NU sáng (06:00-18:00)
        if last_min >= 17 * 60 + 30:
            return NU_MORNING_MODE, has_midday
        # - Có quẹt nghỉ trưa Ca X (10:45-12:30) và ra 15:30-17:29 → Ca X (07:00-16:00)
        if has_lunch_x and last_min >= 15 * 60 + 30:
            return TD_MODE_X, has_midday
        # - Còn lại (ra quanh 14:00-15:30 hoặc không có nghỉ trưa Ca X) → Ca XNU Ca 1 (06:00-14:00)
        return XNU_MODE_1, has_midday
    
    if is_xnu:
        if not today_events:
            return None, False

        # --- Phát hiện XNU làm 2 ca liên tục (16 tiếng: tăng ca) ---
        # Chỉ có làm 2 ca liên tục là Ca 1 & Ca 2 (06:00 - 22:00 cùng ngày):
        # Vào lúc ~6h (< 10h) và ra lúc ~22h (>= 20h), khoảng cách >= 13 tiếng
        if today_events:
            first_t = today_events[0]
            last_t = today_events[-1]
            span_hours = (last_t - first_t).total_seconds() / 3600.0
            has_early_morning = any(item.hour < 10 for item in today_events)
            has_late_night = any(item.hour >= 20 for item in today_events)
            if has_early_morning and has_late_night and span_hours >= 13.0:
                has_midday = any(10 <= item.hour <= 13 for item in today_events)
                return XNU_MODE_1_2, has_midday

        # XNU: detect by A/B/C segments (A: 06-10, B: 10-18, C: 18-24; next-day A for shift 3)
        has_very_early_today = any(item.hour < 6 for item in today_events)
        has_a_today = any(6 <= item.hour < 10 for item in today_events)
        has_b_today = any(10 <= item.hour < 18 for item in today_events)
        has_c_today = any(item.hour >= 18 for item in today_events)
        has_a_next = any(item.hour < 10 for item in next_day_events)

        # Check-in rất sớm (< 6h) + checkout 18-20h cùng ngày = Ca1 làm OT dài, KHÔNG phải Ca3
        # Ca3 check-in thường >= 20h (ca bắt đầu 22h, công nhân vào ~20:30-22:30)
        # Nếu C scan >= 20h thì đó là Ca3 check-in mới, scan sớm là checkout Ca3 đêm trước
        if has_very_early_today and has_c_today:
            has_ca3_entry = any(item.hour >= 20 for item in today_events)
            if not has_ca3_entry:
                has_midday = any(10 <= item.hour <= 13 for item in today_events)
                return XNU_MODE_1, has_midday

        # Ca3 vào sớm (17h-18h) + ra sáng hôm sau (< 8h), không có quẹt tối >= 20h hoặc quẹt ban ngày < 17h
        if (
            all(item.hour >= 17 for item in today_events)
            and not any(item.hour >= 20 for item in today_events)
            and any(item.hour < 8 for item in next_day_events)
        ):
            return XNU_MODE_3, False

        if has_c_today and has_a_next and not has_b_today:
            return XNU_MODE_3, False
        if has_b_today and has_c_today and not has_a_today:
            return XNU_MODE_2, False
        if has_a_today and has_b_today and not has_c_today:
            has_midday = any(10 <= item.hour <= 13 for item in today_events)
            return XNU_MODE_1, has_midday

        # Relaxed match when a punch is missing
        if has_c_today and has_a_next:
            return XNU_MODE_3, False
        if has_b_today and has_c_today:
            return XNU_MODE_2, False
        if has_a_today and has_b_today:
            has_midday = any(10 <= item.hour <= 13 for item in today_events)
            return XNU_MODE_1, has_midday

        if not today_events:
            return None, False

        first_event = today_events[0]
        first_hour = first_event.hour

        # XNU Shift 3: 22:00 - 06:00 (starts late)
        if first_hour >= 18:
            return XNU_MODE_3, False

        # XNU Shift 1: 06:00 - 14:00 (starts early)
        if first_hour <= 10:
            has_midday = any(10 <= item.hour <= 13 for item in today_events)
            return XNU_MODE_1, has_midday

        # XNU Shift 2: 14:00 - 22:00 (starts afternoon)
        if 10 <= first_hour < 18:
            return XNU_MODE_2, False

        return None, False

    # Standard NU logic
    has_midday = any(_is_midday_check(item) for item in today_events)
    if has_midday:
        return NU_MORNING_MODE, has_midday

    has_morning = any(_is_morning_check(item) for item in today_events)
    has_evening = any(_is_evening_check(item) for item in today_events)

    if has_morning and has_evening:
        return NU_MORNING_MODE, has_midday

    has_next_day_morning = any(_is_morning_check(item) for item in next_day_events)
    if has_evening and has_next_day_morning:
        return NU_NIGHT_MODE, has_midday

    return None, has_midday


def _fallback_mode(today_events, is_sunday=False):
    if not today_events:
        return NU_MORNING_MODE

    first_event = today_events[0]
    if first_event.hour <= 10:
        has_evening = any(item.hour >= 14 for item in today_events)
        if has_evening:
            return NU_MORNING_MODE
        return NU_NIGHT_MODE if is_sunday else NU_MORNING_MODE
    if first_event.hour >= 15:
        return NU_NIGHT_MODE

    if any(_is_evening_check(item) for item in today_events):
        return NU_NIGHT_MODE

    return NU_MORNING_MODE


DUPLICATE_SCAN_WINDOW_SECONDS = 180  # Quẹt trùng trong vòng 3 phút chỉ tính 1 lần quẹt


def _collapse_duplicate_punch(check_in, check_out):
    if check_in and check_out:
        diff_sec = (check_out - check_in).total_seconds()
        if 0 <= diff_sec <= DUPLICATE_SCAN_WINDOW_SECONDS:
            return check_in, None
    return check_in, check_out


def _pick_check_times(mode, today_events, next_day_events, is_sunday=False):
    check_in, check_out = _pick_check_times_raw(mode, today_events, next_day_events, is_sunday=is_sunday)
    return _collapse_duplicate_punch(check_in, check_out)


def _pick_check_times_raw(mode, today_events, next_day_events, is_sunday=False):
    if mode == TD_MODE_X:
        # 07:00 - 16:00 (Ca X / TX2 trong TD / TXTD)
        if not today_events:
            return None, None
        return today_events[0], today_events[-1]

    if mode == XNU_MODE_1:
        # 06:00 - 14:00
        check_in = next((item for item in today_events if item.hour < 10), (today_events[0] if today_events else None))
        check_out = next((item for item in reversed(today_events) if item.hour >= 13), (today_events[-1] if today_events else None))
        return check_in, check_out
        
    if mode == XNU_MODE_2:
        # 14:00 - 22:00
        check_in = next((item for item in today_events if 12 <= item.hour < 17), (today_events[0] if today_events else None))
        check_out = next((item for item in reversed(today_events) if item.hour >= 20), (today_events[-1] if today_events else None))
        return check_in, check_out
        
    if mode == XNU_MODE_3:
        # 22:00 - 06:00 (next day)
        # Không lấy giờ ra từ ngày hôm sau nếu hôm nay không có log vào (tránh duplicate giờ vào của ngày hôm sau)
        if not today_events:
            return None, None
        check_in = next((item for item in today_events if item.hour >= 20), (today_events[0] if today_events else None))
        if not check_in:
            return None, None
        # Nếu ngày hôm sau có ca ban ngày (>= 10h), chỉ lấy giờ ra < 8h (giờ đã tách khỏi ngày hôm sau)
        next_has_daytime = any(item.hour >= 10 for item in next_day_events)
        checkout_cutoff = 8 if next_has_daytime else 10
        check_out = next((item for item in next_day_events if item.hour < checkout_cutoff), None)
        return check_in, check_out

    if mode == XNU_MODE_1_2:
        # 06:00 - 22:00 (Ca 1 + Ca 2 liên tục)
        check_in = next((item for item in today_events if item.hour < 10), (today_events[0] if today_events else None))
        check_out = next((item for item in reversed(today_events) if item.hour >= 20), (today_events[-1] if today_events else None))
        return check_in, check_out

    if mode == NU_MORNING_MODE:
        morning_candidates = [item for item in today_events if item.hour < 14]
        evening_candidates = [item for item in today_events if item.hour >= 14]

        check_in = morning_candidates[0] if morning_candidates else (today_events[0] if today_events else None)
        # On Sunday, early morning punches (< 12h) are usually Ca3 checkouts from Sat night.
        # Exception: if there's a midday scan (10-13h), this is genuine Sunday morning work.
        if is_sunday and check_in and check_in.hour < 12:
            has_midday_activity = any(10 <= item.hour <= 13 for item in today_events)
            has_evening_activity = any(item.hour >= 14 for item in today_events)
            if not has_midday_activity and not has_evening_activity:
                return None, None

        check_out = (
            evening_candidates[-1]
            if evening_candidates
            else (today_events[-1] if today_events else None)
        )
        return check_in, check_out

    # Night mode: check-in belongs to the current date evening, check-out belongs to next day.
    if not today_events:
        return None, None
    evening_candidates = [item for item in today_events if item.hour >= 15]
    next_day_candidates = [item for item in next_day_events if item.hour <= 12]

    # Special case: Sunday in night week is usually an off day.
    # Morning punches are just check-outs from Saturday night.
    if is_sunday and not evening_candidates:
        return None, None

    check_in = evening_candidates[0] if evening_candidates else None
    if not check_in:
        return None, None

    check_out = next_day_candidates[0] if next_day_candidates else None

    return check_in, check_out


def _build_shift_name(mode, shift_code):
    code = (shift_code or NU_SHIFT_CODE).upper()
    if code in TD_DYNAMIC_SHIFT_CODES:
        if mode == TD_MODE_X:
            return "Ca TXTD - Ca TX2/X (07:00-16:00)" if code == TXTD_SHIFT_CODE else "Ca TD - Ca X (07:00-16:00)"
        if mode == XNU_MODE_1: return f"Ca {code} - Ca XNU 1 (06:00-14:00)"
        if mode == XNU_MODE_2: return f"Ca {code} - Ca XNU 2 (14:00-22:00)"
        if mode == XNU_MODE_3: return f"Ca {code} - Ca XNU 3 (22:00-06:00)"
        if mode == XNU_MODE_1_2: return f"Ca {code} - 2 ca liên tục XNU (06:00-22:00: Ca 1 & Ca 2)"
        if mode == NU_MORNING_MODE: return f"Ca {code} - Ca NU Sáng (06:00-18:00)"
        if mode == NU_NIGHT_MODE: return f"Ca {code} - Ca NU Tối (18:00-06:00)"
        return f"Ca {code} ({code})"

    if code == XNU_SHIFT_CODE:
        if mode == XNU_MODE_1: return "Ca XNU - Ca 1 (06:00-14:00)"
        if mode == XNU_MODE_2: return "Ca XNU - Ca 2 (14:00-22:00)"
        if mode == XNU_MODE_3: return "Ca XNU - Ca 3 (22:00-06:00)"
        if mode == XNU_MODE_1_2: return "Ca XNU - 2 ca liên tục (06:00-22:00: Ca 1 & Ca 2)"
        return "Ca XNU (XNU)"

    mode_label = "sang" if mode == NU_MORNING_MODE else "toi"

    if code == "NUT1":
        return f"Ca nu {mode_label} +1h OT (NUT1)"
    if code == "NUT2":
        return f"Ca nu {mode_label} +2h OT (NUT2)"
    if code == "NU1":
        return f"Ca nu {mode_label} tru 1h cong (NU1)"
    if code == "NU2":
        return f"Ca nu {mode_label} tru 2h cong (NU2)"
    if code == "NU3":
        return f"Ca nu {mode_label} tru 3h cong (NU3)"
    if code == "NUN":
        return f"Ca nu {mode_label} tru 4h cong (NUN)"

    return f"Ca nu {mode_label} (NU)"


def _hours_between(start_at, end_at):
    if not start_at or not end_at or end_at <= start_at:
        return 0.0
    return (end_at - start_at).total_seconds() / 3600.0


def normalize_nu_overtime_hours(raw_overtime_hours):
    if raw_overtime_hours <= 0:
        return 0.0

    total_minutes = raw_overtime_hours * 60.0
    whole_hours = int(total_minutes // 60.0)
    remainder_minutes = round(total_minutes - (whole_hours * 60.0), 4)

    if remainder_minutes < NU_OT_HALF_HOUR_FROM_MINUTES:
        normalized = float(whole_hours)
    elif remainder_minutes < NU_OT_FULL_HOUR_FROM_MINUTES:
        normalized = whole_hours + 0.5
    else:
        normalized = whole_hours + 1.0
    
    return min(normalized, NU_MAX_OT_HOURS)


def _compute_dynamic_nu_overtime_hours(check_in, check_out, mode):
    if not check_in or not check_out:
        return None
        
    # Cap check-in at 06:00 for Morning mode calculation
    calc_check_in = check_in
    if mode == NU_MORNING_MODE:
        start_6am = check_in.replace(hour=6, minute=0, second=0, microsecond=0)
        if calc_check_in < start_6am:
            calc_check_in = start_6am

    worked_hours = _hours_between(calc_check_in, check_out)
    if worked_hours <= 0:
        return None

    raw_overtime_hours = max(worked_hours - NU_STANDARD_HOURS, 0.0)

    return normalize_nu_overtime_hours(raw_overtime_hours)


# Ngưỡng giờ làm tối thiểu để coi là "hợp lệ" cho mỗi ca XNU
XNU_MIN_HOURS_THRESHOLD = 6.0  # Dưới 6h = bất thường, cần duyệt


def _build_result(mode, week_mode, shift_code, has_midday_check, warning_note, check_in, check_out, night_allowance_rate=0.0, is_sunday=False):
    code = (shift_code or NU_SHIFT_CODE).upper()
    if is_sunday:
        standard_hours = 0.0
    else:
        standard_hours = max(
            NU_STANDARD_HOURS - NU_STANDARD_HOURS_DEDUCTION_BY_CODE.get(code, 0.0),
            0.0,
        )
    base_overtime = (
        NU_NIGHT_DEFAULT_OT_HOURS if mode == NU_NIGHT_MODE else NU_MORNING_DEFAULT_OT_HOURS
    )
    dynamic_overtime = _compute_dynamic_nu_overtime_hours(check_in, check_out, mode)
    is_irregular = False
    is_double_shift = False
    double_shift_desc = None
    resolved_shift_code = None
    if code in TD_DYNAMIC_SHIFT_CODES:
        if mode == TD_MODE_X:
            resolved_shift_code = "TX2" if code == TXTD_SHIFT_CODE else "X"
        elif mode in (XNU_MODE_1, XNU_MODE_2, XNU_MODE_3, XNU_MODE_1_2):
            resolved_shift_code = "XNU"
        else:
            resolved_shift_code = "NU"
    
    if not check_in and not check_out:
        overtime_hours = 0.0
        standard_hours = 0.0
        meal_allowance = 0.0
        meal_count = 0
        night_allowance = 0.0
    else:
        overtime_hours = (
            dynamic_overtime if dynamic_overtime is not None else base_overtime
        )
        overtime_hours += NU_EXTRA_OT_BY_CODE.get(code, 0.0)
        
        # --- Xử lý Ca X / TX2 bên trong TD / TXTD (07:00-16:00) ---
        if mode == TD_MODE_X:
            is_tx_mode = (code == TXTD_SHIFT_CODE)
            if check_in and check_out:
                shift_end_dt = datetime.combine(check_in.date(), time(16, 0))
                ot_checkout = 0.0
                if check_out > shift_end_dt:
                    raw_min = (check_out - shift_end_dt).total_seconds() / 60.0
                    if not is_tx_mode:
                        raw_min -= 30.0
                    ot_checkout = _round_ot_minutes_td(raw_min)
                    if not is_tx_mode and ot_checkout < 1.0:
                        ot_checkout = 0.0

                ot_early = 0.0
                if is_tx_mode:
                    # TX2: OT vào sớm trước 07:00 (làm tròn 30p gần nhất, >= 1h)
                    m = check_in.minute
                    if m <= 15:
                        eff_in = check_in.replace(minute=0, second=0, microsecond=0)
                    elif m <= 45:
                        eff_in = check_in.replace(minute=30, second=0, microsecond=0)
                    else:
                        eff_in = check_in.replace(hour=(check_in.hour + 1) % 24, minute=0, second=0, microsecond=0)
                    shift_start_dt = datetime.combine(check_in.date(), time(7, 0))
                    if eff_in < shift_start_dt:
                        early_h = (shift_start_dt - eff_in).total_seconds() / 3600.0
                        early_h = math.floor(early_h * 2 + 0.5) / 2.0
                        if early_h >= 1.0:
                            ot_early = early_h

                overtime_hours = ot_checkout + ot_early
            else:
                overtime_hours = 0.0

            if is_tx_mode:
                # TX2 tự động tiền ăn: sáng (< 9h) + tối (ra >= 17:46 hoặc OT >= 3h)
                has_morning = bool(check_in and check_in.hour < 9)
                co_rounds_to_18h = bool(
                    check_out and check_in and (
                        check_out.date() > check_in.date()
                        or (check_out.hour * 60 + check_out.minute) >= 17 * 60 + 46
                    )
                )
                has_late = bool(
                    co_rounds_to_18h
                    or (check_in and check_in.hour >= 18)
                    or (not is_sunday and overtime_hours >= 3.0)
                )
                meal_count = (1 if has_morning else 0) + (1 if has_late else 0)
            else:
                # Ca X chuẩn: 1 bữa chính (tăng ca dùng ot_eligible / xot)
                meal_count = 1 if check_in else 0
            meal_allowance = 35000.0 * meal_count
            night_allowance = 0.0

            if check_in and check_out:
                worked_hours = _hours_between(check_in, check_out)
                if worked_hours < XNU_MIN_HOURS_THRESHOLD:
                    is_irregular = True
                    meal_allowance = 0.0
                    meal_count = 0
            elif check_in or check_out:
                is_irregular = True
                meal_allowance = 0.0
                meal_count = 0

        # --- Xử lý làm 2 ca liên tục cho XNU (Ca 1 & Ca 2: 06:00-22:00) ---
        elif mode == XNU_MODE_1_2:
            is_double_shift = True
            is_irregular = False
            if is_sunday:
                double_shift_desc = "Ca 1 (06:00-14:00: 8h) & Ca 2 (14:00-22:00: 8h) - Chủ nhật (16h OT)"
                standard_hours = 0.0
                overtime_hours = 16.0
            else:
                double_shift_desc = "Ca 1 (06:00-14:00: 8h) & Ca 2 (14:00-22:00: 8h)"
                standard_hours = 8.0
                overtime_hours = 8.0
            meal_count = 1  # 1 bữa ca chính (khi chưa xác nhận tăng ca)
            meal_allowance = 35000.0
            night_allowance = 0.0

        # --- Tính tiền ăn theo từng ca XNU ---
        elif mode == XNU_MODE_2:
            # Ca 2 (14:00-22:00): có check-in → 1 bữa chiều
            # Quy tắc: nếu detect được Ca 2 và có dữ liệu chấm công → tính 1 bữa
            meal_count = 1 if check_in else 0
            meal_allowance = 35000.0 * meal_count
            
            # Kiểm tra giờ bất thường: check-out quá sớm (trước 20h, tức < 6h làm)
            if check_in and check_out:
                worked_hours = _hours_between(check_in, check_out)
                if worked_hours < XNU_MIN_HOURS_THRESHOLD:
                    is_irregular = True
                    # Mặc định KHÔNG tính tiền ăn cho giờ bất thường → chờ duyệt
                    meal_allowance = 0.0
                    meal_count = 0
            elif check_in and not check_out:
                # Có vào mà không có ra → bất thường
                is_irregular = True
                meal_allowance = 0.0
                meal_count = 0
                
        elif mode == XNU_MODE_1:
            # Ca 1 (06:00-14:00): check-in < 9h → 1 bữa sáng
            meal_has_morning = bool(check_in and check_in.hour < 9)
            meal_count = 1 if meal_has_morning else 0
            meal_allowance = 35000.0 * meal_count
            
            # Kiểm tra giờ bất thường: check-out trước 12h (< 6h làm)
            if check_in and check_out:
                worked_hours = _hours_between(check_in, check_out)
                if worked_hours < XNU_MIN_HOURS_THRESHOLD:
                    is_irregular = True
                    meal_allowance = 0.0
                    meal_count = 0
            elif check_in and not check_out:
                is_irregular = True
                meal_allowance = 0.0
                meal_count = 0
                
        elif mode == XNU_MODE_3:
            # Ca 3 (22:00-06:00): luôn 1 bữa nếu đủ cả giờ vào và giờ ra
            meal_count = 1
            meal_allowance = 35000.0
            
            # Kiểm tra bất thường (thiếu giờ vào hoặc thiếu giờ ra hoặc < 6h)
            if check_in and check_out:
                worked_hours = _hours_between(check_in, check_out)
                if worked_hours < XNU_MIN_HOURS_THRESHOLD:
                    is_irregular = True
                    meal_allowance = 0.0
                    meal_count = 0
            elif check_in or check_out:
                is_irregular = True
                meal_allowance = 0.0
                meal_count = 0
        else:
            # Các ca NU/NUT1/NUT2/... khác: giữ quy tắc cũ
            meal_has_morning = bool(check_in and check_in.hour < 9)
            meal_has_late = bool(
                (check_out and (
                    (check_out.hour * 60 + check_out.minute) >= 17 * 60 + 46
                    or (check_in and check_out < check_in)
                ))
                or (check_in and check_in.hour >= 18)
                or (overtime_hours >= 3)
            )
            meal_count = (1 if meal_has_morning else 0) + (1 if meal_has_late else 0)
            meal_allowance = 35000.0 * meal_count

            # Kiểm tra giờ bất thường / làm không đủ ca cho NU (worked_hours < 6.0h hoặc thiếu vào/ra)
            if check_in and check_out:
                worked_hours = _hours_between(check_in, check_out)
                if worked_hours < XNU_MIN_HOURS_THRESHOLD:
                    is_irregular = True
                    meal_allowance = 0.0
                    meal_count = 0
            elif check_in or check_out:
                is_irregular = True
                meal_allowance = 0.0
                meal_count = 0

        # Quy tắc OT >= 1h cho XNU và NU bên trong TD / TXTD (ngày thường)
        if not is_sunday and code in TD_DYNAMIC_SHIFT_CODES and mode in (XNU_MODE_1, XNU_MODE_2, XNU_MODE_3):
            if check_in and check_out:
                end_map = {
                    XNU_MODE_1: (time(14, 0), False),
                    XNU_MODE_2: (time(22, 0), False),
                    XNU_MODE_3: (time(6, 0), True),
                }
                end_t, ends_next = end_map[mode]
                shift_end_dt = datetime.combine(
                    check_in.date() + timedelta(days=1) if ends_next else check_in.date(),
                    end_t,
                )
                if check_out > shift_end_dt:
                    raw_min = (check_out - shift_end_dt).total_seconds() / 60.0
                    ot_calc = _round_ot_minutes_td(raw_min)
                    overtime_hours = ot_calc if ot_calc >= 1.0 else 0.0
                else:
                    overtime_hours = 0.0
            else:
                overtime_hours = 0.0
        elif not is_sunday and code in TD_DYNAMIC_SHIFT_CODES and mode in (NU_MORNING_MODE, NU_NIGHT_MODE):
            if overtime_hours < 1.0:
                overtime_hours = 0.0

        # Quy tắc Chủ Nhật: nếu có làm thì mặc định 8h OT cho ca XNU và NU
        if is_sunday and mode not in (XNU_MODE_1_2, TD_MODE_X):
            standard_hours = 0.0
            if check_in and check_out:
                worked_hours = _hours_between(check_in, check_out)
                if worked_hours >= XNU_MIN_HOURS_THRESHOLD:
                    # Làm đủ ca (>= 6h) -> mặc định tính 8h OT (hoặc hơn nếu làm thêm giờ)
                    overtime_hours = max(8.0, normalize_nu_overtime_hours(worked_hours))
                else:
                    overtime_hours = normalize_nu_overtime_hours(worked_hours)
            elif check_in or check_out:
                overtime_hours = 8.0

        # Phụ cấp ca đêm chỉ cho ca tối
        if mode in (NU_NIGHT_MODE, XNU_MODE_3):
            night_allowance = night_allowance_rate if night_allowance_rate > 0 else NU_NIGHT_PCCD
            # Nếu bất thường thì cũng không tính PC đêm
            if is_irregular:
                night_allowance = 0.0
        else:
            night_allowance = 0.0

    return NuShiftDayResult(
        mode=mode,
        week_mode=week_mode,
        shift_code=code,
        has_midday_check=has_midday_check,
        warning_note=warning_note,
        check_in=check_in,
        check_out=check_out,
        standard_hours=standard_hours,
        total_ot_hours=overtime_hours,
        meal_allowance=meal_allowance,
        meal_count=meal_count,
        night_allowance=night_allowance,
        shift_name=_build_shift_name(mode, code),
        is_irregular=is_irregular,
        is_double_shift=is_double_shift,
        double_shift_desc=double_shift_desc,
        resolved_shift_code=resolved_shift_code,
    )


def build_nu_shift_day_results(
    nu_shift_code_map,
    employee_id_list,
    attendance_log_rows,
    night_allowance_rate=0.0
):
    """
    nu_shift_code_map: {(employee_id, date): shift_code}
    attendance_log_rows: list of objects with employee_id and event_time
    """
    events_by_employee_date = defaultdict(list)

    for row in attendance_log_rows:
        employee_id = getattr(row, "employee_id", None)
        event_time = getattr(row, "event_time", None)

        if employee_id is None or not isinstance(event_time, datetime):
            continue

        events_by_employee_date[(employee_id, event_time.date())].append(event_time)

    for event_list in events_by_employee_date.values():
        event_list.sort()

    results = {}

    for employee_id in employee_id_list:
        # Get all relevant dates for this employee from the map
        emp_dates = [k[1] for k in nu_shift_code_map.keys() if k[0] == employee_id]
        if not emp_dates:
            continue
            
        sorted_dates = sorted(emp_dates)
        day_mode_candidates = {}
        week_to_modes = defaultdict(list)
        week_to_days = defaultdict(list)
        night_shift_dates = set()

        for work_date in sorted_dates:
            raw_today_events = events_by_employee_date.get((employee_id, work_date), [])
            next_day_events = events_by_employee_date.get((employee_id, work_date + timedelta(days=1)), [])

            # Night shift checkouts (before 8h) on day N+1 must not be mistaken for day N+1 check-ins.
            if work_date - timedelta(days=1) in night_shift_dates:
                today_events = [e for e in raw_today_events if e.hour >= 8]
            else:
                today_events = raw_today_events

            is_sun = (work_date.weekday() == 6)
            shift_code = str(nu_shift_code_map.get((employee_id, work_date), NU_SHIFT_CODE)).upper()
            detected_mode, has_midday = _detect_daily_mode(today_events, next_day_events, is_sunday=is_sun, shift_code=shift_code)
            fallback_mode = _fallback_mode(today_events, is_sunday=is_sun)

            effective_check_mode = detected_mode or fallback_mode
            if effective_check_mode in (NU_NIGHT_MODE, XNU_MODE_3):
                night_shift_dates.add(work_date)

            day_mode_candidates[work_date] = {
                "detected_mode": detected_mode,
                "fallback_mode": fallback_mode,
                "has_midday": has_midday,
                "today_events": today_events,
                "next_day_events": next_day_events,
            }

            # NU week starts on Sunday for grouping
            week_start = work_date - timedelta(days=(work_date.weekday() + 1) % 7)
            week_key = week_start
            week_to_days[week_key].append(work_date)
            if detected_mode:
                week_to_modes[week_key].append(detected_mode)

        week_mode_map = {}
        previous_week_mode = None
        for week_key in sorted(week_to_days.keys()):
            detected_modes = week_to_modes.get(week_key, [])
            if detected_modes:
                week_mode_map[week_key] = detected_modes[0]
            elif previous_week_mode:
                week_mode_map[week_key] = previous_week_mode
            else:
                week_days = week_to_days.get(week_key, [])
                fallback_modes = [day_mode_candidates[item]["fallback_mode"] for item in week_days]
                week_mode_map[week_key] = Counter(fallback_modes).most_common(1)[0][0]

            previous_week_mode = week_mode_map[week_key]

        for work_date in sorted_dates:
            shift_code = str(nu_shift_code_map.get((employee_id, work_date), NU_SHIFT_CODE)).upper()
            data = day_mode_candidates[work_date]
            detected_mode = data["detected_mode"]
            
            week_start = work_date - timedelta(days=(work_date.weekday() + 1) % 7)
            week_key = week_start
            week_mode = week_mode_map.get(week_key) or data["fallback_mode"]
            
            effective_mode = detected_mode or week_mode
            # Sunday night rotation special case
            if work_date.weekday() == 6 and detected_mode == NU_NIGHT_MODE:
                effective_mode = NU_NIGHT_MODE

            today_events = data["today_events"]
            next_day_events = data["next_day_events"]
            has_midday = data["has_midday"]

            warning_parts = []
            if (
                effective_mode == NU_MORNING_MODE
                and work_date.weekday() != 6
                and today_events
                and not has_midday
            ):
                warning_parts.append("Tuan sang thieu check giua ca (10h-13h)")

            warning_note = None
            if warning_parts:
                warning_note = f"{NU_WARNING_NOTE_PREFIX} {'; '.join(warning_parts)}"

            check_in, check_out = _pick_check_times(effective_mode, today_events, next_day_events, is_sunday=(work_date.weekday() == 6))

            results[(employee_id, work_date)] = _build_result(
                effective_mode,
                week_mode,
                shift_code,
                has_midday_check=has_midday,
                warning_note=warning_note,
                check_in=check_in,
                check_out=check_out,
                night_allowance_rate=night_allowance_rate,
                is_sunday=(work_date.weekday() == 6)
            )

    return results

# Keep these for backward compatibility if needed, but they are simplified
def is_nu_warning_note(notes):
    text_value = str(notes or "").lower()
    return NU_WARNING_NOTE_PREFIX.lower() in text_value

def calculate_nu_shift_details(shift_code: str, actual_hours: float, is_night: bool = False, night_allowance_rate: float = 0.0, is_sunday: bool = False):
    # This is a simplified version for single-day calculation without log access
    code = shift_code.upper()
    if is_sunday:
        standard_hours = 0.0
        if actual_hours >= XNU_MIN_HOURS_THRESHOLD:
            total_ot = max(8.0, normalize_nu_overtime_hours(actual_hours))
        else:
            total_ot = normalize_nu_overtime_hours(actual_hours)
    else:
        standard_hours = max(NU_STANDARD_HOURS - NU_STANDARD_HOURS_DEDUCTION_BY_CODE.get(code, 0.0), 0.0)
        raw_ot = max(actual_hours - NU_STANDARD_HOURS, 0.0)
        normalized_ot = normalize_nu_overtime_hours(raw_ot)
        extra_ot = NU_EXTRA_OT_BY_CODE.get(code, 0.0)
        total_ot = normalized_ot + extra_ot
    
    # Không có check_in/out thực tế: dùng is_night để suy luận điều kiện bữa ăn
    # Ca tối (is_night=True): check-in >= 18h → bữa tối; Ca sáng: giả định check-in 6h < 9h → bữa sáng
    if is_night:
        meal_has_morning = False
        meal_has_late = True  # ca tối luôn có bữa tối
        night_allowance = night_allowance_rate if night_allowance_rate > 0 else NU_NIGHT_PCCD
    else:
        meal_has_morning = True  # ca sáng giả định check-in trước 9h
        meal_has_late = total_ot >= 3.0  # OT >= 3h → thêm bữa tối
        night_allowance = 0.0
    meal_count_calc = (1 if meal_has_morning else 0) + (1 if meal_has_late else 0)
    meal_allowance = 35000.0 * meal_count_calc
            
    return {
        "standard_hours": standard_hours,
        "ot_hours": total_ot,
        "meal_allowance": meal_allowance,
        "night_allowance": night_allowance,
        "is_night": is_night
    }

