import { create } from 'zustand';
import api, { clearAuthStorage } from '../api/client';

const getOrCreateDeviceId = () => {
  let devId = localStorage.getItem('device_id');
  if (!devId) {
    devId = 'dev_' + Math.random().toString(36).substring(2, 15) + '_' + Date.now().toString(36);
    localStorage.setItem('device_id', devId);
  }
  return devId;
};

const safeParseUser = () => {
  try {
    return JSON.parse(localStorage.getItem('user') || 'null');
  } catch {
    localStorage.removeItem('user');
    return null;
  }
};

const useAuthStore = create((set, get) => ({
  user: safeParseUser(),
  isAuthenticated: !!localStorage.getItem('access_token'),
  sessionId: localStorage.getItem('session_id') || null,
  loading: false,

  login: async (username, password, deviceName = null) => {
    set({ loading: true });
    try {
      const deviceId = getOrCreateDeviceId();
      const res = await api.post('/auth/login', {
        username: String(username || '').trim(),
        password,
        device_id: deviceId,
        ...(deviceName ? { device_name: deviceName } : {}),
      });
      const data = res.data;

      // OTP required — thiết bị / IP lạ
      if (data.otp_required) {
        set({ loading: false });
        return {
          success: false,
          otp_required: true,
          otp_session_id: data.otp_session_id,
          email_hint: data.email_hint,
          resend_cooldown_secs: data.resend_cooldown_secs ?? 120,
        };
      }

      // Login thành công
      const { access_token, refresh_token, user, session_id } = data;
      localStorage.setItem('access_token', access_token);
      localStorage.setItem('refresh_token', refresh_token);
      localStorage.setItem('user', JSON.stringify(user));
      if (session_id) localStorage.setItem('session_id', session_id);
      set({ user, isAuthenticated: true, sessionId: session_id, loading: false });
      return { success: true };
    } catch (err) {
      set({ loading: false });
      const status = err.response?.status;
      const headers = err.response?.headers || {};
      const detail = err.response?.data?.detail || err.friendlyMessage || 'Đăng nhập thất bại. Vui lòng thử lại.';

      // Không có phản hồi HTTP (mất mạng / timeout / VPS không phản hồi)
      if (!err.response) {
        return {
          success: false,
          errorType: 'network',
          error: detail,
        };
      }

      // HTTP 429: khóa tài khoản do sai quá số lần hoặc rate limit IP
      if (status === 429) {
        const rawLock = headers['x-lockout-seconds'] ?? headers['retry-after'];
        const parsedLock = parseInt(rawLock, 10);
        const lockoutSecs = Number.isFinite(parsedLock) && parsedLock > 0 ? parsedLock : 60;
        const isAccountLock = headers['x-lockout-seconds'] !== undefined;
        return {
          success: false,
          errorType: isAccountLock ? 'locked' : 'rate_limit',
          error: detail,
          lockout_seconds: lockoutSecs,
        };
      }

      // HTTP 403: tài khoản bị vô hiệu hóa
      if (status === 403) {
        return {
          success: false,
          errorType: 'inactive',
          error: detail,
        };
      }

      // HTTP 401: sai tên đăng nhập / mật khẩu
      if (status === 401) {
        const rawRemaining = headers['x-attempts-remaining'];
        const parsedRem = rawRemaining !== undefined ? parseInt(rawRemaining, 10) : undefined;
        return {
          success: false,
          errorType: 'credentials',
          error: detail,
          attempts_remaining: Number.isFinite(parsedRem) ? parsedRem : undefined,
        };
      }

      // HTTP 422 / 5xx
      return {
        success: false,
        errorType: status >= 500 ? 'server' : 'validation',
        error: detail,
      };
    }
  },

  // Lưu token sau khi xác thực OTP thành công
  setAuthFromToken: (data) => {
    const { access_token, refresh_token, user, session_id } = data;
    localStorage.setItem('access_token', access_token);
    localStorage.setItem('refresh_token', refresh_token);
    localStorage.setItem('user', JSON.stringify(user));
    if (session_id) localStorage.setItem('session_id', session_id);
    set({ user, isAuthenticated: true, sessionId: session_id });
  },

  logout: async () => {
    try {
      await api.post('/auth/logout');
    } catch {
      // ignore network failure on logout
    }
    clearAuthStorage();
    set({ user: null, isAuthenticated: false, sessionId: null });
  },

  hasRole: (...roles) => {
    const user = get().user;
    return user && roles.includes(user.role);
  },

  updateProfile: async (data) => {
    try {
      const res = await api.put('/auth/me', data);
      const updatedUser = res.data;
      localStorage.setItem('user', JSON.stringify(updatedUser));
      set({ user: updatedUser });
      return { success: true };
    } catch (err) {
      return { success: false, error: err.response?.data?.detail || err.friendlyMessage || 'Cập nhật thất bại' };
    }
  },

  changePassword: async (oldPassword, newPassword, confirmPassword) => {
    try {
      const res = await api.put('/auth/change-password', {
        old_password: oldPassword,
        new_password: newPassword,
        confirm_password: confirmPassword,
      });
      return { success: true, message: res.data?.detail };
    } catch (err) {
      return { success: false, error: err.response?.data?.detail || err.friendlyMessage || 'Đổi mật khẩu thất bại' };
    }
  },

  completeSetup: async (password, email) => {
    try {
      const res = await api.post('/auth/complete-setup', {
        password,
        email,
      });
      const updatedUser = res.data;
      localStorage.setItem('user', JSON.stringify(updatedUser));
      set({ user: updatedUser });
      return { success: true };
    } catch (err) {
      return { success: false, error: err.response?.data?.detail || err.friendlyMessage || 'Thiết lập tài khoản thất bại' };
    }
  },

  // ── Quản lý thiết bị ────────────────────────────────────────────────────
  getSessions: async () => {
    try {
      const res = await api.get('/auth/sessions');
      return { success: true, data: res.data };
    } catch (err) {
      return { success: false, error: err.response?.data?.detail || err.friendlyMessage || 'Không lấy được danh sách phiên' };
    }
  },

  revokeSession: async (sessionId) => {
    try {
      await api.delete(`/auth/sessions/${sessionId}`);
      return { success: true };
    } catch (err) {
      return { success: false, error: err.response?.data?.detail || err.friendlyMessage || 'Thu hồi phiên thất bại' };
    }
  },

  revokeAllOtherSessions: async () => {
    try {
      const res = await api.delete('/auth/sessions');
      return { success: true, message: res.data?.detail };
    } catch (err) {
      return { success: false, error: err.response?.data?.detail || err.friendlyMessage || 'Thất bại' };
    }
  },
}));

export default useAuthStore;
