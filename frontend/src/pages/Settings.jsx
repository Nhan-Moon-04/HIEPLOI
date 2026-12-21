import { useState, useEffect, useCallback } from 'react';
import { Form, Input, Button, message, Radio, Table, Tag, Popconfirm } from 'antd';
import {
  UserOutlined,
  LockOutlined,
  BankOutlined,
  FormatPainterOutlined,
  SaveOutlined,
  CheckOutlined,
  SunOutlined,
  MoonOutlined,
  LoadingOutlined,
  KeyOutlined,
  IdcardOutlined,
  MailOutlined,
  InfoCircleOutlined,
  SettingOutlined,
  LaptopOutlined,
  LogoutOutlined,
  ReloadOutlined,
  GlobalOutlined,
  LayoutOutlined,
} from '@ant-design/icons';
import useAuthStore from '../stores/authStore';
import useThemeStore from '../stores/themeStore';
import { PageHeader } from '../components/Common/PageShell';

const COLORS = [
  { name: 'Xanh Hàng Hải (Chuẩn)', value: '#154d86' },
  { name: 'Xanh Ngọc Cảng',        value: '#0d736b' },
  { name: 'Xanh MISA',             value: '#276EF1' },
  { name: 'Tím Hoàng Gia',         value: '#7209b7' },
  { name: 'Hổ Phách',              value: '#b45309' },
  { name: 'Đỏ Đô',                 value: '#be123c' },
];

const SIDEBAR_THEMES = [
  { key: 'navy',   name: 'Xanh Hải Quân',  desc: 'Mặc định đậm',    bg: '#0c1d33', accent: '#5cb5f7', checkColor: '#fff' },
  { key: 'light',  name: 'Sáng Tối Giản',  desc: 'Nền trắng sạch',  bg: '#ffffff', accent: '#154d86', checkColor: '#154d86' },
  { key: 'blue',   name: 'Xanh Dương',     desc: 'Xanh đại dương',  bg: '#133e6e', accent: '#7dd3fc', checkColor: '#fff' },
  { key: 'indigo', name: 'Xanh Chàm',      desc: 'Slate hiện đại',  bg: '#1e293b', accent: '#60a5fa', checkColor: '#fff' },
  { key: 'slate',  name: 'Xám Than',       desc: 'Tối trung tính',  bg: '#18181b', accent: '#60a5fa', checkColor: '#fff' },
  { key: 'teal',   name: 'Xanh Ngọc',      desc: 'Ngọc lục bảo',    bg: '#0b3b38', accent: '#5eead4', checkColor: '#fff' },
];

const NAV_ITEMS = [
  { key: 'profile',       icon: <IdcardOutlined />,        label: 'Hồ sơ & Mật khẩu' },
  { key: 'sessions',      icon: <LaptopOutlined />,        label: 'Thiết bị & Phiên' },
  { key: 'appearance',    icon: <FormatPainterOutlined />, label: 'Giao diện' },
  { key: 'company',       icon: <BankOutlined />,          label: 'Công ty' },
  { key: 'salary_config', icon: <SaveOutlined />,          label: 'Cấu hình tính lương' },
];

const ROLE_LABELS = {
  admin: 'Quản trị viên',
  accountant: 'Kế toán',
  import_export: 'Xuất nhập khẩu',
  worker: 'Nhân viên',
};

const DEFAULT_COMPANY = {
  name: 'CÔNG TY TNHH HIỆP LỢI',
  mst: '3701609885',
  address: 'Số 123, Đường ABC, KCN VSIP, Bình Dương',
  phone: '',
};

function loadCompanyInfo() {
  try {
    const raw = localStorage.getItem('hl_company_info');
    return raw ? { ...DEFAULT_COMPANY, ...JSON.parse(raw) } : DEFAULT_COMPANY;
  } catch {
    return DEFAULT_COMPANY;
  }
}

