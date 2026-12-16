import { useState, useMemo } from 'react';
import { DatePicker, Button, Table, Tag, Progress, Empty } from 'antd';
import {
  DownloadOutlined,
  TeamOutlined,
  BankOutlined,
  SafetyCertificateOutlined,
  FileTextOutlined,
  BarChartOutlined,
  ArrowUpOutlined,
  CalendarOutlined,
  ClockCircleOutlined,
  UserOutlined,
  CheckCircleOutlined,
  CoffeeOutlined,
  RiseOutlined,
  RightOutlined,
} from '@ant-design/icons';
import { useQuery } from '@tanstack/react-query';
import { useNavigate } from 'react-router-dom';
import ReactECharts from 'echarts-for-react';
import dayjs from 'dayjs';
import api from '../api/client';
import useAuthStore from '../stores/authStore';
import useThemeStore from '../stores/themeStore';

// ══════════════════════════════════════════════════════════════════════════════
// ADMIN DASHBOARD — Precision Ledger v2 (Ref: XNK Dashboard)
// ══════════════════════════════════════════════════════════════════════════════

function AdminDashboard() {
  const [monthKey, setMonthKey] = useState(dayjs().format('YYYY-MM'));
  const month = dayjs(monthKey);
  const navigate = useNavigate();
  const isDark = useThemeStore((s) => s.mode === 'dark');

  const { data: stats } = useQuery({
    queryKey: ['dashboard', monthKey],
    queryFn: () => api.get('/dashboard/stats', { params: { month_key: monthKey } }).then((r) => r.data),
  });

  const { data: empData } = useQuery({
    queryKey: ['employees-dash'],
    queryFn: () => api.get('/employees', { params: { page: 1, page_size: 5 } }).then((r) => r.data),
  });

  const s = stats || {};
  const axisText = isDark ? '#93a6be' : '#4b5563';
  const splitLineColor = isDark ? '#22324b' : '#e5eaf1';

  const barOption = useMemo(() => ({
    tooltip: { trigger: 'axis', axisPointer: { type: 'shadow' } },
    grid: { left: 132, right: 48, top: 14, bottom: 24 },
    xAxis: {
      type: 'value',
      axisLabel: { color: axisText, fontSize: 11 },
      splitLine: { lineStyle: { color: splitLineColor, type: 'dashed' } },
    },
    yAxis: {
      type: 'category',
      data: ['SX trực tiếp - 622', 'Văn phòng - 642', 'Bán hàng - 641', 'SX gián tiếp - 627'],
      axisLabel: { color: axisText, fontSize: 11.5, fontWeight: 500 },
      axisLine: { show: false },
      axisTick: { show: false },
    },
    series: [{
      type: 'bar',
      data: [
        { value: 229, itemStyle: { color: isDark ? '#58aaf0' : '#154d86', borderRadius: [0, 4, 4, 0] } },
        { value: 173, itemStyle: { color: isDark ? '#2dd4bf' : '#0d736b', borderRadius: [0, 4, 4, 0] } },
        { value: 38, itemStyle: { color: isDark ? '#f59e0b' : '#b45309', borderRadius: [0, 4, 4, 0] } },
        { value: 23, itemStyle: { color: isDark ? '#64748b' : '#6c87a6', borderRadius: [0, 4, 4, 0] } },
      ],
      barWidth: 18,
      label: {
        show: true,
        position: 'right',
        formatter: (p) => `${p.value}tr`,
        color: axisText,
        fontSize: 11,
        fontWeight: 600,
      },
    }],
  }), [isDark, axisText, splitLineColor]);

  const dailySample = useMemo(
    () => Array.from({ length: 30 }, (_, i) => 28 + ((i * 7) % 10)),
    []
  );

  const colOption = useMemo(() => ({
    tooltip: { trigger: 'axis' },
    grid: { left: 32, right: 12, top: 14, bottom: 28 },
    xAxis: {
      type: 'category',
      data: Array.from({ length: 30 }, (_, i) => `${i + 1}/${month.format('M')}`),
      axisLabel: { color: axisText, fontSize: 10, interval: 4 },
      axisLine: { lineStyle: { color: splitLineColor } },
      axisTick: { show: false },
    },
    yAxis: {
      type: 'value',
      axisLabel: { show: false },
      splitLine: { lineStyle: { color: splitLineColor, type: 'dashed' } },
    },
    series: [{
      type: 'bar',
      data: dailySample,
      itemStyle: { color: isDark ? '#58aaf0' : '#154d86', borderRadius: [3, 3, 0, 0] },
      barWidth: 8,
    }],
  }), [isDark, axisText, splitLineColor, month, dailySample]);

  const salaryColumns = [
    {
      title: 'Họ và tên',
      dataIndex: 'full_name',
      render: (t, r) => (
        <button
          type="button"
          onClick={() => navigate(`/employees/${r.id}`)}
          style={{
            background: 'none',
            border: 'none',
            padding: 0,
            cursor: 'pointer',
            fontWeight: 600,
            color: 'var(--brand-primary)',
            textAlign: 'left',
          }}
        >
          {t}
        </button>
      ),
    },
    { title: 'Bộ phận', dataIndex: 'department', render: (t) => t || '—' },
    { title: 'Ngày công', dataIndex: 'days', render: () => '26', align: 'center' },
    {
      title: 'Lương cơ bản',
      dataIndex: 'base_salary',
      render: (v) => (v ? `${Number(v).toLocaleString('vi-VN')} đ` : '—'),
      align: 'right',
    },
    { title: 'Trạng thái', key: 'status', render: () => <Tag color="green">Đang làm việc</Tag>, align: 'center' },
  ];

  const statCards = [
    {
      label: 'Nhân viên hoạt động',
      value: s.total_employees ?? 0,
      sub: 'Hồ sơ đang làm việc',
      icon: <TeamOutlined />,
      accent: 'var(--brand-primary)',
      soft: 'var(--brand-primary-light)',
      showArrow: true,
      to: '/employees',
    },
    {
      label: 'Tổng giờ công tháng',
      value: s.total_hours ? Number(s.total_hours).toLocaleString('vi-VN') : '0',
      sub: `${s.total_attendance_records ?? 0} bản ghi chấm công`,
      icon: <ClockCircleOutlined />,
      accent: 'var(--hl-green)',
      soft: 'var(--hl-green-light)',
      to: '/attendance',
    },
    {
      label: 'Tỉ lệ chuyên cần',
      value: `${s.attendance_rate ?? 0}%`,
      sub: `Kỳ công ${month.format('MM/YYYY')}`,
      icon: <SafetyCertificateOutlined />,
      accent: 'var(--hl-orange)',
      soft: 'var(--hl-orange-light)',
      to: '/schedules',
    },
    {
      label: 'Cảnh báo vắng mặt',
      value: s.total_warnings ?? 0,
      sub: 'Ngày nghỉ không phép (N)',
      icon: <FileTextOutlined />,
      accent: 'var(--hl-red)',
      soft: 'var(--hl-red-light)',
      to: '/attendance',
    },
  ];

  return (
    <div className="hl-dash">
      <div className="hl-dash-hero">
        <div className="hl-dash-hero-left">
          <div className="hl-dash-hero-icon" aria-hidden="true">
            <BarChartOutlined />
          </div>
          <div>
            <div className="hl-dash-title-row">
              <h1 className="hl-dash-title">Trung tâm điều hành Nhân sự</h1>
              <span className="hl-dash-month-pill">{month.format('MM/YYYY')}</span>
            </div>
            <div className="hl-dash-sub">
              <CalendarOutlined aria-hidden="true" />
              <span>Tổng quan chấm công, nhân sự và bảng lương tháng {month.format('M/YYYY')}</span>
            </div>
          </div>
        </div>
        <div className="hl-dash-actions">
          <DatePicker
            picker="month"
            value={month}
            onChange={(d) => d && setMonthKey(d.format('YYYY-MM'))}
            format="[Tháng] M / YYYY"
            style={{ width: 158 }}
          />
          <Button icon={<DownloadOutlined />} onClick={() => navigate('/import-export')}>
            Import / Export
          </Button>
          <Button type="primary" icon={<BankOutlined />} onClick={() => navigate('/salaries/payroll')}>
            Bảng lương
          </Button>
        </div>
      </div>

      <div className="hl-kpi-grid">
        {statCards.map((card) => (
          <div
            key={card.label}
            className="hl-kpi-card"
            style={{ '--kpi-accent': card.accent, '--kpi-soft': card.soft, cursor: 'pointer' }}
            onClick={() => navigate(card.to)}
            role="button"
            tabIndex={0}
            onKeyDown={(e) => {
              if (e.key === 'Enter' || e.key === ' ') {
                e.preventDefault();
                navigate(card.to);
              }
            }}
          >
            <div className="hl-kpi-head">
              <span className="hl-kpi-label">{card.label}</span>
              <span className="hl-kpi-orb" aria-hidden="true">{card.icon}</span>
            </div>
            <div className="hl-kpi-val">{card.value}</div>
            <div className="hl-kpi-foot">
              <span>
                {card.showArrow && <ArrowUpOutlined style={{ fontSize: 10, marginRight: 4, color: 'var(--hl-green)' }} />}
                {card.sub}
              </span>
              <RightOutlined style={{ fontSize: 10 }} aria-hidden="true" />
            </div>
          </div>
        ))}
      </div>

      <div className="charts-row" style={{ marginBottom: 0 }}>
        <div className="hl-panel">
          <div className="hl-panel-head">
            <h2 className="hl-panel-title">Hạch toán chi phí theo khối bộ phận</h2>
          </div>
          <div className="hl-panel-body">
            <ReactECharts option={barOption} style={{ height: 210 }} />
          </div>
        </div>
        <div className="hl-panel">
          <div className="hl-panel-head">
            <h2 className="hl-panel-title">Nhịp chấm công 30 ngày</h2>
            <span style={{ fontSize: 11.5, color: 'var(--text-muted)' }}>
              Tỉ lệ chuyên cần: <strong style={{ color: 'var(--text-main)' }}>{s.attendance_rate ?? 0}%</strong>
            </span>
          </div>
          <div className="hl-panel-body">
            <ReactECharts option={colOption} style={{ height: 210 }} />
          </div>
        </div>
      </div>

      <div className="hl-panel">
        <div className="hl-panel-head">
          <h2 className="hl-panel-title">Danh sách nhân sự nổi bật</h2>
          <Button type="link" size="small" onClick={() => navigate('/employees')}>
            Xem tất cả <RightOutlined style={{ fontSize: 10 }} />
          </Button>
        </div>
        <div className="hl-panel-body hl-panel-body--flush">
          <Table
            columns={salaryColumns}
            dataSource={(empData?.items || []).slice(0, 5)}
            rowKey="id"
            size="small"
            pagination={false}
          />
        </div>
      </div>
    </div>
  );
}

