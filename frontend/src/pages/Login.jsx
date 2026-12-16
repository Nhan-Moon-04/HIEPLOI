import { useState, useEffect, useRef } from 'react';
import { Form, Input, Button, message, Modal, Alert } from 'antd';
import {
  UserOutlined, LockOutlined, MailOutlined,
  ExclamationCircleOutlined, SafetyOutlined, ClockCircleOutlined,
  SendOutlined, CheckCircleOutlined, SunOutlined, MoonOutlined,
  SafetyCertificateOutlined, WifiOutlined, StopOutlined,
  WarningOutlined, InfoCircleOutlined,
} from '@ant-design/icons';
import { useNavigate, useSearchParams } from 'react-router-dom';
import useAuthStore from '../stores/authStore';
import useThemeStore from '../stores/themeStore';
import api from '../api/client';
import loginBg from '../assets/login-bg.jpg';

export default function Login() {
  const navigate = useNavigate();
  const [searchParams, setSearchParams] = useSearchParams();
  const { login, loading } = useAuthStore();
  const { mode, toggle } = useThemeStore();
  const [form] = Form.useForm();
  const passwordInputRef = useRef(null);

  // ── Login state ───────────────────────────────────────────────────────────
  const [loginError, setLoginError]       = useState(null); // { type, message, hint }
  const [attemptsLeft, setAttemptsLeft]   = useState(null);
  const [lockoutSecs, setLockoutSecs]     = useState(0);
  const [shakeKey, setShakeKey]           = useState(0);
  const [capsLockOn, setCapsLockOn]       = useState(false);
  const [sessionExpired, setSessionExpired] = useState(false);

  // ── Forgot password modal ─────────────────────────────────────────────────
  const [forgotOpen, setForgotOpen]           = useState(false);
  const [forgotEmail, setForgotEmail]         = useState('');
  const [forgotLoading, setForgotLoading]     = useState(false);
  const [forgotSent, setForgotSent]           = useState(false);
  const [forgotCooldown, setForgotCooldown]   = useState(0);
  const [forgotError, setForgotError]         = useState(null);

  // ── OTP modal ─────────────────────────────────────────────────────────────
  const [otpOpen, setOtpOpen]                     = useState(false);
  const [otpSessionId, setOtpSessionId]           = useState(null);
  const [emailHint, setEmailHint]                 = useState('');
  const [otpCode, setOtpCode]                     = useState('');
  const [otpLoading, setOtpLoading]               = useState(false);
  const [otpError, setOtpError]                   = useState(null);
  const [otpExpiry, setOtpExpiry]                 = useState(300);
  const [otpResendCooldown, setOtpResendCooldown] = useState(0);
  const [otpResendLoading, setOtpResendLoading]   = useState(false);

  const otpRefs = useRef([]);

  // Check ?reason=expired query param
  useEffect(() => {
    if (searchParams.get('reason') === 'expired') {
      setSessionExpired(true);
      searchParams.delete('reason');
      setSearchParams(searchParams, { replace: true });
    }
  }, [searchParams, setSearchParams]);

  // ── Countdown: lockout ────────────────────────────────────────────────────
  useEffect(() => {
    if (lockoutSecs <= 0) return;
    const t = setTimeout(() => {
      setLockoutSecs((s) => {
        const next = Math.max(0, s - 1);
        if (next === 0) {
          setLoginError(null);
        }
        return next;
      });
    }, 1000);
    return () => clearTimeout(t);
  }, [lockoutSecs]);

  // ── Countdown: OTP expiry ─────────────────────────────────────────────────
  useEffect(() => {
    if (!otpOpen || otpExpiry <= 0) return;
    const t = setInterval(() => setOtpExpiry((s) => Math.max(0, s - 1)), 1000);
    return () => clearInterval(t);
  }, [otpOpen, otpExpiry]);

  // ── Countdown: forgot cooldown ────────────────────────────────────────────
  useEffect(() => {
    if (forgotCooldown <= 0) return;
    const t = setInterval(() => setForgotCooldown((s) => Math.max(0, s - 1)), 1000);
    return () => clearInterval(t);
  }, [forgotCooldown]);

  // ── Countdown: OTP resend cooldown ────────────────────────────────────────
  useEffect(() => {
    if (otpResendCooldown <= 0) return;
    const t = setInterval(() => setOtpResendCooldown((s) => Math.max(0, s - 1)), 1000);
    return () => clearInterval(t);
  }, [otpResendCooldown]);

  useEffect(() => {
    if (otpOpen) {
      setTimeout(() => otpRefs.current[0]?.focus(), 150);
    }
  }, [otpOpen]);

  const fmtSecs = (s) => {
    const m = Math.floor(s / 60);
    const sec = s % 60;
    return m > 0 ? `${m}:${String(sec).padStart(2, '0')}` : `${sec}s`;
  };

  const handlePasswordKeyEvent = (e) => {
    if (typeof e.getModifierState === 'function') {
      setCapsLockOn(e.getModifierState('CapsLock'));
    }
  };

  // ── Login submit ──────────────────────────────────────────────────────────
  const onFinish = async (values) => {
    const trimmedUsername = String(values.username || '').trim();
    if (!trimmedUsername) {
      form.setFields([{ name: 'username', errors: ['Vui lòng nhập tên đăng nhập (không để khoảng trắng).'] }]);
      return;
    }

    setLoginError(null);
    setAttemptsLeft(null);
    setSessionExpired(false);

    const result = await login(trimmedUsername, values.password);

    if (result.success) {
      message.success('Đăng nhập thành công!');
      navigate('/dashboard');
      return;
    }

    // OTP required (thiết bị mới)
    if (result.otp_required) {
      setOtpSessionId(result.otp_session_id);
      setEmailHint(result.email_hint || '');
      setOtpExpiry(300);
      setOtpCode('');
      setOtpError(null);
      setOtpResendCooldown(result.resend_cooldown_secs ?? 120);
      setOtpOpen(true);
      return;
    }

    setShakeKey((k) => k + 1);

    // Lockout / Rate limit (429)
    if (result.lockout_seconds) {
      setLockoutSecs(result.lockout_seconds);
      setLoginError({
        type: result.errorType || 'locked',
        message: result.error || 'Tài khoản tạm thời bị khoá do nhập sai quá số lần quy định.',
        hint:
          result.errorType === 'rate_limit'
            ? 'Hệ thống đang giới hạn tần suất đăng nhập từ địa chỉ mạng của bạn.'
            : 'Vui lòng chờ hết thời gian đếm ngược hoặc dùng chức năng Quên mật khẩu.',
      });
      form.setFieldValue('password', '');
      return;
    }

    // Network / Server error — giữ nguyên mật khẩu đã nhập để thử lại nhanh
    if (result.errorType === 'network' || result.errorType === 'server') {
      setLoginError({
        type: result.errorType,
        message: result.error,
        hint:
          result.errorType === 'network'
            ? 'Kiểm tra kết nối Internet / VPN hoặc trạng thái máy chủ hieploivn.duckdns.org:444.'
            : 'Vui lòng thử lại sau vài giây hoặc thông báo bộ phận IT.',
      });
      return;
    }

    // Inactive account (403)
    if (result.errorType === 'inactive') {
      setLoginError({
        type: 'inactive',
        message: result.error || 'Tài khoản của bạn đã bị vô hiệu hóa.',
        hint: 'Liên hệ Phòng Nhân sự hoặc Quản trị viên để kích hoạt lại tài khoản.',
      });
      return;
    }

    // Wrong credentials (401)
    form.setFieldValue('password', '');
    if (result.attempts_remaining !== undefined) {
      setAttemptsLeft(result.attempts_remaining);
    }
    setLoginError({
      type: 'credentials',
      message: result.error || 'Tên đăng nhập hoặc mật khẩu không chính xác.',
      hint:
        result.attempts_remaining !== undefined
          ? `Lưu ý: mật khẩu có phân biệt chữ HOA / chữ thường. Còn ${result.attempts_remaining} lần thử trước khi khoá tạm 15 phút.`
          : 'Vui lòng kiểm tra lại tên đăng nhập, mật khẩu (phân biệt chữ HOA / thường) và phím Caps Lock.',
    });
    setTimeout(() => passwordInputRef.current?.focus(), 60);
  };

  // ── OTP verify ────────────────────────────────────────────────────────────
  const handleOtpVerify = async () => {
    if (otpCode.length !== 6) {
      setOtpError('Vui lòng nhập đủ 6 chữ số mã OTP');
      return;
    }
    setOtpLoading(true);
    setOtpError(null);
    try {
      const res = await api.post('/auth/otp/verify', {
        otp_session_id: otpSessionId,
        code: otpCode,
        device_id: localStorage.getItem('device_id'),
      });
      useAuthStore.getState().setAuthFromToken(res.data);
      setOtpOpen(false);
      message.success('Xác thực thiết bị thành công!');
      navigate('/dashboard');
    } catch (err) {
      const errMsg = err.response?.data?.detail || err.friendlyMessage || 'Mã OTP không đúng hoặc đã hết hạn';
      setOtpError(errMsg);
      setOtpCode('');
      setTimeout(() => otpRefs.current[0]?.focus(), 100);
    } finally {
      setOtpLoading(false);
    }
  };

  // ── OTP resend ────────────────────────────────────────────────────────────
  const handleOtpResend = async () => {
    setOtpResendLoading(true);
    try {
      const res = await api.post('/auth/otp/resend', { otp_session_id: otpSessionId });
      setOtpResendCooldown(res.data.resend_cooldown_secs ?? 120);
      setOtpExpiry(300);
      setOtpCode('');
      setOtpError(null);
      message.success('Đã gửi lại mã OTP mới về email của bạn!');
      setTimeout(() => otpRefs.current[0]?.focus(), 100);
    } catch (err) {
      const retryAfter = parseInt(err.response?.headers?.['retry-after'] || '120', 10);
      setOtpResendCooldown(Number.isFinite(retryAfter) ? retryAfter : 120);
      message.error(err.response?.data?.detail || err.friendlyMessage || 'Không thể gửi lại mã OTP. Vui lòng thử lại sau.');
    } finally {
      setOtpResendLoading(false);
    }
  };

  // ── Forgot password send ──────────────────────────────────────────────────
  const handleForgotSend = async () => {
    const target = forgotEmail.trim();
    if (!target) {
      setForgotError('Vui lòng nhập địa chỉ email hoặc tên đăng nhập.');
      return;
    }
    setForgotLoading(true);
    setForgotError(null);
    try {
      await api.post('/auth/forgot-password', {
        email: target,
        frontend_origin: window.location.origin,
      });
      setForgotSent(true);
      setForgotCooldown(60);
    } catch (err) {
      if (err.response?.status === 429) {
        const retryAfter = parseInt(err.response.headers?.['retry-after'] || '900', 10);
        setForgotCooldown(Number.isFinite(retryAfter) ? retryAfter : 900);
        setForgotError(err.response.data?.detail || 'Bạn gửi yêu cầu quá nhiều lần. Vui lòng thử lại sau.');
      } else {
        setForgotError(err.response?.data?.detail || err.friendlyMessage || 'Không thể gửi yêu cầu đặt lại mật khẩu. Vui lòng thử lại.');
      }
    } finally {
      setForgotLoading(false);
    }
  };

  const closeForgotModal = () => {
    setForgotOpen(false);
    setTimeout(() => {
      setForgotSent(false);
      setForgotEmail('');
      setForgotError(null);
    }, 250);
  };

  const handleOtpInput = (i, e) => {
    const val = e.target.value.replace(/\D/g, '');
    const arr = otpCode.split('');
    arr[i] = val;
    const next = arr.join('').slice(0, 6);
    setOtpCode(next);
    setOtpError(null);
    if (val && i < 5) otpRefs.current[i + 1]?.focus();
  };

  const handleOtpKeyDown = (i, e) => {
    if (e.key === 'Backspace') {
      if (otpCode[i]) {
        const arr = otpCode.split('');
        arr[i] = '';
        setOtpCode(arr.join(''));
      } else if (i > 0) {
        otpRefs.current[i - 1]?.focus();
      }
    } else if (e.key === 'Enter' && otpCode.length === 6) {
      handleOtpVerify();
    }
  };

  const handleOtpPaste = (e) => {
    e.preventDefault();
    const pasted = e.clipboardData.getData('text').replace(/\D/g, '').slice(0, 6);
    setOtpCode(pasted);
    setOtpError(null);
    const nextIdx = Math.min(pasted.length, 5);
    otpRefs.current[nextIdx]?.focus();
  };

  const renderErrorIcon = () => {
    if (!loginError) return null;
    if (loginError.type === 'network') return <WifiOutlined />;
    if (loginError.type === 'inactive') return <StopOutlined />;
    if (loginError.type === 'locked' || loginError.type === 'rate_limit') return <ClockCircleOutlined />;
    return <ExclamationCircleOutlined />;
  };

  // ─── Render ───────────────────────────────────────────────────────────────
  return (
    <div className="hl-login-root">
      {/* Left Enterprise Showcase Panel (40% — Ref: XNK v13) */}
      <div className="hl-login-showcase">
        <div className="hl-login-showcase-top">
          <div className="hl-login-brand">
            <div className="hl-login-badge" translate="no">HL</div>
            <div>
              <div className="hl-login-brand-name" translate="no">Hiệp Lợi HR Enterprise</div>
              <div className="hl-login-brand-sub">Công ty TNHH Hiệp Lợi · Quản trị Nhân sự &amp; Tiền lương</div>
            </div>
          </div>
        </div>

        <div className="hl-login-showcase-body">
          <div className="hl-login-eyebrow">
            <span className="hl-login-eyebrow-dot" />
            <span>Hệ thống vận hành trực tuyến · Oracle VPS</span>
          </div>
          <h1 className="hl-login-headline">
            Nền tảng quản trị nhân sự, chấm công &amp; bảng lương chính xác
          </h1>
          <p className="hl-login-desc">
            Kiểm soát xuyên suốt dữ liệu quẹt thẻ, phân ca sản xuất, tăng ca OT, phụ cấp tiền ăn,
            tính lương BHXH/TNCN và quỹ công đoàn với cơ chế khóa sổ &amp; nhật ký kiểm toán toàn vẹn.
          </p>
          <div className="hl-login-pillars">
            <div className="hl-login-pillar">
              <div className="hl-login-pillar-val">Chấm công</div>
              <div className="hl-login-pillar-lbl">Tự động ghép ca ngày / ca đêm &amp; đối soát quên quẹt</div>
            </div>
            <div className="hl-login-pillar">
              <div className="hl-login-pillar-val">Lương · Thuế</div>
              <div className="hl-login-pillar-lbl">Tính tiền ăn, tăng ca, BHXH/TNCN &amp; khóa sổ kỳ lương</div>
            </div>
            <div className="hl-login-pillar">
              <div className="hl-login-pillar-val">Bảo mật 2FA</div>
              <div className="hl-login-pillar-lbl">OTP thiết bị mới, quản lý phiên &amp; toàn vẹn Audit Log</div>
            </div>
          </div>
        </div>

        <footer className="hl-login-showcase-foot">
          <span>&copy; 2026 CÔNG TY TNHH HIỆP LỢI · HR &amp; Payroll Portal</span>
          <span className="hl-login-law-pill">
            <SafetyCertificateOutlined />
            <span>Luật 91/2025 · Bảo mật DLCN</span>
          </span>
        </footer>
      </div>

      {/* Right Full-Bleed Architectural Backdrop & Glass Login Card (60%) */}
      <div
        className="hl-login-pane"
        style={{ '--hl-login-bg': `url(${loginBg})` }}
      >
        <div className="hl-login-seam" aria-hidden="true" />

        <div className="hl-login-topbar">
          <button
            type="button"
            className="hl-login-theme-btn"
            onClick={toggle}
            aria-label="Chuyển đổi giao diện sáng / tối"
          >
            {mode === 'light' ? <MoonOutlined /> : <SunOutlined />}
            <span>{mode === 'light' ? 'Chế độ tối' : 'Chế độ sáng'}</span>
          </button>
        </div>

        <div key={shakeKey} className={`hl-login-card${shakeKey > 0 && loginError ? ' hl-login-card--shake' : ''}`}>
          <div className="hl-login-card-header">
            <div className="hl-login-card-logo-row">
              <div className="hl-login-card-logo" translate="no">HL</div>
              <div className="hl-login-card-tag">
                <SafetyOutlined />
                <span>Hiệp Lợi HR · Portal</span>
              </div>
            </div>
            <h2 className="hl-login-card-title">Đăng nhập hệ thống</h2>
            <p className="hl-login-card-sub">
              Nhập tài khoản nội bộ để truy cập trung tâm nhân sự &amp; chấm công
            </p>
          </div>

          {/* Thông báo phiên hết hạn khi redirect từ trang trong */}
          {sessionExpired && !loginError && lockoutSecs === 0 && (
            <Alert
              type="info"
              icon={<InfoCircleOutlined />}
              showIcon
              className="hl-login-alert"
              title="Phiên đăng nhập đã hết hạn"
              description="Vì lý do bảo mật, vui lòng đăng nhập lại để tiếp tục công việc."
            />
          )}

          {/* Cảnh báo khóa tài khoản / giới hạn tốc độ (429) */}
          {lockoutSecs > 0 && (
            <Alert
              type="error"
              icon={<ClockCircleOutlined />}
              showIcon
              className="hl-login-alert"
              title={
                <span>
                  {loginError?.type === 'rate_limit'
                    ? 'Tạm giới hạn tần suất đăng nhập — Thử lại sau '
                    : 'Tài khoản tạm thời bị khoá — Thử lại sau '}
                  <strong className="login-countdown">{fmtSecs(lockoutSecs)}</strong>
                </span>
              }
              description={loginError?.message}
            />
          )}

          {/* Thông báo lỗi chi tiết (sai TK/MK, tài khoản bị khóa 403, mất mạng, lỗi máy chủ) */}
          {loginError && lockoutSecs === 0 && (
            <Alert
              type={loginError.type === 'network' ? 'warning' : 'error'}
              icon={renderErrorIcon()}
              showIcon
              className="hl-login-alert"
              title={loginError.message}
              description={loginError.hint}
            />
          )}

          {/* Thanh cảnh báo số lần thử còn lại */}
          {attemptsLeft !== null && attemptsLeft > 0 && lockoutSecs === 0 && (
            <div className="hl-login-attempts-bar" role="status">
              <WarningOutlined />
              <span>
                Còn <strong>{attemptsLeft}</strong> lần nhập sai trước khi tài khoản bị khoá tạm 15 phút
              </span>
            </div>
          )}

          <Form
            form={form}
            layout="vertical"
            onFinish={onFinish}
            onValuesChange={() => {
              if (loginError && lockoutSecs === 0) setLoginError(null);
            }}
            size="large"
            autoComplete="on"
            disabled={lockoutSecs > 0}
            requiredMark={false}
          >
            <Form.Item
              name="username"
              label="Tên đăng nhập"
              rules={[
                { required: true, message: 'Vui lòng nhập tên đăng nhập' },
                {
                  validator: (_, value) =>
                    !value || value.trim().length > 0
                      ? Promise.resolve()
                      : Promise.reject(new Error('Tên đăng nhập không được chỉ chứa khoảng trắng')),
                },
              ]}
              style={{ marginBottom: 14 }}
            >
              <Input
                prefix={<UserOutlined style={{ color: 'var(--text-muted)' }} />}
                placeholder="Nhập tên đăng nhập…"
                autoComplete="username"
                spellCheck={false}
                autoFocus
                className="login-input"
              />
            </Form.Item>

            <Form.Item
              name="password"
              label={
                <div className="hl-login-pass-label">
                  <span>Mật khẩu</span>
                  {capsLockOn && (
                    <span className="hl-capslock-badge">
                      <WarningOutlined /> Đang bật Caps Lock
                    </span>
                  )}
                </div>
              }
              rules={[{ required: true, message: 'Vui lòng nhập mật khẩu' }]}
              style={{ marginBottom: 8 }}
            >
              <Input.Password
                ref={passwordInputRef}
                prefix={<LockOutlined style={{ color: 'var(--text-muted)' }} />}
                placeholder="Nhập mật khẩu…"
                autoComplete="current-password"
                onKeyUp={handlePasswordKeyEvent}
                onKeyDown={handlePasswordKeyEvent}
                className="login-input"
              />
            </Form.Item>

            <div className="hl-login-meta-row">
              <span className="hl-login-hint-text">Phân biệt chữ HOA / thường</span>
              <button
                type="button"
                className="login-forgot-link"
                onClick={() => {
                  const currUser = form.getFieldValue('username');
                  if (currUser && !forgotEmail) setForgotEmail(String(currUser).trim());
                  setForgotOpen(true);
                  setForgotError(null);
                }}
              >
                Quên mật khẩu?
              </button>
            </div>

            <Form.Item style={{ marginBottom: 0 }}>
              <Button
                type="primary"
                htmlType="submit"
                loading={loading}
                block
                disabled={lockoutSecs > 0}
                className="login-btn"
              >
                {lockoutSecs > 0
                  ? `Tạm khoá · Thử lại sau ${fmtSecs(lockoutSecs)}`
                  : loading
                    ? 'Đang xác thực tài khoản…'
                    : 'Đăng nhập vào hệ thống'}
              </Button>
            </Form.Item>
          </Form>

          <div className="hl-login-security-foot">
            <SafetyCertificateOutlined />
            <span>Bảo vệ bởi JWT Session, OTP thiết bị mới &amp; lưu vết Audit Log</span>
          </div>
        </div>
      </div>

      {/* ══════════════════════════════════════════════════════
          Modal Quên mật khẩu
      ══════════════════════════════════════════════════════ */}
      <Modal
        title={null}
        open={forgotOpen}
        onCancel={closeForgotModal}
        footer={null}
        width={410}
        centered
        className="login-modal"
        destroyOnHidden
      >
        <div className="lm-header">
          <div className="lm-icon lm-icon--blue">
            <MailOutlined />
          </div>
          <h2 className="lm-title">Quên mật khẩu</h2>
          <p className="lm-sub">
            {!forgotSent
              ? 'Nhập email hoặc tên đăng nhập để nhận liên kết đặt lại mật khẩu'
              : 'Kiểm tra hộp thư email của bạn'}
          </p>
        </div>

        {!forgotSent ? (
          <div className="lm-body">
            <div className="lm-field-wrap">
              <Input
                prefix={<MailOutlined style={{ color: 'var(--text-muted)' }} />}
                placeholder="Email hoặc tên đăng nhập"
                size="large"
                value={forgotEmail}
                onChange={(e) => {
                  setForgotEmail(e.target.value);
                  setForgotError(null);
                }}
                onPressEnter={handleForgotSend}
                disabled={forgotCooldown > 0 || forgotLoading}
                className="login-input"
                autoFocus
              />
              {forgotError && <div className="lm-field-error">{forgotError}</div>}
            </div>

            <Button
              type="primary"
              block
              size="large"
              loading={forgotLoading}
              disabled={forgotCooldown > 0}
              onClick={handleForgotSend}
              icon={<SendOutlined />}
              className="login-btn"
            >
              {forgotCooldown > 0
                ? `Gửi lại sau ${fmtSecs(forgotCooldown)}`
                : 'Gửi link đặt lại mật khẩu'}
            </Button>

            <button type="button" className="lm-cancel-link" onClick={closeForgotModal}>
              Huỷ — quay lại đăng nhập
            </button>
          </div>
        ) : (
          <div className="lm-body lm-body--center">
            <div className="lm-success-icon">
              <CheckCircleOutlined />
            </div>
            <h3 className="lm-success-title">Email đã được gửi!</h3>
            <p className="lm-success-desc">
              Nếu <strong>{forgotEmail}</strong> tồn tại trong hệ thống, bạn sẽ nhận được email
              chứa liên kết đặt lại mật khẩu (hiệu lực <strong>5 phút</strong>).
            </p>
            <p className="lm-success-spam">
              Không thấy email? Vui lòng kiểm tra thêm thư mục Spam / Junk.
            </p>

            {forgotCooldown > 0 ? (
              <p className="lm-resend-wait">
                Gửi lại sau <strong className="login-countdown">{fmtSecs(forgotCooldown)}</strong>
              </p>
            ) : (
              <button
                type="button"
                className="lm-resend-btn"
                onClick={() => {
                  setForgotSent(false);
                  setForgotError(null);
                }}
              >
                Gửi lại email
              </button>
            )}

            <Button block style={{ marginTop: 16, borderRadius: 8 }} onClick={closeForgotModal}>
              Đóng
            </Button>
          </div>
        )}
      </Modal>

      {/* ══════════════════════════════════════════════════════
          Modal OTP — Thiết bị mới
      ══════════════════════════════════════════════════════ */}
      <Modal
        title={null}
        open={otpOpen}
        onCancel={() => !otpLoading && setOtpOpen(false)}
        footer={null}
        width={410}
        centered
        className="login-modal"
        closable={!otpLoading}
        mask={{ closable: false }}
        destroyOnHidden
      >
        <div className="lm-header">
          <div className="lm-icon lm-icon--purple">
            <SafetyOutlined />
          </div>
          <h2 className="lm-title">Xác thực thiết bị mới</h2>
          <p className="lm-sub">
            Phát hiện đăng nhập từ <strong>thiết bị hoặc mạng chưa nhận diện</strong>
          </p>
        </div>

        <div className="lm-body lm-body--center">
          {emailHint && (
            <div className="otp-email-hint">
              Mã OTP đã gửi tới: <strong>{emailHint}</strong>
            </div>
          )}

          <div className="otp-input-row" onPaste={handleOtpPaste}>
            {[0, 1, 2, 3, 4, 5].map((i) => (
              <input
                key={i}
                ref={(el) => (otpRefs.current[i] = el)}
                className={`otp-digit${otpCode[i] ? ' otp-digit--filled' : ''}${otpError ? ' otp-digit--error' : ''}`}
                type="text"
                inputMode="numeric"
                maxLength={1}
                value={otpCode[i] || ''}
                onChange={(e) => handleOtpInput(i, e)}
                onKeyDown={(e) => handleOtpKeyDown(i, e)}
                disabled={otpLoading || otpExpiry === 0}
                autoComplete="one-time-code"
                aria-label={`Chữ số OTP thứ ${i + 1}`}
              />
            ))}
          </div>

          {otpError && (
            <div className="otp-error-msg">
              <ExclamationCircleOutlined style={{ marginRight: 6 }} />
              {otpError}
            </div>
          )}

          <div className={`otp-timer${otpExpiry < 60 ? ' otp-timer--urgent' : ''}`}>
            {otpExpiry > 0 ? (
              <>Mã hết hạn sau <strong className="login-countdown">{fmtSecs(otpExpiry)}</strong></>
            ) : (
              <span className="otp-expired">Mã OTP đã hết hạn — vui lòng gửi lại hoặc đăng nhập lại</span>
            )}
          </div>

          <Button
            type="primary"
            block
            size="large"
            loading={otpLoading}
            disabled={otpCode.length !== 6 || otpExpiry === 0}
            onClick={handleOtpVerify}
            className="login-btn"
          >
            Xác nhận đăng nhập
          </Button>

          <div className="otp-resend-row">
            <span className="otp-resend-label">Không nhận được mã?</span>
            {otpResendCooldown > 0 ? (
              <span className="otp-resend-wait">
                Gửi lại sau <strong className="login-countdown">{fmtSecs(otpResendCooldown)}</strong>
              </span>
            ) : (
              <Button
                type="link"
                size="small"
                loading={otpResendLoading}
                onClick={handleOtpResend}
                className="otp-resend-btn"
              >
                Gửi lại mã OTP
              </Button>
            )}
          </div>

          <button
            type="button"
            className="lm-cancel-link"
            onClick={() => setOtpOpen(false)}
            disabled={otpLoading}
          >
            Huỷ — quay lại đăng nhập
          </button>
        </div>
      </Modal>
    </div>
  );
}
