import { useState, useMemo } from 'react';
import {
  Table, Button, Modal, Form, Input, InputNumber, TimePicker,
  Switch, Space, message, Tag, Popconfirm, Tooltip,
} from 'antd';
import {
  PlusOutlined, EditOutlined, DeleteOutlined, ScheduleOutlined,
  SearchOutlined, MoonOutlined, ClockCircleOutlined, CoffeeOutlined,
} from '@ant-design/icons';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import dayjs from 'dayjs';
import api from '../api/client';
import {
  PageHeader,
  FilterToolbar,
  KpiGrid,
  KpiCard,
  QuickFilterPills,
  normalizeSearchText,
} from '../components/Common/PageShell';

export default function Shifts() {
  const [modal, setModal] = useState(false);
  const [editing, setEditing] = useState(null);
  const [search, setSearch] = useState('');
  const [typeFilter, setTypeFilter] = useState('all'); // all | day | night | leave | ot
  const [form] = Form.useForm();
  const qc = useQueryClient();

  const { data: shifts = [], isLoading } = useQuery({
    queryKey: ['shifts'],
    queryFn: () => api.get('/shifts').then((r) => r.data),
  });

  const save = useMutation({
    mutationFn: (v) => {
      const p = { ...v };
      if (p.start_time) p.start_time = p.start_time.format('HH:mm:ss');
      if (p.end_time) p.end_time = p.end_time.format('HH:mm:ss');
      return editing ? api.put(`/shifts/${editing.id}`, p) : api.post('/shifts', p);
    },
    onSuccess: () => {
      message.success('Lưu mã ca thành công!');
      qc.invalidateQueries({ queryKey: ['shifts'] });
      setModal(false);
      setEditing(null);
    },
    onError: (e) => message.error(e.response?.data?.detail || 'Lỗi khi lưu mã ca'),
  });

  const del = useMutation({
    mutationFn: (id) => api.delete(`/shifts/${id}`),
    onSuccess: () => {
      message.success('Đã xóa mã ca!');
      qc.invalidateQueries({ queryKey: ['shifts'] });
    },
    onError: (e) => message.error(e.response?.data?.detail || 'Không thể xóa mã ca đang được sử dụng'),
  });

  const openEdit = (r) => {
    setEditing(r);
    form.setFieldsValue({
      ...r,
      start_time: r.start_time ? dayjs(r.start_time, 'HH:mm:ss') : null,
      end_time: r.end_time ? dayjs(r.end_time, 'HH:mm:ss') : null,
    });
    setModal(true);
  };

  const counts = useMemo(() => ({
    all: shifts.length,
    day: shifts.filter((s) => !s.is_night_shift && !s.is_leave_code).length,
    night: shifts.filter((s) => s.is_night_shift).length,
    leave: shifts.filter((s) => s.is_leave_code).length,
    ot: shifts.filter((s) => (s.default_overtime_hours || 0) > 0).length,
  }), [shifts]);

  const filteredShifts = useMemo(() => {
    const q = normalizeSearchText(search);
    return shifts.filter((s) => {
      if (typeFilter === 'day' && (s.is_night_shift || s.is_leave_code)) return false;
      if (typeFilter === 'night' && !s.is_night_shift) return false;
      if (typeFilter === 'leave' && !s.is_leave_code) return false;
      if (typeFilter === 'ot' && !(s.default_overtime_hours > 0)) return false;
      if (q) {
        const hay = normalizeSearchText(`${s.code} ${s.name} ${s.notes || ''}`);
        if (!hay.includes(q)) return false;
      }
      return true;
    });
  }, [shifts, search, typeFilter]);

  const fmtTime = (t) => (t ? String(t).slice(0, 5) : '–');

  const columns = [
    {
      title: 'Mã ca',
      dataIndex: 'code',
      width: 82,
      sorter: (a, b) => String(a.code || '').localeCompare(String(b.code || '')),
      render: (t) => <Tag color="blue" style={{ fontWeight: 700, margin: 0 }}>{t}</Tag>,
    },
    {
      title: 'Tên ca làm việc',
      dataIndex: 'name',
      width: 170,
      render: (t) => <span style={{ fontWeight: 600 }}>{t}</span>,
    },
    { title: 'Giờ vào', dataIndex: 'start_time', width: 82, render: fmtTime, align: 'center' },
    { title: 'Giờ ra', dataIndex: 'end_time', width: 82, render: fmtTime, align: 'center' },
    { title: 'Giờ chuẩn', dataIndex: 'standard_hours', width: 86, align: 'center', render: (v) => (v ? `${v}h` : '–') },
    {
      title: 'OT mặc định',
      dataIndex: 'default_overtime_hours',
      width: 92,
      align: 'center',
      render: (v) => (v > 0 ? <Tag color="orange">+{v}h</Tag> : '–'),
    },
    {
      title: 'Tiền ăn',
      dataIndex: 'meal_allowance',
      width: 112,
      align: 'right',
      render: (v) => (v > 0 ? <b style={{ color: 'var(--hl-green)' }}>{Number(v).toLocaleString('vi-VN')} đ</b> : '–'),
    },
    { title: 'Bữa', dataIndex: 'meal_count', width: 58, align: 'center', render: (v) => (v > 0 ? v : '–') },
    {
      title: 'Phân loại',
      key: 'flags',
      width: 150,
      render: (_, r) => (
        <Space size={4} wrap>
          {r.is_night_shift && <Tag color="purple" style={{ margin: 0 }}>Ca đêm</Tag>}
          {r.is_leave_code && <Tag color="orange" style={{ margin: 0 }}>Mã nghỉ</Tag>}
          {r.is_paid_leave && <Tag color="green" style={{ margin: 0 }}>Có lương</Tag>}
          {!r.is_night_shift && !r.is_leave_code && <Tag style={{ margin: 0 }}>Ca ngày</Tag>}
        </Space>
      ),
    },
    { title: 'Ghi chú', dataIndex: 'notes', render: (v) => v || <span style={{ color: 'var(--text-muted)' }}>–</span> },
    {
      title: 'Thao tác',
      width: 84,
      fixed: 'right',
      align: 'center',
      render: (_, r) => (
        <Space size={2}>
          <Tooltip title="Chỉnh sửa mã ca">
            <Button type="text" size="small" icon={<EditOutlined />} onClick={() => openEdit(r)} />
          </Tooltip>
          <Popconfirm title={`Xóa mã ca ${r.code}?`} onConfirm={() => del.mutate(r.id)} okText="Xóa" cancelText="Hủy" okButtonProps={{ danger: true }}>
            <Tooltip title="Xóa mã ca">
              <Button type="text" size="small" icon={<DeleteOutlined />} danger />
            </Tooltip>
          </Popconfirm>
        </Space>
      ),
    },
  ];

  return (
    <div className="hl-page">
      <PageHeader
        title="Quản lý mã ca làm việc"
        subtitle="Danh mục khung giờ ca ngày, ca đêm, giờ chuẩn, tiền ăn và mã nghỉ phép"
        extra={
          <Button
            type="primary"
            icon={<PlusOutlined />}
            onClick={() => {
              setEditing(null);
              form.resetFields();
              setModal(true);
            }}
          >
            Thêm mã ca
          </Button>
        }
      />

      <KpiGrid cols={4}>
        <KpiCard label="Tổng mã ca" value={counts.all} sub="Đang cấu hình" icon={<ScheduleOutlined />} tone="blue" />
        <KpiCard label="Ca ngày" value={counts.day} sub="Ca sản xuất & văn phòng" icon={<ClockCircleOutlined />} tone="green" />
        <KpiCard label="Ca đêm" value={counts.night} sub="Hưởng phụ cấp đêm" icon={<MoonOutlined />} tone="purple" />
        <KpiCard label="Mã nghỉ / Có OT" value={`${counts.leave} / ${counts.ot}`} sub="Mã nghỉ · Ca có OT mặc định" icon={<CoffeeOutlined />} tone="orange" />
      </KpiGrid>

      <FilterToolbar
        right={
          <QuickFilterPills
            value={typeFilter}
            onChange={setTypeFilter}
            options={[
              { value: 'all', label: 'Tất cả', count: counts.all },
              { value: 'day', label: 'Ca ngày', count: counts.day },
              { value: 'night', label: 'Ca đêm', count: counts.night },
              { value: 'leave', label: 'Mã nghỉ', count: counts.leave },
              { value: 'ot', label: 'Có OT', count: counts.ot },
            ]}
          />
        }
      >
        <Input
          placeholder="Tìm mã ca, tên ca, ghi chú..."
          prefix={<SearchOutlined style={{ color: 'var(--text-muted)' }} />}
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          allowClear
          style={{ width: 240 }}
        />
      </FilterToolbar>

      <div className="hl-surface-card">
        <Table
          columns={columns}
          dataSource={filteredShifts}
          rowKey="id"
          loading={isLoading}
          size="small"
          pagination={false}
          scroll={{ x: 1020 }}
          locale={{ emptyText: 'Không tìm thấy mã ca phù hợp' }}
        />
      </div>

      <Modal
        title={editing ? `Chỉnh sửa mã ca ${editing.code}` : 'Thêm mã ca mới'}
        open={modal}
        onCancel={() => setModal(false)}
        onOk={() => form.submit()}
        confirmLoading={save.isPending}
        width={620}
        okText="Lưu mã ca"
        cancelText="Hủy"
      >
        <Form
          form={form}
          layout="vertical"
          onFinish={(v) => save.mutate(v)}
          style={{ marginTop: 14 }}
          initialValues={{ standard_hours: 8, break_minutes: 60, default_overtime_hours: 0, meal_allowance: 0, meal_count: 0 }}
        >
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '0 16px' }}>
            <Form.Item name="code" label="Mã ca" rules={[{ required: true, message: 'Vui lòng nhập mã ca' }]}>
              <Input placeholder="VD: X, D, N, XNU..." disabled={!!editing} />
            </Form.Item>
            <Form.Item name="name" label="Tên ca" rules={[{ required: true, message: 'Vui lòng nhập tên ca' }]}>
              <Input placeholder="VD: Ca ngày, Ca đêm..." />
            </Form.Item>
            <Form.Item name="start_time" label="Giờ vào">
              <TimePicker format="HH:mm" style={{ width: '100%' }} />
            </Form.Item>
            <Form.Item name="end_time" label="Giờ ra">
              <TimePicker format="HH:mm" style={{ width: '100%' }} />
            </Form.Item>
            <Form.Item name="standard_hours" label="Giờ chuẩn">
              <InputNumber min={0} max={24} step={0.5} style={{ width: '100%' }} />
            </Form.Item>
            <Form.Item name="default_overtime_hours" label="OT mặc định (giờ)">
              <InputNumber min={0} max={12} step={0.5} style={{ width: '100%' }} />
            </Form.Item>
            <Form.Item name="meal_allowance" label="Tiền ăn (VND)">
              <InputNumber
                min={0}
                step={5000}
                style={{ width: '100%' }}
                formatter={(v) => `${v}`.replace(/\B(?=(\d{3})+(?!\d))/g, ',')}
                parser={(v) => v.replace(/\$\s?|(,*)/g, '')}
              />
            </Form.Item>
            <Form.Item name="meal_count" label="Số bữa ăn">
              <InputNumber min={0} max={4} style={{ width: '100%' }} />
            </Form.Item>
          </div>
          <div style={{ display: 'flex', gap: 28, flexWrap: 'wrap' }}>
            <Form.Item name="is_night_shift" label="Ca đêm" valuePropName="checked"><Switch size="small" /></Form.Item>
            <Form.Item name="is_leave_code" label="Mã nghỉ" valuePropName="checked"><Switch size="small" /></Form.Item>
            <Form.Item name="is_paid_leave" label="Nghỉ có lương" valuePropName="checked"><Switch size="small" /></Form.Item>
          </div>
          <Form.Item name="notes" label="Ghi chú"><Input.TextArea rows={2} /></Form.Item>
        </Form>
      </Modal>
    </div>
  );
}
