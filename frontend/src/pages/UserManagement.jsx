import { useState, useEffect, useCallback, useMemo } from 'react';
import {
  Button, Table, Tag, Tooltip, Modal, Form, Input, Select,
  Popconfirm, message, Drawer, Badge, Space, Tabs,
} from 'antd';
import {
  UserAddOutlined, EditOutlined, DeleteOutlined,
  StopOutlined, CheckCircleOutlined, LogoutOutlined,
  ReloadOutlined, WifiOutlined, SearchOutlined,
  KeyOutlined, TeamOutlined, GlobalOutlined, SafetyCertificateOutlined,
} from '@ant-design/icons';
import api from '../api/client';
import {
  PageHeader,
  FilterToolbar,
  KpiGrid,
  KpiCard,
  normalizeSearchText,
} from '../components/Common/PageShell';

const ROLE_OPTIONS = [
  { value: 'admin',         label: 'Quản trị viên' },
  { value: 'accountant',    label: 'Kế toán' },
  { value: 'import_export', label: 'Xuất nhập khẩu' },
  { value: 'worker',        label: 'Nhân viên' },
];

const ROLE_COLORS = {
  admin: 'red',
  accountant: 'blue',
  import_export: 'purple',
  worker: 'cyan',
};

function parseServerDate(dt) {
  if (!dt) return null;
  const s = String(dt).trim();
  const normalized = /(Z|[+-]\d{2}:?\d{2})$/i.test(s) ? s : `${s}Z`;
  const d = new Date(normalized);
  return Number.isNaN(d.getTime()) ? null : d;
}

function timeAgo(dt) {
  const d = parseServerDate(dt);
  if (!d) return '—';
  const diff = Math.max(0, Math.floor((Date.now() - d.getTime()) / 1000));
  if (diff < 60) return `${diff}s trước`;
  if (diff < 3600) return `${Math.floor(diff / 60)}m trước`;
  if (diff < 86400) return `${Math.floor(diff / 3600)}h trước`;
  return `${Math.floor(diff / 86400)}d trước`;
}

function fmtDate(dt) {
  const d = parseServerDate(dt);
  return d ? d.toLocaleString('vi-VN') : '—';
}

