import { useState, useMemo, useEffect } from 'react';
import {
  Tabs, DatePicker, Button, Table, Tag, message, Modal, Form, Input, InputNumber,
  Select, Popconfirm, Upload, Badge, Tooltip, Statistic, Spin, Empty, Switch,
} from 'antd';
import {
  BankOutlined, WalletOutlined, GiftOutlined, UsergroupAddOutlined, UploadOutlined,
  PlusOutlined, DeleteOutlined, EyeOutlined, ManOutlined, WomanOutlined,
  DollarOutlined, ArrowUpOutlined, ArrowDownOutlined, FileExcelOutlined,
  CalendarOutlined, TeamOutlined, ThunderboltOutlined, EditOutlined,
} from '@ant-design/icons';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import dayjs from 'dayjs';
import { PageHeader, KpiGrid, KpiCard, normalizeSearchText } from '../components/Common/PageShell';
import api from '../api/client';
import useAuthStore from '../stores/authStore';

const { Option } = Select;

const CATEGORY_LABELS = {
  doan_phi: { text: 'Đoàn phí', color: 'blue' },
  kinh_phi: { text: 'Kinh phí', color: 'purple' },
  luong_bch: { text: 'Lương BCH', color: 'gold' },
  phi_ql: { text: 'Phí QL', color: 'default' },
  lai: { text: 'Lãi', color: 'green' },
  rut_sec: { text: 'Rút Séc', color: 'red' },
  thuong_le: { text: 'Thưởng lễ', color: 'magenta' },
  tham_hoi: { text: 'Thăm hỏi', color: 'orange' },
  nop_cap_tren: { text: 'Nộp cấp trên', color: 'cyan' },
  phi_ck: { text: 'Phí CK', color: 'default' },
  other: { text: 'Khác', color: 'default' },
};

const EVENT_TYPE_LABELS = {
  tet_duong: { text: 'Tết Dương lịch', color: '#ef4444', icon: '🎆' },
  tat_nien: { text: 'Tất niên', color: '#dc2626', icon: '🧧' },
  quocte_phunu: { text: 'Quốc tế Phụ nữ 8/3', color: '#ec4899', icon: '🌸' },
  gio_to: { text: 'Giỗ Tổ Hùng Vương', color: '#f59e0b', icon: '🏯' },
  le_304_105: { text: 'Lễ 30/4 & 1/5', color: '#22c55e', icon: '⭐' },
  quoc_khanh: { text: 'Quốc khánh 2/9', color: '#ef4444', icon: '🇻🇳' },
  trung_thu: { text: 'Trung thu', color: '#f59e0b', icon: '🥮' },
  phunu_vn: { text: 'Phụ nữ VN 20/10', color: '#ec4899', icon: '🌹' },
  ngay_nam: { text: 'Ngày Nam giới 19/11', color: '#3b82f6', icon: '👨' },
  other: { text: 'Khác', color: '#6b7280', icon: '📋' },
};

const POSITION_MAP = {
  chu_tich: { text: 'Chủ tịch', color: 'red' },
  pho_chu_tich: { text: 'Phó chủ tịch', color: 'orange' },
  thu_quy: { text: 'Thủ quỹ', color: 'purple' },
  uy_vien_bch: { text: 'Ủy viên BCH', color: 'gold' },
  doan_vien: { text: 'Đoàn viên', color: 'default' },
};

