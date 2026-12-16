import { useState, useEffect } from 'react';
import { Form, Input, Button, Result, Spin, Alert } from 'antd';
import {
  LockOutlined, CheckCircleOutlined, CloseCircleOutlined,
  WifiOutlined, SunOutlined, MoonOutlined, ArrowLeftOutlined,
} from '@ant-design/icons';
import { useSearchParams, useNavigate } from 'react-router-dom';
import api from '../api/client';
import useThemeStore from '../stores/themeStore';

export default function ResetPassword() {
  const [searchParams] = useSearchParams();
  const navigate = useNavigate();
  const { mode, toggle } = useThemeStore();
  const token = searchParams.get('token');

  const [status, setStatus] = useState('checking'); // checking | valid | invalid | network_error | success
  const [statusError, setStatusError] = useState('');
  const [submitError, setSubmitError] = useState(null);
  const [username, setUsername] = useState('');
  const [loading, setLoading] = useState(false);
  const [countdown, setCountdown] = useState(5);
  const [form] = Form.useForm();

  const checkToken = () => {
    if (!token) {
      setStatus('invalid');
      return;
    }
    setStatus('checking');
    api
      .get('/auth/reset-password/check', { params: { token } })
      .then((res) => {
        setUsername(res.data.username || '');
        setStatus('valid');
      })
      .catch((err) => {
        if (!err.response || err.response.status >= 500) {
          setStatusError(err.friendlyMessage || 'Không thể kết nối máy chủ để kiểm tra liên kết.');
          setStatus('network_error');
        } else {
          setStatusError(err.response?.data?.detail || '');
          setStatus('invalid');
        }
      });
  };

  useEffect(() => {
    checkToken();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [token]);

  useEffect(() => {
    if (status !== 'success') return;
    const t = setInterval(() => {
      setCountdown((c) => {
        if (c <= 1) {
          navigate('/login');
          clearInterval(t);
          return 0;
        }
        return c - 1;
      });
    }, 1000);
    return () => clearInterval(t);
  }, [status, navigate]);

  const onFinish = async (values) => {
    setLoading(true);
    setSubmitError(null);
    try {
      await api.post('/auth/reset-password', {
        token,
        new_password: values.new_password,
      });
      setStatus('success');
    } catch (err) {
      setSubmitError(err.response?.data?.detail || err.friendlyMessage || 'Đặt lại mật khẩu thất bại. Vui lòng thử lại.');
    } finally {
      setLoading(false);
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
          <div className="rp-logo">HL</div>
          <h1 className="rp-title">Hiệp Lợi HR</h1>
          <p className="rp-sub">Khôi phục mật khẩu tài khoản</p>
        </div>

        {status === 'checking' && (
          <div className="rp-center">
            <Spin size="large" />
            <p style={{ marginTop: 12, color: 'var(--text-muted)', fontSize: 13 }}>Đang xác thực liên kết…</p>
          </div>
        )}

        {status === 'network_error' && (
          <Result
            icon={<WifiOutlined style={{ color: 'var(--hl-orange)' }} />}
            title="Không kết nối được máy chủ"
            subTitle={statusError}
            extra={[
              <Button key="retry" type="primary" onClick={checkToken}>Thử lại</Button>,
              <Button key="back" onClick={() => navigate('/login')}>Về đăng nhập</Button>,
            ]}
          />
        )}

        {status === 'invalid' && (
          <Result
            icon={<CloseCircleOutlined style={{ color: 'var(--hl-red)' }} />}
            title="Liên kết không hợp lệ"
            subTitle={statusError || 'Liên kết đặt lại mật khẩu đã hết hạn hoặc đã được sử dụng. Vui lòng yêu cầu lại.'}
            extra={
              <Button type="primary" onClick={() => navigate('/login')}>
                Về trang đăng nhập
              </Button>
            }
          />
        )}

        {status === 'valid' && (
          <div className="rp-form-wrap">
            <div className="rp-form-title">
              <LockOutlined style={{ color: 'var(--brand-primary)', marginRight: 8 }} />
              Đặt mật khẩu mới
              {username && <span className="rp-username"> cho @{username}</span>}
            </div>

            {submitError && (
              <Alert
                type="error"
                showIcon
                title={submitError}
                style={{ marginTop: 12, borderRadius: 8 }}
              />
            )}

            <Form form={form} layout="vertical" onFinish={onFinish} style={{ marginTop: 16 }} requiredMark={false}>
              <Form.Item
                name="new_password"
                label="Mật khẩu mới"
                rules={[
                  { required: true, message: 'Vui lòng nhập mật khẩu mới' },
                  { min: 6, message: 'Mật khẩu phải có ít nhất 6 ký tự' },
                ]}
                style={{ marginBottom: 12 }}
              >
                <Input.Password
                  prefix={<LockOutlined style={{ color: 'var(--text-muted)' }} />}
                  placeholder="Tối thiểu 6 ký tự"
                  size="large"
                  className="login-input"
                />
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
                style={{ marginBottom: 18 }}
              >
                <Input.Password
                  prefix={<LockOutlined style={{ color: 'var(--text-muted)' }} />}
                  placeholder="Nhập lại mật khẩu mới"
                  size="large"
                  className="login-input"
                />
              </Form.Item>

              <Button type="primary" htmlType="submit" loading={loading} block size="large" className="login-btn">
                Cập nhật mật khẩu
              </Button>
            </Form>

            <div className="rp-expire-note">
              Liên kết có hiệu lực trong <strong>5 phút</strong> kể từ khi yêu cầu.
            </div>
            <div style={{ textAlign: 'center', marginTop: 10 }}>
              <Button type="link" size="small" icon={<ArrowLeftOutlined />} onClick={() => navigate('/login')}>
                Quay lại đăng nhập
              </Button>
            </div>
          </div>
        )}

        {status === 'success' && (
          <Result
            icon={<CheckCircleOutlined style={{ color: 'var(--hl-green)', fontSize: 48 }} />}
            title="Mật khẩu đã được cập nhật!"
            subTitle="Tất cả phiên đăng nhập cũ đã tự động đăng xuất để bảo vệ tài khoản."
            extra={
              <div style={{ textAlign: 'center' }}>
                <Button type="primary" onClick={() => navigate('/login')}>
                  Đăng nhập ngay
                </Button>
                <p style={{ marginTop: 10, color: 'var(--text-muted)', fontSize: 12 }}>
                  Tự động chuyển sau <strong>{countdown}s</strong>
                </p>
              </div>
            }
          />
        )}
      </div>
    </div>
  );
}
