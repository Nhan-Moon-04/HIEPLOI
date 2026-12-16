import { useState, useMemo } from 'react';
import { DatePicker, Select, Input, Spin, Tooltip, Button, message } from 'antd';
import {
  ClockCircleOutlined,
  DownloadOutlined,
  CalendarOutlined,
  TeamOutlined,
  CheckCircleOutlined,
  CloseCircleOutlined,
  WarningOutlined,
  UserOutlined,
  HistoryOutlined,
  SearchOutlined,
  CloseOutlined,
} from '@ant-design/icons';
import { useQuery } from '@tanstack/react-query';
import dayjs from 'dayjs';
import api from '../api/client';
import AttendanceDetailModal from '../components/Attendance/AttendanceDetailModal';
import ForgotScanModal from '../components/Attendance/ForgotScanModal';
import FixedScansModal from '../components/Attendance/FixedScansModal';
import useAuthStore from '../stores/authStore';
import useMonthStore from '../stores/monthStore';

const { RangePicker } = DatePicker;

const DOW_VN = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

const normalizeSearchText = (str) =>
  String(str || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/đ/g, 'd')
    .replace(/Đ/g, 'D')
    .toLowerCase();

const STATUS_MAP = {
  full:        { label: 'Đủ giờ',   icon: '✓' },
  early_leave: { label: 'Về sớm',   icon: '↙' },
  short:       { label: 'Thiếu giờ',icon: '!' },
  absent:      { label: 'Vắng',     icon: 'N' },
  forgot_scan: { label: 'Quên quẹt',icon: 'Q' },
  holiday:     { label: 'Ngày lễ',  icon: 'H' },
  off:         { label: 'Nghỉ',     icon: '–' },
  no_data:     { label: '',         icon: '' },
};