// ══════════════════════════════════════════════════════════════════════════════
// WORKER DASHBOARD — Giao diện cá nhân cho công nhân
// ══════════════════════════════════════════════════════════════════════════════

function WorkerDashboard() {
  const [monthKey, setMonthKey] = useState(dayjs().format('YYYY-MM'));
  const month = dayjs(monthKey);
  const { user } = useAuthStore();
  const isDark = useThemeStore((s) => s.mode === 'dark');

  const { data } = useQuery({
    queryKey: ['my-dashboard', monthKey],
    queryFn: () => api.get('/dashboard/my-stats', { params: { month_key: monthKey } }).then((r) => r.data),
  });

  const emp = data?.employee;
  const att = data?.attendance || {};
  const leave = data?.leave || {};
  const recentDays = data?.recent_days || [];

  const greeting = () => {
    const hour = new Date().getHours();
    if (hour < 12) return 'Chào buổi sáng';
    if (hour < 18) return 'Chào buổi chiều';
    return 'Chào buổi tối';
  };

  const workerCards = [
    {
      label: 'Ngày công',
      value: att.total_present || 0,
      sub: '/ 26 ngày chuẩn',
      icon: <CheckCircleOutlined />,
      accent: 'var(--hl-green)',
      soft: 'var(--hl-green-light)',
    },
    {
      label: 'Giờ làm việc',
      value: att.total_hours || 0,
      sub: 'Tổng giờ thực tế',
      icon: <ClockCircleOutlined />,
      accent: 'var(--brand-primary)',
      soft: 'var(--brand-primary-light)',
    },
    {
      label: 'Tăng ca (OT)',
      value: att.total_ot || 0,
      sub: 'Giờ tăng ca',
      icon: <RiseOutlined />,
      accent: 'var(--hl-orange)',
      soft: 'var(--hl-orange-light)',
    },
    {
      label: 'Phụ cấp tiền ăn',
      value: att.total_meal_allowance ? Number(att.total_meal_allowance).toLocaleString('vi-VN') : '0',
      sub: 'VNĐ trong tháng',
      icon: <CoffeeOutlined />,
      accent: 'var(--brand-primary)',
      soft: 'var(--brand-primary-light)',
    },
  ];

  const recentColumns = [
    {
      title: 'Ngày',
      dataIndex: 'date',
      render: (d) => {
        const dd = dayjs(d);
        return (
          <div>
            <div style={{ fontWeight: 600, fontSize: 13 }}>{dd.format('DD/MM/YYYY')}</div>
            <div style={{ fontSize: 11, color: 'var(--text-muted)' }}>{dd.format('dddd')}</div>
          </div>
        );
      },
    },
    {
      title: 'Giờ vào',
      dataIndex: 'check_in',
      align: 'center',
      render: (t) => (t ? <Tag color="green" style={{ margin: 0 }}>{t}</Tag> : <span style={{ color: 'var(--text-muted)' }}>—</span>),
    },
    {
      title: 'Giờ ra',
      dataIndex: 'check_out',
      align: 'center',
      render: (t) => (t ? <Tag color="blue" style={{ margin: 0 }}>{t}</Tag> : <span style={{ color: 'var(--text-muted)' }}>—</span>),
    },
    {
      title: 'Tổng giờ',
      dataIndex: 'hours',
      align: 'center',
      render: (v) => <span style={{ fontWeight: 600 }}>{v > 0 ? `${v.toFixed(1)}h` : '—'}</span>,
    },
  ];

  return (
    <div className="hl-dash">
      <div className="hl-dash-hero">
        <div className="hl-dash-hero-left">
          <div className="hl-dash-hero-icon" aria-hidden="true">
            <UserOutlined />
          </div>
          <div>
            <h1 className="hl-dash-title">
              {greeting()}, {emp?.full_name || user?.full_name || user?.username}
            </h1>
            <div className="hl-dash-sub">
              {emp ? (
                <>
                  <strong>{emp.employee_code}</strong>
                  <span>·</span>
                  <span>{emp.department || 'Chưa phân bộ phận'}</span>
                  {emp.position && (
                    <>
                      <span>·</span>
                      <span>{emp.position}</span>
                    </>
                  )}
                </>
              ) : (
                <span>Chưa liên kết hồ sơ nhân viên</span>
              )}
            </div>
          </div>
        </div>
        <div className="hl-dash-actions">
          <DatePicker
            picker="month"
            value={month}
            onChange={(d) => d && setMonthKey(d.format('YYYY-MM'))}
            format="[Tháng] M / YYYY"
            style={{ width: 158 }}
          />
        </div>
      </div>

      <div className="hl-kpi-grid">
        {workerCards.map((card) => (
          <div
            key={card.label}
            className="hl-kpi-card"
            style={{ '--kpi-accent': card.accent, '--kpi-soft': card.soft }}
          >
            <div className="hl-kpi-head">
              <span className="hl-kpi-label">{card.label}</span>
              <span className="hl-kpi-orb" aria-hidden="true">{card.icon}</span>
            </div>
            <div className="hl-kpi-val">{card.value}</div>
            <div className="hl-kpi-foot"><span>{card.sub}</span></div>
          </div>
        ))}
      </div>

      <div className="charts-row" style={{ marginBottom: 0 }}>
        <div className="hl-panel">
          <div className="hl-panel-head">
            <h2 className="hl-panel-title">
              <CalendarOutlined /> Phép năm {month.format('YYYY')}
            </h2>
          </div>
          <div className="hl-panel-body">
            <div className="wd-leave-wrap">
              <div className="wd-leave-progress">
                <Progress
                  type="dashboard"
                  percent={leave.total ? Math.round(((leave.total - (leave.remaining || 0)) / leave.total) * 100) : 0}
                  size={130}
                  strokeColor={isDark ? '#58aaf0' : '#154d86'}
                  trailColor={isDark ? '#22324b' : '#dbe2eb'}
                  format={() => (
                    <div style={{ textAlign: 'center' }}>
                      <div style={{ fontSize: 24, fontWeight: 800, color: 'var(--text-main)' }}>
                        {leave.remaining ?? 0}
                      </div>
                      <div style={{ fontSize: 11, color: 'var(--text-muted)' }}>ngày còn lại</div>
                    </div>
                  )}
                />
              </div>
              <div className="wd-leave-details">
                <div className="wd-leave-row">
                  <span className="wd-leave-label">Tổng phép năm:</span>
                  <span className="wd-leave-val">{leave.total || 12} ngày</span>
                </div>
                <div className="wd-leave-row">
                  <span className="wd-leave-label">Đã sử dụng:</span>
                  <span className="wd-leave-val" style={{ color: 'var(--hl-red)' }}>{leave.used || 0} ngày</span>
                </div>
                <div className="wd-leave-row">
                  <span className="wd-leave-label">Còn lại:</span>
                  <span className="wd-leave-val" style={{ color: 'var(--hl-green)', fontWeight: 700 }}>
                    {leave.remaining ?? 0} ngày
                  </span>
                </div>
              </div>
            </div>
          </div>
        </div>

        <div className="hl-panel">
          <div className="hl-panel-head">
            <h2 className="hl-panel-title">
              <UserOutlined /> Thông tin cá nhân
            </h2>
          </div>
          <div className="hl-panel-body">
            {emp ? (
              <div className="wd-info-grid">
                <div className="wd-info-item">
                  <span className="wd-info-label">Mã NV</span>
                  <span className="wd-info-val">{emp.employee_code}</span>
                </div>
                <div className="wd-info-item">
                  <span className="wd-info-label">Họ tên</span>
                  <span className="wd-info-val">{emp.full_name}</span>
                </div>
                <div className="wd-info-item">
                  <span className="wd-info-label">Bộ phận</span>
                  <span className="wd-info-val">{emp.department || '—'}</span>
                </div>
                <div className="wd-info-item">
                  <span className="wd-info-label">Chức vụ</span>
                  <span className="wd-info-val">{emp.position || '—'}</span>
                </div>
                <div className="wd-info-item">
                  <span className="wd-info-label">Ngày vào</span>
                  <span className="wd-info-val">{emp.join_date ? dayjs(emp.join_date).format('DD/MM/YYYY') : '—'}</span>
                </div>
                <div className="wd-info-item">
                  <span className="wd-info-label">Vắng mặt</span>
                  <span className="wd-info-val" style={{ color: att.total_absent > 0 ? 'var(--hl-red)' : 'var(--hl-green)' }}>
                    {att.total_absent || 0} ngày
                  </span>
                </div>
              </div>
            ) : (
              <Empty description="Chưa liên kết hồ sơ" image={Empty.PRESENTED_IMAGE_SIMPLE} />
            )}
          </div>
        </div>
      </div>

      <div className="hl-panel">
        <div className="hl-panel-head">
          <h2 className="hl-panel-title">
            <ClockCircleOutlined /> Chấm công gần đây — Tháng {month.format('M/YYYY')}
          </h2>
        </div>
        <div className="hl-panel-body hl-panel-body--flush">
          {recentDays.length > 0 ? (
            <Table
              columns={recentColumns}
              dataSource={recentDays}
              rowKey="date"
              size="small"
              pagination={false}
            />
          ) : (
            <div style={{ padding: 24 }}>
              <Empty description="Chưa có dữ liệu chấm công tháng này" image={Empty.PRESENTED_IMAGE_SIMPLE} />
            </div>
          )}
        </div>
      </div>
    </div>
  );
}

// ══════════════════════════════════════════════════════════════════════════════
// MAIN EXPORT — Tự chọn layout theo role
// ══════════════════════════════════════════════════════════════════════════════

export default function Dashboard() {
  const { user } = useAuthStore();
  const isWorker = user?.role === 'worker';
  return isWorker ? <WorkerDashboard /> : <AdminDashboard />;
}
