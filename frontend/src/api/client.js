import axios from 'axios';

const AUTH_STORAGE_KEYS = ['access_token', 'refresh_token', 'user', 'session_id'];

export function clearAuthStorage() {
  AUTH_STORAGE_KEYS.forEach((key) => localStorage.removeItem(key));
}

const AUTH_NO_REDIRECT_PATHS = [
  '/auth/login',
  '/auth/refresh',
  '/auth/otp/verify',
  '/auth/otp/resend',
  '/auth/forgot-password',
  '/auth/reset-password',
];

function isAuthFlowRequest(url = '') {
  return AUTH_NO_REDIRECT_PATHS.some((p) => url.includes(p));
}

const api = axios.create({
  baseURL: '/api',
  timeout: 15000,
  headers: { 'Content-Type': 'application/json' },
});

let cachedPublicIp = sessionStorage.getItem('client_public_ip') || '';

export async function fetchPublicIp() {
  if (cachedPublicIp) return cachedPublicIp;
  try {
    const res = await fetch('https://api.ipify.org?format=json', { signal: AbortSignal.timeout(3000) });
    const data = await res.json();
    if (data && data.ip) {
      cachedPublicIp = data.ip;
      sessionStorage.setItem('client_public_ip', data.ip);
      return data.ip;
    }
  } catch {
    try {
      const res2 = await fetch('https://icanhazip.com', { signal: AbortSignal.timeout(3000) });
      const text = await res2.text();
      if (text && text.trim()) {
        cachedPublicIp = text.trim();
        sessionStorage.setItem('client_public_ip', cachedPublicIp);
        return cachedPublicIp;
      }
    } catch {
      // ignore offline / LAN
    }
  }
  return '';
}

// Fetch non-blocking in background
fetchPublicIp();

// Single-flight refresh promise to avoid parallel 401 refresh storms
let refreshPromise = null;

// Request interceptor - add JWT token & non-blocking Public IP header
api.interceptors.request.use((config) => {
  const token = localStorage.getItem('access_token');
  if (token) {
    config.headers.Authorization = `Bearer ${token}`;
  }
  if (cachedPublicIp) {
    config.headers['X-Client-Public-IP'] = cachedPublicIp;
  }
  return config;
});

function normalizeApiError(error) {
  if (!error.response) {
    if (error.code === 'ECONNABORTED' || String(error.message || '').toLowerCase().includes('timeout')) {
      error.friendlyMessage = 'Máy chủ phản hồi quá chậm (hết thời gian chờ). Vui lòng kiểm tra kết nối mạng và thử lại.';
    } else {
      error.friendlyMessage = 'Không thể kết nối tới máy chủ Hiệp Lợi HR. Vui lòng kiểm tra Wi-Fi/Internet hoặc liên hệ quản trị viên.';
    }
    return error;
  }

  const status = error.response.status;
  const rawDetail = error.response.data?.detail;

  if (rawDetail) {
    if (Array.isArray(rawDetail)) {
      const formatted = rawDetail
        .map((err) => {
          const field = err.loc ? err.loc.filter((l) => l !== 'body').join('.') : '';
          return `${field ? `${field}: ` : ''}${err.msg}`;
        })
        .join(', ');
      error.response.data.detail = formatted;
      error.friendlyMessage = formatted;
      return error;
    }
    if (typeof rawDetail === 'object') {
      const str = JSON.stringify(rawDetail);
      error.response.data.detail = str;
      error.friendlyMessage = str;
      return error;
    }
    error.friendlyMessage = String(rawDetail);
    return error;
  }

  if (status === 502 || status === 503 || status === 504) {
    error.friendlyMessage = 'Máy chủ VPS đang khởi động lại hoặc tạm thời bảo trì (HTTP ' + status + '). Vui lòng thử lại sau ít giây.';
  } else if (status >= 500) {
    error.friendlyMessage = 'Máy chủ gặp sự cố nội bộ (HTTP ' + status + '). Vui lòng thử lại sau hoặc báo quản trị viên.';
  } else if (status === 403) {
    error.friendlyMessage = 'Bạn không có quyền thực hiện thao tác này.';
  } else if (status === 429) {
    error.friendlyMessage = 'Gửi quá nhiều yêu cầu liên tiếp. Vui lòng chờ một lát rồi thử lại.';
  } else if (status === 401) {
    error.friendlyMessage = 'Tên đăng nhập hoặc mật khẩu không đúng.';
  } else {
    error.friendlyMessage = `Yêu cầu thất bại (HTTP ${status}).`;
  }
  return error;
}

// Response interceptor - handle 401 safely without wiping login errors or local prefs
api.interceptors.response.use(
  (response) => response,
  async (error) => {
    normalizeApiError(error);

    const status = error.response?.status;
    const reqUrl = error.config?.url || '';

    // NEVER intercept 401 on login / OTP / password-reset flows — let the screen display exact feedback!
    if (status === 401 && !isAuthFlowRequest(reqUrl)) {
      const refreshToken = localStorage.getItem('refresh_token');
      if (refreshToken && error.config && !error.config._retry) {
        error.config._retry = true;
        try {
          if (!refreshPromise) {
            refreshPromise = axios
              .post('/api/auth/refresh', { refresh_token: refreshToken }, { timeout: 12000 })
              .then((res) => {
                localStorage.setItem('access_token', res.data.access_token);
                if (res.data.refresh_token) {
                  localStorage.setItem('refresh_token', res.data.refresh_token);
                }
                if (res.data.session_id) {
                  localStorage.setItem('session_id', res.data.session_id);
                }
                return res.data.access_token;
              })
              .finally(() => {
                refreshPromise = null;
              });
          }
          const newAccessToken = await refreshPromise;
          error.config.headers.Authorization = `Bearer ${newAccessToken}`;
          return api(error.config);
        } catch {
          clearAuthStorage();
          if (window.location.pathname !== '/login') {
            window.location.href = '/login?reason=expired';
          }
        }
      } else {
        clearAuthStorage();
        if (window.location.pathname !== '/login') {
          window.location.href = '/login?reason=expired';
        }
      }
    }

    return Promise.reject(error);
  }
);

export default api;
