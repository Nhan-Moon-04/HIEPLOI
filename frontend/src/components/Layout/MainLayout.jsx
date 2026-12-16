import { useState, useEffect, useMemo, useRef } from 'react';
import { Button, Dropdown, Avatar, Tooltip, Badge, notification } from 'antd';
import {
  MenuFoldOutlined, MenuUnfoldOutlined,
  SunOutlined, MoonOutlined,
  LogoutOutlined, SettingOutlined,
  BellOutlined, SearchOutlined,
  DownOutlined, RightOutlined,
  MessageOutlined,
} from '@ant-design/icons';
import { useLocation, useNavigate } from 'react-router-dom';
import Sidebar, { SIDEBAR_SECTIONS } from './Sidebar';
import useThemeStore from '../../stores/themeStore';
import useAuthStore from '../../stores/authStore';
import useChatStore from '../../stores/chatStore';

const ROUTE_META = {
  '/dashboard':       ['Tổng quan',    'Dashboard'],
  '/employees':       ['Nhân sự',      'Nhân viên'],
  '/departments':     ['Nhân sự',      'Bộ phận'],
  '/schedules':       ['Nhân sự',      'Lịch làm'],
  '/attendance':      ['Nhân sự',      'Chấm công'],
  '/overtime':        ['Nhân sự',      'Tăng ca'],
  '/shifts':          ['Nhân sự',      'Mã ca'],
  '/leave':           ['Nhân sự',      'Phép năm'],
  '/meal-allowance':  ['Lương & Thuế', 'Tiền ăn'],
  '/salaries':        ['Lương & Thuế', 'Lương cơ bản'],
  '/salaries/payroll':['Lương & Thuế', 'Bảng lương'],
  '/payslips':        ['Lương & Thuế', 'Phiếu lương'],
  '/insurance':       ['Lương & Thuế', 'BHXH / Thuế'],
  '/advances':        ['Lương & Thuế', 'Tạm ứng'],
  '/holidays':        ['Hệ thống',     'Ngày OFF & Lễ'],
  '/import-export':   ['Hệ thống',     'Import / Export'],
  '/audit':           ['Hệ thống',     'Nhật ký'],
  '/settings':        ['Hệ thống',     'Cài đặt'],
  '/union':           ['Công đoàn',    'Công đoàn'],
  '/user-management': ['Hệ thống',     'Quản lý người dùng'],
  '/chat':            ['Tổng quan',    'Tin nhắn'],
};

const ROLE_LABELS = {
  admin: 'Quản trị viên',
  accountant: 'Kế toán',
  import_export: 'Xuất nhập khẩu',
  worker: 'Nhân viên',
};