function fmtDate(dt) {
  if (!dt) return '—';
  const s = String(dt).trim();
  const normalized = /(Z|[+-]\d{2}:?\d{2})$/i.test(s) ? s : `${s}Z`;
  const d = new Date(normalized);
  return Number.isNaN(d.getTime()) ? '—' : d.toLocaleString('vi-VN');
}

export default function Settings() {
  const {
    user,
    sessionId,
    updateProfile,
    changePassword,
    getSessions,
    revokeSession,
    revokeAllOtherSessions,
  } = useAuthStore();
  const { mode, primaryColor, sidebarTheme, setTheme, setSidebarTheme } = useThemeStore();
  const [activeTab, setActiveTab] = useState('profile');
  const [profileLoading, setProfileLoading] = useState(false);
  const [otStyle, setOtStyle] = useState(() => localStorage.getItem('otCalculationStyle') || 'old');
  const [pwLoading, setPwLoading] = useState(false);
  const [mySessions, setMySessions] = useState([]);
  const [sessLoading, setSessLoading] = useState(false);
  const [pwForm] = Form.useForm();

  const handleOtStyleChange = (e) => {
    const val = e.target.value;
    setOtStyle(val);
    localStorage.setItem('otCalculationStyle', val);
    message.success('Đã lưu cấu hình tính tăng ca');
  };

  const visibleNavItems = NAV_ITEMS.filter((item) => {
    if (user?.role === 'worker') {
      return item.key === 'profile' || item.key === 'sessions' || item.key === 'appearance';
    }
    return true;
  });

  const loadMySessions = useCallback(async () => {
    setSessLoading(true);
    const res = await getSessions();
    setSessLoading(false);
    if (res.success) {
      setMySessions(res.data || []);
    } else {
      message.error(res.error || 'Không tải được danh sách thiết bị');
    }
  }, [getSessions]);

  useEffect(() => {
    if (activeTab === 'sessions') {
      loadMySessions();
    }
  }, [activeTab, loadMySessions]);

  const handleRevokeOne = async (id) => {
    const res = await revokeSession(id);
    if (res.success) {
      message.success('Đã đăng xuất thiết bị');
      loadMySessions();
    } else {
      message.error(res.error);
    }
  };

  const handleRevokeOthers = async () => {
    const res = await revokeAllOtherSessions();
    if (res.success) {
      message.success(res.message || 'Đã đăng xuất tất cả thiết bị khác');
      loadMySessions();
    } else {
      message.error(res.error);
    }
  };

  const onFinishProfile = async (values) => {
    setProfileLoading(true);
    const result = await updateProfile({ full_name: values.full_name, email: values.email || null });
    setProfileLoading(false);
    result.success ? message.success('Đã cập nhật thông tin tài khoản') : message.error(result.error);
  };

  const onFinishPassword = async (values) => {
    setPwLoading(true);
    const result = await changePassword(values.oldPassword, values.newPassword, values.confirmPassword);
    setPwLoading(false);
    if (result.success) {
      message.success('Đã đổi mật khẩu thành công');
      pwForm.resetFields();
    } else {
      message.error(result.error);
    }
  };

  const onFinishCompany = (values) => {
    try {
      localStorage.setItem('hl_company_info', JSON.stringify(values));
      message.success('Đã lưu thông tin công ty trên trình duyệt này');
    } catch {
      message.error('Không thể lưu cấu hình công ty');
    }
  };

  const sessionColumns = [
    {
      title: 'Thiết bị & IP',
      dataIndex: 'device_name',
      render: (v, r) => (
        <div>
          <div style={{ fontWeight: 600, fontSize: 12.5, color: 'var(--text-main)', display: 'flex', alignItems: 'center', gap: 6 }}>
            <span>{v || 'Trình duyệt web'}</span>
            {r.id === sessionId && <Tag color="blue" style={{ margin: 0, fontSize: 10 }}>Thiết bị này</Tag>}
          </div>
          <div style={{ fontSize: 11, color: 'var(--text-muted)', display: 'flex', alignItems: 'center', gap: 4, marginTop: 2 }}>
            <GlobalOutlined style={{ color: 'var(--brand-primary)' }} />
            <span>{r.ip_address || '—'}</span>
          </div>
        </div>
      ),
    },
    {
      title: 'Hoạt động gần nhất',
      dataIndex: 'last_active_at',
      width: 165,
      render: (v) => <span style={{ fontSize: 12, color: 'var(--text-secondary)' }}>{fmtDate(v)}</span>,
    },
    {
      title: 'Đăng nhập lúc',
      dataIndex: 'created_at',
      width: 165,
      render: (v) => <span style={{ fontSize: 12, color: 'var(--text-muted)' }}>{fmtDate(v)}</span>,
    },
    {
      title: '',
      key: 'act',
      width: 105,
      align: 'center',
      render: (_, r) =>
        r.id === sessionId ? (
          <Tag color="green" style={{ margin: 0 }}>Hiện tại</Tag>
        ) : (
          <Popconfirm
            title="Đăng xuất phiên thiết bị này?"
            onConfirm={() => handleRevokeOne(r.id)}
            okText="Đăng xuất"
            okType="danger"
            cancelText="Hủy"
          >
            <Button size="small" danger icon={<LogoutOutlined />}>
              Thu hồi
            </Button>
          </Popconfirm>
        ),
    },
  ];

  return (
    <div className="hl-page">
      <PageHeader
        title="Cài đặt hệ thống"
        subtitle="Quản lý hồ sơ cá nhân, bảo mật phiên đăng nhập, giao diện và cấu hình tính lương"
        prefix={<SettingOutlined style={{ color: 'var(--brand-primary)', fontSize: 18 }} />}
      />

      <div className="st-layout">
        {/* Left nav */}
        <nav className="st-nav">
          {visibleNavItems.map((item) => (
            <button
              key={item.key}
              type="button"
              className={`st-nav-item${activeTab === item.key ? ' st-nav-item--active' : ''}`}
              onClick={() => setActiveTab(item.key)}
            >
              <span className="st-nav-icon">{item.icon}</span>
              <span>{item.label}</span>
            </button>
          ))}
        </nav>

        <div className="st-content">
          {/* ── Hồ sơ & Mật khẩu ── */}
          {activeTab === 'profile' && (
            <div className="st-profile-grid">
              {/* Card: Thông tin tài khoản */}
              <div className="st-card">
                <div className="st-card-head">
                  <UserOutlined className="st-card-icon" />
                  <div>
                    <div className="st-card-title">Thông tin tài khoản</div>
                    <div className="st-card-desc">Cập nhật họ tên và email nhận OTP</div>
                  </div>
                </div>

                <div className="st-user-badge">
                  <div className="st-user-avatar">
                    {(user?.full_name || user?.username || 'U')[0].toUpperCase()}
                  </div>
                  <div>
                    <div className="st-user-name">{user?.full_name || user?.username}</div>
                    <div className="st-user-role">{ROLE_LABELS[user?.role] || user?.role}</div>
                  </div>
                </div>

                <Form
                  layout="vertical"
                  initialValues={{ full_name: user?.full_name, email: user?.email }}
                  onFinish={onFinishProfile}
                  className="st-form-compact"
                >
                  <Form.Item label="Tên đăng nhập" style={{ marginBottom: 10 }}>
                    <Input
                      disabled
                      value={user?.username}
                      prefix={<UserOutlined style={{ color: 'var(--text-muted)' }} />}
                      size="small"
                    />
                  </Form.Item>
                  <Form.Item
                    label="Họ và tên"
                    name="full_name"
                    rules={[{ required: true, message: 'Nhập họ và tên' }]}
                    style={{ marginBottom: 10 }}
                  >
                    <Input size="small" placeholder="Nhập họ tên đầy đủ" />
                  </Form.Item>
                  <Form.Item
                    label={
                      <span>
                        Email nhận OTP &amp; reset mật khẩu
                        <InfoCircleOutlined style={{ marginLeft: 5, color: 'var(--text-muted)', fontSize: 11 }} />
                      </span>
                    }
                    name="email"
                    rules={[{ type: 'email', message: 'Email không hợp lệ' }]}
                    style={{ marginBottom: 12 }}
                    tooltip="Email này dùng để nhận mã OTP khi đăng nhập từ thiết bị lạ và link đặt lại mật khẩu"
                  >
                    <Input
                      size="small"
                      prefix={<MailOutlined style={{ color: 'var(--text-muted)' }} />}
                      placeholder="vd: ten@gmail.com"
                    />
                  </Form.Item>
                  <Button
                    type="primary"
                    htmlType="submit"
                    size="small"
                    icon={profileLoading ? <LoadingOutlined /> : <SaveOutlined />}
                    loading={profileLoading}
                  >
                    Lưu thay đổi
                  </Button>
                </Form>
              </div>

              {/* Card: Đổi mật khẩu */}
              <div className="st-card">
                <div className="st-card-head">
                  <KeyOutlined className="st-card-icon st-card-icon--amber" />
                  <div>
                    <div className="st-card-title">Đổi mật khẩu</div>
                    <div className="st-card-desc">Dùng mật khẩu mạnh để bảo mật tài khoản</div>
                  </div>
                </div>

                <Form
                  form={pwForm}
                  layout="vertical"
                  onFinish={onFinishPassword}
                  className="st-form-compact"
                >
                  <Form.Item
                    label="Mật khẩu hiện tại"
                    name="oldPassword"
                    rules={[{ required: true, message: 'Nhập mật khẩu hiện tại' }]}
                    style={{ marginBottom: 10 }}
                  >
                    <Input.Password size="small" placeholder="••••••••" />
                  </Form.Item>
                  <Form.Item
                    label="Mật khẩu mới"
                    name="newPassword"
                    rules={[
                      { required: true, message: 'Nhập mật khẩu mới' },
                      { min: 6, message: 'Tối thiểu 6 ký tự' },
                    ]}
                    style={{ marginBottom: 10 }}
                  >
                    <Input.Password size="small" placeholder="Tối thiểu 6 ký tự" />
                  </Form.Item>
                  <Form.Item
                    label="Xác nhận mật khẩu"
                    name="confirmPassword"
                    dependencies={['newPassword']}
                    rules={[
                      { required: true, message: 'Xác nhận mật khẩu' },
                      ({ getFieldValue }) => ({
                        validator(_, value) {
                          if (!value || getFieldValue('newPassword') === value) return Promise.resolve();
                          return Promise.reject(new Error('Mật khẩu không khớp'));
                        },
                      }),
                    ]}
                    style={{ marginBottom: 12 }}
                  >
                    <Input.Password size="small" placeholder="Nhập lại mật khẩu mới" />
                  </Form.Item>
                  <Button
                    type="primary"
                    htmlType="submit"
                    size="small"
                    icon={pwLoading ? <LoadingOutlined /> : <LockOutlined />}
                    loading={pwLoading}
                  >
                    Đổi mật khẩu
                  </Button>
                </Form>
              </div>
            </div>
          )}

          {/* ── Thiết bị & Phiên đăng nhập ── */}
          {activeTab === 'sessions' && (
            <div className="st-card st-card--single">
              <div className="st-card-head" style={{ justifyContent: 'space-between', flexWrap: 'wrap', gap: 10 }}>
                <div style={{ display: 'flex', alignItems: 'center', gap: 12 }}>
                  <LaptopOutlined className="st-card-icon" />
                  <div>
                    <div className="st-card-title">Thiết bị &amp; phiên đăng nhập</div>
                    <div className="st-card-desc">Kiểm tra các thiết bị đang giữ phiên đăng nhập của tài khoản bạn</div>
                  </div>
                </div>
                <div style={{ display: 'flex', gap: 8 }}>
                  <Button size="small" icon={<ReloadOutlined />} onClick={loadMySessions} loading={sessLoading}>
                    Làm mới
                  </Button>
                  {mySessions.length > 1 && (
                    <Popconfirm
                      title="Đăng xuất khỏi tất cả thiết bị khác?"
                      onConfirm={handleRevokeOthers}
                      okText="Đăng xuất hết"
                      okType="danger"
                      cancelText="Hủy"
                    >
                      <Button size="small" danger icon={<LogoutOutlined />}>
                        Đăng xuất thiết bị khác
                      </Button>
                    </Popconfirm>
                  )}
                </div>
              </div>

              <Table
                dataSource={mySessions}
                columns={sessionColumns}
                rowKey="id"
                loading={sessLoading}
                size="small"
                pagination={false}
                scroll={{ x: 560 }}
              />
            </div>
          )}

          {/* ── Công ty ── */}
          {activeTab === 'company' && (
            <div className="st-card st-card--single">
              <div className="st-card-head">
                <BankOutlined className="st-card-icon st-card-icon--green" />
                <div>
                  <div className="st-card-title">Thông tin công ty</div>
                  <div className="st-card-desc">Hiển thị trên báo cáo Excel và phiếu lương</div>
                </div>
              </div>
              <Form
                layout="vertical"
                initialValues={loadCompanyInfo()}
                onFinish={onFinishCompany}
                className="st-form-compact st-form-company"
              >
                <div className="st-form-row2">
                  <Form.Item label="Tên công ty" name="name" rules={[{ required: true, message: 'Nhập tên công ty' }]} style={{ marginBottom: 10 }}>
                    <Input size="small" />
                  </Form.Item>
                  <Form.Item label="Mã số thuế" name="mst" style={{ marginBottom: 10 }}>
                    <Input size="small" />
                  </Form.Item>
                </div>
                <div className="st-form-row2">
                  <Form.Item label="Địa chỉ" name="address" style={{ marginBottom: 10 }}>
                    <Input size="small" />
                  </Form.Item>
                  <Form.Item label="Số điện thoại" name="phone" style={{ marginBottom: 10 }}>
                    <Input size="small" />
                  </Form.Item>
                </div>
                <Button type="primary" htmlType="submit" size="small" icon={<SaveOutlined />}>
                  Lưu cấu hình
                </Button>
              </Form>
            </div>
          )}

          {/* ── Giao diện ── */}
          {activeTab === 'appearance' && (
            <div className="st-profile-grid">
              {/* Mode */}
              <div className="st-card">
                <div className="st-card-head">
                  <SunOutlined className="st-card-icon" />
                  <div>
                    <div className="st-card-title">Chế độ hiển thị</div>
                    <div className="st-card-desc">Chuyển đổi nhanh giữa giao diện Sáng và Tối</div>
                  </div>
                </div>
                <div className="st-mode-row-compact">
                  <button
                    type="button"
                    className={`st-mode-btn${mode === 'light' ? ' st-mode-btn--active' : ''}`}
                    onClick={() => setTheme('light', primaryColor)}
                  >
                    <SunOutlined />
                    <span>Sáng</span>
                    {mode === 'light' && <CheckOutlined className="st-mode-check" />}
                  </button>
                  <button
                    type="button"
                    className={`st-mode-btn${mode === 'dark' ? ' st-mode-btn--active' : ''}`}
                    onClick={() => setTheme('dark', primaryColor)}
                  >
                    <MoonOutlined />
                    <span>Tối</span>
                    {mode === 'dark' && <CheckOutlined className="st-mode-check" />}
                  </button>
                </div>
              </div>

              {/* Colors */}
              <div className="st-card">
                <div className="st-card-head">
                  <FormatPainterOutlined className="st-card-icon" />
                  <div>
                    <div className="st-card-title">Màu chủ đạo</div>
                    <div className="st-card-desc">Áp dụng đồng bộ cho cả chế độ Sáng &amp; Tối</div>
                  </div>
                </div>
                <div className="st-colors-compact">
                  {COLORS.map((c) => (
                    <button
                      type="button"
                      key={c.value}
                      className={`st-swatch${primaryColor === c.value ? ' st-swatch--active' : ''}`}
                      onClick={() => setTheme(mode, c.value)}
                      title={c.name}
                      style={{ '--sw-color': c.value }}
                    >
                      <span className="st-swatch-dot" style={{ background: c.value }}>
                        {primaryColor === c.value && <CheckOutlined style={{ color: '#fff', fontSize: 10 }} />}
                      </span>
                      <span className="st-swatch-name">{c.name}</span>
                    </button>
                  ))}
                </div>
              </div>

              {/* Sidebar Theme */}
              <div className="st-card" style={{ gridColumn: '1 / -1' }}>
                <div className="st-card-head">
                  <LayoutOutlined className="st-card-icon" />
                  <div>
                    <div className="st-card-title">Theme thanh Sidebar</div>
                    <div className="st-card-desc">Tùy chọn màu sắc cho thanh điều hướng bên trái</div>
                  </div>
                </div>
                <div className="st-sb-grid">
                  {SIDEBAR_THEMES.map((t) => {
                    const active = (sidebarTheme || 'navy') === t.key;
                    return (
                      <button
                        type="button"
                        key={t.key}
                        className={`st-sb-option${active ? ' st-sb-option--active' : ''}`}
                        onClick={() => {
                          setSidebarTheme(t.key);
                          message.success(`Đã đổi thanh sidebar sang "${t.name}"`);
                        }}
                      >
                        <span className="st-sb-preview" style={{ background: t.bg }}>
                          <span className="st-sb-preview-accent" style={{ background: t.accent }} />
                          {active && <CheckOutlined style={{ color: t.checkColor, fontSize: 11 }} />}
                        </span>
                        <span className="st-sb-meta">
                          <div className="st-sb-name">{t.name}</div>
                          <div className="st-sb-desc">{t.desc}</div>
                        </span>
                      </button>
                    );
                  })}
                </div>
              </div>
            </div>
          )}

          {/* ── Cấu hình tính lương ── */}
          {activeTab === 'salary_config' && (
            <div className="st-card st-card--single">
              <div className="st-card-head">
                <SaveOutlined className="st-card-icon" />
                <div>
                  <div className="st-card-title">Cấu hình tính lương &amp; tăng ca (OT)</div>
                  <div className="st-card-desc">Thiết lập hình thức tính toán công và OT cho bảng lương</div>
                </div>
              </div>
              <div style={{ marginTop: 16 }}>
                <h4 style={{ marginBottom: 12, fontSize: 13.5, color: 'var(--text-main)' }}>Hình thức tính tăng ca (OT):</h4>
                <Radio.Group value={otStyle} onChange={handleOtStyleChange} size="middle" className="ot-radio-group">
                  <div style={{ marginBottom: 16 }}>
                    <Radio value="old">
                      <span style={{ fontWeight: 600 }}>Kiểu cũ (Tự động)</span>
                    </Radio>
                    <div style={{ paddingLeft: 24, color: 'var(--text-muted)', fontSize: 12, marginTop: 4 }}>
                      Tự động tính giờ tăng ca (OT) dựa trên ca làm việc và log quẹt thẻ của nhân viên (tự động cộng OT ngày thường, nhân hệ số ngày Chủ nhật/Lễ).
                    </div>
                  </div>
                  <div>
                    <Radio value="new">
                      <span style={{ fontWeight: 600 }}>Kiểu mới (Theo OT thực tế duyệt)</span>
                    </Radio>
                    <div style={{ paddingLeft: 24, color: 'var(--text-muted)', fontSize: 12, marginTop: 4 }}>
                      Chỉ tính tăng ca dựa trên giờ OT thực tế đã được duyệt thủ công hoặc import từ file Excel trên bảng lương. Nếu không có duyệt, giờ OT mặc định là 0.
                    </div>
                  </div>
                </Radio.Group>
              </div>
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
