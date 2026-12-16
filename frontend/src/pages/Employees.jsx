import { useState, useMemo } from 'react';
import {
  Table, Button, Modal, Form, Input, InputNumber, Select, DatePicker,
  Switch, Space, message, Tag, Popconfirm, Tooltip,
} from 'antd';
import {
  PlusOutlined, EditOutlined, DeleteOutlined, SearchOutlined, CalendarOutlined,
  UserOutlined, TeamOutlined, CheckCircleOutlined, UserAddOutlined,
  StopOutlined, CoffeeOutlined, EyeOutlined,
} from '@ant-design/icons';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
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

export default function Employees() {
  const navigate = useNavigate();
  const { user } = useAuthStore();
  const isWorker = user?.role === 'worker';
  const [modal, setModal] = useState(false);
  const [editing, setEditing] = useState(null);
  const [search, setSearch] = useState('');
  const [deptFilter, setDeptFilter] = useState(null);
  const [shiftFilter, setShiftFilter] = useState(null);
  const [statusFilter, setStatusFilter] = useState('all'); // all | active | new | leaving | left
  const { monthKey, setMonthKey } = useMonthStore();
  const [form] = Form.useForm();
  const qc = useQueryClient();

  const { data, isLoading } = useQuery({
    queryKey: ['employees', monthKey],
    queryFn: () =>
      api.get('/employees', {
        params: { page: 1, page_size: 200, month_key: monthKey || undefined },
      }).then((r) => r.data),
  });

  const { data: departments = [] } = useQuery({
    queryKey: ['departments'],
    queryFn: () => api.get('/employees/departments').then((r) => r.data),
  });

  const { data: shifts = [] } = useQuery({
    queryKey: ['shifts'],
    queryFn: () => api.get('/shifts').then((r) => r.data),
  });

  const save = useMutation({
    mutationFn: (v) => {
      const p = { ...v };
      if (p.join_date) p.join_date = p.join_date.format('YYYY-MM-DD');
      if (p.leave_date) p.leave_date = p.leave_date.format('YYYY-MM-DD');
      return editing ? api.put(`/employees/${editing.id}`, p) : api.post('/employees', p);
    },
    onSuccess: () => {
      message.success('Lưu thông tin nhân viên thành công!');
      qc.invalidateQueries({ queryKey: ['employees'] });
      qc.invalidateQueries({ queryKey: ['attendance'] });
      qc.invalidateQueries({ queryKey: ['schedule'] });
      qc.invalidateQueries({ queryKey: ['payroll-att'] });
      qc.invalidateQueries({ queryKey: ['overtime'] });
      qc.invalidateQueries({ queryKey: ['leave-summary'] });
      setModal(false);
      setEditing(null);
    },
    onError: (e) => message.error(e.response?.data?.detail || 'Lỗi khi lưu nhân viên'),
  });

  const del = useMutation({
    mutationFn: (id) => api.delete(`/employees/${id}`),
    onSuccess: () => {
      message.success('Đã xóa nhân viên!');
      qc.invalidateQueries({ queryKey: ['employees'] });
      qc.invalidateQueries({ queryKey: ['attendance'] });
      qc.invalidateQueries({ queryKey: ['schedule'] });
      qc.invalidateQueries({ queryKey: ['payroll-att'] });
      qc.invalidateQueries({ queryKey: ['overtime'] });
      qc.invalidateQueries({ queryKey: ['leave-summary'] });
    },
    onError: (e) => message.error(e.response?.data?.detail || 'Không thể xóa nhân viên'),
  });

  const openEdit = (r) => {
    setEditing(r);
    form.setFieldsValue({
      ...r,
      join_date: r.join_date ? dayjs(r.join_date) : null,
      leave_date: r.leave_date ? dayjs(r.leave_date) : null,
    });
    setModal(true);
  };

  const getMonthStatus = (emp) => {
    if (!monthKey) return 'active';
    const monthStart = dayjs(`${monthKey}-01`);
    const monthEnd = monthStart.endOf('month');
    const joined = emp.join_date ? dayjs(emp.join_date) : null;
    const left = emp.leave_date ? dayjs(emp.leave_date) : null;
    if (left && left.isBefore(monthStart)) return 'left';
    if (joined && joined.isAfter(monthEnd)) return 'not_yet';
    if (left && left.isBefore(monthEnd)) return 'leaving';
    if (joined && joined.isAfter(monthStart)) return 'new';
    return 'active';
  };

  const statusMap = {
    active: { color: 'success', text: 'Đang làm' },
    new: { color: 'processing', text: 'Mới vào' },
    leaving: { color: 'warning', text: 'Sắp nghỉ' },
    left: { color: 'error', text: 'Đã nghỉ' },
    not_yet: { color: 'default', text: 'Chưa vào' },
  };

  const allItems = data?.items || [];

  const stats = useMemo(() => {
    let active = 0, left = 0, newly = 0, leaving = 0;
    allItems.forEach((e) => {
      const st = getMonthStatus(e);
      if (st === 'active' || st === 'new') active++;
      if (st === 'left') left++;
      if (st === 'new') newly++;
      if (st === 'leaving') leaving++;
    });
    return { total: allItems.length, active, left, newly, leaving };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [allItems, monthKey]);

  const filteredItems = useMemo(() => {
    const q = normalizeSearchText(search);
    return allItems.filter((emp) => {
      if (deptFilter && emp.department !== deptFilter) return false;
      if (shiftFilter && emp.default_shift_code !== shiftFilter) return false;
      const st = getMonthStatus(emp);
      if (statusFilter === 'active' && st !== 'active' && st !== 'new') return false;
      if (statusFilter === 'new' && st !== 'new') return false;
      if (statusFilter === 'leaving' && st !== 'leaving') return false;
      if (statusFilter === 'left' && st !== 'left') return false;
      if (q) {
        const hay = normalizeSearchText(`${emp.employee_code} ${emp.full_name} ${emp.department || ''} ${emp.position || ''} ${emp.default_shift_code || ''}`);
        if (!hay.includes(q)) return false;
      }
      return true;
    });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [allItems, search, deptFilter, shiftFilter, statusFilter, monthKey]);

  const columns = [
    {
      title: 'Mã NV',
      dataIndex: 'employee_code',
      width: 78,
      fixed: 'left',
      sorter: (a, b) => String(a.employee_code || '').localeCompare(String(b.employee_code || ''), undefined, { numeric: true }),
      render: (t) => <span className="emp-code">#{t}</span>,
    },
    {
      title: 'Họ tên & Chức vụ',
      dataIndex: 'full_name',
      width: 230,
      fixed: 'left',
      sorter: (a, b) => String(a.full_name || '').localeCompare(String(b.full_name || ''), 'vi'),
      render: (t, r) => (
        <div className="emp-name-cell" onClick={() => navigate(`/employees/${r.id}`)}>
          <div className="emp-avatar">{(t || '?')[0].toUpperCase()}</div>
          <div style={{ minWidth: 0 }}>
            <div className="emp-name">{t}</div>
            {r.position && <div className="emp-pos">{r.position}</div>}
          </div>
        </div>
      ),
    },
    {
      title: 'Bộ phận',
      dataIndex: 'department',
      width: 145,
      sorter: (a, b) => String(a.department || '').localeCompare(String(b.department || ''), 'vi'),
      render: (t) => t ? <span className="emp-dept">{t}</span> : <span className="emp-dash">—</span>,
    },
    {
      title: 'Ca mặc định',
      dataIndex: 'default_shift_code',
      width: 96,
      align: 'center',
      render: (t) => t ? <Tag color="blue" style={{ margin: 0 }}>{t}</Tag> : <span className="emp-dash">—</span>,
    },
    {
      title: 'Lương cơ bản',
      key: 'salary',
      width: 138,
      align: 'right',
      sorter: (a, b) => Number(a.month_salary ?? a.base_salary ?? 0) - Number(b.month_salary ?? b.base_salary ?? 0),
      render: (_, r) => {
        const val = r.month_salary !== null ? r.month_salary : r.base_salary;
        return val ? (
          <span style={{ fontWeight: 700, color: r.month_salary !== null ? 'var(--hl-green)' : 'var(--text-main)' }}>
            {Number(val).toLocaleString('vi-VN')} đ
          </span>
        ) : <span className="emp-dash">—</span>;
      },
    },
    {
      title: 'Ngày vào',
      dataIndex: 'join_date',
      width: 108,
      sorter: (a, b) => String(a.join_date || '').localeCompare(String(b.join_date || '')),
      render: (d) => d ? <span style={{ color: 'var(--text-secondary)' }}>{dayjs(d).format('DD/MM/YYYY')}</span> : <span className="emp-dash">—</span>,
    },
    {
      title: 'Ngày nghỉ',
      dataIndex: 'leave_date',
      width: 108,
      render: (d) => d ? <span style={{ color: 'var(--hl-red)', fontWeight: 600 }}>{dayjs(d).format('DD/MM/YYYY')}</span> : <span className="emp-dash">—</span>,
    },
    {
      title: `T.${dayjs(monthKey).format('M/YY')}`,
      key: 'month_status',
      width: 102,
      align: 'center',
      render: (_, r) => {
        const st = getMonthStatus(r);
        if (!st) return '—';
        const { color, text } = statusMap[st];
        return <Tag color={color} style={{ margin: 0 }}>{text}</Tag>;
      },
    },
    {
      title: 'Thao tác',
      key: 'actions',
      width: 132,
      fixed: 'right',
      align: 'center',
      render: (_, r) => (
        <Space size={2}>
          <Tooltip title="Xem hồ sơ & chấm công">
            <Button type="text" size="small" icon={<EyeOutlined />} onClick={() => navigate(`/employees/${r.id}`)} />
          </Tooltip>
          <Tooltip title="Xem chi tiết tiền ăn">
            <Button
              type="text"
              size="small"
              icon={<CoffeeOutlined />}
              onClick={() => {
                const start = dayjs(monthKey).startOf('month').format('YYYY-MM-DD');
                const end = dayjs(monthKey).endOf('month').format('YYYY-MM-DD');
                const nightRate = localStorage.getItem('nightAllowanceRate') || '100000';
                navigate(`/meal-allowance/${r.id}?month_key=${monthKey}&start_date=${start}&end_date=${end}&night_rate=${nightRate}`);
              }}
            />
          </Tooltip>
          {!isWorker && (
            <>
              <Tooltip title="Chỉnh sửa">
                <Button type="text" size="small" icon={<EditOutlined />} onClick={() => openEdit(r)} />
              </Tooltip>
              <Popconfirm
                title={`Xóa nhân viên ${r.full_name}?`}
                onConfirm={() => del.mutate(r.id)}
                okText="Xóa"
                cancelText="Hủy"
                okButtonProps={{ danger: true }}
              >
                <Tooltip title="Xóa nhân viên">
                  <Button type="text" size="small" icon={<DeleteOutlined />} danger />
                </Tooltip>
              </Popconfirm>
            </>
          )}
        </Space>
      ),
    },
  ];

  const hasFilter = Boolean(search || deptFilter || shiftFilter || statusFilter !== 'all');

  return (
    <div className="hl-page">
      <PageHeader
        title="Danh sách nhân viên"
        chips={
          <span className="emp-stat-chip">
            <CalendarOutlined style={{ fontSize: 10 }} />
            Kỳ Tháng {dayjs(monthKey).format('MM/YYYY')}
          </span>
        }
        extra={
          !isWorker && (
            <Button
              type="primary"
              icon={<PlusOutlined />}
              onClick={() => {
                setEditing(null);
                form.resetFields();
                setModal(true);
              }}
            >
              Thêm nhân viên
            </Button>
          )
        }
      />

      <KpiGrid cols={4}>
        <KpiCard
          label="Tổng nhân sự"
          value={stats.total}
          sub={`Hiển thị ${filteredItems.length} nhân viên`}
          icon={<TeamOutlined />}
          tone="blue"
          onClick={() => setStatusFilter('all')}
        />
        <KpiCard
          label="Đang làm việc"
          value={stats.active}
          sub={`Tháng ${dayjs(monthKey).format('MM/YYYY')}`}
          icon={<CheckCircleOutlined />}
          tone="green"
          onClick={() => setStatusFilter('active')}
        />
        <KpiCard
          label="Mới vào kỳ này"
          value={stats.newly}
          sub={stats.leaving > 0 ? `${stats.leaving} sắp nghỉ` : 'Ổn định nhân sự'}
          icon={<UserAddOutlined />}
          tone="orange"
          onClick={() => setStatusFilter('new')}
        />
        <KpiCard
          label="Đã nghỉ việc"
          value={stats.left}
          sub="Trước kỳ đang chọn"
          icon={<StopOutlined />}
          tone="red"
          onClick={() => setStatusFilter('left')}
        />
      </KpiGrid>

      <FilterToolbar
        right={
          <QuickFilterPills
            value={statusFilter}
            onChange={setStatusFilter}
            options={[
              { value: 'all', label: 'Tất cả', count: stats.total },
              { value: 'active', label: 'Đang làm', count: stats.active },
              { value: 'new', label: 'Mới vào', count: stats.newly },
              { value: 'left', label: 'Đã nghỉ', count: stats.left },
            ]}
          />
        }
      >
        <DatePicker
          picker="month"
          value={dayjs(monthKey)}
          onChange={(d) => d && setMonthKey(d.format('YYYY-MM'))}
          format="[Tháng] MM/YYYY"
          style={{ width: 150 }}
          allowClear={false}
          suffixIcon={<CalendarOutlined style={{ color: 'var(--text-muted)' }} />}
        />

        {!isWorker && (
          <Select
            placeholder="Tất cả bộ phận"
            allowClear
            showSearch
            style={{ width: 165 }}
            value={deptFilter}
            onChange={setDeptFilter}
            options={departments.map((d) => ({ value: d, label: d }))}
          />
        )}

        <Select
          placeholder="Tất cả ca"
          allowClear
          showSearch
          style={{ width: 125 }}
          value={shiftFilter}
          onChange={setShiftFilter}
          options={shifts.map((s) => ({ value: s.code, label: s.code }))}
        />

        <Input
          placeholder="Tìm mã NV, họ tên, chức vụ..."
          prefix={<SearchOutlined style={{ color: 'var(--text-muted)' }} />}
          style={{ width: 225 }}
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          allowClear
        />

        {hasFilter && (
          <Button
            size="small"
            onClick={() => {
              setSearch('');
              setDeptFilter(null);
              setShiftFilter(null);
              setStatusFilter('all');
            }}
          >
            Xóa lọc
          </Button>
        )}
      </FilterToolbar>

      <div className="hl-surface-card">
        <Table
          columns={columns}
          dataSource={filteredItems}
          rowKey="id"
          loading={isLoading}
          size="small"
          scroll={{ x: 1020 }}
          pagination={{
            pageSize: 50,
            showSizeChanger: true,
            pageSizeOptions: ['25', '50', '100'],
            showTotal: (t) => `Tổng ${t} nhân viên`,
            size: 'small',
          }}
        />
      </div>

      {/* Add / Edit Modal */}
      <Modal
        title={
          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <UserOutlined style={{ color: 'var(--brand-primary)' }} />
            <span>{editing ? 'Chỉnh sửa thông tin nhân viên' : 'Thêm nhân viên mới'}</span>
          </div>
        }
        open={modal}
        onCancel={() => setModal(false)}
        onOk={() => form.submit()}
        confirmLoading={save.isPending}
        width={640}
        okText="Lưu thông tin"
        cancelText="Hủy"
      >
        <Form
          form={form}
          layout="vertical"
          onFinish={(v) => save.mutate(v)}
          style={{ marginTop: 14 }}
          initialValues={{ is_active: true, base_salary: 0 }}
        >
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0 16px' }}>
            <Form.Item name="employee_code" label="Mã NV" rules={[{ required: true, message: 'Nhập mã nhân viên' }]}>
              <Input disabled={!!editing} />
            </Form.Item>
            <Form.Item name="full_name" label="Họ tên" rules={[{ required: true, message: 'Nhập họ tên nhân viên' }]}>
              <Input />
            </Form.Item>
            <Form.Item name="department" label="Bộ phận">
              <Select allowClear showSearch placeholder="Chọn bộ phận" options={departments.map((d) => ({ value: d, label: d }))} />
            </Form.Item>
            <Form.Item name="position" label="Chức vụ"><Input /></Form.Item>
            <Form.Item name="default_shift_code" label="Ca mặc định">
              <Select allowClear showSearch options={shifts.map((s) => ({ value: s.code, label: `${s.code} — ${s.name}` }))} />
            </Form.Item>
            <Form.Item name="base_salary" label="Lương cơ bản">
              <InputNumber
                min={0}
                step={100000}
                style={{ width: '100%' }}
                formatter={(v) => `${v}`.replace(/\B(?=(\d{3})+(?!\d))/g, ',')}
                parser={(v) => v.replace(/\$\s?|(,*)/g, '')}
              />
            </Form.Item>
            <Form.Item name="join_date" label="Ngày vào"><DatePicker style={{ width: '100%' }} format="DD/MM/YYYY" /></Form.Item>
            <Form.Item name="leave_date" label="Ngày nghỉ"><DatePicker style={{ width: '100%' }} format="DD/MM/YYYY" /></Form.Item>
            <Form.Item name="gender" label="Giới tính">
              <Select options={[{ value: 'Nam' }, { value: 'Nữ' }]} allowClear />
            </Form.Item>
            <Form.Item name="is_active" label="Đang làm việc" valuePropName="checked"><Switch size="small" /></Form.Item>
          </div>
          <Form.Item name="notes" label="Ghi chú"><Input.TextArea rows={2} /></Form.Item>
        </Form>
      </Modal>
    </div>
  );
}
