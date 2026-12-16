import { useState } from 'react';
import { Form, Input, Button, message, Alert } from 'antd';
import {
  LockOutlined, MailOutlined, SafetyCertificateOutlined,
  LogoutOutlined, SunOutlined, MoonOutlined,
} from '@ant-design/icons';
import useAuthStore from '../stores/authStore';
import useThemeStore from '../stores/themeStore';

export default function SetupWizard() {
  const { user, completeSetup, logout } = useAuthStore();
  const { mode, toggle } = useThemeStore();
  const [loading, setLoading] = useState(false);
  const [errorMsg, setErrorMsg] = useState(null);

  const onFinish = async (values) => {
    const password = values.password;
    const email = String(values.email || '').trim().toLowerCase();
    setErrorMsg(null);
    setLoading(true);

    const result = await completeSetup(password, email);
    setLoading(false);

    if (result.success) {
      message.success('Thiết lập tài khoản thành công! Chào mừng bạn đến với Hiệp Lợi HR.');
    } else {
      setErrorMsg(result.error);
    }
  };

  return (
    <div className="login-page">
      <div className="hl-login-topbar">
        <button type="button" className="hl-login-theme-btn" onClick={toggle}>
          {mode === 'light' ? <MoonOutlined /> : <SunOutlined />}
          <span>{mode === 'light' ? 'Chế độ tối' : 'Chế độ sáng'}</span>
        </button>
      </div>

      <div className="rp-box">
        <div className="rp-header">
          <div className="rp-logo" style={{ background: 'linear-gradient(135deg, #0d736b, #154d86)' }}>
            <SafetyCertificateOutlined style={{ fontSize: 22, color: '#fff' }} />
          </div>
          <h1 className="rp-title">Thiết lập tài khoản lần đầu</h1>
          <p className="rp-sub" style={{ marginTop: 8, fontSize: 13 }}>
            Xin chào <strong style={{ color: 'var(--brand-primary)' }}>{user?.full_name || user?.username}</strong>.
            Để bảo vệ tài khoản, vui lòng đặt mật khẩu mới và liên kết địa chỉ Gmail nhận mã OTP.
          </p>
        </div>

        {errorMsg && (
          <Alert
            title={errorMsg}
            type="error"
            showIcon
            style={{ marginBottom: 16, borderRadius: 8 }}
          />
        )}

        <Form layout="vertical" onFinish={onFinish} size="large" autoComplete="off" requiredMark={false}>
          <Form.Item
            label="Mật khẩu mới"
            name="password"
            rules={[
              { required: true, message: 'Vui lòng nhập mật khẩu mới' },
              { min: 6, message: 'Mật khẩu phải chứa ít nhất 6 ký tự' },
            ]}
            hasFeedback
          >
            <Input.Password
              prefix={<LockOutlined style={{ color: 'var(--text-muted)' }} />}
              placeholder="Tối thiểu 6 ký tự"
              className="login-input"
            />
          </Form.Item>

          <Form.Item
            label="Xác nhận mật khẩu mới"
            name="confirmPassword"
            dependencies={['password']}
            hasFeedback
            rules={[
              { required: true, message: 'Vui lòng xác nhận mật khẩu mới' },
              ({ getFieldValue }) => ({
                validator(_, value) {
                  if (!value || getFieldValue('password') === value) return Promise.resolve();
                  return Promise.reject(new Error('Mật khẩu xác nhận không khớp!'));
                },
              }),
            ]}
          >
            <Input.Password
              prefix={<LockOutlined style={{ color: 'var(--text-muted)' }} />}
              placeholder="Nhập lại mật khẩu mới"
              className="login-input"
            />
          </Form.Item>

          <Form.Item
            label="Địa chỉ Gmail (nhận mã OTP bảo mật)"
            name="email"
            normalize={(v) => (typeof v === 'string' ? v.trim() : v)}
            rules={[
              { required: true, message: 'Vui lòng nhập địa chỉ Gmail' },
              { type: 'email', message: 'Địa chỉ email không hợp lệ' },
              {
                validator(_, value) {
                  const normalized = String(value || '').trim().toLowerCase();
                  if (!normalized || normalized.endsWith('@gmail.com')) {
                    return Promise.resolve();
                  }
                  return Promise.reject(new Error('Hệ thống hiện hỗ trợ địa chỉ Gmail (@gmail.com)'));
                },
              },
            ]}
            hasFeedback
          >
            <Input
              prefix={<MailOutlined style={{ color: 'var(--text-muted)' }} />}
              placeholder="tenban@gmail.com"
              className="login-input"
            />
          </Form.Item>

          <Form.Item style={{ marginTop: 20, marginBottom: 10 }}>
            <Button type="primary" htmlType="submit" loading={loading} block className="login-btn">
              Hoàn tất thiết lập &amp; Vào hệ thống
            </Button>
          </Form.Item>
        </Form>

        <div style={{ textAlign: 'center', marginTop: 12 }}>
          <Button
            type="text"
            icon={<LogoutOutlined />}
            onClick={logout}
            style={{ color: 'var(--hl-red)', fontSize: 13, fontWeight: 600 }}
          >
            Đăng xuất tài khoản
          </Button>
        </div>
      </div>
    </div>
  );
}