function fmt(n) {
  if (!n && n !== 0) return '—';
  return Math.round(n).toLocaleString('vi-VN');
}
// ─── Transaction Tab ──────────────────────────────────────────────────────────
function TransactionTab({ year }) {
  const { user } = useAuthStore();
  const isAdmin = user?.role === 'admin' || user?.role === 'accountant';
  const qc = useQueryClient();
  const [filterType, setFilterType] = useState(null);
  const [filterQuarter, setFilterQuarter] = useState(null);
  const [txModal, setTxModal] = useState(null);
  const [form] = Form.useForm();

  const { data: transactions = [], isLoading } = useQuery({
    queryKey: ['union-transactions', year, filterType, filterQuarter],
    queryFn: () => api.get('/union/transactions', {
      params: { year, ...(filterType ? { transaction_type: filterType } : {}), ...(filterQuarter ? { quarter: filterQuarter } : {}) },
    }).then(r => r.data),
  });

  const { data: summary } = useQuery({
    queryKey: ['union-summary', year],
    queryFn: () => api.get('/union/summary', { params: { year } }).then(r => r.data),
  });

  const saveMut = useMutation({
    mutationFn: (vals) => txModal?.id
      ? api.put(`/union/transactions/${txModal.id}`, vals)
      : api.post('/union/transactions', vals),
    onSuccess: () => {
      message.success(txModal?.id ? 'Đã cập nhật giao dịch' : 'Đã thêm giao dịch');
      setTxModal(null);
      form.resetFields();
      qc.invalidateQueries({ queryKey: ['union-transactions'] });
      qc.invalidateQueries({ queryKey: ['union-summary'] });
    },
    onError: (e) => message.error(e.response?.data?.detail || 'Lỗi'),
  });

  const deleteMut = useMutation({
    mutationFn: (id) => api.delete(`/union/transactions/${id}`),
    onSuccess: () => {
      message.success('Đã xóa giao dịch');
      qc.invalidateQueries({ queryKey: ['union-transactions'] });
      qc.invalidateQueries({ queryKey: ['union-summary'] });
    },
    onError: (e) => message.error(e.response?.data?.detail || 'Lỗi'),
  });

  useEffect(() => {
    if (txModal) {
      if (txModal.id) {
        form.setFieldsValue({ ...txModal, transaction_date: txModal.transaction_date ? dayjs(txModal.transaction_date) : null });
      } else {
        form.setFieldsValue({ transaction_type: 'bank', category: 'other', deposit: 0, withdrawal: 0 });
      }
    }
  }, [txModal, form]);

  const totals = useMemo(() => {
    const dep = transactions.reduce((s, t) => s + t.deposit, 0);
    const wd = transactions.reduce((s, t) => s + t.withdrawal, 0);
    return { deposit: dep, withdrawal: wd };
  }, [transactions]);
  const columns = [
    { title: 'Ngày', dataIndex: 'transaction_date', width: 100, render: (v) => v ? dayjs(v).format('DD/MM/YY') : '—' },
    { title: 'Nội dung', dataIndex: 'description', ellipsis: true, render: (v) => <span style={{ fontSize: 13 }}>{v}</span> },
    {
      title: 'Loại', dataIndex: 'category', width: 110,
      render: (v) => { const cat = CATEGORY_LABELS[v] || CATEGORY_LABELS.other; return <Tag style={{ borderRadius: 4 }} color={cat.color}>{cat.text}</Tag>; },
    },
    {
      title: 'Hình thức', dataIndex: 'transaction_type', width: 90, align: 'center',
      render: (v) => v === 'bank' ? <Tag icon={<BankOutlined />} color="blue">NH</Tag> : <Tag icon={<WalletOutlined />} color="green">TM</Tag>,
    },
    { title: 'Thu', dataIndex: 'deposit', width: 130, align: 'right', render: (v) => v > 0 ? <span style={{ color: 'var(--hl-green)', fontWeight: 600 }}>{fmt(v)}</span> : '—' },
    { title: 'Chi', dataIndex: 'withdrawal', width: 130, align: 'right', render: (v) => v > 0 ? <span style={{ color: 'var(--hl-red)', fontWeight: 600 }}>{fmt(v)}</span> : '—' },
    { title: 'Số dư', dataIndex: 'balance', width: 140, align: 'right', render: (v) => <b style={{ color: 'var(--text-main)' }}>{fmt(v)}</b> },
    ...(isAdmin ? [{
      title: '', width: 80, fixed: 'right',
      render: (_, r) => (
        <div style={{ display: 'flex', gap: 4 }}>
          <Button size="small" icon={<EditOutlined />} type="text" onClick={() => setTxModal(r)} />
          <Popconfirm title="Xóa giao dịch này?" okText="Xóa" cancelText="Hủy" onConfirm={() => deleteMut.mutate(r.id)}>
            <Button size="small" danger icon={<DeleteOutlined />} type="text" />
          </Popconfirm>
        </div>
      ),
    }] : []),
  ];

  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
      <KpiGrid cols={4}>
        <KpiCard label="Số dư ngân hàng" value={`${fmt(summary?.bank_balance || 0)} đ`} icon={<BankOutlined />} tone="blue" />
        <KpiCard label="Tổng thu" value={`${fmt(totals.deposit)} đ`} icon={<DollarOutlined />} tone="green" />
        <KpiCard label="Tổng chi" value={`${fmt(totals.withdrawal)} đ`} icon={<DollarOutlined />} tone="red" />
        <KpiCard label="Tồn quỹ tiền mặt" value={`${fmt(summary?.cash_balance || 0)} đ`} icon={<WalletOutlined />} tone="purple" />
      </KpiGrid>
      <div className="hl-toolbar">
        <div className="hl-toolbar-group">
          <Select value={filterType} onChange={setFilterType} allowClear placeholder="Hình thức" style={{ width: 145 }}>
            <Option value="bank">Ngân hàng</Option>
            <Option value="cash">Tiền mặt</Option>
          </Select>
          <Select value={filterQuarter} onChange={setFilterQuarter} allowClear placeholder="Quý" style={{ width: 110 }}>
            <Option value="Q1">Q1</Option><Option value="Q2">Q2</Option><Option value="Q3">Q3</Option><Option value="Q4">Q4</Option>
          </Select>
        </div>
        <div className="hl-toolbar-group">
          <Tag style={{ margin: 0 }}>{transactions.length} giao dịch</Tag>
          {isAdmin && <Button type="primary" icon={<PlusOutlined />} onClick={() => setTxModal({})}>Thêm giao dịch</Button>}
        </div>
      </div>
      <div className="hl-surface-card">
        <Table columns={columns} dataSource={transactions} rowKey="id" loading={isLoading} size="small"
          pagination={{ pageSize: 50 }} scroll={{ x: 900 }}
          locale={{ emptyText: 'Chưa có dữ liệu. Nhấn "Import Excel" để nhập.' }} />
      </div>
      <Modal
        title={<><DollarOutlined style={{ color: '#276EF1', marginRight: 8 }} />{txModal?.id ? 'Sửa giao dịch' : 'Thêm giao dịch công đoàn'}</>}
        open={!!txModal} onCancel={() => { setTxModal(null); form.resetFields(); }}
        onOk={() => form.submit()} okText={txModal?.id ? 'Cập nhật' : 'Tạo giao dịch'}
        confirmLoading={saveMut.isPending} destroyOnHidden>
        <Form form={form} layout="vertical" onFinish={(vals) => {
          saveMut.mutate({ ...vals, transaction_date: vals.transaction_date.format('YYYY-MM-DD') });
        }}>
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 12 }}>
            <Form.Item name="transaction_date" label="Ngày" rules={[{ required: true }]}>
              <DatePicker style={{ width: '100%' }} format="DD/MM/YYYY" />
            </Form.Item>
            <Form.Item name="transaction_type" label="Hình thức" rules={[{ required: true }]}>
              <Select><Option value="bank">Ngân hàng</Option><Option value="cash">Tiền mặt</Option></Select>
            </Form.Item>
          </div>
          <Form.Item name="description" label="Nội dung" rules={[{ required: true }]}>
            <Input.TextArea rows={2} />
          </Form.Item>
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 12 }}>
            <Form.Item name="deposit" label="Thu (đ)">
              <InputNumber style={{ width: '100%' }} min={0} step={100000}
                formatter={(v) => v ? Number(v).toLocaleString('vi-VN') : ''} parser={(v) => v?.replace(/[^\d]/g, '') || 0} />
            </Form.Item>
            <Form.Item name="withdrawal" label="Chi (đ)">
              <InputNumber style={{ width: '100%' }} min={0} step={100000}
                formatter={(v) => v ? Number(v).toLocaleString('vi-VN') : ''} parser={(v) => v?.replace(/[^\d]/g, '') || 0} />
            </Form.Item>
          </div>
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 12 }}>
            <Form.Item name="category" label="Phân loại">
              <Select>{Object.entries(CATEGORY_LABELS).map(([k, v]) => <Option key={k} value={k}>{v.text}</Option>)}</Select>
            </Form.Item>
            <Form.Item name="receipt_no" label="Số phiếu"><Input placeholder="PT / PC" /></Form.Item>
          </div>
          <Form.Item name="notes" label="Ghi chú"><Input /></Form.Item>
        </Form>
      </Modal>
    </div>
  );
}


