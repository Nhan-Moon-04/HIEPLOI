import { useMemo, useState, useRef, useCallback, useEffect } from 'react';
import { useParams, useSearchParams, useNavigate } from 'react-router-dom';
import {
  ArrowLeftOutlined,
  FullscreenOutlined,
  FullscreenExitOutlined,
  MinusCircleOutlined,
  CameraOutlined,
  SettingOutlined,
  ArrowUpOutlined,
  ArrowDownOutlined,
  ReloadOutlined,
  EyeOutlined,
  EyeInvisibleOutlined,
  DownloadOutlined,
  CopyOutlined,
  CheckOutlined,
} from '@ant-design/icons';
import { useQuery } from '@tanstack/react-query';
import { Spin, Button, Alert, Modal, Checkbox, message, Space } from 'antd';
import dayjs from 'dayjs';
import html2canvas from 'html2canvas';
import api from '../api/client';
import useAuthStore from '../stores/authStore';
import './MealAllowanceDetail.css';

const DOW_VN = ['CN', 'T2', 'T3', 'T4', 'T5', 'T6', 'T7'];
const SUMMARY_KEYS = [
  'total_present',
  'total_absent',
  'total_forgot_scan',
  'total_early_leave',
  'total_hours',
  'total_ot',
  'total_meal_count',
  'total_meal_allowance',
  'total_night_allowance',
  'total_paid_leave',
];

const DEFAULT_COLUMNS = [
  { id: 'day', label: 'Ngày', align: 'center', visible: true, width: '54px' },
  { id: 'dow', label: 'Thứ', align: 'center', visible: true, width: '48px' },
  { id: 'shift_code', label: 'Ca', align: 'center', visible: true, width: '62px' },
  { id: 'check_in', label: 'Giờ vào', align: 'center', visible: true, width: '74px' },
  { id: 'check_out', label: 'Giờ ra', align: 'center', visible: true, width: '74px' },
  { id: 'work_hours', label: 'Giờ làm', align: 'center', visible: true, width: '72px' },
  { id: 'ot_hours', label: 'Tăng ca', align: 'center', visible: true, width: '72px' },
  { id: 'meal_count', label: 'Bữa', align: 'center', visible: true, width: '52px' },
  { id: 'meal_allowance', label: 'Tiền ăn', align: 'right', visible: true, width: '98px' },
  { id: 'night_allowance', label: 'PC đêm', align: 'right', visible: true, width: '94px' },
  { id: 'total_amount', label: 'Tổng tiền', align: 'right', visible: true, width: '104px' },
  { id: 'status', label: 'Trạng thái', align: 'left', visible: true, width: '112px' },
  { id: 'notes', label: 'Ghi chú', align: 'left', visible: false, width: '150px' },
];

// Self-contained pure-HEX CSS injected into html2canvas clone so Tailwind v4 oklch/color-mix never breaks capture
const EXPORT_SHEET_CSS = `
  * { box-sizing: border-box; margin: 0; padding: 0; }
  body {
    margin: 0;
    padding: 0;
    background: #FFFFFF;
    font-family: "Inter", -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
    color: #0F172A;
    -webkit-font-smoothing: antialiased;
  }
  .es-root {
    background: #FFFFFF;
    color: #0F172A;
    border-top: 4px solid #1E3A8A;
    padding: 24px 28px 20px;
  }
  .es-header {
    display: flex;
    justify-content: space-between;
    align-items: flex-start;
    gap: 16px;
    padding-bottom: 14px;
    border-bottom: 1px solid #CBD5E1;
  }
  .es-company {
    font-size: 11px;
    font-weight: 700;
    letter-spacing: 0.8px;
    color: #64748B;
    text-transform: uppercase;
    margin-bottom: 4px;
  }
  .es-doc-title {
    font-size: 17px;
    font-weight: 800;
    color: #0F172A;
    letter-spacing: -0.2px;
    line-height: 1.25;
  }
  .es-period-box {
    text-align: right;
    flex-shrink: 0;
  }
  .es-period-label {
    font-size: 10.5px;
    font-weight: 600;
    color: #64748B;
    text-transform: uppercase;
    letter-spacing: 0.4px;
  }
  .es-period-val {
    font-size: 13px;
    font-weight: 700;
    color: #0F172A;
    margin-top: 2px;
    font-variant-numeric: tabular-nums;
  }
  .es-meta-bar {
    display: flex;
    justify-content: space-between;
    align-items: center;
    gap: 16px;
    padding: 12px 0;
    border-bottom: 1px solid #E2E8F0;
  }
  .es-emp-name {
    font-size: 16px;
    font-weight: 700;
    color: #0F172A;
    line-height: 1.3;
  }
  .es-emp-sub {
    font-size: 12px;
    color: #475569;
    margin-top: 2px;
  }
  .es-emp-sub b { color: #0F172A; font-weight: 600; }
  .es-summary {
    display: flex;
    align-items: stretch;
    border: 1px solid #CBD5E1;
    border-radius: 6px;
    background: #F8FAFC;
    overflow: hidden;
  }
  .es-sum-item {
    padding: 7px 14px;
    border-right: 1px solid #E2E8F0;
    text-align: right;
  }
  .es-sum-item:last-child { border-right: none; background: #EFF6FF; }
  .es-sum-label {
    font-size: 10px;
    font-weight: 600;
    color: #64748B;
    text-transform: uppercase;
    letter-spacing: 0.3px;
  }
  .es-sum-val {
    font-size: 14px;
    font-weight: 700;
    color: #0F172A;
    margin-top: 1px;
    font-variant-numeric: tabular-nums;
    white-space: nowrap;
  }
  .es-sum-item:last-child .es-sum-label { color: #1E3A8A; }
  .es-sum-item:last-child .es-sum-val { color: #1E3A8A; font-size: 15px; font-weight: 800; }
  .es-table {
    width: 100%;
    border-collapse: collapse;
    margin-top: 14px;
    font-size: 12px;
    border: 1px solid #CBD5E1;
  }
  .es-table th {
    background: #F1F5F9;
    color: #334155;
    font-size: 10.5px;
    font-weight: 700;
    text-transform: uppercase;
    letter-spacing: 0.3px;
    padding: 8px 8px;
    border-bottom: 1.5px solid #94A3B8;
    border-right: 1px solid #E2E8F0;
    white-space: nowrap;
  }
  .es-table th:last-child { border-right: none; }
  .es-table td {
    padding: 6.5px 8px;
    border-bottom: 1px solid #E2E8F0;
    border-right: 1px solid #F1F5F9;
    color: #0F172A;
    font-variant-numeric: tabular-nums;
    vertical-align: middle;
  }
  .es-table td:last-child { border-right: none; }
  .es-row-alt td { background: #FAFBFD; }
  .es-row-rest td { background: #F8FAFC; color: #64748B; }
  .es-day-accent { color: #B91C1C; font-weight: 700; }
  .es-day-normal { color: #0F172A; font-weight: 600; }
  .es-dow { font-size: 11px; font-weight: 600; color: #64748B; }
  .es-dow-sun { color: #B91C1C; font-weight: 700; }
  .es-dow-hol { color: #1E3A8A; font-weight: 700; }
  .es-shift { font-weight: 600; color: #1E293B; font-size: 11.5px; }
  .es-shift-absent { font-weight: 700; color: #B91C1C; }
  .es-mono { font-variant-numeric: tabular-nums; color: #334155; }
  .es-hours { font-weight: 600; color: #0F172A; }
  .es-ot { font-weight: 700; color: #92400E; }
  .es-meal { font-weight: 600; color: #0F172A; }
  .es-money { color: #334155; font-weight: 500; white-space: nowrap; }
  .es-money-total { color: #0F172A; font-weight: 700; white-space: nowrap; }
  .es-dash { color: #CBD5E1; }
  .es-notes { font-size: 11px; color: #475569; white-space: normal; word-break: break-word; }
  .es-status { font-size: 11.5px; font-weight: 500; white-space: nowrap; }
  .es-st-present { color: #15803D; font-weight: 600; }
  .es-st-special { color: #1E3A8A; font-weight: 600; }
  .es-st-warn { color: #B45309; font-weight: 600; }
  .es-st-absent { color: #B91C1C; font-weight: 600; }
  .es-st-muted { color: #94A3B8; }
  .es-table tfoot td {
    background: #F1F5F9;
    border-top: 2px solid #334155;
    border-bottom: none;
    padding: 8.5px 8px;
    font-weight: 700;
    color: #0F172A;
    white-space: nowrap;
  }
  .es-foot-total { color: #1E3A8A !important; font-weight: 800 !important; font-size: 12.5px; }
  .es-footer {
    display: flex;
    justify-content: space-between;
    align-items: center;
    gap: 12px;
    margin-top: 10px;
    font-size: 10.5px;
    color: #64748B;
  }
`;