export default function UserManagement() {
  const [users, setUsers] = useState([]);
  const [employees, setEmployees] = useState([]);
  const [loading, setLoading] = useState(false);
  const [saving, setSaving] = useState(false);
  const [createOpen, setCreateOpen] = useState(false);
  const [editUser, setEditUser] = useState(null);
  const [pwUser, setPwUser] = useState(null);
  const [sessionUser, setSessionUser] = useState(null);
  const [sessions, setSessions] = useState([]);
  const [sessLoading, setSessLoading] = useState(false);
  const [allSessions, setAllSessions] = useState([]);
  const [allSessLoading, setAllSessLoading] = useState(false);
  const [activeTab, setActiveTab] = useState('users');

  // Filter states
  const [searchText, setSearchText] = useState('');
  const [roleFilter, setRoleFilter] = useState(undefined);
  const [statusFilter, setStatusFilter] = useState('all');
  const [sessSearch, setSessSearch] = useState('');

  const [createForm] = Form.useForm();
  const [editForm] = Form.useForm();
  const [pwForm] = Form.useForm();

  // ── Fetch ──────────────────────────────────────────────────────────────────
  const fetchUsers = useCallback(async () => {
    setLoading(true);
    try {
      const res = await api.get('/admin/users');
      setUsers(res.data || []);
    } catch {
      message.error('Không lấy được danh sách người dùng');
    } finally {
      setLoading(false);
    }
  }, []);

  const fetchEmployees = useCallback(async () => {
    try {
      const res = await api.get('/employees', { params: { page_size: 500 } });
      setEmployees(res.data?.items || res.data || []);
    } catch {
      message.error('Không lấy được danh sách nhân viên');
    }
  }, []);

  const fetchAllSessions = useCallback(async () => {
    setAllSessLoading(true);
    try {
      const res = await api.get('/admin/sessions');
      setAllSessions(res.data || []);
    } catch {
      message.error('Không lấy được danh sách phiên đăng nhập');
    } finally {
      setAllSessLoading(false);
    }
  }, []);

  useEffect(() => { fetchUsers(); fetchEmployees(); }, [fetchUsers, fetchEmployees]);
  useEffect(() => {
    if (activeTab === 'sessions') fetchAllSessions();
  }, [activeTab, fetchAllSessions]);

  // Auto refresh online status every 30s
  useEffect(() => {
    const t = setInterval(fetchUsers, 30000);
    return () => clearInterval(t);
  }, [fetchUsers]);

  // ── Filtered datasets ──────────────────────────────────────────────────────
  const filteredUsers = useMemo(() => {
    const q = normalizeSearchText(searchText);
    return users.filter((u) => {
      if (roleFilter && u.role !== roleFilter) return false;
      if (statusFilter === 'active' && !u.is_active) return false;
      if (statusFilter === 'inactive' && u.is_active) return false;
      if (statusFilter === 'online' && !u.is_online) return false;
      if (q) {
        const hay = normalizeSearchText(`${u.username} ${u.full_name || ''} ${u.email || ''}`);
        if (!hay.includes(q)) return false;
      }
      return true;
    });
  }, [users, searchText, roleFilter, statusFilter]);

  const filteredSessions = useMemo(() => {
    const q = normalizeSearchText(sessSearch);
    if (!q) return allSessions;
    return allSessions.filter((s) => {
      const hay = normalizeSearchText(`${s.username || ''} ${s.device_name || ''} ${s.ip_address || ''}`);
      return hay.includes(q);
    });
  }, [allSessions, sessSearch]);

  const activeCount = useMemo(() => users.filter((u) => u.is_active).length, [users]);
  const onlineCount = useMemo(() => users.filter((u) => u.is_online).length, [users]);

  // ── Create user ────────────────────────────────────────────────────────────
  const handleCreate = async (values) => {
    setSaving(true);
    try {
      await api.post('/admin/users', { ...values, username: values.username?.trim() });
      message.success('Đã tạo tài khoản thành công');
      setCreateOpen(false);
      createForm.resetFields();
      fetchUsers();
    } catch (err) {
      message.error(err.response?.data?.detail || 'Tạo tài khoản thất bại');
    } finally {
      setSaving(false);
    }
  };

  // ── Edit user ──────────────────────────────────────────────────────────────
  const openEdit = (user) => {
    setEditUser(user);
    editForm.setFieldsValue({ full_name: user.full_name, role: user.role, employee_id: user.employee_id });
  };

  const handleEdit = async (values) => {
    setSaving(true);
    try {
      await api.put(`/admin/users/${editUser.id}`, values);
      message.success('Đã cập nhật thông tin tài khoản');
      setEditUser(null);
      fetchUsers();
    } catch (err) {
      message.error(err.response?.data?.detail || 'Cập nhật thất bại');
    } finally {
      setSaving(false);
    }
  };

  // ── Set password ───────────────────────────────────────────────────────────
  const handleSetPassword = async (values) => {
    setSaving(true);
    try {
      await api.put(`/admin/users/${pwUser.id}/password`, { new_password: values.new_password });
      message.success(`Đã đặt lại mật khẩu cho @${pwUser.username}`);
      setPwUser(null);
      pwForm.resetFields();
    } catch (err) {
      message.error(err.response?.data?.detail || 'Đặt lại mật khẩu thất bại');
    } finally {
      setSaving(false);
    }
  };

  // ── Toggle active ──────────────────────────────────────────────────────────
  const handleToggleActive = async (user) => {
    try {
      const res = await api.put(`/admin/users/${user.id}/toggle-active`);
      message.success(res.data.detail);
      fetchUsers();
    } catch (err) {
      message.error(err.response?.data?.detail || 'Thao tác thất bại');
    }
  };

  // ── Delete ─────────────────────────────────────────────────────────────────
  const handleDelete = async (user) => {
    try {
      await api.delete(`/admin/users/${user.id}`);
      message.success(`Đã xóa tài khoản @${user.username}`);
      fetchUsers();
    } catch (err) {
      message.error(err.response?.data?.detail || 'Xóa tài khoản thất bại');
    }
  };

  // ── Sessions ───────────────────────────────────────────────────────────────
  const openSessions = async (user) => {
    setSessionUser(user);
    setSessLoading(true);
    try {
      const res = await api.get(`/admin/users/${user.id}/sessions`);
      setSessions(res.data || []);
    } catch {
      message.error('Không lấy được danh sách phiên');
    } finally {
      setSessLoading(false);
    }
  };

  const revokeSession = async (sessionId, userId) => {
    try {
      await api.delete(`/admin/users/${userId}/sessions/${sessionId}`);
      message.success('Đã thu hồi phiên thiết bị');
      if (sessionUser) openSessions(sessionUser);
      if (activeTab === 'sessions') fetchAllSessions();
      fetchUsers();
    } catch (err) {
      message.error(err.response?.data?.detail || 'Thu hồi thất bại');
    }
  };

  const revokeAllSessions = async (userId) => {
    try {
      const res = await api.delete(`/admin/users/${userId}/sessions`);
      message.success(res.data.detail);
      if (sessionUser) openSessions(sessionUser);
      if (activeTab === 'sessions') fetchAllSessions();
      fetchUsers();
    } catch (err) {
      message.error(err.response?.data?.detail || 'Thu hồi thất bại');
    }
  };

  // ── Table columns ──────────────────────────────────────────────────────────
  const columns = [
    {
      title: '#',
      dataIndex: 'id',
      width: 54,
      render: (v) => <span className="um-id">#{v}</span>,
    },
    {
      title: 'Người dùng',
      key: 'user',
      render: (_, r) => (
        <div className="um-user-cell">
          <div
            className="um-avatar"
            style={{
              background: r.is_active
                ? 'linear-gradient(135deg, #0c1d33, var(--brand-primary))'
                : 'var(--text-muted)',
            }}
          >
            {(r.full_name || r.username)[0].toUpperCase()}
          </div>
          <div>
            <div className="um-username">{r.full_name || r.username}</div>
            <div className="um-user-sub">@{r.username}</div>
          </div>
        </div>
      ),
    },
    {
      title: 'Quyền hạn',
      dataIndex: 'role',
      width: 140,
      render: (v) => (
        <Tag color={ROLE_COLORS[v]} style={{ fontSize: 11, margin: 0 }}>
          {ROLE_OPTIONS.find((o) => o.value === v)?.label || v}
        </Tag>
      ),
    },
    {
      title: 'Trạng thái',
      key: 'status',
      width: 135,
      render: (_, r) => (
        <div style={{ display: 'flex', flexDirection: 'column', gap: 3 }}>
          {r.is_active
            ? <Tag color="success" style={{ fontSize: 10.5, margin: 0, width: 'fit-content' }}>Hoạt động</Tag>
            : <Tag color="default" style={{ fontSize: 10.5, margin: 0, width: 'fit-content' }}>Vô hiệu hóa</Tag>
          }
          {r.is_active && (
            r.is_online
              ? <span className="um-online"><Badge status="success" /> Online</span>
              : <span className="um-offline"><Badge status="default" /> {timeAgo(r.last_seen)}</span>
          )}
        </div>
      ),
    },
    {
      title: 'Phiên đăng nhập',
      key: 'sessions',
      width: 125,
      render: (_, r) => (
        <Tooltip title="Xem thiết bị đang đăng nhập">
          <button type="button" className="um-sess-btn" onClick={() => openSessions(r)}>
            <WifiOutlined style={{ color: r.active_sessions > 0 ? 'var(--brand-primary)' : 'var(--text-muted)' }} />
            <span>{r.active_sessions} thiết bị</span>
          </button>
        </Tooltip>
      ),
    },
    {
      title: 'Thao tác',
      key: 'actions',
      width: 185,
      align: 'center',
      render: (_, r) => (
        <Space size={4}>
          <Tooltip title="Sửa thông tin">
            <Button size="small" icon={<EditOutlined />} onClick={() => openEdit(r)} />
          </Tooltip>
          <Tooltip title="Đặt lại mật khẩu">
            <Button size="small" icon={<KeyOutlined />} onClick={() => setPwUser(r)} />
          </Tooltip>
          <Tooltip title={r.is_active ? 'Vô hiệu hóa' : 'Kích hoạt lại'}>
            <Popconfirm
              title={`${r.is_active ? 'Vô hiệu hóa' : 'Kích hoạt'} tài khoản @${r.username}?`}
              onConfirm={() => handleToggleActive(r)}
              okText="Xác nhận" cancelText="Hủy"
            >
              <Button
                size="small"
                icon={r.is_active ? <StopOutlined /> : <CheckCircleOutlined />}
                danger={r.is_active}
              />
            </Popconfirm>
          </Tooltip>
          <Tooltip title="Đăng xuất tất cả thiết bị">
            <Popconfirm
              title={`Đăng xuất tất cả thiết bị của @${r.username}?`}
              onConfirm={() => revokeAllSessions(r.id)}
              okText="Xác nhận" cancelText="Hủy"
            >
              <Button size="small" icon={<LogoutOutlined />} />
            </Popconfirm>
          </Tooltip>
          <Tooltip title="Xóa vĩnh viễn">
            <Popconfirm
              title={`Xóa tài khoản @${r.username}? Không thể khôi phục!`}
              onConfirm={() => handleDelete(r)}
              okText="Xóa" okType="danger" cancelText="Hủy"
            >
              <Button size="small" icon={<DeleteOutlined />} danger />
            </Popconfirm>
          </Tooltip>
        </Space>
      ),
    },
  ];

  const sessionCols = (showUser = false) => [
    ...(showUser ? [{
      title: 'Tài khoản',
      dataIndex: 'username',
      width: 115,
      render: (v) => <span style={{ fontWeight: 700, fontSize: 12, color: 'var(--brand-primary)' }}>@{v}</span>,
    }] : []),
    {
      title: 'Thiết bị & IP',
      dataIndex: 'device_name',
      render: (v, r) => (
        <div>
          <div style={{ fontWeight: 600, fontSize: 12.5, color: 'var(--text-main)' }}>{v || 'Thiết bị chưa xác định'}</div>
          <div style={{ fontSize: 11, color: 'var(--text-muted)', display: 'flex', alignItems: 'center', gap: 4, marginTop: 2 }}>
            <GlobalOutlined style={{ color: 'var(--brand-primary)' }} />
            <span style={{ fontVariantNumeric: 'tabular-nums' }}>{r.ip_address || '—'}</span>
          </div>
        </div>
      ),
    },
    {
      title: 'Trạng thái',
      key: 'online',
      width: 105,
      render: (_, r) => r.is_online
        ? <Tag color="success" style={{ fontSize: 10.5, margin: 0 }}>Online</Tag>
        : (r.is_active
          ? <Tag color="warning" style={{ fontSize: 10.5, margin: 0 }}>Không hoạt động</Tag>
          : <Tag color="default" style={{ fontSize: 10.5, margin: 0 }}>Đã đăng xuất</Tag>
        ),
    },
    {
      title: 'Hoạt động cuối',
      dataIndex: 'last_active_at',
      width: 145,
      render: (v) => (
        <div style={{ fontSize: 11.5 }}>
          <div style={{ color: 'var(--text-main)', fontWeight: 600 }}>{timeAgo(v)}</div>
          <div style={{ color: 'var(--text-muted)', fontSize: 10.5 }}>{fmtDate(v)}</div>
        </div>
      ),
    },
    {
      title: 'Đăng nhập lúc',
      dataIndex: 'created_at',
      width: 145,
      render: (v) => <span style={{ fontSize: 11.5, color: 'var(--text-secondary)' }}>{fmtDate(v)}</span>,
    },
    {
      title: '',
      key: 'kick',
      width: 90,
      align: 'center',
      render: (_, r) => r.is_active
        ? (
          <Popconfirm
            title="Thu hồi phiên đăng nhập trên thiết bị này?"
            onConfirm={() => revokeSession(r.id, r.user_id)}
            okText="Thu hồi" okType="danger" cancelText="Hủy"
          >
            <Button size="small" danger icon={<LogoutOutlined />}>Kick</Button>
          </Popconfirm>
        )
        : <span style={{ fontSize: 11, color: 'var(--text-muted)' }}>Đã thu hồi</span>,
    },
  ];

  return (
    <div className="hl-page">
      <PageHeader
        title="Quản lý người dùng & phiên"
        subtitle="Phân quyền tài khoản, theo dõi thiết bị đăng nhập và thu hồi phiên truy cập"
        prefix={<SafetyCertificateOutlined style={{ color: 'var(--brand-primary)', fontSize: 18 }} />}
        extra={
          <Space>
            <Button
              icon={<ReloadOutlined />}
              onClick={() => { fetchUsers(); if (activeTab === 'sessions') fetchAllSessions(); }}
            >
              Làm mới
            </Button>
            <Button
              type="primary"
              icon={<UserAddOutlined />}
              onClick={() => setCreateOpen(true)}
            >
              Thêm tài khoản
            </Button>
          </Space>
        }
      />

      <KpiGrid cols={3}>
        <KpiCard
          label="Tổng tài khoản"
          value={users.length}
          sub={`${users.length - activeCount} đang vô hiệu hóa`}
          icon={<TeamOutlined />}
          tone="blue"
        />
        <KpiCard
          label="Đang hoạt động"
          value={activeCount}
          sub="Được phép đăng nhập hệ thống"
          icon={<CheckCircleOutlined />}
          tone="green"
        />
        <KpiCard
          label="Đang trực tuyến"
          value={onlineCount}
          sub="Cập nhật tự động mỗi 30 giây"
          icon={<WifiOutlined />}
          tone="orange"
        />
      </KpiGrid>

      <Tabs
        activeKey={activeTab}
        onChange={setActiveTab}
        size="small"
        style={{ marginBottom: 0 }}
        items={[
          {
            key: 'users',
            label: <span><TeamOutlined /> Danh sách tài khoản ({users.length})</span>,
          },
          {
            key: 'sessions',
            label: (
              <span>
                <GlobalOutlined /> Phiên đăng nhập
                {allSessions.filter((s) => s.is_online).length > 0 && (
                  <Badge
                    count={allSessions.filter((s) => s.is_online).length}
                    style={{ marginLeft: 6, background: '#047857', color: '#ffffff' }}
                  />
                )}
              </span>
            ),
          },
        ]}
      />

      {activeTab === 'users' && (
        <>
          <FilterToolbar>
            <Input
              placeholder="Tìm tên đăng nhập, họ tên, email..."
              prefix={<SearchOutlined style={{ color: 'var(--text-muted)' }} />}
              value={searchText}
              onChange={(e) => setSearchText(e.target.value)}
              allowClear
              style={{ width: 260 }}
            />
            <Select
              placeholder="Lọc theo quyền"
              value={roleFilter}
              onChange={setRoleFilter}
              allowClear
              options={ROLE_OPTIONS}
              style={{ width: 165 }}
            />
            <Select
              value={statusFilter}
              onChange={setStatusFilter}
              style={{ width: 160 }}
              options={[
                { value: 'all', label: 'Tất cả trạng thái' },
                { value: 'active', label: 'Đang hoạt động' },
                { value: 'online', label: 'Đang online' },
                { value: 'inactive', label: 'Đã vô hiệu hóa' },
              ]}
            />
          </FilterToolbar>

          <div className="um-table-card">
            <Table
              dataSource={filteredUsers}
              columns={columns}
              rowKey="id"
              loading={loading}
              size="small"
              scroll={{ x: 820 }}
              pagination={{ pageSize: 20, showSizeChanger: false, showTotal: (t) => `${t} tài khoản` }}
              rowClassName={(r) => (!r.is_active ? 'um-row-disabled' : '')}
            />
          </div>
        </>
      )}

      {activeTab === 'sessions' && (
        <>
          <FilterToolbar
            right={
              <span style={{ fontSize: 12, color: 'var(--text-muted)', fontVariantNumeric: 'tabular-nums' }}>
                {allSessions.filter((s) => s.is_online).length} online · {allSessions.length} phiên hoạt động
              </span>
            }
          >
            <Input
              placeholder="Tìm tài khoản, thiết bị, địa chỉ IP..."
              prefix={<SearchOutlined style={{ color: 'var(--text-muted)' }} />}
              value={sessSearch}
              onChange={(e) => setSessSearch(e.target.value)}
              allowClear
              style={{ width: 280 }}
            />
          </FilterToolbar>

          <div className="um-table-card">
            <Table
              dataSource={filteredSessions}
              columns={sessionCols(true)}
              rowKey="id"
              loading={allSessLoading}
              size="small"
              scroll={{ x: 780 }}
              pagination={{ pageSize: 30, showSizeChanger: false, showTotal: (t) => `${t} phiên` }}
            />
          </div>
        </>
      )}

      {/* ── Modal Tạo user ── */}
      <Modal
        title={<span><UserAddOutlined /> Thêm tài khoản mới</span>}
        open={createOpen}
        onCancel={() => { setCreateOpen(false); createForm.resetFields(); }}
        onOk={() => createForm.submit()}
        confirmLoading={saving}
        okText="Tạo tài khoản"
        cancelText="Hủy"
        width={430}
      >
        <Form form={createForm} layout="vertical" onFinish={handleCreate} style={{ marginTop: 12 }}>
          <Form.Item name="username" label="Tên đăng nhập" rules={[{ required: true, message: 'Vui lòng nhập tên đăng nhập' }]}>
            <Input prefix="@" placeholder="username" />
          </Form.Item>
          <Form.Item name="full_name" label="Họ và tên">
            <Input placeholder="Nguyễn Văn A" />
          </Form.Item>
          <Form.Item
            name="password"
            label="Mật khẩu"
            rules={[
              { required: true, message: 'Vui lòng nhập mật khẩu' },
              { min: 6, message: 'Tối thiểu 6 ký tự' },
            ]}
          >
            <Input.Password placeholder="Tối thiểu 6 ký tự" />
          </Form.Item>
          <Form.Item name="role" label="Quyền hạn" initialValue="worker">
            <Select options={ROLE_OPTIONS} />
          </Form.Item>
          <Form.Item name="employee_id" label="Liên kết nhân viên (tùy chọn)">
            <Select
              showSearch
              placeholder="Chọn nhân viên"
              optionFilterProp="label"
              allowClear
              options={employees.map((e) => ({
                value: e.id,
                label: `[${e.employee_code}] ${e.full_name} - ${e.department || ''}`,
              }))}
            />
          </Form.Item>
        </Form>
      </Modal>

      {/* ── Modal Sửa user ── */}
      <Modal
        title={<span><EditOutlined /> Sửa thông tin — @{editUser?.username}</span>}
        open={!!editUser}
        onCancel={() => setEditUser(null)}
        onOk={() => editForm.submit()}
        confirmLoading={saving}
        okText="Lưu thay đổi"
        cancelText="Hủy"
        width={400}
      >
        <Form form={editForm} layout="vertical" onFinish={handleEdit} style={{ marginTop: 12 }}>
          <Form.Item name="full_name" label="Họ và tên" rules={[{ required: true, message: 'Vui lòng nhập họ tên' }]}>
            <Input />
          </Form.Item>
          <Form.Item name="role" label="Quyền hạn">
            <Select options={ROLE_OPTIONS} />
          </Form.Item>
          <Form.Item name="employee_id" label="Liên kết nhân viên">
            <Select
              showSearch
              placeholder="Chọn nhân viên"
              optionFilterProp="label"
              allowClear
              options={employees.map((e) => ({
                value: e.id,
                label: `[${e.employee_code}] ${e.full_name} - ${e.department || ''}`,
              }))}
            />
          </Form.Item>
        </Form>
      </Modal>

      {/* ── Modal Đặt lại mật khẩu ── */}
      <Modal
        title={<span><KeyOutlined /> Đặt lại mật khẩu — @{pwUser?.username}</span>}
        open={!!pwUser}
        onCancel={() => { setPwUser(null); pwForm.resetFields(); }}
        onOk={() => pwForm.submit()}
        confirmLoading={saving}
        okText="Đặt mật khẩu"
        cancelText="Hủy"
        width={380}
      >
        <Form form={pwForm} layout="vertical" onFinish={handleSetPassword} style={{ marginTop: 12 }}>
          <Form.Item
            name="new_password"
            label="Mật khẩu mới"
            rules={[
              { required: true, message: 'Vui lòng nhập mật khẩu mới' },
              { min: 6, message: 'Tối thiểu 6 ký tự' },
            ]}
          >
            <Input.Password placeholder="Nhập mật khẩu mới" />
          </Form.Item>
          <Form.Item
            name="confirm"
            label="Xác nhận mật khẩu"
            dependencies={['new_password']}
            rules={[
              { required: true, message: 'Vui lòng xác nhận mật khẩu' },
              ({ getFieldValue }) => ({
                validator(_, value) {
                  if (!value || getFieldValue('new_password') === value) return Promise.resolve();
                  return Promise.reject(new Error('Mật khẩu xác nhận không khớp'));
                },
              }),
            ]}
          >
            <Input.Password placeholder="Nhập lại mật khẩu" />
          </Form.Item>
        </Form>
      </Modal>

      {/* ── Drawer Sessions của 1 user ── */}
      <Drawer
        title={
          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <WifiOutlined style={{ color: 'var(--brand-primary)' }} />
            <span>Thiết bị đăng nhập — @{sessionUser?.username}</span>
            {sessionUser?.is_online && <Badge status="success" text="Online" />}
          </div>
        }
        open={!!sessionUser}
        onClose={() => setSessionUser(null)}
        size={640}
        extra={
          sessionUser?.active_sessions > 0 && (
            <Popconfirm
              title="Đăng xuất TẤT CẢ thiết bị của tài khoản này?"
              onConfirm={() => revokeAllSessions(sessionUser.id)}
              okText="Đăng xuất hết" okType="danger" cancelText="Hủy"
            >
              <Button danger size="small" icon={<LogoutOutlined />}>
                Kick tất cả
              </Button>
            </Popconfirm>
          )
        }
      >
        <Table
          dataSource={sessions}
          columns={sessionCols(false)}
          rowKey="id"
          loading={sessLoading}
          size="small"
          pagination={false}
        />
      </Drawer>
    </div>
  );
}