export default function MainLayout({ children }) {
  const [collapsed, setCollapsed] = useState(false);
  const [isMobile, setIsMobile] = useState(window.innerWidth <= 960);
  const [mobileOpen, setMobileOpen] = useState(false);
  const [cmdOpen, setCmdOpen] = useState(false);
  const [cmdQuery, setCmdQuery] = useState('');
  const [cmdIdx, setCmdIdx] = useState(0);
  const cmdInputRef = useRef(null);

  const { mode, toggle } = useThemeStore();
  const { user, logout, hasRole } = useAuthStore();
  const location = useLocation();
  const navigate = useNavigate();

  // Responsive breakpoint synced with XNK (960px)
  useEffect(() => {
    const handleResize = () => {
      const mobile = window.innerWidth <= 960;
      setIsMobile(mobile);
      if (mobile) {
        setCollapsed(true);
        setMobileOpen(false);
      }
    };
    handleResize();
    window.addEventListener('resize', handleResize);
    return () => window.removeEventListener('resize', handleResize);
  }, []);

  // Tự đóng sidebar khi chuyển trang (mobile)
  useEffect(() => {
    if (isMobile) setMobileOpen(false);
  }, [location.pathname, isMobile]);

  // Global Ctrl+K shortcut for quick navigation spotlight (ref: XNK Command Palette)
  useEffect(() => {
    const onKeyDown = (e) => {
      if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') {
        e.preventDefault();
        setCmdOpen((prev) => !prev);
        setCmdQuery('');
        setCmdIdx(0);
      } else if (e.key === 'Escape' && cmdOpen) {
        setCmdOpen(false);
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [cmdOpen]);

  useEffect(() => {
    if (cmdOpen) {
      setTimeout(() => cmdInputRef.current?.focus(), 30);
    }
  }, [cmdOpen]);

  // Request browser notification permission
  useEffect(() => {
    useChatStore.getState().requestNotificationPermission();
  }, []);

  // Listen cho in-app chat notification toast (giữ nguyên logic gốc)
  useEffect(() => {
    const handleChatNotif = (e) => {
      const { senderName, preview, convName } = e.detail;
      notification.info({
        message: convName || senderName,
        description: `${senderName}: ${preview}`,
        placement: 'topRight',
        duration: 4,
        icon: <MessageOutlined style={{ color: 'var(--brand-primary)' }} />,
        className: 'chat-toast-notification',
        onClick: () => {
          navigate('/chat');
          notification.destroy();
        },
        style: { cursor: 'pointer' },
      });
    };
    window.addEventListener('chat-notification', handleChatNotif);
    return () => window.removeEventListener('chat-notification', handleChatNotif);
  }, [navigate]);

  const handleLogout = async () => {
    useChatStore.getState().disconnectWS();
    await logout();
    navigate('/login');
  };

  const handleToggle = () => {
    if (isMobile) {
      setMobileOpen(!mobileOpen);
    } else {
      setCollapsed(!collapsed);
    }
  };

  const permittedNavItems = useMemo(() => {
    const items = [];
    for (const sec of SIDEBAR_SECTIONS) {
      if (sec.roles && !sec.roles.some((r) => hasRole(r))) continue;
      for (const item of sec.items) {
        if (item.roles && !item.roles.some((r) => hasRole(r))) continue;
        items.push({ ...item, group: sec.group });
      }
    }
    return items;
  }, [user?.role]);

  const filteredCmdItems = useMemo(() => {
    const q = cmdQuery.trim().toLowerCase();
    if (!q) return permittedNavItems;
    return permittedNavItems.filter(
      (i) =>
        i.label.toLowerCase().includes(q) ||
        i.group.toLowerCase().includes(q) ||
        i.key.toLowerCase().includes(q)
    );
  }, [permittedNavItems, cmdQuery]);

  const meta = ROUTE_META[location.pathname]
    || (location.pathname.startsWith('/meal-allowance/') ? ['Lương & Thuế', 'Chi tiết tiền ăn'] : null)
    || (location.pathname.startsWith('/employees/') ? ['Nhân sự', 'Chi tiết nhân viên'] : null)
    || [];

  const userMenu = {
    items: [
      {
        key: 'info',
        label: (
          <div style={{ padding: '4px 2px', minWidth: 170 }}>
            <div style={{ fontWeight: 700, fontSize: 13 }}>{user?.full_name || user?.username}</div>
            <div style={{ fontSize: 11, color: 'var(--text-muted)', marginTop: 2 }}>
              {ROLE_LABELS[user?.role] || user?.role?.toUpperCase()} · @{user?.username}
            </div>
          </div>
        ),
        disabled: true,
      },
      { type: 'divider' },
      {
        key: 'settings',
        label: 'Cài đặt tài khoản',
        icon: <SettingOutlined />,
        onClick: () => navigate('/settings'),
      },
      { type: 'divider' },
      {
        key: 'logout',
        label: 'Đăng xuất',
        icon: <LogoutOutlined />,
        danger: true,
        onClick: handleLogout,
      },
    ],
  };

  const unreadTotal = useChatStore((s) => s.unreadTotal);
  const sidebarCollapsed = isMobile ? true : collapsed;

  return (
    <div className={`ml ${mode === 'dark' ? 'dark' : ''}`}>
      <a href="#main-content" className="skip-link">Chuyển nhanh đến nội dung chính</a>

      {isMobile && mobileOpen && (
        <div className="ml-backdrop" onClick={() => setMobileOpen(false)} aria-hidden="true" />
      )}

      <div className={`sb-wrap ${isMobile ? 'sb-wrap--mobile' : ''} ${mobileOpen ? 'sb-wrap--open' : ''}`}>
        <Sidebar
          collapsed={isMobile ? false : collapsed}
          onToggleCollapse={() => setCollapsed((c) => !c)}
          isMobile={isMobile}
        />
      </div>

      <div className={`ml-body ${sidebarCollapsed ? 'ml-body--col' : ''} ${isMobile ? 'ml-body--mobile' : ''}`}>
        <header className="ml-hd">
          <div className="ml-hd-left">
            <Button
              type="text"
              size="small"
              aria-label={(!isMobile && collapsed) || (isMobile && !mobileOpen) ? 'Mở menu' : 'Thu gọn menu'}
              icon={(!isMobile && collapsed) || (isMobile && !mobileOpen) ? <MenuUnfoldOutlined /> : <MenuFoldOutlined />}
              onClick={handleToggle}
              className="ml-toggle"
            />
            {meta.length > 0 && (
              <div className="ml-bc">
                <span className="ml-bc-parent">{meta[0]}</span>
                <RightOutlined className="ml-bc-sep" aria-hidden="true" />
                <span className="ml-bc-cur">{meta[1]}</span>
              </div>
            )}
          </div>

          <div className="ml-hd-center">
            <button
              type="button"
              className="hl-topbar-search"
              onClick={() => {
                setCmdOpen(true);
                setCmdQuery('');
                setCmdIdx(0);
              }}
              aria-label="Mở bảng chuyển nhanh chức năng (Ctrl+K)"
            >
              <SearchOutlined aria-hidden="true" />
              <span className="hl-topbar-search-text">Chuyển nhanh phân hệ…</span>
              <span className="hl-kbd">Ctrl K</span>
            </button>
          </div>

          <div className="ml-hd-right">
            <Tooltip title={mode === 'light' ? 'Chuyển sang giao diện tối' : 'Chuyển sang giao diện sáng'}>
              <Button
                type="text"
                size="small"
                aria-label={mode === 'light' ? 'Bật chế độ tối' : 'Bật chế độ sáng'}
                icon={mode === 'light' ? <MoonOutlined /> : <SunOutlined />}
                onClick={toggle}
                className="ml-hd-btn"
              />
            </Tooltip>

            <Tooltip title={unreadTotal > 0 ? `${unreadTotal} tin nhắn chưa đọc` : 'Tin nhắn & Thông báo'}>
              <Badge count={unreadTotal} size="small" offset={[-2, 2]}>
                <Button
                  type="text"
                  size="small"
                  aria-label="Mở hộp thư tin nhắn"
                  icon={<BellOutlined />}
                  className="ml-hd-btn"
                  onClick={() => navigate('/chat')}
                />
              </Badge>
            </Tooltip>

            <div className="ml-hd-divider" />

            <Dropdown menu={userMenu} placement="bottomRight" trigger={['click']}>
              <button type="button" className="ml-user" aria-label="Menu tài khoản">
                <Avatar
                  size={24}
                  shape="square"
                  style={{
                    background: mode === 'dark' ? '#58aaf0' : '#0c1d33',
                    color: mode === 'dark' ? '#0b1220' : '#ffffff',
                    fontSize: 11,
                    fontWeight: 700,
                    borderRadius: 5,
                  }}
                >
                  {(user?.full_name || user?.username || '?')[0].toUpperCase()}
                </Avatar>
                <span className="ml-user-name">{user?.full_name || user?.username}</span>
                <DownOutlined style={{ fontSize: 9, color: 'var(--text-muted)' }} aria-hidden="true" />
              </button>
            </Dropdown>
          </div>
        </header>

        <main id="main-content" className="ml-page">{children}</main>
      </div>

      {/* Ctrl+K Quick Navigation Spotlight */}
      {cmdOpen && (
        <div
          className="hl-cmdk-backdrop"
          role="dialog"
          aria-modal="true"
          aria-label="Chuyển nhanh phân hệ"
          onClick={(e) => {
            if (e.target === e.currentTarget) setCmdOpen(false);
          }}
        >
          <div className="hl-cmdk-dialog">
            <div className="hl-cmdk-head">
              <SearchOutlined aria-hidden="true" />
              <input
                ref={cmdInputRef}
                type="text"
                className="hl-cmdk-input"
                placeholder="Gõ tên phân hệ (VD: Chấm công, Bảng lương, Tiền ăn, Nhân viên…)"
                value={cmdQuery}
                onChange={(e) => {
                  setCmdQuery(e.target.value);
                  setCmdIdx(0);
                }}
                onKeyDown={(e) => {
                  if (e.key === 'ArrowDown') {
                    e.preventDefault();
                    setCmdIdx((i) => Math.min(filteredCmdItems.length - 1, i + 1));
                  } else if (e.key === 'ArrowUp') {
                    e.preventDefault();
                    setCmdIdx((i) => Math.max(0, i - 1));
                  } else if (e.key === 'Enter' && filteredCmdItems[cmdIdx]) {
                    e.preventDefault();
                    navigate(filteredCmdItems[cmdIdx].key);
                    setCmdOpen(false);
                  }
                }}
              />
              <button type="button" className="hl-kbd" onClick={() => setCmdOpen(false)}>ESC</button>
            </div>
            <div className="hl-cmdk-body">
              {filteredCmdItems.length === 0 ? (
                <div style={{ padding: '18px 12px', textAlign: 'center', fontSize: 12.5, color: 'var(--text-muted)' }}>
                  Không tìm thấy phân hệ phù hợp.
                </div>
              ) : (
                filteredCmdItems.map((item, idx) => (
                  <button
                    type="button"
                    key={item.key}
                    className={`hl-cmdk-item ${idx === cmdIdx ? 'hl-cmdk-item--active' : ''}`}
                    onMouseEnter={() => setCmdIdx(idx)}
                    onClick={() => {
                      navigate(item.key);
                      setCmdOpen(false);
                    }}
                  >
                    <span className="hl-cmdk-item-left">
                      <span aria-hidden="true">{item.icon}</span>
                      <span>{item.label}</span>
                    </span>
                    <span className="hl-cmdk-item-path">{item.group}</span>
                  </button>
                ))
              )}
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
