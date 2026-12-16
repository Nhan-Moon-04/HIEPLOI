import { useEffect, useMemo, useState } from 'react';
import { useNavigate, useParams } from 'react-router-dom';
import { DatePicker, Button, Table, Spin, Modal, Form, Input, Space, message, Select, Tag, Alert, Tooltip } from 'antd';
import {
  ArrowLeftOutlined,
  UserOutlined,
  TeamOutlined,
  CalendarOutlined,
  CoffeeOutlined,
  MoonOutlined,
  DollarCircleOutlined,
  BankOutlined,
  LockOutlined,
  CopyOutlined,
} from '@ant-design/icons';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import dayjs from 'dayjs';
import api from '../api/client';
import useAuthStore from '../stores/authStore';
import useMonthStore from '../stores/monthStore';
import { PageHeader, KpiGrid, KpiCard, QuickFilterPills } from '../components/Common/PageShell';

const DOW_VN = ['CN', 'T2', 'T3', 'T4', 'T5', 'T6', 'T7'];
const STATUS_LABELS = {
  full: { text: 'Đủ giờ', color: 'success' },
  early_leave: { text: 'Về sớm', color: 'warning' },
  short: { text: 'Thiếu giờ', color: 'orange' },
  absent: { text: 'Vắng', color: 'error' },
  forgot_scan: { text: 'Quên quẹt', color: 'orange' },
  holiday: { text: 'Ngày lễ', color: 'purple' },
  off: { text: 'Nghỉ phép', color: 'default' },
  sunday_off: { text: 'Nghỉ CN', color: 'blue' },
  no_data: { text: '–', color: 'default' },
};