const getStoredColumns = () => {
  try {
    const raw = localStorage.getItem('mad_columns_v5');
    if (raw) {
      const parsed = JSON.parse(raw);
      if (Array.isArray(parsed) && parsed.length > 0) {
        const defaultMap = new Map(DEFAULT_COLUMNS.map((c) => [c.id, c]));
        const merged = parsed
          .filter((c) => defaultMap.has(c.id))
          .map((c) => ({ ...defaultMap.get(c.id), visible: c.visible }));
        DEFAULT_COLUMNS.forEach((c) => {
          if (!merged.find((m) => m.id === c.id)) {
            merged.push(c);
          }
        });
        return merged;
      }
    }
  } catch (e) {
    console.warn('Error reading stored columns:', e);
  }
  return DEFAULT_COLUMNS;
};

const buildDateList = (start, end) => {
  if (!start || !end) return [];
  const list = [];
  let cursor = start.startOf('day');
  const last = end.startOf('day');
  while (cursor.isBefore(last, 'day') || cursor.isSame(last, 'day')) {
    list.push(cursor);
    cursor = cursor.add(1, 'day');
  }
  return list;
};

const buildMonthList = (start, end) => {
  if (!start || !end) return [];
  const months = [];
  let cursor = start.startOf('month');
  const last = end.startOf('month');
  while (cursor.isBefore(last, 'month') || cursor.isSame(last, 'month')) {
    months.push(cursor);
    cursor = cursor.add(1, 'month');
  }
  return months;
};

const mergeAttendanceResponses = (responses) => {
  const rowMap = new Map();

  (responses || []).forEach((res) => {
    (res?.rows || []).forEach((row) => {
      const existing = rowMap.get(row.employee_id);
      if (!existing) {
        const cellsByDate = {};
        (row.days || []).forEach((cell) => {
          cellsByDate[cell.work_date] = cell;
        });
        rowMap.set(row.employee_id, {
          ...row,
          summary: { ...(row.summary || {}) },
          cellsByDate,
        });
        return;
      }

      (row.days || []).forEach((cell) => {
        existing.cellsByDate[cell.work_date] = cell;
      });

      SUMMARY_KEYS.forEach((key) => {
        existing.summary[key] = (existing.summary[key] || 0) + (row.summary?.[key] || 0);
      });
    });
  });

  return { rows: Array.from(rowMap.values()) };
};

const resolveCellStatus = (cell) => {
  const isSun = cell.dow === 'CN' || cell.is_sunday;
  const isHol = cell.is_holiday;
  const isAbsent = cell.status === 'absent';
  const isForgot =
    cell.status === 'forgot_scan' ||
    (!cell.check_in && cell.check_out) ||
    (cell.check_in && !cell.check_out);
  const isEarly = cell.status === 'early_leave';
  const isShort = cell.status === 'short';
  const hasWorked =
    cell.actual_hours > 0 ||
    (cell.check_in && cell.check_out) ||
    (cell.meal_count > 0 && !isAbsent);
  const isNoData =
    cell.status === 'no_data' ||
    (!cell.check_in &&
      !cell.check_out &&
      !cell.actual_hours &&
      !cell.meal_count &&
      !cell.shift_code &&
      !isSun &&
      !isHol);

  if (hasWorked || ['full', 'present'].includes(cell.status)) {
    if (isSun) return { label: 'Đi làm (CN)', tone: 'special', hasWorked: true };
    if (isHol) return { label: 'Đi làm (Lễ)', tone: 'special', hasWorked: true };
    if (isEarly) return { label: 'Về sớm', tone: 'warn', hasWorked: true };
    if (isShort) return { label: 'Thiếu giờ', tone: 'warn', hasWorked: true };
    return { label: 'Đi làm', tone: 'present', hasWorked: true };
  }

  if (isForgot && !isAbsent) return { label: 'Quên quét thẻ', tone: 'warn', hasWorked: false };
  if (isAbsent) return { label: 'Vắng', tone: 'absent', hasWorked: false };
  if (isSun) return { label: 'Nghỉ CN', tone: 'muted', hasWorked: false };
  if (isHol) return { label: 'Nghỉ lễ', tone: 'muted', hasWorked: false };
  if (cell.status === 'off') return { label: 'Nghỉ', tone: 'muted', hasWorked: false };
  if (isNoData) return { label: '–', tone: 'empty', hasWorked: false };
  return { label: cell.status || '–', tone: 'muted', hasWorked: false };
};