// ─── Bulk Member Modal ────────────────────────────────────────────────────────
function BulkMemberModal({ open, event, onClose, onSuccess }) {
  const [form] = Form.useForm();
  const mut = useMutation({
    mutationFn: (vals) => api.post(`/union/events/${event?.id}/members/bulk-from-list`, vals),
    onSuccess: (res) => { message.success(`Đã phát cho ${res.data.count} đoàn viên`); form.resetFields(); onSuccess?.(); },
    onError: (e) => message.error(e.response?.data?.detail || 'Lỗi'),
  });
  return (
    <Modal title={<><ThunderboltOutlined style={{ color: '#276EF1', marginRight: 8 }} />Phát từ danh sách đoàn viên</>}
      open={open} onCancel={onClose} onOk={() => form.submit()} okText="Phát thưởng" confirmLoading={mut.isPending} destroyOnHidden>
      <Form form={form} layout="vertical" onFinish={(vals) => mut.mutate(vals)} initialValues={{ gender: null }}>
        <Form.Item name="amount_per_person" label="Số tiền / người (đ)" rules={[{ required: true }]}>
          <InputNumber style={{ width: '100%' }} min={0} step={50000}
            formatter={(v) => v ? Number(v).toLocaleString('vi-VN') : ''} parser={(v) => v?.replace(/[^\d]/g, '') || 0} />
        </Form.Item>
        <Form.Item name="gender" label="Lọc giới tính">
          <Select allowClear placeholder="Tất cả (Nam + Nữ)">
            <Option value="male">Chỉ Nam</Option><Option value="female">Chỉ Nữ</Option>
          </Select>
        </Form.Item>
      </Form>
    </Modal>
  );
}
// ─── Events Tab ───────────────────────────────────────────────────────────────
function EventsTab({ year }) {
  const { user } = useAuthStore();
  const isAdmin = user?.role === 'admin' || user?.role === 'accountant';
  const qc = useQueryClient();
  const [selectedEvent, setSelectedEvent] = useState(null);
  const [createModal, setCreateModal] = useState(false);
  const [bulkModal, setBulkModal] = useState(false);
  const [addMemberModal, setAddMemberModal] = useState(false);
  const [form] = Form.useForm();
  const [addForm] = Form.useForm();

  const { data: events = [], isLoading } = useQuery({
    queryKey: ['union-events', year],
    queryFn: () => api.get('/union/events', { params: { year } }).then(r => r.data),
  });

  const { data: members = [], isLoading: membersLoading } = useQuery({
    queryKey: ['union-event-members', selectedEvent?.id],
    queryFn: () => api.get(`/union/events/${selectedEvent.id}/members`).then(r => r.data),
    enabled: !!selectedEvent?.id,
  });

  const createMut = useMutation({
    mutationFn: (vals) => api.post('/union/events', vals),
    onSuccess: () => { message.success('Đã tạo sự kiện'); setCreateModal(false); form.resetFields(); qc.invalidateQueries({ queryKey: ['union-events'] }); },
    onError: (e) => message.error(e.response?.data?.detail || 'Lỗi'),
  });

  const addMemberMut = useMutation({
    mutationFn: (vals) => api.post(`/union/events/${selectedEvent?.id}/members`, vals),
    onSuccess: () => {
      message.success('Đã thêm đoàn viên'); setAddMemberModal(false); addForm.resetFields();
      qc.invalidateQueries({ queryKey: ['union-event-members', selectedEvent?.id] });
      qc.invalidateQueries({ queryKey: ['union-events'] });
    },
    onError: (e) => message.error(e.response?.data?.detail || 'Lỗi'),
  });

  const deleteEvMut = useMutation({
    mutationFn: (id) => api.delete(`/union/events/${id}`),
    onSuccess: () => { message.success('Đã xóa sự kiện'); setSelectedEvent(null); qc.invalidateQueries({ queryKey: ['union-events'] }); },
    onError: (e) => message.error(e.response?.data?.detail || 'Lỗi'),
  });

  const deleteMemberMut = useMutation({
    mutationFn: (mid) => api.delete(`/union/events/${selectedEvent?.id}/members/${mid}`),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['union-event-members', selectedEvent?.id] });
      qc.invalidateQueries({ queryKey: ['union-events'] });
    },
  });

  const totalAmount = events.reduce((s, e) => s + e.total_amount, 0);
  const totalMembers = events.reduce((s, e) => s + e.total_members, 0);

  const memberColumns = [
    { title: 'STT', width: 55, align: 'center', render: (_, __, i) => i + 1 },
    {
      title: 'Họ và Tên', dataIndex: 'full_name', width: 220,
      render: (v, r) => (
        <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
          {r.gender === 'male' ? <ManOutlined style={{ color: '#3b82f6' }} /> : <WomanOutlined style={{ color: '#ec4899' }} />}
          <span style={{ fontWeight: 500 }}>{v}</span>
          {r.employee_id && <Tooltip title="Đã liên kết NV"><Badge status="success" /></Tooltip>}
        </div>
      ),
    },
    { title: 'Giới tính', dataIndex: 'gender', width: 90, align: 'center', render: (v) => v === 'male' ? <Tag color="blue">Nam</Tag> : <Tag color="pink">Nữ</Tag> },
    { title: 'Số tiền', dataIndex: 'amount', width: 120, align: 'right', render: (v) => <b style={{ color: '#059669' }}>{fmt(v)} đ</b> },
    { title: 'Ghi chú', dataIndex: 'notes', ellipsis: true, render: (v) => v || '—' },
    ...(isAdmin ? [{
      title: '', width: 50,
      render: (_, r) => (
        <Popconfirm title="Xóa?" okText="Xóa" cancelText="Hủy" onConfirm={() => deleteMemberMut.mutate(r.id)}>
          <Button size="small" danger icon={<DeleteOutlined />} type="text" />
        </Popconfirm>
      ),
    }] : []),
  ];
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
      <KpiGrid cols={3}>
        <KpiCard label="Số sự kiện" value={events.length} sub={`Năm ${year}`} icon={<GiftOutlined />} tone="orange" />
        <KpiCard label="Tổng chi thưởng" value={`${fmt(totalAmount)} đ`} sub="Toàn bộ sự kiện" icon={<DollarOutlined />} tone="blue" />
        <KpiCard label="Tổng lượt nhận" value={totalMembers} sub="Đoàn viên tham gia" icon={<UsergroupAddOutlined />} tone="green" />
      </KpiGrid>
      <div className="hl-toolbar">
        <div style={{ fontSize: 13, color: 'var(--text-muted)' }}>{events.length} sự kiện trong năm {year}</div>
        {isAdmin && <Button type="primary" icon={<PlusOutlined />} onClick={() => setCreateModal(true)}>Tạo sự kiện</Button>}
      </div>
      {isLoading ? <div style={{ textAlign: 'center', padding: 40 }}><Spin size="large" /></div>
      : events.length === 0 ? <Empty description="Chưa có sự kiện nào" />
      : (
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(auto-fill, minmax(300px, 1fr))', gap: 12 }}>
          {events.map((ev) => {
            const meta = EVENT_TYPE_LABELS[ev.event_type] || EVENT_TYPE_LABELS.other;
            const isSelected = selectedEvent?.id === ev.id;
            return (
              <div
                key={ev.id}
                onClick={() => setSelectedEvent(isSelected ? null : ev)}
                style={{
                  background: isSelected ? 'var(--brand-primary-light)' : 'var(--bg-surface)',
                  border: isSelected ? '1.5px solid var(--brand-primary)' : '1px solid var(--border-color)',
                  borderRadius: 10,
                  padding: '14px 16px',
                  cursor: 'pointer',
                  transition: 'border-color 0.14s ease, background-color 0.14s ease',
                }}
              >
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start' }}>
                  <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
                    <span style={{ fontSize: 22 }}>{meta.icon}</span>
                    <div>
                      <div style={{ fontWeight: 700, fontSize: 13.5, color: 'var(--text-main)' }}>{ev.event_name}</div>
                      <Tag color={meta.color} style={{ fontSize: 10.5, marginTop: 4 }}>{meta.text}</Tag>
                    </div>
                  </div>
                  {isAdmin && (
                    <Popconfirm title="Xóa sự kiện này?" okText="Xóa" onConfirm={(e) => { e.stopPropagation(); deleteEvMut.mutate(ev.id); }}>
                      <Button size="small" danger type="text" icon={<DeleteOutlined />} onClick={(e) => e.stopPropagation()} />
                    </Popconfirm>
                  )}
                </div>
                <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 8, marginTop: 12 }}>
                  <div>
                    <div style={{ fontSize: 11, color: 'var(--text-muted)' }}>Số người</div>
                    <div style={{ fontWeight: 700, fontSize: 16, color: 'var(--text-main)' }}>{ev.total_members}
                      <span style={{ fontSize: 11, fontWeight: 400, color: 'var(--text-muted)', marginLeft: 4 }}>({ev.total_male}♂ {ev.total_female}♀)</span>
                    </div>
                  </div>
                  <div style={{ textAlign: 'right' }}>
                    <div style={{ fontSize: 11, color: 'var(--text-muted)' }}>Tổng tiền</div>
                    <div style={{ fontWeight: 700, fontSize: 16, color: 'var(--hl-green)' }}>{fmt(ev.total_amount)}đ</div>
                  </div>
                </div>
                {ev.amount_per_person > 0 && (
                  <div style={{ marginTop: 8, fontSize: 11.5, color: 'var(--text-secondary)', background: 'var(--bg-subtle)', border: '1px solid var(--border-color)', borderRadius: 6, padding: '4px 8px', textAlign: 'center' }}>
                    {fmt(ev.amount_per_person)} đ / người
                  </div>
                )}
              </div>
            );
          })}
        </div>
      )}
      {selectedEvent && (
        <div className="hl-surface-card">
          <div style={{ padding: '12px 16px', borderBottom: '1px solid var(--border-color)', background: 'var(--bg-subtle)', display: 'flex', justifyContent: 'space-between', alignItems: 'center', flexWrap: 'wrap', gap: 8 }}>
            <div>
              <span style={{ fontWeight: 700, fontSize: 14, color: 'var(--text-main)' }}>{selectedEvent.event_name}</span>
              <span style={{ color: 'var(--text-muted)', fontSize: 12, marginLeft: 8 }}>— {members.length} đoàn viên</span>
            </div>
            <div style={{ display: 'flex', gap: 8 }}>
              {isAdmin && (
                <>
                  <Button size="small" icon={<ThunderboltOutlined />} type="primary" onClick={() => setBulkModal(true)}>
                    Phát từ DS đoàn viên
                  </Button>
                  <Button size="small" icon={<PlusOutlined />} onClick={() => setAddMemberModal(true)}>Thêm 1 người</Button>
                </>
              )}
              <Button size="small" onClick={() => setSelectedEvent(null)}>Đóng</Button>
            </div>
          </div>
          <Table columns={memberColumns} dataSource={members} rowKey="id" loading={membersLoading} size="small"
            pagination={false} scroll={{ y: 400 }} locale={{ emptyText: 'Chưa có đoàn viên' }} />
        </div>
      )}
      <Modal title={<><GiftOutlined style={{ color: '#276EF1', marginRight: 8 }} />Tạo sự kiện công đoàn</>}
        open={createModal} onCancel={() => setCreateModal(false)} onOk={() => form.submit()}
        okText="Tạo sự kiện" confirmLoading={createMut.isPending} destroyOnHidden>
        <Form form={form} layout="vertical" onFinish={(vals) => {
          createMut.mutate({ ...vals, event_date: vals.event_date ? vals.event_date.format('YYYY-MM-DD') : null });
        }} initialValues={{ year, event_type: 'other', amount_per_person: 0 }}>
          <Form.Item name="event_name" label="Tên sự kiện" rules={[{ required: true }]}>
            <Input placeholder="VD: Tết Dương lịch 01/01/2026" />
          </Form.Item>
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 12 }}>
            <Form.Item name="event_date" label="Ngày sự kiện"><DatePicker style={{ width: '100%' }} format="DD/MM/YYYY" /></Form.Item>
            <Form.Item name="event_type" label="Loại sự kiện">
              <Select>{Object.entries(EVENT_TYPE_LABELS).map(([k, v]) => <Option key={k} value={k}>{v.icon} {v.text}</Option>)}</Select>
            </Form.Item>
          </div>
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 12 }}>
            <Form.Item name="year" label="Năm" rules={[{ required: true }]}><InputNumber style={{ width: '100%' }} /></Form.Item>
            <Form.Item name="amount_per_person" label="Số tiền / người (đ)">
              <InputNumber style={{ width: '100%' }} min={0} step={50000}
                formatter={(v) => v ? Number(v).toLocaleString('vi-VN') : ''} parser={(v) => v?.replace(/[^\d]/g, '') || 0} />
            </Form.Item>
          </div>
          <Form.Item name="notes" label="Ghi chú"><Input /></Form.Item>
        </Form>
      </Modal>
      <BulkMemberModal open={bulkModal} event={selectedEvent} onClose={() => setBulkModal(false)}
        onSuccess={() => { setBulkModal(false); qc.invalidateQueries({ queryKey: ['union-event-members', selectedEvent?.id] }); qc.invalidateQueries({ queryKey: ['union-events'] }); }} />
      <Modal title="Thêm đoàn viên vào sự kiện" open={addMemberModal}
        onCancel={() => { setAddMemberModal(false); addForm.resetFields(); }}
        onOk={() => addForm.submit()} okText="Thêm" confirmLoading={addMemberMut.isPending} destroyOnHidden>
        <Form form={addForm} layout="vertical" onFinish={(vals) => addMemberMut.mutate(vals)}
          initialValues={{ gender: 'male', amount: selectedEvent?.amount_per_person || 0 }}>
          <Form.Item name="full_name" label="Họ và tên" rules={[{ required: true }]}><Input /></Form.Item>
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 12 }}>
            <Form.Item name="gender" label="Giới tính">
              <Select><Option value="male">Nam</Option><Option value="female">Nữ</Option></Select>
            </Form.Item>
            <Form.Item name="amount" label="Số tiền (đ)" rules={[{ required: true }]}>
              <InputNumber style={{ width: '100%' }} min={0} step={50000}
                formatter={(v) => v ? Number(v).toLocaleString('vi-VN') : ''} parser={(v) => v?.replace(/[^\d]/g, '') || 0} />
            </Form.Item>
          </div>
          <Form.Item name="notes" label="Ghi chú"><Input /></Form.Item>
        </Form>
      </Modal>
    </div>
  );
}
// ─── Members Tab ──────────────────────────────────────────────────────────────
function MembersTab() {
  const { user } = useAuthStore();
  const isAdmin = user?.role === 'admin' || user?.role === 'accountant';
  const qc = useQueryClient();
  const [modal, setModal] = useState(null);
  const [form] = Form.useForm();

  const { data: members = [], isLoading } = useQuery({
    queryKey: ['union-members'],
    queryFn: () => api.get('/union/members').then(r => r.data),
  });

  const saveMut = useMutation({
    mutationFn: (vals) => modal?.id ? api.put(`/union/members/${modal.id}`, vals) : api.post('/union/members', vals),
    onSuccess: () => {
      message.success(modal?.id ? 'Đã cập nhật' : 'Đã thêm đoàn viên');
      setModal(null); form.resetFields();
      qc.invalidateQueries({ queryKey: ['union-members'] });
    },
    onError: (e) => message.error(e.response?.data?.detail || 'Lỗi'),
  });

  const toggleMut = useMutation({
    mutationFn: ({ id, is_active }) => api.patch(`/union/members/${id}/toggle-active`, { is_active }),
    onSuccess: () => qc.invalidateQueries({ queryKey: ['union-members'] }),
  });

  const deleteMut = useMutation({
    mutationFn: (id) => api.delete(`/union/members/${id}`),
    onSuccess: () => { message.success('Đã xóa đoàn viên'); qc.invalidateQueries({ queryKey: ['union-members'] }); },
    onError: (e) => message.error(e.response?.data?.detail || 'Lỗi'),
  });

  const activeMembers = members.filter(m => m.is_active);
  const bchMembers = members.filter(m => m.position !== 'doan_vien' && m.is_active);
  const monthlyBCH = bchMembers.reduce((s, m) => s + (m.bch_monthly_salary || 0), 0);

  const columns = [
    { title: 'STT', width: 55, align: 'center', render: (_, __, i) => i + 1 },
    {
      title: 'Họ và Tên', dataIndex: 'full_name', width: 220,
      render: (v, r) => (
        <div style={{ display: 'flex', alignItems: 'center', gap: 6 }}>
          {r.gender === 'male' ? <ManOutlined style={{ color: '#3b82f6' }} /> : <WomanOutlined style={{ color: '#ec4899' }} />}
          <span style={{ fontWeight: 500 }}>{v}</span>
        </div>
      ),
    },
    {
      title: 'Chức vụ', dataIndex: 'position', width: 140,
      render: (v) => { const p = POSITION_MAP[v] || POSITION_MAP.doan_vien; return <Tag color={p.color}>{p.text}</Tag>; },
    },
    { title: 'PC BCH/tháng', dataIndex: 'bch_monthly_salary', width: 130, align: 'right', render: (v) => v > 0 ? <b style={{ color: '#d97706' }}>{fmt(v)}đ</b> : '—' },
    { title: 'Ngày gia nhập', dataIndex: 'join_date', width: 120, render: (v) => v ? dayjs(v).format('DD/MM/YYYY') : '—' },
    {
      title: 'Trạng thái', dataIndex: 'is_active', width: 100, align: 'center',
      render: (v, r) => <Switch size="small" checked={v} disabled={!isAdmin} onChange={(val) => toggleMut.mutate({ id: r.id, is_active: val })} />,
    },
    ...(isAdmin ? [{
      title: '', width: 80, fixed: 'right',
      render: (_, r) => (
        <div style={{ display: 'flex', gap: 4 }}>
          <Button size="small" icon={<EditOutlined />} type="text"
            onClick={() => { setModal(r); form.setFieldsValue({ ...r, join_date: r.join_date ? dayjs(r.join_date) : null }); }} />
          <Popconfirm title="Xóa đoàn viên này?" okText="Xóa" cancelText="Hủy" onConfirm={() => deleteMut.mutate(r.id)}>
            <Button size="small" danger icon={<DeleteOutlined />} type="text" />
          </Popconfirm>
        </div>
      ),
    }] : []),
  ];
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
      <KpiGrid cols={4}>
        <KpiCard label="Tổng đoàn viên" value={members.length} icon={<UsergroupAddOutlined />} tone="blue" />
        <KpiCard label="Đang hoạt động" value={activeMembers.length} icon={<UsergroupAddOutlined />} tone="green" />
        <KpiCard label="Thành viên BCH" value={bchMembers.length} icon={<GiftOutlined />} tone="orange" />
        <KpiCard label="Quỹ lương BCH/tháng" value={`${fmt(monthlyBCH)} đ`} icon={<DollarOutlined />} tone="purple" />
      </KpiGrid>
      {bchMembers.length > 0 && (
        <div className="hl-notice-bar" style={{ flexDirection: 'column', alignItems: 'flex-start', padding: '12px 16px' }}>
          <div style={{ fontSize: 11.5, fontWeight: 700, color: 'var(--hl-orange)', letterSpacing: '0.04em' }}>BAN CHẤP HÀNH CÔNG ĐOÀN</div>
          <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
            {bchMembers.map((m) => {
              const p = POSITION_MAP[m.position] || POSITION_MAP.doan_vien;
              return (
                <div key={m.id} style={{ background: 'var(--bg-surface)', border: '1px solid var(--border-color)', borderRadius: 8, padding: '5px 11px', display: 'flex', alignItems: 'center', gap: 6 }}>
                  {m.gender === 'male' ? <ManOutlined style={{ color: 'var(--brand-primary)', fontSize: 12 }} /> : <WomanOutlined style={{ color: '#ec4899', fontSize: 12 }} />}
                  <span style={{ fontWeight: 600, fontSize: 12.5, color: 'var(--text-main)' }}>{m.full_name}</span>
                  <Tag color={p.color} style={{ fontSize: 10, margin: 0 }}>{p.text}</Tag>
                  {m.bch_monthly_salary > 0 && <span style={{ fontSize: 11.5, color: 'var(--hl-orange)', fontWeight: 600 }}>{fmt(m.bch_monthly_salary)}đ</span>}
                </div>
              );
            })}
          </div>
        </div>
      )}
      <div className="hl-toolbar">
        <div style={{ fontSize: 13, color: 'var(--text-muted)' }}>{members.length} đoàn viên</div>
        {isAdmin && (
          <Button type="primary" icon={<PlusOutlined />} onClick={() => { setModal({}); form.resetFields(); }}>
            Thêm đoàn viên
          </Button>
        )}
      </div>
      <div className="hl-surface-card">
        <Table columns={columns} dataSource={members} rowKey="id" loading={isLoading} size="small" pagination={{ pageSize: 50 }} scroll={{ x: 800 }} />
      </div>
      <Modal title={<><UsergroupAddOutlined style={{ color: '#276EF1', marginRight: 8 }} />{modal?.id ? 'Sửa đoàn viên' : 'Thêm đoàn viên'}</>}
        open={modal !== null} onCancel={() => { setModal(null); form.resetFields(); }}
        onOk={() => form.submit()} okText={modal?.id ? 'Cập nhật' : 'Thêm'} confirmLoading={saveMut.isPending} destroyOnHidden>
        <Form form={form} layout="vertical" onFinish={(vals) => {
          saveMut.mutate({ ...vals, join_date: vals.join_date ? vals.join_date.format('YYYY-MM-DD') : null });
        }} initialValues={{ gender: 'male', position: 'doan_vien', bch_monthly_salary: 0, is_active: true }}>
          <Form.Item name="full_name" label="Họ và tên" rules={[{ required: true }]}><Input /></Form.Item>
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 12 }}>
            <Form.Item name="gender" label="Giới tính">
              <Select><Option value="male">Nam</Option><Option value="female">Nữ</Option></Select>
            </Form.Item>
            <Form.Item name="position" label="Chức vụ">
              <Select>{Object.entries(POSITION_MAP).map(([k, v]) => <Option key={k} value={k}>{v.text}</Option>)}</Select>
            </Form.Item>
          </div>
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 12 }}>
            <Form.Item name="bch_monthly_salary" label="Phụ cấp BCH/tháng (đ)">
              <InputNumber style={{ width: '100%' }} min={0} step={100000}
                formatter={(v) => v ? Number(v).toLocaleString('vi-VN') : ''} parser={(v) => v?.replace(/[^\d]/g, '') || 0} />
            </Form.Item>
            <Form.Item name="join_date" label="Ngày gia nhập"><DatePicker style={{ width: '100%' }} format="DD/MM/YYYY" /></Form.Item>
          </div>
          <Form.Item name="notes" label="Ghi chú"><Input /></Form.Item>
        </Form>
      </Modal>
    </div>
  );
}
// ─── Main Component ───────────────────────────────────────────────────────────
export default function Union() {
  const { user } = useAuthStore();
  const isAdmin = user?.role === 'admin';
  const [year, setYear] = useState(dayjs().year());
  const yearOptions = Array.from({ length: 5 }, (_, i) => dayjs().year() - 2 + i);
  const qc = useQueryClient();

  const importMut = useMutation({
    mutationFn: (file) => {
      const fd = new FormData();
      fd.append('file', file);
      return api.post('/union/import', fd, { headers: { 'Content-Type': 'multipart/form-data' } });
    },
    onSuccess: (res) => {
      message.success(res.data.message);
      qc.invalidateQueries({ queryKey: ['union-transactions'] });
      qc.invalidateQueries({ queryKey: ['union-events'] });
      qc.invalidateQueries({ queryKey: ['union-summary'] });
    },
    onError: (e) => message.error(e.response?.data?.detail || 'Lỗi import'),
  });

  const tabItems = [
    {
      key: 'transactions',
      label: <span><BankOutlined style={{ marginRight: 6 }} />Sổ Thu Chi</span>,
      children: <TransactionTab year={year} />,
    },
    {
      key: 'events',
      label: <span><GiftOutlined style={{ marginRight: 6 }} />Sự kiện & Thưởng</span>,
      children: <EventsTab year={year} />,
    },
    {
      key: 'members',
      label: <span><UsergroupAddOutlined style={{ marginRight: 6 }} />Đoàn viên & BCH</span>,
      children: <MembersTab />,
    },
  ];

  return (
    <div className="hl-page">
      <PageHeader
        title="Quản lý Công đoàn"
        subtitle="ĐACS Công ty TNHH Hiệp Lợi — Sổ thu chi tài chính, sự kiện & đoàn viên"
        extra={
          <>
            <Select value={year} onChange={setYear} style={{ width: 110 }}>
              {yearOptions.map((y) => <Option key={y} value={y}>Năm {y}</Option>)}
            </Select>
            {isAdmin && (
              <Upload accept=".xls,.xlsx" showUploadList={false} beforeUpload={(file) => { importMut.mutate(file); return false; }}>
                <Button icon={<FileExcelOutlined />} type="primary" loading={importMut.isPending}>
                  Import Excel CĐ
                </Button>
              </Upload>
            )}
          </>
        }
      />
      <Tabs items={tabItems} defaultActiveKey="transactions" size="middle" />
    </div>
  );
}