export default function Attendance() {
  const { user } = useAuthStore();
  const isWorker = user?.role === 'worker';
  const { monthKey, setMonthKey } = useMonthStore();
  const [dateRange, setDateRange] = useState(null);
  const [dept, setDept] = useState(null);
  const [searchTerm, setSearchTerm] = useState('');
  const [selectedRow, setSelectedRow] = useState(null);
  const [forgotModalVisible, setForgotModalVisible] = useState(false);
  const [fixedModalVisible, setFixedModalVisible] = useState(false);
  const [exporting, setExporting] = useState(false);

  const startDateStr = dateRange?.[0]?.format('YYYY-MM-DD');
  const endDateStr = dateRange?.[1]?.format('YYYY-MM-DD');

  const { data: att, isLoading, refetch } = useQuery({
    queryKey: ['attendance', monthKey, dept, startDateStr || null, endDateStr || null],
    queryFn: () =>
      api.get('/attendance', {
        params: {
          month_key: monthKey,
          department: dept || undefined,
          start_date: startDateStr,
          end_date: endDateStr,
        },
      }).then((r) => r.data),
  });

  const { data: departments = [] } = useQuery({
    queryKey: ['departments'],
    queryFn: () => api.get('/employees/departments').then((r) => r.data),
    enabled: !isWorker,
  });

  const s = att || { rows: [], days_in_month: 30 };

  const activeStart = dateRange?.[0] || dayjs(`${monthKey}-01`);
  const activeEnd = dateRange?.[1] || dayjs(`${monthKey}-01`).endOf('month');
  const activeStartStr = activeStart.format('YYYY-MM-DD');
  const activeEndStr = activeEnd.format('YYYY-MM-DD');
  const isCrossMonth = activeStart.format('YYYY-MM') !== activeEnd.format('YYYY-MM');

  const days = useMemo(() => {
    const start = dayjs(activeStartStr);
    const end = dayjs(activeEndStr);
    const total = end.diff(start, 'day') + 1;
    if (total <= 0) return [];
    return Array.from({ length: total }, (_, i) => {
      const d = start.add(i, 'day');
      return {
        dateStr: d.format('YYYY-MM-DD'),
        label: isCrossMonth ? d.format('DD/MM') : String(d.date()),
        fallbackDow: DOW_VN[(d.day() + 6) % 7],
      };
    });
  }, [activeStartStr, activeEndStr, isCrossMonth]);

  const rangePresets = useMemo(() => {
    const monthStart = dayjs(`${monthKey}-01`);
    const monthEnd = monthStart.endOf('month');
    const prevMonth = dayjs().subtract(1, 'month');
    return [
      { label: 'Đợt 1 (1–15)', value: [monthStart, monthStart.add(14, 'day')] },
      { label: 'Đợt 2 (16–cuối)', value: [monthStart.add(15, 'day'), monthEnd] },
      { label: 'Cả tháng', value: [monthStart, monthEnd] },
      { label: '7 ngày gần nhất', value: [dayjs().subtract(6, 'day'), dayjs()] },
      { label: 'Tháng trước', value: [prevMonth.startOf('month'), prevMonth.endOf('month')] },
    ];
  }, [monthKey]);

  const [quickIssue, setQuickIssue] = useState('all'); // all | forgot | absent | early

  const filteredRows = useMemo(() => {
    const rows = s.rows || [];
    const tokens = normalizeSearchText(searchTerm).trim().split(/\s+/).filter(Boolean);
    return rows.filter((row) => {
      if (quickIssue === 'forgot' && !(row.summary?.total_forgot_scan > 0)) return false;
      if (quickIssue === 'absent' && !(row.summary?.total_absent > 0)) return false;
      if (quickIssue === 'early' && !(row.summary?.total_early_leave > 0)) return false;
      if (tokens.length === 0) return true;
      const haystack = normalizeSearchText(
        `${row.employee_code || ''} ${row.full_name || ''} ${row.default_shift_code || ''} ${row.department || ''}`
      );
      return tokens.every((token) => haystack.includes(token));
    });
  }, [s.rows, searchTerm, quickIssue]);

  const firstRowDayMap = useMemo(() => {
    const map = new Map();
    for (const cell of (s.rows?.[0]?.days || [])) {
      map.set(cell.work_date, cell);
    }
    return map;
  }, [s.rows]);

  const rowCellMaps = useMemo(() => {
    const map = new Map();
    for (const row of filteredRows) {
      const cellMap = new Map();
      for (const cell of (row.days || [])) {
        cellMap.set(cell.work_date, cell);
      }
      map.set(row.employee_id, cellMap);
    }
    return map;
  }, [filteredRows]);

  const { totalPresent, totalAbsent, totalEarly, totalForgot } = useMemo(() => {
    let present = 0;
    let absent = 0;
    let early = 0;
    let forgot = 0;
    for (const r of filteredRows) {
      present += r.summary?.total_present || 0;
      absent += r.summary?.total_absent || 0;
      early += r.summary?.total_early_leave || 0;
      forgot += r.summary?.total_forgot_scan || 0;
    }
    return { totalPresent: present, totalAbsent: absent, totalEarly: early, totalForgot: forgot };
  }, [filteredRows]);

  const totalRows = s.rows?.length || 0;
  const isSearchActive = searchTerm.trim().length > 0;
  const hasActiveFilters = Boolean(dateRange || dept || isSearchActive || quickIssue !== 'all');

  const periodLabel = dateRange?.[0] && dateRange?.[1]
    ? dateRange[0].year() === dateRange[1].year()
      ? `${dateRange[0].format('DD/MM')} – ${dateRange[1].format('DD/MM/YYYY')}`
      : `${dateRange[0].format('DD/MM/YYYY')} – ${dateRange[1].format('DD/MM/YYYY')}`
    : `Tháng ${dayjs(`${monthKey}-01`).format('MM/YYYY')}`;

  const handleExportExcel = async () => {
    setExporting(true);
    try {
      const response = await api.get('/attendance/export', {
        params: {
          month_key: monthKey,
          department: dept || undefined,
          start_date: startDateStr,
          end_date: endDateStr,
          search: searchTerm.trim() || undefined,
        },
        responseType: 'blob',
      });
      const url = window.URL.createObjectURL(new Blob([response.data]));
      const link = document.createElement('a');
      link.href = url;
      const periodSlug = startDateStr && endDateStr ? `${startDateStr}_${endDateStr}` : monthKey;
      link.setAttribute('download', `cham_cong_${periodSlug}${dept ? `_${dept}` : ''}.xlsx`);
      document.body.appendChild(link);
      link.click();
      link.remove();
      window.URL.revokeObjectURL(url);
      message.success('Đã xuất bảng chấm công Excel');
    } catch (error) {
      message.error(error.response?.data?.detail || 'Lỗi khi xuất file Excel chấm công');
    } finally {
      setExporting(false);
    }
  };

  const renderCell = (cell) => {
    if (cell.status === 'no_data') return <span className="ma-cell-dot">·</span>;

    const label = cell.check_in
      ? dayjs(cell.check_in).format('HH:mm')
      : (STATUS_MAP[cell.status]?.icon || '');

    return (
      <Tooltip
        title={
          <div className="att-tooltip">
            <div className="att-tooltip-hd">
              <span className="att-tooltip-code">{cell.shift_code}</span>
              <span className="att-tooltip-name">{cell.shift_name}</span>
            </div>
            {cell.shift_start && (
              <div className="att-tooltip-row">Ca: {cell.shift_start} – {cell.shift_end}</div>
            )}
            {cell.check_in && (
              <div className="att-tooltip-row">Vào: <b>{dayjs(cell.check_in).format('HH:mm')}</b></div>
            )}
            {cell.check_out && (
              <div className="att-tooltip-row">Ra: <b>{dayjs(cell.check_out).format('HH:mm')}</b></div>
            )}
            {cell.actual_hours > 0 && (
              <div className="att-tooltip-row">Thực: <b>{cell.actual_hours}h</b></div>
            )}
            {cell.deviation !== 0 && cell.deviation != null && (
              <div className="att-tooltip-row">Chênh: {cell.deviation > 0 ? '+' : ''}{cell.deviation}h</div>
            )}
            {cell.notes && <div className="att-tooltip-note">{cell.notes}</div>}
          </div>
        }
        mouseEnterDelay={0.15}
      >
        <div className={`att-cell att-cell--${cell.status}`}>{label}</div>
      </Tooltip>
    );
  };

  return (
    <div className="att-page">
      {/* Title bar */}
      <div className="emp-titlebar">
        <div className="emp-titlebar-left">
          <h2 className="emp-title">Bảng chấm công</h2>
          <div className="emp-stats">
            <div className="emp-stat-chip">
              <CalendarOutlined style={{ fontSize: 10 }} aria-hidden="true" />
              {periodLabel}
            </div>
            <div className="emp-stat-chip">
              <UserOutlined style={{ fontSize: 10 }} aria-hidden="true" />
              <strong>{filteredRows.length}</strong>
              {isSearchActive && filteredRows.length !== totalRows ? ` / ${totalRows}` : ''} nhân viên
            </div>
            <div className="emp-stat-chip">
              <span className="emp-stat-dot emp-stat-dot--green" />
              Ngày công <strong>{totalPresent}</strong>
            </div>
            {totalAbsent > 0 && (
              <div className="emp-stat-chip">
                <span className="emp-stat-dot emp-stat-dot--red" />
                Vắng <strong>{totalAbsent}</strong>
              </div>
            )}
          </div>
        </div>
        {!isWorker && (
          <div style={{ display: 'flex', gap: 8, flexWrap: 'wrap' }}>
            <Button
              icon={<WarningOutlined />}
              onClick={() => setForgotModalVisible(true)}
              style={totalForgot > 0 ? { borderColor: 'var(--hl-orange)', color: 'var(--hl-orange)', background: 'var(--hl-orange-light)' } : undefined}
            >
              Quên quẹt thẻ{totalForgot > 0 ? ` (${totalForgot})` : ''}
            </Button>
            <Button
              icon={<HistoryOutlined />}
              onClick={() => setFixedModalVisible(true)}
            >
              Lịch sử sửa
            </Button>
            <Button
              icon={<DownloadOutlined />}
              type="primary"
              loading={exporting}
              onClick={handleExportExcel}
            >
              Xuất Excel
            </Button>
          </div>
        )}
      </div>

      {/* Filter bar */}
      <div className="emp-filterbar">
        <DatePicker
          picker="month"
          allowClear={false}
          aria-label="Chọn tháng chấm công"
          value={dayjs(`${monthKey}-01`)}
          onChange={(d) => {
            if (d) {
              setMonthKey(d.format('YYYY-MM'));
              setDateRange(null);
            }
          }}
          format="[Tháng] MM/YYYY"
          style={{ width: 155 }}
          size="middle"
        />
        <RangePicker
          aria-label="Chọn khoảng ngày chấm công"
          value={dateRange}
          presets={rangePresets}
          onChange={(dates) => {
            if (dates?.[0] && dates?.[1]) {
              setDateRange(dates);
              setMonthKey(dates[0].format('YYYY-MM'));
            } else {
              setDateRange(null);
            }
          }}
          format="DD/MM/YYYY"
          placeholder={['Từ ngày', 'Đến ngày']}
          allowClear
          style={{ width: 240 }}
          size="middle"
        />
        {!isWorker && (
          <>
            <Select
              placeholder="Bộ phận"
              aria-label="Lọc theo bộ phận"
              allowClear
              style={{ width: 160 }}
              value={dept}
              onChange={setDept}
              options={departments.map((d) => ({ value: d, label: d }))}
              suffixIcon={<TeamOutlined style={{ color: '#9ca3af' }} aria-hidden="true" />}
              size="middle"
            />
            <Input
              placeholder="Tìm mã NV, họ tên, ca…"
              aria-label="Tìm kiếm nhân viên theo mã, họ tên, ca hoặc bộ phận"
              allowClear
              value={searchTerm}
              onChange={(e) => setSearchTerm(e.target.value)}
              prefix={<SearchOutlined style={{ color: '#9ca3af' }} aria-hidden="true" />}
              style={{ width: 230 }}
              size="middle"
            />
          </>
        )}
        {!isWorker && (
          <div className="hl-pill-group" style={{ marginLeft: 'auto' }}>
            {[
              { value: 'all', label: 'Tất cả' },
              { value: 'forgot', label: 'Có quên quẹt' },
              { value: 'absent', label: 'Có vắng' },
              { value: 'early', label: 'Có về sớm' },
            ].map((opt) => (
              <button
                key={opt.value}
                type="button"
                className={`hl-pill${quickIssue === opt.value ? ' hl-pill--active' : ''}`}
                onClick={() => setQuickIssue(opt.value)}
              >
                {opt.label}
              </button>
            ))}
          </div>
        )}
        {hasActiveFilters && (
          <Button
            size="middle"
            icon={<CloseOutlined />}
            onClick={() => {
              setDateRange(null);
              setDept(null);
              setSearchTerm('');
              setQuickIssue('all');
            }}
          >
            Xóa lọc
          </Button>
        )}
      </div>

      {/* KPI row */}
      <div className="att-kpi-row">
        <div className="att-kpi-card att-kpi--blue">
          <ClockCircleOutlined className="att-kpi-icon" aria-hidden="true" />
          <div>
            <div className="att-kpi-label">NHÂN VIÊN</div>
            <div className="att-kpi-value">
              {filteredRows.length}
              {isSearchActive && filteredRows.length !== totalRows && (
                <span className="att-kpi-sub"> / {totalRows}</span>
              )}
            </div>
          </div>
        </div>
        <div className="att-kpi-card att-kpi--green">
          <CheckCircleOutlined className="att-kpi-icon" aria-hidden="true" />
          <div>
            <div className="att-kpi-label">TỔNG NGÀY CÔNG</div>
            <div className="att-kpi-value">{totalPresent}</div>
          </div>
        </div>
        <div className="att-kpi-card att-kpi--red">
          <CloseCircleOutlined className="att-kpi-icon" aria-hidden="true" />
          <div>
            <div className="att-kpi-label">TỔNG NGÀY VẮNG</div>
            <div className="att-kpi-value">{totalAbsent}</div>
          </div>
        </div>
        <div className="att-kpi-card att-kpi--orange">
          <WarningOutlined className="att-kpi-icon" aria-hidden="true" />
          <div>
            <div className="att-kpi-label">VỀ SỚM / THIẾU GIỜ</div>
            <div className="att-kpi-value">{totalEarly}</div>
          </div>
        </div>
      </div>

      {/* Attendance table */}
      <div className="ma-table-card">
        {isLoading ? (
          <div className="ma-loading"><Spin size="large" /></div>
        ) : (
          <div className="ma-scroll">
            <table className="ma-table">
              <thead>
                <tr>
                  <th className="ma-th ma-th--s0">Mã</th>
                  <th className="ma-th ma-th--s1">Họ tên</th>
                  <th className="ma-th ma-th--s2">Ca</th>
                  {days.map((d) => {
                    const cell = firstRowDayMap.get(d.dateStr);
                    const dow = cell?.dow || d.fallbackDow;
                    return (
                      <th
                        key={d.dateStr}
                        className={`ma-th ma-th--day${isCrossMonth ? ' ma-th--day-wide' : ''}${cell?.is_holiday ? ' ma-th--hol' : dow === 'CN' ? ' ma-th--sun' : ''}`}
                      >
                        <div className="ma-th-num">{d.label}</div>
                        <div className="ma-th-dow">{dow}</div>
                      </th>
                    );
                  })}
                  <th className="ma-th ma-th--sum att-sum--green">Có</th>
                  <th className="ma-th ma-th--sum att-sum--red">Vắng</th>
                  <th className="ma-th ma-th--sum att-sum--orange">Quên</th>
                  <th className="ma-th ma-th--sum att-sum--amber">V.Sớm</th>
                </tr>
              </thead>
              <tbody>
                {filteredRows.map((row, idx) => {
                  const cellMap = rowCellMaps.get(row.employee_id);
                  return (
                    <tr key={row.employee_id} className={idx % 2 === 1 ? 'ma-row--alt' : ''}>
                      <td className="ma-td ma-td--s0 ma-td--code">{row.employee_code}</td>
                      <td className="ma-td ma-td--s1">
                        <div
                          className="ma-name-cell"
                          onClick={() => setSelectedRow(row)}
                          style={{ cursor: 'pointer' }}
                        >
                          <div className="ma-avatar">{(row.full_name || '?')[0].toUpperCase()}</div>
                          <span className="ma-name-text">{row.full_name}</span>
                        </div>
                      </td>
                      <td className="ma-td ma-td--s2">
                        <span className="att-shift-badge">{row.default_shift_code || '–'}</span>
                      </td>
                      {days.map((d) => {
                        const cell = cellMap?.get(d.dateStr);
                        return (
                          <td key={d.dateStr} className="ma-td ma-td--cell">
                            {cell ? renderCell(cell) : <span className="ma-cell-dot">·</span>}
                          </td>
                        );
                      })}
                      <td className="ma-td ma-td--sum att-td--green">{row.summary?.total_present || 0}</td>
                      <td className="ma-td ma-td--sum att-td--red">{row.summary?.total_absent || 0}</td>
                      <td className="ma-td ma-td--sum att-td--orange">{row.summary?.total_forgot_scan || 0}</td>
                      <td className="ma-td ma-td--sum att-td--amber">{row.summary?.total_early_leave || 0}</td>
                    </tr>
                  );
                })}
                {filteredRows.length === 0 && (
                  <tr>
                    <td colSpan={3 + days.length + 4} className="ma-empty">
                      {isSearchActive && totalRows > 0
                        ? `Không tìm thấy nhân viên phù hợp với “${searchTerm.trim()}”`
                        : 'Không có dữ liệu'}
                    </td>
                  </tr>
                )}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {/* Legend */}
      <div className="att-legend">
        {Object.entries(STATUS_MAP)
          .filter(([k]) => k !== 'no_data')
          .map(([key, st]) => (
            <div key={key} className="att-legend-item">
              <span className={`att-cell att-cell--${key} att-cell--sm`}>{st.icon}</span>
              <span className="att-legend-label">{st.label}</span>
            </div>
          ))}
        <div className="att-legend-hint">* Về sớm &gt; 15p = cảnh báo &nbsp;·&nbsp; Click tên NV để xem chi tiết</div>
      </div>

      <AttendanceDetailModal
        visible={!!selectedRow}
        onClose={() => setSelectedRow(null)}
        data={selectedRow}
      />
      <ForgotScanModal
        visible={forgotModalVisible}
        onClose={() => setForgotModalVisible(false)}
        monthKey={monthKey}
        onSaveSuccess={refetch}
      />
      <FixedScansModal
        visible={fixedModalVisible}
        onClose={() => setFixedModalVisible(false)}
        monthKey={monthKey}
        onSaveSuccess={refetch}
      />
    </div>
  );
}