export default function EmployeeDetail() {
  const { user } = useAuthStore();
  const isAdmin = user?.role === 'admin';
  const isWorker = user?.role === 'worker';
  const { id } = useParams();
  const navigate = useNavigate();
  const employeeId = Number(id);
  const isUnauthorized = isWorker && employeeId !== user?.employee_id;

  // All hooks declared unconditionally before any early returns
  const { monthKey, setMonthKey } = useMonthStore();
  const [nightAllowanceRate, setNightAllowanceRate] = useState(100000);
  const [dayFilter, setDayFilter] = useState('all'); // all | worked | ot | issue
  const [actionModal, setActionModal] = useState(null);
  const [form] = Form.useForm();
  const qc = useQueryClient();

  useEffect(() => {
    const saved = localStorage.getItem('nightAllowanceRate');
    if (saved) setNightAllowanceRate(Number(saved));
  }, []);

  const { data: emp, isLoading: empLoading } = useQuery({
    queryKey: ['employee', employeeId],
    queryFn: () => api.get(`/employees/${employeeId}`).then((r) => r.data),
    enabled: Number.isFinite(employeeId) && !isUnauthorized,
  });

  const { data: attendance, isLoading: attLoading } = useQuery({
    queryKey: ['attendance', employeeId, monthKey, nightAllowanceRate],
    queryFn: () =>
      api.get('/attendance', {
        params: { month_key: monthKey, employee_id: employeeId, night_allowance_rate: nightAllowanceRate },
      }).then((r) => r.data),
    enabled: Number.isFinite(employeeId) && !isUnauthorized,
  });

  const { data: salaryHistory = [], isLoading: salaryLoading } = useQuery({
    queryKey: ['salary-history', employeeId],
    queryFn: () => api.get('/salaries/history', { params: { employee_id: employeeId } }).then((r) => r.data),
    enabled: Number.isFinite(employeeId) && !isUnauthorized,
  });

  const { data: shifts = [] } = useQuery({
    queryKey: ['shifts'],
    queryFn: () => api.get('/shifts').then((r) => r.data),
    enabled: !isUnauthorized,
  });

  const actionMut = useMutation({
    mutationFn: (payload) => api.post('/attendance/manual-action', payload),
    onSuccess: (res) => {
      message.success(res.data?.message || 'Đã cập nhật chấm công');
      setActionModal(null);
      form.resetFields();
      qc.invalidateQueries({ queryKey: ['attendance'] });
      qc.invalidateQueries({ queryKey: ['overtime'] });
    },
    onError: (e) => message.error(e.response?.data?.detail || 'Lỗi cập nhật'),
  });

  const row = attendance?.rows?.[0];
  const days = useMemo(() => row?.days || [], [row]);
  const summary = row?.summary || {};
  const isLocked = !!attendance?.is_locked;

  const shiftSummaryData = useMemo(() => {
    const map = {};
    days.forEach((cell) => {
      if (!cell.shift_code) return;
      if (!map[cell.shift_code]) map[cell.shift_code] = { code: cell.shift_code, name: cell.shift_name, days: 0, ot: 0, totalMeal: 0 };
      map[cell.shift_code].days += 1;
      map[cell.shift_code].ot += cell.ot_hours || 0;
      map[cell.shift_code].totalMeal += (cell.meal_allowance || 0) + (cell.night_allowance || 0);
    });
    return Object.values(map);
  }, [days]);

  const filteredDays = useMemo(() => {
    if (dayFilter === 'all') return days;
    return days.filter((d) => {
      if (dayFilter === 'worked') return (d.actual_hours || 0) > 0 || d.status === 'full';
      if (dayFilter === 'ot') return (d.ot_hours || 0) > 0;
      if (dayFilter === 'issue') return ['absent', 'forgot_scan', 'early_leave', 'short'].includes(d.status);
      return true;
    });
  }, [days, dayFilter]);

  if (isUnauthorized) {
    return (
      <Alert
        title="Không có quyền truy cập"
        description="Bạn không có quyền xem chi tiết thông tin của nhân viên khác."
        type="error"
        showIcon
      />
    );
  }

  if (empLoading) {
    return <div className="ma-loading"><Spin size="large" /></div>;
  }

  const mealDays = summary.total_meal_count || days.filter((d) => (d.meal_allowance || 0) > 0).length;
  const nightDays = days.filter((d) => (d.night_allowance || 0) > 0).length;
  const totalMeal = summary.total_meal_allowance || 0;
  const totalNight = summary.total_night_allowance || 0;

  const currentSalary = salaryHistory.find((s) => s.month_key === monthKey);
  const baseSalary = currentSalary?.base_salary ?? emp?.base_salary ?? 0;
  const allowance = currentSalary?.allowance ?? 0;
  const totalSalary = baseSalary + allowance;
  const fmt = (v) => Number(v || 0).toLocaleString('vi-VN');

  const dayColumns = [
    {
      title: 'Ngày',
      dataIndex: 'work_date',
      key: 'work_date',
      width: 112,
      render: (t) => {
        if (!t) return '–';
        const d = dayjs(t);
        const dow = DOW_VN[d.day()];
        return (
          <span>
            <b>{d.format('DD/MM')}</b>{' '}
            <span style={{ color: dow === 'CN' ? 'var(--hl-red)' : 'var(--text-muted)', fontSize: 11.5 }}>({dow})</span>
          </span>
        );
      },
    },
    {
      title: 'Ca',
      dataIndex: 'shift_code',
      key: 'shift_code',
      width: 74,
      render: (v) => v ? <span className="att-shift-badge">{v}</span> : '–',
    },
    { title: 'Vào', dataIndex: 'check_in', key: 'check_in', width: 76, render: (t) => t ? dayjs(t).format('HH:mm') : '–' },
    { title: 'Ra', dataIndex: 'check_out', key: 'check_out', width: 76, render: (t) => t ? dayjs(t).format('HH:mm') : '–' },
    { title: 'Thực', dataIndex: 'actual_hours', key: 'actual_hours', width: 68, align: 'center', render: (v) => v > 0 ? `${v.toFixed(1)}h` : '–' },
    {
      title: 'OT',
      dataIndex: 'ot_hours',
      key: 'ot_hours',
      width: 64,
      align: 'center',
      render: (v) => v > 0 ? <span style={{ color: 'var(--hl-orange)', fontWeight: 700 }}>+{v.toFixed(1)}h</span> : '–',
    },
    { title: 'Bữa', dataIndex: 'meal_count', key: 'meal_count', width: 54, align: 'center', render: (v) => v > 0 ? v : '–' },
    {
      title: 'Tiền ăn',
      dataIndex: 'meal_allowance',
      key: 'meal_allowance',
      width: 96,
      align: 'right',
      render: (v) => v > 0 ? <span style={{ color: 'var(--hl-green)', fontWeight: 600 }}>{fmt(v)}</span> : '–',
    },
    {
      title: 'PC Đêm',
      dataIndex: 'night_allowance',
      key: 'night_allowance',
      width: 96,
      align: 'right',
      render: (v) => v > 0 ? <span style={{ color: 'var(--hl-purple)', fontWeight: 600 }}>{fmt(v)}</span> : '–',
    },
    {
      title: 'Trạng thái',
      dataIndex: 'status',
      key: 'status',
      width: 104,
      render: (v, r) => {
        const key = (v === 'off' && r.is_sunday) ? 'sunday_off' : v;
        const st = STATUS_LABELS[key] || STATUS_LABELS.no_data;
        return <Tag color={st.color} style={{ margin: 0 }}>{st.text}</Tag>;
      },
    },
    { title: 'Ghi chú', dataIndex: 'notes', key: 'notes', render: (v) => v || '–' },
  ];

  const dayColumnsWithActions = (isAdmin && !isLocked)
    ? [
        ...dayColumns,
        {
          title: 'Thao tác',
          key: 'actions',
          width: 170,
          render: (_, r) => {
            const hasMissingScan = (!!r.check_in && !r.check_out) || (!r.check_in && !!r.check_out);
            const sameScan = r.check_in && r.check_out && dayjs(r.check_in).isSame(dayjs(r.check_out));
            const isForgotScan = r.status === 'forgot_scan' || hasMissingScan || sameScan;
            const isAbsent = r.status === 'absent';
            if (!isAbsent && !isForgotScan) return '–';
            return (
              <Space size={4}>
                {isAbsent && (
                  <>
                    <Button size="small" onClick={() => { form.resetFields(); setActionModal({ action: 'convert_paid_leave', record: r }); }}>
                      Có phép
                    </Button>
                    <Button size="small" onClick={() => { form.resetFields(); setActionModal({ action: 'mark_worked', record: r }); }}>
                      Đi làm
                    </Button>
                  </>
                )}
                <Button
                  size="small"
                  type="primary"
                  ghost
                  onClick={() => {
                    form.resetFields();
                    form.setFieldsValue({ shift_code: r.shift_code });
                    setActionModal({ action: 'change_shift', record: r });
                  }}
                >
                  Đổi ca
                </Button>
              </Space>
            );
          },
        },
      ]
    : dayColumns;

  const salaryColumns = [
    { title: 'Tháng', dataIndex: 'month_key', key: 'month_key', width: 96 },
    { title: 'Lương cơ bản', dataIndex: 'base_salary', key: 'base_salary', width: 132, align: 'right', render: (v) => `${fmt(v)} đ` },
    { title: 'Phụ cấp', dataIndex: 'allowance', key: 'allowance', width: 112, align: 'right', render: (v) => `${fmt(v)} đ` },
    {
      title: 'Tổng',
      key: 'total',
      width: 134,
      align: 'right',
      render: (_, r) => <b style={{ color: 'var(--brand-primary)' }}>{fmt((r.base_salary || 0) + (r.allowance || 0))} đ</b>,
    },
    { title: 'Lương/ngày', dataIndex: 'base_daily_wage', key: 'base_daily_wage', width: 110, align: 'right', render: (v) => fmt(v) },
    { title: 'Hệ số', dataIndex: 'salary_coefficient', key: 'salary_coefficient', width: 80, align: 'center', render: (v) => v ? Number(v).toFixed(2) : '1.00' },
    { title: 'Hình thức', dataIndex: 'pay_method', key: 'pay_method', width: 110, render: (v) => v || '–' },
    { title: 'Cập nhật', dataIndex: 'updated_at', key: 'updated_at', width: 116, render: (v) => v ? dayjs(v).format('DD/MM/YYYY') : '–' },
  ];

  return (
    <div className="hl-page">
      <PageHeader
        prefix={
          <Button icon={<ArrowLeftOutlined />} onClick={() => navigate(-1)}>
            Quay lại
          </Button>
        }
        title={emp?.full_name || 'Hồ sơ nhân viên'}
        chips={
          <>
            <Tooltip title="Bấm để sao chép mã nhân viên">
              <span
                className="emp-stat-chip"
                style={{ color: 'var(--brand-primary)', cursor: 'pointer' }}
                onClick={() => {
                  navigator.clipboard?.writeText(String(emp?.employee_code || ''));
                  message.success(`Đã sao chép mã NV #${emp?.employee_code}`);
                }}
              >
                #{emp?.employee_code} <CopyOutlined style={{ fontSize: 10, marginLeft: 3 }} />
              </span>
            </Tooltip>
            {emp?.department && <span className="emp-stat-chip"><TeamOutlined style={{ fontSize: 10 }} /> {emp.department}</span>}
            {emp?.position && <span className="emp-stat-chip">{emp.position}</span>}
            {emp?.default_shift_code && <span className="emp-stat-chip">Ca: <strong>{emp.default_shift_code}</strong></span>}
            {isLocked && <Tag color="red" icon={<LockOutlined />} style={{ margin: 0 }}>Đã chốt tháng</Tag>}
          </>
        }
        extra={
          <>
            <Button
              icon={<CoffeeOutlined />}
              onClick={() => {
                const start = dayjs(monthKey).startOf('month').format('YYYY-MM-DD');
                const end = dayjs(monthKey).endOf('month').format('YYYY-MM-DD');
                navigate(`/meal-allowance/${employeeId}?month_key=${monthKey}&start_date=${start}&end_date=${end}&night_rate=${nightAllowanceRate}`);
              }}
            >
              Phiếu tiền ăn
            </Button>
            <DatePicker
              picker="month"
              value={dayjs(monthKey)}
              onChange={(d) => d && setMonthKey(d.format('YYYY-MM'))}
              format="[Tháng] MM/YYYY"
              style={{ width: 155 }}
              allowClear={false}
            />
          </>
        }
      />

      {isLocked && (
        <Alert
          title={`Dữ liệu chấm công tháng ${dayjs(monthKey).format('MM/YYYY')} đã được chốt sổ.`}
          description="Mọi thao tác chỉnh sửa trực tiếp đều bị khóa cho tháng này."
          type="warning"
          showIcon
          icon={<LockOutlined />}
        />
      )}

      <KpiGrid cols={5}>
        <KpiCard label="Ngày đi làm" value={summary.total_present || 0} sub="Công trong tháng" icon={<UserOutlined />} tone="blue" />
        <KpiCard label="Số bữa ăn" value={mealDays} sub="Suất ăn tích lũy" icon={<CoffeeOutlined />} tone="green" />
        <KpiCard label="Số ca đêm" value={nightDays} sub={`PC ${fmt(totalNight)} đ`} icon={<MoonOutlined />} tone="purple" />
        <KpiCard label="Tiền ăn + PC đêm" value={`${fmt(totalMeal + totalNight)} đ`} sub="Tổng phụ cấp kỳ" icon={<DollarCircleOutlined />} tone="blue" />
        <KpiCard label="Lương cơ bản + PC" value={`${fmt(totalSalary)} đ`} sub={`Tháng ${dayjs(monthKey).format('MM/YYYY')}`} icon={<BankOutlined />} tone="orange" />
      </KpiGrid>

      {/* Shift summary */}
      <div className="ed-section">
        <div className="ed-section-title">Tổng hợp ca làm — Tháng {dayjs(monthKey).format('MM/YYYY')}</div>
        <Table
          dataSource={shiftSummaryData}
          rowKey="code"
          pagination={false}
          size="small"
          columns={[
            { title: 'Mã ca', dataIndex: 'code', key: 'code', width: 90, render: (v) => <span className="att-shift-badge">{v}</span> },
            { title: 'Tên ca', dataIndex: 'name', key: 'name' },
            { title: 'Số ngày', dataIndex: 'days', key: 'days', width: 90, align: 'center', render: (v) => <b>{v}</b> },
            { title: 'Tổng OT', dataIndex: 'ot', key: 'ot', width: 95, align: 'center', render: (v) => v > 0 ? <b style={{ color: 'var(--hl-orange)' }}>+{v.toFixed(1)}h</b> : '–' },
            { title: 'Tiền ăn + PC Đêm', dataIndex: 'totalMeal', key: 'totalMeal', width: 170, align: 'right', render: (v) => <b style={{ color: 'var(--hl-green)' }}>{fmt(v)} đ</b> },
          ]}
          locale={{ emptyText: 'Chưa có dữ liệu ca làm' }}
        />
      </div>

      {/* Attendance log */}
      <div className="ed-section">
        <div className="ed-section-title" style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: 8 }}>
          <span>Lịch chấm công — Tháng {dayjs(monthKey).format('MM/YYYY')}</span>
          <QuickFilterPills
            value={dayFilter}
            onChange={setDayFilter}
            options={[
              { value: 'all', label: 'Tất cả', count: days.length },
              { value: 'worked', label: 'Đi làm' },
              { value: 'ot', label: 'Có OT' },
              { value: 'issue', label: 'Bất thường / Vắng' },
            ]}
          />
        </div>
        {attLoading ? (
          <div className="ma-loading"><Spin /></div>
        ) : (
          <Table
            dataSource={filteredDays}
            rowKey="day"
            pagination={false}
            size="small"
            scroll={{ x: 1080, y: 400 }}
            columns={dayColumnsWithActions}
            rowClassName={(r) => (r.status === 'absent' ? 'ed-row-absent' : r.is_sunday || r.is_holiday ? 'ed-row-off' : '')}
            locale={{ emptyText: 'Chưa có dữ liệu chấm công' }}
          />
        )}
      </div>

      {/* Salary history */}
      <div className="ed-section">
        <div className="ed-section-title">Lịch sử lương</div>
        {salaryLoading ? (
          <div className="ma-loading"><Spin /></div>
        ) : (
          <Table
            dataSource={salaryHistory}
            rowKey="month_key"
            pagination={{ pageSize: 12, showTotal: (t) => `${t} tháng` }}
            size="small"
            scroll={{ x: 860 }}
            columns={salaryColumns}
            locale={{ emptyText: 'Chưa có dữ liệu lương' }}
          />
        )}
      </div>

      {/* Action modal */}
      <Modal
        title={
          actionModal?.action === 'convert_paid_leave'
            ? 'Chuyển sang nghỉ phép có phép (P)'
            : actionModal?.action === 'change_shift'
              ? 'Thay đổi mã ca làm việc'
              : 'Đánh dấu đi làm'
        }
        open={!!actionModal}
        onCancel={() => { setActionModal(null); form.resetFields(); }}
        okText="Xác nhận"
        onOk={() => form.submit()}
        confirmLoading={actionMut.isPending}
        centered
      >
        <div style={{ marginBottom: 12, fontSize: 12.5, color: 'var(--text-muted)' }}>
          Ngày: <b>{actionModal?.record?.work_date ? dayjs(actionModal.record.work_date).format('DD/MM/YYYY') : '–'}</b>
        </div>
        <Form
          form={form}
          layout="vertical"
          onFinish={(v) => {
            if (!actionModal) return;
            actionMut.mutate({
              employee_id: employeeId,
              work_date: actionModal.record.work_date,
              action: actionModal.action,
              reason: v.reason,
              shift_code: v.shift_code,
            });
          }}
        >
          {actionModal?.action === 'change_shift' && (
            <Form.Item name="shift_code" label="Mã ca mới" rules={[{ required: true, message: 'Chọn mã ca' }]}>
              <Select placeholder="Chọn mã ca" showSearch optionFilterProp="children">
                {shifts.map((s) => (
                  <Select.Option key={s.id} value={s.code}>{s.code} – {s.name}</Select.Option>
                ))}
              </Select>
            </Form.Item>
          )}
          <Form.Item name="reason" label="Lý do" rules={[{ required: true, message: 'Vui lòng nhập lý do' }]}>
            <Input.TextArea rows={3} placeholder="Nhập lý do..." />
          </Form.Item>
        </Form>
      </Modal>
    </div>
  );
}