export default function MealAllowanceDetail() {
  const { id } = useParams();
  const [searchParams] = useSearchParams();
  const navigate = useNavigate();
  const { user } = useAuthStore();
  const isWorker = user?.role === 'worker';

  const [isExpanded, setIsExpanded] = useState(false);
  const [columns, setColumns] = useState(() => getStoredColumns());
  const [isColModalOpen, setIsColModalOpen] = useState(false);
  const [isCapturing, setIsCapturing] = useState(false);
  const [capturePreview, setCapturePreview] = useState(null); // { url, blob, filename, copied }
  const [copySuccess, setCopySuccess] = useState(false);

  const exportSheetRef = useRef(null);

  // Lock background scroll & handle Escape key in expanded mode
  useEffect(() => {
    if (!isExpanded) return undefined;
    const prevOverflow = document.body.style.overflow;
    document.body.style.overflow = 'hidden';

    const onKeyDown = (e) => {
      if (e.key === 'Escape' && !isColModalOpen && !capturePreview) {
        setIsExpanded(false);
      }
    };
    window.addEventListener('keydown', onKeyDown);

    return () => {
      document.body.style.overflow = prevOverflow;
      window.removeEventListener('keydown', onKeyDown);
    };
  }, [isExpanded, isColModalOpen, capturePreview]);

  // Revoke object URL when preview closes or unmounts
  useEffect(() => {
    return () => {
      if (capturePreview?.url) {
        URL.revokeObjectURL(capturePreview.url);
      }
    };
  }, [capturePreview]);

  const toggleExpand = useCallback(() => {
    setIsExpanded((prev) => !prev);
  }, []);

  const saveColumns = (newCols) => {
    setColumns(newCols);
    localStorage.setItem('mad_columns_v5', JSON.stringify(newCols));
  };

  const handleMoveColumn = (index, direction) => {
    const targetIndex = index + direction;
    if (targetIndex < 0 || targetIndex >= columns.length) return;
    const newCols = [...columns];
    const [removed] = newCols.splice(index, 1);
    newCols.splice(targetIndex, 0, removed);
    saveColumns(newCols);
  };

  const handleToggleColumn = (colId) => {
    const newCols = columns.map((c) => (c.id === colId ? { ...c, visible: !c.visible } : c));
    saveColumns(newCols);
  };

  const handleResetColumns = () => {
    saveColumns(DEFAULT_COLUMNS);
    message.success('Đã khôi phục cài đặt cột mặc định');
  };

  const handleSelectAllColumns = (val) => {
    const newCols = columns.map((c) => ({ ...c, visible: val }));
    saveColumns(newCols);
  };

  const monthKey = searchParams.get('month_key');
  const startDate = searchParams.get('start_date');
  const endDate = searchParams.get('end_date');
  const nightRate = Number(searchParams.get('night_rate') || 0);
  const isMultiMonth = startDate && endDate
    ? !dayjs(startDate).isSame(dayjs(endDate), 'month')
    : false;

  const { rangeStartStr, rangeEndStr, dateList } = useMemo(() => {
    const start = startDate
      ? dayjs(startDate)
      : (monthKey ? dayjs(monthKey).startOf('month') : dayjs().startOf('month'));
    const end = endDate
      ? dayjs(endDate)
      : (monthKey ? dayjs(monthKey).endOf('month') : dayjs().endOf('month'));
    return {
      rangeStartStr: start.format('YYYY-MM-DD'),
      rangeEndStr: end.format('YYYY-MM-DD'),
      dateList: buildDateList(start, end),
    };
  }, [startDate, endDate, monthKey]);

  const rangeStart = dayjs(rangeStartStr);
  const rangeEnd = dayjs(rangeEndStr);

  const isUnauthorized = isWorker && Number(id) !== user?.employee_id;

  const { data: attResponse, isLoading } = useQuery({
    queryKey: ['attendance-range', id, rangeStartStr, rangeEndStr, nightRate],
    queryFn: async () => {
      if (!id) return { rows: [] };
      const startObj = dayjs(rangeStartStr);
      const endObj = dayjs(rangeEndStr);
      const months = buildMonthList(startObj, endObj);

      const responses = await Promise.all(months.map((m) => {
        const mk = m.format('YYYY-MM');
        const monthStart = m.startOf('month');
        const monthEnd = m.endOf('month');
        const segStart = startObj.isAfter(monthStart) ? startObj : monthStart;
        const segEnd = endObj.isBefore(monthEnd) ? endObj : monthEnd;

        return api.get('/attendance', {
          params: {
            employee_id: id,
            month_key: mk,
            start_date: segStart.format('YYYY-MM-DD'),
            end_date: segEnd.format('YYYY-MM-DD'),
            night_allowance_rate: nightRate,
          },
        }).then((r) => r.data);
      }));

      return mergeAttendanceResponses(responses);
    },
    enabled: !!id && !isUnauthorized,
  });

  const data = attResponse?.rows?.[0];

  useEffect(() => {
    if (data?.full_name) {
      document.title = `Chi tiết tiền ăn - ${data.full_name} | Hiệp Lợi HR`;
    } else {
      document.title = 'Chi tiết tiền ăn | Hiệp Lợi HR';
    }
  }, [data?.full_name]);

  const displayDays = useMemo(() => {
    if (!data) return [];
    const cellsByDate = data.cellsByDate || {};
    return dateList.map((d) => {
      const dateKey = d.format('YYYY-MM-DD');
      const cell = cellsByDate[dateKey];
      if (cell) return cell;
      return {
        work_date: dateKey,
        day: d.date(),
        dow: DOW_VN[d.day()],
        status: 'no_data',
        is_holiday: false,
        is_sunday: d.day() === 0,
        meal_allowance: 0,
        night_allowance: 0,
        meal_count: 0,
        actual_hours: 0,
        ot_hours: 0,
      };
    });
  }, [data, dateList]);

  const totals = useMemo(() => {
    let totalHours = 0;
    let totalOt = 0;
    let totalMeals = 0;
    let totalMealAllowance = 0;
    let totalNightAllowance = 0;
    let workedDays = 0;

    displayDays.forEach((cell) => {
      const isAbsent = cell.status === 'absent';
      const hasWorked =
        cell.actual_hours > 0 ||
        (cell.check_in && cell.check_out) ||
        (cell.meal_count > 0 && !isAbsent);
      if (hasWorked || ['full', 'present'].includes(cell.status)) {
        workedDays++;
      }
      totalHours += cell.actual_hours || 0;
      totalOt += cell.ot_hours || 0;
      totalMeals += cell.meal_count || 0;
      totalMealAllowance += cell.meal_allowance || 0;
      totalNightAllowance += cell.night_allowance || 0;
    });

    return {
      totalHours,
      totalOt,
      totalMeals,
      totalMealAllowance,
      totalNightAllowance,
      grandTotal: totalMealAllowance + totalNightAllowance,
      workedDays,
    };
  }, [displayDays]);

  const visibleColumns = useMemo(() => columns.filter((c) => c.visible), [columns]);
  const hasNotesVisible = useMemo(
    () => visibleColumns.some((c) => c.id === 'notes'),
    [visibleColumns],
  );
  const exportWidth = hasNotesVisible ? 960 : 840;
  const canUseClipboard = Boolean(
    typeof navigator !== 'undefined' && navigator.clipboard && typeof window.ClipboardItem !== 'undefined',
  );

  const copyBlobToClipboard = async (blob) => {
    if (!canUseClipboard || !blob) return false;
    try {
      await navigator.clipboard.write([new window.ClipboardItem({ 'image/png': blob })]);
      return true;
    } catch (err) {
      console.warn('Clipboard write blocked:', err);
      return false;
    }
  };

  const triggerDownload = (url, filename) => {
    const a = document.createElement('a');
    a.href = url;
    a.download = filename;
    document.body.appendChild(a);
    a.click();
    document.body.removeChild(a);
  };

  // Dedicated clean statement capture — immune to Tailwind v4 oklch/color-mix, dark mode, & sticky headers
  const handleCaptureScreenshot = async () => {
    const target = exportSheetRef.current;
    if (!target || !data) return;
    setIsCapturing(true);
    setCopySuccess(false);

    try {
      await new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r)));

      const canvas = await html2canvas(target, {
        scale: 2.5,
        useCORS: true,
        backgroundColor: '#FFFFFF',
        logging: false,
        imageTimeout: 0,
        width: exportWidth,
        windowWidth: exportWidth + 80,
        scrollX: 0,
        scrollY: 0,
        onclone: (clonedDoc, clonedEl) => {
          // Remove app stylesheets (Tailwind v4 color-mix/oklch & AntD CSS) so html2canvas parses only pure HEX CSS
          clonedDoc.querySelectorAll('style, link[rel="stylesheet"]').forEach((node) => {
            const href = node.getAttribute?.('href') || '';
            if (href.includes('fonts.googleapis.com')) return;
            node.remove();
          });

          const styleTag = clonedDoc.createElement('style');
          styleTag.textContent = EXPORT_SHEET_CSS;
          clonedDoc.head.appendChild(styleTag);

          clonedDoc.documentElement.className = '';
          clonedDoc.documentElement.style.cssText = 'margin:0;padding:0;background:#FFFFFF;';
          clonedDoc.body.className = '';
          clonedDoc.body.style.cssText = 'margin:0;padding:0;background:#FFFFFF;';

          clonedEl.style.cssText = `position:static;left:auto;top:auto;width:${exportWidth}px;visibility:visible;opacity:1;display:block;`;
          clonedDoc.body.replaceChildren(clonedEl);
        },
      });

      const blob = await new Promise((resolve) => canvas.toBlob(resolve, 'image/png'));
      if (!blob) {
        throw new Error('Không thể tạo dữ liệu ảnh PNG');
      }

      const safeName = (data.full_name || 'NhanVien')
        .normalize('NFD')
        .replace(/[\u0300-\u036f]/g, '')
        .replace(/đ/g, 'd')
        .replace(/Đ/g, 'D')
        .replace(/[^a-zA-Z0-9]+/g, '_')
        .replace(/^_|_$/g, '');
      const filename = `PhieuTienAn_${safeName}_${rangeStart.format('DDMM')}_${rangeEnd.format('DDMMYYYY')}.png`;

      const copied = await copyBlobToClipboard(blob);
      const url = URL.createObjectURL(blob);

      setCapturePreview((prev) => {
        if (prev?.url) URL.revokeObjectURL(prev.url);
        return { url, blob, filename, copied };
      });
      setCopySuccess(copied);

      if (copied) {
        message.success('Đã chụp & sao chép ảnh vào bộ nhớ tạm (Ctrl+V để gửi ngay)');
      }
    } catch (err) {
      console.error('Capture error:', err);
      message.error('Không thể chụp ảnh bảng: ' + (err?.message || 'Lỗi không xác định'));
    } finally {
      setIsCapturing(false);
    }
  };

  const handleCopyAgain = async () => {
    if (!capturePreview?.blob) return;
    const ok = await copyBlobToClipboard(capturePreview.blob);
    if (ok) {
      setCopySuccess(true);
      message.success('Đã sao chép ảnh vào bộ nhớ tạm');
    } else {
      message.warning('Trình duyệt không hỗ trợ tự sao chép trên HTTP. Hãy chuột phải vào ảnh → Sao chép hình ảnh.');
    }
  };

  const handleClosePreview = () => {
    setCapturePreview(null);
    setCopySuccess(false);
  };

  if (isUnauthorized) {
    return (
      <div style={{ padding: '24px 30px' }}>
        <Alert
          message="Không có quyền truy cập"
          description="Bạn không có quyền xem chi tiết tiền ăn của nhân viên khác."
          type="error"
          showIcon
        />
      </div>
    );
  }

  if (isLoading) {
    return (
      <div className="mad-loading">
        <Spin size="large" />
      </div>
    );
  }

  if (!data) {
    return (
      <div className="mad-loading">
        <div className="mad-empty-state">
          <MinusCircleOutlined style={{ fontSize: 32, marginBottom: 10 }} />
          <div>Không tìm thấy dữ liệu nhân viên</div>
          <Button type="link" onClick={() => navigate(-1)} style={{ marginTop: 6 }}>
            Quay lại danh sách
          </Button>
        </div>
      </div>
    );
  }

  const periodText = `${rangeStart.format('DD/MM/YYYY')} – ${rangeEnd.format('DD/MM/YYYY')}`;
  const generatedAt = dayjs().format('DD/MM/YYYY HH:mm');

  const renderLiveCell = (col, cell, statusInfo) => {
    const isSun = cell.dow === 'CN' || cell.is_sunday;
    const isHol = cell.is_holiday;
    const isAbsent = cell.status === 'absent';
    const rowTotal = (cell.meal_allowance || 0) + (cell.night_allowance || 0);
    const cellStyle = { textAlign: col.align };

    switch (col.id) {
      case 'day':
        return (
          <td key="day" className="mad-td mad-td--day" style={cellStyle}>
            <span className={isSun || isHol ? 'mad-day--accent' : 'mad-day--normal'}>
              {isMultiMonth && cell.work_date ? dayjs(cell.work_date).format('DD/MM') : cell.day}
            </span>
          </td>
        );
      case 'dow':
        return (
          <td key="dow" className="mad-td" style={cellStyle}>
            <span className={isSun ? 'mad-dow mad-dow--sun' : isHol ? 'mad-dow mad-dow--hol' : 'mad-dow'}>
              {cell.dow}
            </span>
          </td>
        );
      case 'shift_code':
        return (
          <td key="shift_code" className="mad-td" style={cellStyle}>
            {cell.shift_code ? (
              <span className={isAbsent ? 'mad-shift mad-shift--absent' : 'mad-shift'}>
                {cell.shift_code}
              </span>
            ) : (
              <span className="mad-dash">–</span>
            )}
          </td>
        );
      case 'check_in':
        return (
          <td key="check_in" className="mad-td mad-td--mono" style={cellStyle}>
            {cell.check_in ? dayjs(cell.check_in).format('HH:mm') : <span className="mad-dash">–</span>}
          </td>
        );
      case 'check_out':
        return (
          <td key="check_out" className="mad-td mad-td--mono" style={cellStyle}>
            {cell.check_out ? dayjs(cell.check_out).format('HH:mm') : <span className="mad-dash">–</span>}
          </td>
        );
      case 'work_hours':
        return (
          <td key="work_hours" className="mad-td mad-td--mono" style={cellStyle}>
            {cell.actual_hours > 0 ? (
              <span className="mad-hours-val">{cell.actual_hours.toFixed(1)}h</span>
            ) : (
              <span className="mad-dash">–</span>
            )}
          </td>
        );
      case 'ot_hours':
        return (
          <td key="ot_hours" className="mad-td mad-td--mono" style={cellStyle}>
            {cell.ot_hours > 0 ? (
              <span className="mad-ot-val">+{cell.ot_hours.toFixed(1)}h</span>
            ) : (
              <span className="mad-dash">–</span>
            )}
          </td>
        );
      case 'meal_count':
        return (
          <td key="meal_count" className="mad-td" style={cellStyle}>
            {cell.meal_count > 0 ? (
              <span className="mad-meal-val">{cell.meal_count}</span>
            ) : (
              <span className="mad-dash">–</span>
            )}
          </td>
        );
      case 'meal_allowance':
        return (
          <td key="meal_allowance" className="mad-td mad-td--amount" style={cellStyle}>
            {cell.meal_allowance > 0 ? (
              <span className="mad-money-val">{cell.meal_allowance.toLocaleString()} đ</span>
            ) : (
              <span className="mad-dash">–</span>
            )}
          </td>
        );
      case 'night_allowance':
        return (
          <td key="night_allowance" className="mad-td mad-td--amount" style={cellStyle}>
            {cell.night_allowance > 0 ? (
              <span className="mad-money-val">{cell.night_allowance.toLocaleString()} đ</span>
            ) : (
              <span className="mad-dash">–</span>
            )}
          </td>
        );
      case 'total_amount':
        return (
          <td key="total_amount" className="mad-td mad-td--amount" style={cellStyle}>
            {rowTotal > 0 ? (
              <span className="mad-money-total">{rowTotal.toLocaleString()} đ</span>
            ) : (
              <span className="mad-dash">–</span>
            )}
          </td>
        );
      case 'status':
        return (
          <td key="status" className="mad-td" style={cellStyle}>
            {statusInfo.tone === 'empty' ? (
              <span className="mad-dash">–</span>
            ) : (
              <span className={`mad-status mad-status--${statusInfo.tone}`}>
                {statusInfo.tone !== 'muted' && <span className="mad-status-dot" aria-hidden="true" />}
                {statusInfo.label}
              </span>
            )}
          </td>
        );
      case 'notes':
        return (
          <td key="notes" className="mad-td mad-td--notes" style={cellStyle} title={cell.notes || ''}>
            {cell.notes || <span className="mad-dash">–</span>}
          </td>
        );
      default:
        return <td key={col.id} className="mad-td" style={cellStyle}>–</td>;
    }
  };

  const renderExportCell = (col, cell, statusInfo) => {
    const isSun = cell.dow === 'CN' || cell.is_sunday;
    const isHol = cell.is_holiday;
    const isAbsent = cell.status === 'absent';
    const rowTotal = (cell.meal_allowance || 0) + (cell.night_allowance || 0);
    const cellStyle = { textAlign: col.align };

    switch (col.id) {
      case 'day':
        return (
          <td key="day" style={cellStyle}>
            <span className={isSun || isHol ? 'es-day-accent' : 'es-day-normal'}>
              {isMultiMonth && cell.work_date ? dayjs(cell.work_date).format('DD/MM') : cell.day}
            </span>
          </td>
        );
      case 'dow':
        return (
          <td key="dow" style={cellStyle}>
            <span className={isSun ? 'es-dow-sun' : isHol ? 'es-dow-hol' : 'es-dow'}>
              {cell.dow}
            </span>
          </td>
        );
      case 'shift_code':
        return (
          <td key="shift_code" style={cellStyle}>
            {cell.shift_code ? (
              <span className={isAbsent ? 'es-shift-absent' : 'es-shift'}>{cell.shift_code}</span>
            ) : (
              <span className="es-dash">–</span>
            )}
          </td>
        );
      case 'check_in':
        return (
          <td key="check_in" className="es-mono" style={cellStyle}>
            {cell.check_in ? dayjs(cell.check_in).format('HH:mm') : <span className="es-dash">–</span>}
          </td>
        );
      case 'check_out':
        return (
          <td key="check_out" className="es-mono" style={cellStyle}>
            {cell.check_out ? dayjs(cell.check_out).format('HH:mm') : <span className="es-dash">–</span>}
          </td>
        );
      case 'work_hours':
        return (
          <td key="work_hours" style={cellStyle}>
            {cell.actual_hours > 0 ? <span className="es-hours">{cell.actual_hours.toFixed(1)}h</span> : <span className="es-dash">–</span>}
          </td>
        );
      case 'ot_hours':
        return (
          <td key="ot_hours" style={cellStyle}>
            {cell.ot_hours > 0 ? <span className="es-ot">+{cell.ot_hours.toFixed(1)}h</span> : <span className="es-dash">–</span>}
          </td>
        );
      case 'meal_count':
        return (
          <td key="meal_count" style={cellStyle}>
            {cell.meal_count > 0 ? <span className="es-meal">{cell.meal_count}</span> : <span className="es-dash">–</span>}
          </td>
        );
      case 'meal_allowance':
        return (
          <td key="meal_allowance" style={cellStyle}>
            {cell.meal_allowance > 0 ? <span className="es-money">{cell.meal_allowance.toLocaleString()} đ</span> : <span className="es-dash">–</span>}
          </td>
        );
      case 'night_allowance':
        return (
          <td key="night_allowance" style={cellStyle}>
            {cell.night_allowance > 0 ? <span className="es-money">{cell.night_allowance.toLocaleString()} đ</span> : <span className="es-dash">–</span>}
          </td>
        );
      case 'total_amount':
        return (
          <td key="total_amount" style={cellStyle}>
            {rowTotal > 0 ? <span className="es-money-total">{rowTotal.toLocaleString()} đ</span> : <span className="es-dash">–</span>}
          </td>
        );
      case 'status':
        return (
          <td key="status" style={cellStyle}>
            {statusInfo.tone === 'empty' ? (
              <span className="es-dash">–</span>
            ) : (
              <span className={`es-status es-st-${statusInfo.tone}`}>{statusInfo.label}</span>
            )}
          </td>
        );
      case 'notes':
        return (
          <td key="notes" className="es-notes" style={cellStyle}>
            {cell.notes || <span className="es-dash">–</span>}
          </td>
        );
      default:
        return <td key={col.id} style={cellStyle}>–</td>;
    }
  };

  const renderFooterCell = (col, idx, isExport = false) => {
    const style = { textAlign: col.align };
    const hasDayCol = visibleColumns.some((c) => c.id === 'day');
    const isFirstCol = idx === 0;
    const dashCls = isExport ? 'es-dash' : 'mad-dash';

    if (col.id === 'day' || (!hasDayCol && isFirstCol)) {
      return (
        <td key="tot-day" className={isExport ? '' : 'mad-td mad-footer-title'} style={style}>
          TỔNG
        </td>
      );
    }

    switch (col.id) {
      case 'dow':
        return (
          <td key="tot-dow" className={isExport ? '' : 'mad-td mad-footer-muted'} style={style}>
            {displayDays.length} ngày
          </td>
        );
      case 'shift_code':
      case 'check_in':
      case 'check_out':
      case 'notes':
        return (
          <td key={`tot-${col.id}`} className={isExport ? dashCls : 'mad-td mad-dash'} style={style}>
            –
          </td>
        );
      case 'work_hours':
        return (
          <td key="tot-work_hours" className={isExport ? '' : 'mad-td mad-footer-val'} style={style}>
            {totals.totalHours.toFixed(1)}h
          </td>
        );
      case 'ot_hours':
        return (
          <td key="tot-ot_hours" className={isExport ? '' : 'mad-td mad-footer-val'} style={style}>
            {totals.totalOt > 0 ? `+${totals.totalOt.toFixed(1)}h` : '–'}
          </td>
        );
      case 'meal_count':
        return (
          <td key="tot-meal_count" className={isExport ? '' : 'mad-td mad-footer-val'} style={style}>
            {totals.totalMeals}
          </td>
        );
      case 'meal_allowance':
        return (
          <td key="tot-meal_allowance" className={isExport ? '' : 'mad-td mad-td--amount mad-footer-val'} style={style}>
            {totals.totalMealAllowance.toLocaleString()} đ
          </td>
        );
      case 'night_allowance':
        return (
          <td key="tot-night_allowance" className={isExport ? '' : 'mad-td mad-td--amount mad-footer-val'} style={style}>
            {totals.totalNightAllowance > 0 ? `${totals.totalNightAllowance.toLocaleString()} đ` : '–'}
          </td>
        );
      case 'total_amount':
        return (
          <td
            key="tot-total_amount"
            className={isExport ? 'es-foot-total' : 'mad-td mad-td--amount mad-footer-total'}
            style={style}
          >
            {totals.grandTotal.toLocaleString()} đ
          </td>
        );
      case 'status':
        return (
          <td key="tot-status" className={isExport ? '' : 'mad-td mad-footer-muted'} style={style}>
            {totals.workedDays} ngày công
          </td>
        );
      default:
        return <td key={`tot-${col.id}`} className={isExport ? dashCls : 'mad-td mad-dash'} style={style}>–</td>;
    }
  };

  return (
    <div className={`mad-page ${isExpanded ? 'mad-page--expanded' : ''}`}>
      {/* ─── TOP ACTION BAR ───────────────────────────────────────── */}
      <div className="mad-topbar">
        <div className="mad-topbar-left">
          <Button
            icon={<ArrowLeftOutlined />}
            onClick={() => (isExpanded ? setIsExpanded(false) : navigate(-1))}
            className="mad-btn"
          >
            {isExpanded ? 'Đóng phóng to' : 'Quay lại'}
          </Button>
          <div className="mad-breadcrumb">
            <span className="mad-breadcrumb-link" onClick={() => navigate('/meal-allowance')}>
              Tiền ăn
            </span>
            <span className="mad-breadcrumb-sep">/</span>
            <span className="mad-breadcrumb-curr">{data.full_name}</span>
          </div>
        </div>

        <div className="mad-top-actions">
          <Button
            icon={<SettingOutlined />}
            onClick={() => setIsColModalOpen(true)}
            className="mad-btn"
          >
            Tùy chỉnh cột
          </Button>

          <Button
            icon={isExpanded ? <FullscreenExitOutlined /> : <FullscreenOutlined />}
            onClick={toggleExpand}
            className={`mad-btn ${isExpanded ? 'mad-btn--active' : ''}`}
            title={isExpanded ? 'Thu nhỏ (Esc)' : 'Phóng to toàn màn hình'}
          >
            {isExpanded ? 'Thu nhỏ (Esc)' : 'Phóng to'}
          </Button>

          <Button
            type="primary"
            icon={<CameraOutlined />}
            loading={isCapturing}
            onClick={handleCaptureScreenshot}
            className="mad-btn-primary"
          >
            {isCapturing ? 'Đang tạo ảnh…' : 'Chụp ảnh bảng'}
          </Button>
        </div>
      </div>

      {/* ─── UNIFIED STATEMENT SHEET (CLEAN SWISS LEDGER) ─────────── */}
      <div className="mad-sheet">
        {/* Letterhead + Employee Identity */}
        <div className="mad-sheet-head">
          <div className="mad-sheet-identity">
            <div className="mad-sheet-brand">Công ty TNHH Hiệp Lợi · Bảng kê chấm công &amp; tiền ăn</div>
            <div className="mad-emp-line">
              <h1 className="mad-emp-name">{data.full_name}</h1>
              <span className="mad-emp-meta">Mã NV <b>#{data.employee_code}</b></span>
              <span className="mad-dot-sep" aria-hidden="true">·</span>
              <span className="mad-emp-meta">{data.department || 'Nhân viên'}</span>
            </div>
          </div>

          <div className="mad-sheet-period">
            <div className="mad-period-label">Kỳ chấm công</div>
            <div className="mad-period-value">{periodText}</div>
            {nightRate > 0 && (
              <div className="mad-period-sub">Mức PC đêm: {nightRate.toLocaleString()} đ/ca</div>
            )}
          </div>
        </div>

        {/* Single Streamlined Summary Strip (replaces 3x redundant headers & rainbow KPI cards) */}
        <div className="mad-summary-strip">
          <div className="mad-metric">
            <span className="mad-metric-label">Ngày công &amp; giờ làm</span>
            <span className="mad-metric-value">{totals.workedDays} ngày</span>
            <span className="mad-metric-sub">
              {totals.totalHours.toFixed(1)}h làm{totals.totalOt > 0 ? ` · +${totals.totalOt.toFixed(1)}h tăng ca` : ''}
            </span>
          </div>

          <div className="mad-metric">
            <span className="mad-metric-label">Tiền ăn</span>
            <span className="mad-metric-value">{totals.totalMealAllowance.toLocaleString()} đ</span>
            <span className="mad-metric-sub">{totals.totalMeals} phần cơm</span>
          </div>

          <div className="mad-metric">
            <span className="mad-metric-label">Phụ cấp ca đêm</span>
            <span className={`mad-metric-value ${totals.totalNightAllowance === 0 ? 'mad-metric-value--muted' : ''}`}>
              {totals.totalNightAllowance.toLocaleString()} đ
            </span>
            <span className="mad-metric-sub">
              {nightRate > 0 ? `${nightRate.toLocaleString()} đ/ca` : 'Không áp dụng'}
            </span>
          </div>

          <div className="mad-metric mad-metric--highlight">
            <span className="mad-metric-label">Tổng thực nhận</span>
            <span className="mad-metric-value mad-metric-value--accent">
              {totals.grandTotal.toLocaleString()} đ
            </span>
            <span className="mad-metric-sub">Tiền ăn + Phụ cấp ca đêm</span>
          </div>
        </div>

        {/* Clean Accounting Table */}
        <div className="mad-table-scroll">
          <table className="mad-table">
            <thead>
              <tr>
                {visibleColumns.map((col) => (
                  <th
                    key={col.id}
                    className="mad-th"
                    style={{ textAlign: col.align, minWidth: col.width }}
                  >
                    {col.label}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {displayDays.map((cell, idx) => {
                const isSun = cell.dow === 'CN' || cell.is_sunday;
                const isHol = cell.is_holiday;
                const statusInfo = resolveCellStatus(cell);

                let rowClass = 'mad-row';
                if ((isSun || isHol) && !statusInfo.hasWorked) {
                  rowClass += ' mad-row--rest';
                } else if (idx % 2 === 1) {
                  rowClass += ' mad-row--alt';
                }

                return (
                  <tr key={cell.work_date || cell.day} className={rowClass}>
                    {visibleColumns.map((col) => renderLiveCell(col, cell, statusInfo))}
                  </tr>
                );
              })}
            </tbody>
            <tfoot>
              <tr className="mad-row mad-row--footer">
                {visibleColumns.map((col, idx) => renderFooterCell(col, idx, false))}
              </tr>
            </tfoot>
          </table>
        </div>

        <div className="mad-sheet-footnote">
          Ca tiêu chuẩn làm đủ giờ mặc định 8h; tăng ca sau ca làm tròn mốc 30 phút. Phụ cấp ca đêm tính theo mức cấu hình.
        </div>
      </div>

      {/* ─── DEDICATED OFFSCREEN STATEMENT FOR CLEAN EMPLOYEE PNG CAPTURE ── */}
      <div className="mad-export-host" aria-hidden="true">
        <div ref={exportSheetRef} className="es-root" style={{ width: exportWidth }}>
          <div className="es-header">
            <div>
              <div className="es-company">Công ty TNHH Hiệp Lợi</div>
              <div className="es-doc-title">Phiếu chi tiết chấm công &amp; tiền ăn</div>
            </div>
            <div className="es-period-box">
              <div className="es-period-label">Kỳ chấm công</div>
              <div className="es-period-val">{periodText}</div>
            </div>
          </div>

          <div className="es-meta-bar">
            <div>
              <div className="es-emp-name">{data.full_name}</div>
              <div className="es-emp-sub">
                Mã NV: <b>#{data.employee_code}</b> &nbsp;·&nbsp; Bộ phận: <b>{data.department || 'Nhân viên'}</b>
                {nightRate > 0 && (
                  <>
                    &nbsp;·&nbsp; PC đêm: <b>{nightRate.toLocaleString()} đ/ca</b>
                  </>
                )}
              </div>
            </div>

            <div className="es-summary">
              <div className="es-sum-item">
                <div className="es-sum-label">Ngày công</div>
                <div className="es-sum-val">{totals.workedDays} ngày</div>
              </div>
              <div className="es-sum-item">
                <div className="es-sum-label">Số bữa</div>
                <div className="es-sum-val">{totals.totalMeals} bữa</div>
              </div>
              {totals.totalNightAllowance > 0 && (
                <div className="es-sum-item">
                  <div className="es-sum-label">PC đêm</div>
                  <div className="es-sum-val">{totals.totalNightAllowance.toLocaleString()} đ</div>
                </div>
              )}
              <div className="es-sum-item">
                <div className="es-sum-label">Tổng thực nhận</div>
                <div className="es-sum-val">{totals.grandTotal.toLocaleString()} đ</div>
              </div>
            </div>
          </div>

          <table className="es-table">
            <thead>
              <tr>
                {visibleColumns.map((col) => (
                  <th key={col.id} style={{ textAlign: col.align }}>
                    {col.label}
                  </th>
                ))}
              </tr>
            </thead>
            <tbody>
              {displayDays.map((cell, idx) => {
                const isSun = cell.dow === 'CN' || cell.is_sunday;
                const isHol = cell.is_holiday;
                const statusInfo = resolveCellStatus(cell);
                const cls = (isSun || isHol) && !statusInfo.hasWorked
                  ? 'es-row-rest'
                  : idx % 2 === 1
                    ? 'es-row-alt'
                    : '';

                return (
                  <tr key={cell.work_date || cell.day} className={cls}>
                    {visibleColumns.map((col) => renderExportCell(col, cell, statusInfo))}
                  </tr>
                );
              })}
            </tbody>
            <tfoot>
              <tr>
                {visibleColumns.map((col, idx) => renderFooterCell(col, idx, true))}
              </tr>
            </tfoot>
          </table>

          <div className="es-footer">
            <span>Ca tiêu chuẩn đủ giờ tính 8h · Tăng ca làm tròn mốc 30 phút</span>
            <span>Xuất ngày {generatedAt}</span>
          </div>
        </div>
      </div>

      {/* ─── MODAL: CAPTURE PREVIEW (FOR ZALO / DOWNLOAD) ─────────── */}
      <Modal
        title="Ảnh phiếu tiền ăn gửi nhân viên"
        open={!!capturePreview}
        onCancel={handleClosePreview}
        width={900}
        centered
        className="mad-preview-modal"
        footer={[
          <Button key="close" onClick={handleClosePreview}>
            Đóng
          </Button>,
          canUseClipboard && (
            <Button
              key="copy"
              icon={copySuccess ? <CheckOutlined /> : <CopyOutlined />}
              onClick={handleCopyAgain}
            >
              {copySuccess ? 'Đã sao chép' : 'Sao chép ảnh'}
            </Button>
          ),
          <Button
            key="download"
            type="primary"
            icon={<DownloadOutlined />}
            className="mad-btn-primary"
            onClick={() => capturePreview && triggerDownload(capturePreview.url, capturePreview.filename)}
          >
            Tải ảnh PNG
          </Button>,
        ].filter(Boolean)}
      >
        {capturePreview && (
          <div className="mad-preview-body">
            <div className={`mad-preview-hint ${capturePreview.copied ? 'mad-preview-hint--ok' : ''}`}>
              {capturePreview.copied
                ? 'Ảnh đã được tự động sao chép — bạn có thể dán (Ctrl+V) gửi Zalo cho nhân viên ngay.'
                : 'Kết nối HTTP không cho phép tự sao chép — bấm chuột phải vào ảnh chọn “Sao chép hình ảnh” để dán vào Zalo, hoặc bấm “Tải ảnh PNG”.'}
            </div>
            <div className="mad-preview-frame">
              <img
                src={capturePreview.url}
                alt={`Phiếu chi tiết chấm công và tiền ăn của ${data.full_name}`}
                className="mad-preview-img"
              />
            </div>
          </div>
        )}
      </Modal>

      {/* ─── MODAL: CUSTOMIZE COLUMNS ─────────────────────────────── */}
      <Modal
        title={
          <div className="mad-modal-title">
            <SettingOutlined style={{ color: '#1E3A8A' }} />
            <span>Tùy chỉnh cột hiển thị &amp; thứ tự</span>
          </div>
        }
        open={isColModalOpen}
        onCancel={() => setIsColModalOpen(false)}
        footer={[
          <Button key="reset" icon={<ReloadOutlined />} onClick={handleResetColumns} className="mad-modal-btn-reset">
            Mặc định ban đầu
          </Button>,
          <Button key="close" type="primary" onClick={() => setIsColModalOpen(false)} className="mad-btn-primary">
            Hoàn tất
          </Button>,
        ]}
        width={460}
        className="mad-col-modal"
      >
        <div className="mad-modal-toolbar">
          <span className="mad-modal-count">
            Đang hiển thị <b>{visibleColumns.length}</b>/{columns.length} cột
          </span>
          <Space size="small">
            <Button size="small" onClick={() => handleSelectAllColumns(true)}>Hiện tất cả</Button>
            <Button size="small" onClick={() => handleSelectAllColumns(false)}>Ẩn tất cả</Button>
          </Space>
        </div>

        <div className="mad-col-list">
          {columns.map((col, index) => (
            <div key={col.id} className="mad-col-item">
              <Checkbox
                checked={col.visible}
                onChange={() => handleToggleColumn(col.id)}
              >
                <span className={`mad-col-name ${!col.visible ? 'mad-col-name--dim' : ''}`}>
                  {col.label}
                </span>
              </Checkbox>

              <div className="mad-col-actions">
                <Button
                  size="small"
                  type="text"
                  icon={<ArrowUpOutlined />}
                  disabled={index === 0}
                  onClick={() => handleMoveColumn(index, -1)}
                  aria-label={`Di chuyển cột ${col.label} lên`}
                  title="Di chuyển lên"
                />
                <Button
                  size="small"
                  type="text"
                  icon={<ArrowDownOutlined />}
                  disabled={index === columns.length - 1}
                  onClick={() => handleMoveColumn(index, 1)}
                  aria-label={`Di chuyển cột ${col.label} xuống`}
                  title="Di chuyển xuống"
                />
                <Button
                  size="small"
                  type="text"
                  icon={col.visible ? <EyeOutlined style={{ color: '#1E3A8A' }} /> : <EyeInvisibleOutlined style={{ color: '#94A3B8' }} />}
                  onClick={() => handleToggleColumn(col.id)}
                  aria-label={col.visible ? `Ẩn cột ${col.label}` : `Hiện cột ${col.label}`}
                  title={col.visible ? 'Ẩn' : 'Hiện'}
                />
              </div>
            </div>
          ))}
        </div>
      </Modal>
    </div>
  );
}
