import React, { useState, useMemo } from 'react';
import { DatePicker, Select, Spin, Tooltip, Button, Input, Tag, message } from 'antd';
import {
  RiseOutlined,
  CalendarOutlined,
  TeamOutlined,
  ClockCircleOutlined,
  StarOutlined,
  GiftOutlined,
  DownloadOutlined,
  FileTextOutlined,
  SearchOutlined,
} from '@ant-design/icons';
import { useQuery } from '@tanstack/react-query';
import { useNavigate } from 'react-router-dom';
import dayjs from 'dayjs';
import api from '../api/client';
import useAuthStore from '../stores/authStore';
import useMonthStore from '../stores/monthStore';
import {
  PageHeader,
  FilterToolbar,
  KpiGrid,
  KpiCard,
  QuickFilterPills,
  normalizeSearchText,
} from '../components/Common/PageShell';

export default function Overtime() {
  const navigate = useNavigate();
  const { user } = useAuthStore();
  const isWorker = user?.role === 'worker';
  const { monthKey, setMonthKey } = useMonthStore();
  const [dept, setDept] = useState(null);
  const [searchTerm, setSearchTerm] = useState('');
  const [quickFilter, setQuickFilter] = useState('all'); // all | sunday | holiday
  const [showActualOT, setShowActualOT] = useState(false);
  const [exporting, setExporting] = useState(false);

  const { data: ot, isLoading } = useQuery({
    queryKey: ['overtime', monthKey, dept],
    queryFn: () =>
      api.get('/overtime', {
        params: { month_key: monthKey, department: dept || undefined },
      }).then((r) => r.data),
  });

  const { data: actualOT, isLoading: actualLoading } = useQuery({
    queryKey: ['overtime-actual', monthKey],
    queryFn: () =>
      api.get('/overtime/actual-ot', {
        params: { month_key: monthKey },
      }).then((r) => r.data),
    enabled: showActualOT,
  });

  const { data: departments = [] } = useQuery({
    queryKey: ['departments'],
    queryFn: () => api.get('/employees/departments').then((r) => r.data),
    enabled: !isWorker,
  });

  const handleExport = async () => {
    setExporting(true);
    try {
      const resp = await api.get('/overtime/actual-ot/export', {
        params: { month_key: monthKey },
        responseType: 'blob',
      });
      const url = window.URL.createObjectURL(new Blob([resp.data]));
      const a = document.createElement('a');
      a.href = url;
      a.download = `OT_thuc_te_${monthKey}.xlsx`;
      a.click();
      window.URL.revokeObjectURL(url);
      message.success(`Đã xuất file OT_thuc_te_${monthKey}.xlsx`);
    } catch (e) {
      message.error(e.response?.data?.detail || 'Không thể xuất file Excel OT thực tế');
    } finally {
      setExporting(false);
    }
  };

  const s = ot || { rows: [], weekdays: {}, days_in_month: 30, summary: {} };
  const days = Array.from({ length: s.days_in_month }, (_, i) => i + 1);
  const sum = s.summary || {};

  const allRowsWithOT = useMemo(() => (s.rows || []).filter((r) => r.total_ot_hours > 0), [s.rows]);

  const rowsWithOT = useMemo(() => {
    const q = normalizeSearchText(searchTerm);
    return allRowsWithOT.filter((r) => {
      if (quickFilter === 'sunday' && !(r.total_ot_sunday > 0)) return false;
      if (quickFilter === 'holiday' && !(r.total_ot_holiday > 0)) return false;
      if (q) {
        const hay = normalizeSearchText(`${r.employee_code} ${r.full_name} ${r.department || ''}`);
        if (!hay.includes(q)) return false;
      }
      return true;
    });
  }, [allRowsWithOT, searchTerm, quickFilter]);

  const filteredActualRows = useMemo(() => {
    const q = normalizeSearchText(searchTerm);
    const deptEmpCodes = dept ? new Set((s.rows || []).map((r) => String(r.employee_code))) : null;
    return (actualOT?.rows || []).filter((row) => {
      if (deptEmpCodes && !deptEmpCodes.has(String(row.employee_code))) return false;
      if (quickFilter === 'sunday' && !row.is_sunday) return false;
      if (q) {
        const hay = normalizeSearchText(`${row.employee_code} ${row.full_name} ${row.work_date || ''}`);
        if (!hay.includes(q)) return false;
      }
      return true;
    });
  }, [actualOT, searchTerm, dept, s.rows, quickFilter]);

  const totalActualOtHours = useMemo(
    () => filteredActualRows.reduce((acc, r) => acc + (Number(r.ot_hours) || 0), 0),
    [filteredActualRows]
  );

  const sundayCount = allRowsWithOT.filter((r) => r.total_ot_sunday > 0).length;
  const holidayCount = allRowsWithOT.filter((r) => r.total_ot_holiday > 0).length;

  const renderCell = (row, day) => {
    const cell = row.days[day];
    if (!cell || !cell.ot || cell.ot === 0) return <span className="ma-cell-dot">·</span>;
    const cls = cell.is_holiday ? 'ot-cell--holiday' : cell.is_sunday ? 'ot-cell--sunday' : 'ot-cell--normal';
    const label = cell.is_holiday ? '×3' : cell.is_sunday ? '×2' : '×1.5';
    return (
      <Tooltip title={`${cell.shift || 'OT'} · ${cell.ot}h (${label})`} mouseEnterDelay={0.15}>
        <div className={`ot-cell ${cls}`}>{cell.ot}</div>
      </Tooltip>
    );
  };

  return (
    <div className="hl-page">
      <PageHeader
        title="Tăng ca (OT)"
        chips={
          <>
            <span className="emp-stat-chip">
              <CalendarOutlined style={{ fontSize: 10 }} /> Tháng {dayjs(monthKey).format('MM/YYYY')}
            </span>
            <span className="emp-stat-chip">
              Tổng <strong>{(sum.total_ot_hours || 0).toFixed(1)}h</strong> OT
            </span>
            <span className="emp-stat-chip">
              <strong>{sum.employees_with_ot || 0}</strong> / {sum.total_employees || 0} NV có OT
            </span>
          </>
        }
        extra={
          <Button
            type={showActualOT ? 'default' : 'primary'}
            icon={<FileTextOutlined />}
            onClick={() => setShowActualOT((v) => !v)}
          >
            {showActualOT ? 'Ẩn bảng OT thực tế' : 'Xem OT thực tế (Kế toán)'}
          </Button>
        }
      />

      <KpiGrid cols={5}>
        <KpiCard label="Tổng giờ OT" value={`${(sum.total_ot_hours || 0).toFixed(1)}h`} sub="Toàn kỳ" icon={<RiseOutlined />} tone="blue" />
        <KpiCard label="OT thường (×1.5)" value={`${(sum.total_ot_normal || 0).toFixed(1)}h`} sub="Ngày làm việc" icon={<ClockCircleOutlined />} tone="purple" />
        <KpiCard label="OT Chủ nhật (×2)" value={`${(sum.total_ot_sunday || 0).toFixed(1)}h`} sub={`${sundayCount} NV làm CN`} icon={<StarOutlined />} tone="orange" />
        <KpiCard label="OT ngày lễ (×3)" value={`${(sum.total_ot_holiday || 0).toFixed(1)}h`} sub={`${holidayCount} NV làm lễ`} icon={<GiftOutlined />} tone="red" />
        <KpiCard label="Nhân sự có OT" value={`${sum.employees_with_ot || 0} / ${sum.total_employees || 0}`} sub={`Hiển thị ${rowsWithOT.length} NV`} icon={<TeamOutlined />} tone="green" />
      </KpiGrid>

      <FilterToolbar
        right={
          <QuickFilterPills
            value={quickFilter}
            onChange={setQuickFilter}
            options={[
              { value: 'all', label: 'Tất cả có OT', count: allRowsWithOT.length },
              { value: 'sunday', label: 'Có OT CN (×2)', count: sundayCount },
              { value: 'holiday', label: 'Có OT Lễ (×3)', count: holidayCount },
            ]}
          />
        }
      >
        <DatePicker
          picker="month"
          value={dayjs(monthKey)}
          onChange={(d) => d && setMonthKey(d.format('YYYY-MM'))}
          format="[Tháng] MM/YYYY"
          style={{ width: 155 }}
          allowClear={false}
        />
        {!isWorker && (
          <Select
            placeholder="Tất cả bộ phận"
            allowClear
            showSearch
            style={{ width: 170 }}
            value={dept}
            onChange={setDept}
            options={departments.map((d) => ({ value: d, label: d }))}
            suffixIcon={<TeamOutlined style={{ color: 'var(--text-muted)' }} />}
          />
        )}
        <Input
          placeholder="Tìm mã NV, họ tên..."
          prefix={<SearchOutlined style={{ color: 'var(--text-muted)' }} />}
          value={searchTerm}
          onChange={(e) => setSearchTerm(e.target.value)}
          allowClear
          style={{ width: 220 }}
        />
        {(dept || searchTerm || quickFilter !== 'all') && (
          <Button
            size="small"
            onClick={() => {
              setDept(null);
              setSearchTerm('');
              setQuickFilter('all');
            }}
          >
            Xóa lọc
          </Button>
        )}
      </FilterToolbar>

      {/* Main OT Matrix */}
      <div className="ma-table-card">
        {isLoading ? (
          <div className="ma-loading"><Spin size="large" /></div>
        ) : rowsWithOT.length === 0 ? (
          <div className="ma-empty">
            Không có nhân viên nào có OT phù hợp bộ lọc trong tháng này.
            <div style={{ fontSize: 11.5, marginTop: 4, color: 'var(--text-muted)' }}>
              OT dựa trên ca có giờ tăng ca hoặc làm việc ngày Chủ nhật / ngày lễ.
            </div>
          </div>
        ) : (
          <div className="ma-scroll">
            <table className="ma-table">
              <thead>
                <tr>
                  <th className="ma-th ma-th--s0">Mã</th>
                  <th className="ma-th ma-th--s1">Họ tên</th>
                  {days.map((d) => {
                    const isSun = s.weekdays[d] === 'CN';
                    const isHol = s.rows?.[0]?.days?.[d]?.is_holiday;
                    return (
                      <th key={d} className={`ma-th ma-th--day${isHol ? ' ma-th--hol' : isSun ? ' ma-th--sun' : ''}`}>
                        <div className="ma-th-num">{d}</div>
                        <div className="ma-th-dow">{s.weekdays[d]}</div>
                      </th>
                    );
                  })}
                  <th className="ma-th ma-th--sum ot-sum--indigo">×1.5</th>
                  <th className="ma-th ma-th--sum ot-sum--orange">×2.0</th>
                  <th className="ma-th ma-th--sum ot-sum--purple">×3.0</th>
                  <th className="ma-th ma-th--sum ot-sum--green">Tổng</th>
                </tr>
              </thead>
              <tbody>
                {rowsWithOT.map((row, idx) => (
                  <tr key={row.employee_id} className={idx % 2 === 1 ? 'ma-row--alt' : ''}>
                    <td className="ma-td ma-td--s0 ma-td--code">{row.employee_code}</td>
                    <td className="ma-td ma-td--s1">
                      <Tooltip title="Bấm xem hồ sơ nhân viên">
                        <span
                          className="ma-name-text"
                          style={{ cursor: 'pointer' }}
                          onClick={() => navigate(`/employees/${row.employee_id}`)}
                        >
                          {row.full_name}
                        </span>
                      </Tooltip>
                    </td>
                    {days.map((d) => (
                      <td key={d} className="ma-td ma-td--cell">{renderCell(row, d)}</td>
                    ))}
                    <td className="ma-td ma-td--sum ot-td--indigo">
                      {row.total_ot_normal > 0 ? row.total_ot_normal.toFixed(1) : <span className="ma-cell-dot">–</span>}
                    </td>
                    <td className="ma-td ma-td--sum ot-td--orange">
                      {row.total_ot_sunday > 0 ? row.total_ot_sunday.toFixed(1) : <span className="ma-cell-dot">–</span>}
                    </td>
                    <td className="ma-td ma-td--sum ot-td--purple">
                      {row.total_ot_holiday > 0 ? row.total_ot_holiday.toFixed(1) : <span className="ma-cell-dot">–</span>}
                    </td>
                    <td className="ma-td ma-td--sum ot-td--green">{row.total_ot_hours.toFixed(1)}</td>
                  </tr>
                ))}
                <tr className="ot-total-row">
                  <td className="ma-td ma-td--s0 ot-total-label" colSpan={2}>
                    TỔNG ({rowsWithOT.length} NV)
                  </td>
                  {days.map((d) => <td key={d} className="ma-td" />)}
                  <td className="ma-td ma-td--sum ot-td--indigo">
                    {rowsWithOT.reduce((a, r) => a + (r.total_ot_normal || 0), 0).toFixed(1)}
                  </td>
                  <td className="ma-td ma-td--sum ot-td--orange">
                    {rowsWithOT.reduce((a, r) => a + (r.total_ot_sunday || 0), 0).toFixed(1)}
                  </td>
                  <td className="ma-td ma-td--sum ot-td--purple">
                    {rowsWithOT.reduce((a, r) => a + (r.total_ot_holiday || 0), 0).toFixed(1)}
                  </td>
                  <td className="ma-td ma-td--sum ot-td--green ot-td--total">
                    {rowsWithOT.reduce((a, r) => a + (r.total_ot_hours || 0), 0).toFixed(1)}
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
        )}
      </div>

      <div className="ma-footer-hint">
        * ×1.5 = OT ngày thường &nbsp;·&nbsp; ×2.0 = OT Chủ nhật &nbsp;·&nbsp; ×3.0 = OT ngày lễ &nbsp;·&nbsp; Bấm vào tên nhân viên để xem hồ sơ chi tiết.
      </div>

      {/* OT Thực Tế (Kế Toán) — Full Dark Mode & Fixed Sticky Overlap */}
      <div className="ma-table-card">
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'space-between',
            flexWrap: 'wrap',
            gap: 10,
            padding: '12px 16px',
            borderBottom: showActualOT ? '1px solid var(--border-color)' : 'none',
            background: 'var(--bg-subtle)',
          }}
        >
          <div style={{ display: 'flex', alignItems: 'center', gap: 8, flexWrap: 'wrap' }}>
            <FileTextOutlined style={{ color: 'var(--brand-primary)' }} />
            <span style={{ fontWeight: 700, fontSize: 14, color: 'var(--text-main)' }}>
              OT Thực Tế (Kế Toán)
            </span>
            {showActualOT && (
              <>
                <Tag color="blue" style={{ margin: 0 }}>{filteredActualRows.length} dòng</Tag>
                <Tag color="green" style={{ margin: 0 }}>Tổng {totalActualOtHours.toFixed(1)}h</Tag>
              </>
            )}
          </div>
          <div style={{ display: 'flex', gap: 8 }}>
            {showActualOT && (
              <Button
                size="small"
                type="primary"
                icon={<DownloadOutlined />}
                loading={exporting}
                onClick={handleExport}
              >
                Xuất Excel
              </Button>
            )}
            <Button
              size="small"
              type={showActualOT ? 'default' : 'primary'}
              onClick={() => setShowActualOT((v) => !v)}
            >
              {showActualOT ? 'Thu gọn' : 'Xem OT thực tế'}
            </Button>
          </div>
        </div>

        {showActualOT && (
          <div>
            {actualLoading ? (
              <div className="ma-loading"><Spin size="large" /></div>
            ) : filteredActualRows.length === 0 ? (
              <div className="ma-empty">Không có dữ liệu OT thực tế phù hợp bộ lọc trong tháng này.</div>
            ) : (
              <div className="ma-scroll">
                <table className="ma-table">
                  <thead>
                    <tr>
                      <th className="ma-th" style={{ width: 48, textAlign: 'center' }}>STT</th>
                      <th className="ma-th" style={{ width: 76, textAlign: 'center' }}>Mã NV</th>
                      <th className="ma-th" style={{ minWidth: 190, textAlign: 'left', paddingLeft: 12 }}>Họ tên</th>
                      <th className="ma-th" style={{ width: 100, textAlign: 'center' }}>Ngày</th>
                      <th className="ma-th" style={{ width: 54, textAlign: 'center' }}>Thứ</th>
                      <th className="ma-th" style={{ width: 112, textAlign: 'center' }}>Giờ ca</th>
                      <th className="ma-th" style={{ width: 78, textAlign: 'center' }}>Giờ vào</th>
                      <th className="ma-th" style={{ width: 78, textAlign: 'center' }}>Giờ ra</th>
                      <th className="ma-th" style={{ width: 74, textAlign: 'center' }}>OT (h)</th>
                    </tr>
                  </thead>
                  <tbody>
                    {filteredActualRows.map((row, idx) => (
                      <tr
                        key={`${row.employee_code}_${row.work_date}_${idx}`}
                        className={row.is_sunday ? 'ed-row-off' : idx % 2 === 1 ? 'ma-row--alt' : ''}
                      >
                        <td className="ma-td" style={{ textAlign: 'center', color: 'var(--text-muted)', fontSize: 11.5 }}>{idx + 1}</td>
                        <td className="ma-td ma-td--code" style={{ textAlign: 'center' }}>{row.employee_code}</td>
                        <td className="ma-td" style={{ textAlign: 'left', paddingLeft: 12, fontWeight: 600 }}>{row.full_name}</td>
                        <td className="ma-td" style={{ textAlign: 'center', fontSize: 12 }}>{row.work_date}</td>
                        <td className="ma-td" style={{ textAlign: 'center', fontWeight: row.is_sunday ? 700 : 500, color: row.is_sunday ? 'var(--hl-orange)' : 'var(--text-secondary)' }}>
                          {row.weekday}
                        </td>
                        <td className="ma-td" style={{ textAlign: 'center', fontSize: 12, color: 'var(--brand-primary)', fontWeight: 600 }}>{row.shift_hours}</td>
                        <td className="ma-td" style={{ textAlign: 'center', fontSize: 12 }}>{row.check_in}</td>
                        <td className="ma-td" style={{ textAlign: 'center', fontSize: 12 }}>{row.check_out}</td>
                        <td className="ma-td" style={{ textAlign: 'center', fontWeight: 700, color: row.is_sunday ? 'var(--hl-orange)' : 'var(--brand-primary)' }}>
                          {typeof row.ot_hours === 'number' ? row.ot_hours.toFixed(1) : row.ot_hours}
                        </td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
            <div className="hl-notice-bar" style={{ borderRadius: 0, borderLeft: 'none', borderRight: 'none', borderBottom: 'none' }}>
              <span>
                * Hàng <b>CN</b> hiển thị giờ OT thực tế chưa ×2 (Excel kế toán tự nhân đôi theo công thức) · Ca 9h trừ 30p nghỉ nếu làm sáng · Ca 8h liên tục (XNU…) không trừ nghỉ.
              </span>
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
