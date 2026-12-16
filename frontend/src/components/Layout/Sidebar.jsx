import { useState, useEffect } from 'react';
import { useNavigate, useLocation } from 'react-router-dom';
import {
  AppstoreOutlined, TeamOutlined, ClockCircleOutlined, ScheduleOutlined,
  CalendarOutlined, DollarOutlined, FileTextOutlined, SafetyOutlined,
  BankOutlined, ImportOutlined, AuditOutlined, SettingOutlined, RiseOutlined,
  UsergroupAddOutlined, UserSwitchOutlined, DownOutlined, MessageOutlined,
  MenuFoldOutlined, MenuUnfoldOutlined,
} from '@ant-design/icons';
import useAuthStore from '../../stores/authStore';
import useChatStore from '../../stores/chatStore';

export const SIDEBAR_SECTIONS = [
  {
    group: 'TỔNG QUAN',
    items: [
      { key: '/dashboard', icon: <AppstoreOutlined />, label: 'Dashboard' },
      { key: '/chat', icon: <MessageOutlined />, label: 'Tin nhắn', hasBadge: true },
    ],
  },
  {
    group: 'NHÂN SỰ',
    roles: ['admin', 'accountant', 'worker'],
    items: [
      { key: '/employees', icon: <TeamOutlined />, label: 'Nhân viên', roles: ['admin', 'accountant'] },
      { key: '/departments', icon: <AppstoreOutlined />, label: 'Bộ phận', roles: ['admin', 'accountant'] },
      { key: '/schedules', icon: <CalendarOutlined />, label: 'Lịch làm', roles: ['admin', 'accountant'] },
      { key: '/attendance', icon: <ClockCircleOutlined />, label: 'Chấm công' },
      { key: '/overtime', icon: <RiseOutlined />, label: 'Tăng ca', roles: ['admin', 'accountant'] },
      { key: '/shifts', icon: <ScheduleOutlined />, label: 'Mã ca', roles: ['admin', 'accountant'] },
      { key: '/leave', icon: <CalendarOutlined />, label: 'Phép năm' },
    ],
  },
  {
    group: 'LƯƠNG & THUẾ',
    roles: ['admin', 'accountant', 'worker'],
    items: [
      { key: '/meal-allowance', icon: <DollarOutlined />, label: 'Tiền ăn', roles: ['admin', 'accountant'] },
      { key: '/salaries', icon: <DollarOutlined />, label: 'Lương cơ bản', roles: ['admin', 'accountant'] },
      { key: '/salaries/payroll', icon: <FileTextOutlined />, label: 'Bảng lương' },
      { key: '/insurance', icon: <SafetyOutlined />, label: 'BHXH / Thuế', roles: ['admin', 'accountant'] },
      { key: '/advances', icon: <BankOutlined />, label: 'Tạm ứng' },
    ],
  },
  {
    group: 'CÔNG ĐOÀN',
    roles: ['admin', 'accountant'],
    items: [
      { key: '/union', icon: <UsergroupAddOutlined />, label: 'Công đoàn' },
    ],
  },
  {
    group: 'HỆ THỐNG',
    roles: ['admin'],
    items: [
      { key: '/holidays', icon: <CalendarOutlined />, label: 'Ngày OFF & Lễ', roles: ['admin'] },
      { key: '/import-export', icon: <ImportOutlined />, label: 'Import / Export', roles: ['admin'] },
      { key: '/audit', icon: <AuditOutlined />, label: 'Nhật ký', roles: ['admin'] },
      { key: '/user-management', icon: <UserSwitchOutlined />, label: 'Quản lý người dùng', roles: ['admin'] },
      { key: '/settings', icon: <SettingOutlined />, label: 'Cài đặt', roles: ['admin'] },
    ],
  },
];

export default function Sidebar({ collapsed, onToggleCollapse, isMobile = false }) {
  const navigate = useNavigate();
  const location = useLocation();
  const { hasRole } = useAuthStore();
  const unreadTotal = useChatStore((s) => s.unreadTotal);
  const loadUnreadCount = useChatStore((s) => s.loadUnreadCount);
  const connectWS = useChatStore((s) => s.connectWS);

  // Load unread count on mount + mỗi 30s (giữ nguyên 100% cơ chế gốc)
  useEffect(() => {
    loadUnreadCount();
    connectWS();
    const interval = setInterval(loadUnreadCount, 30000);
    return () => clearInterval(interval);
  }, []);

  const [expandedGroups, setExpandedGroups] = useState({
    'TỔNG QUAN': true,
    'NHÂN SỰ': true,
    'LƯƠNG & THUẾ': true,
    'CÔNG ĐOÀN': true,
    'HỆ THỐNG': false,
  });

  useEffect(() => {
    const activeGroup = SIDEBAR_SECTIONS.find((sec) =>
      sec.items.some((item) => location.pathname === item.key || location.pathname.startsWith(item.key + '/'))
    );
    if (activeGroup) {
      setExpandedGroups((prev) => ({
        ...prev,
        [activeGroup.group]: true,
      }));
    }
  }, [location.pathname]);

  const toggleGroup = (group) => {
    setExpandedGroups((prev) => ({
      ...prev,
      [group]: !prev[group],
    }));
  };

  return (
    <aside className={`sb ${collapsed ? 'sb--col' : ''}`} aria-label="Điều hướng chính">
      <div
        className="sb-logo"
        role="button"
        tabIndex={0}
        onClick={() => navigate('/dashboard')}
        onKeyDown={(e) => {
          if (e.key === 'Enter' || e.key === ' ') {
            e.preventDefault();
            navigate('/dashboard');
          }
        }}
        title="Trang chủ Hiệp Lợi HR"
      >
        <div className="sb-logo-badge" translate="no">HL</div>
        {!collapsed && (
          <div className="sb-logo-text">
            <div className="sb-logo-name" translate="no">Hiệp Lợi HR</div>
            <div className="sb-logo-sub">Nhân sự · Chấm công · Lương</div>
          </div>
        )}
      </div>

      <nav className="sb-nav">
        {SIDEBAR_SECTIONS.map((sec) => {
          if (sec.roles && !sec.roles.some((r) => hasRole(r))) return null;

          const visibleItems = sec.items.filter((item) => {
            if (item.roles && !item.roles.some((r) => hasRole(r))) return false;
            return true;
          });

          if (visibleItems.length === 0) return null;

          const isExpanded = expandedGroups[sec.group];

          return (
            <div key={sec.group} className="sb-section">
              {!collapsed && (
                <button
                  type="button"
                  className="sb-group"
                  onClick={() => toggleGroup(sec.group)}
                  aria-expanded={isExpanded}
                >
                  <span>{sec.group}</span>
                  <DownOutlined
                    aria-hidden="true"
                    className={`sb-group-arrow ${!isExpanded ? 'sb-group-arrow--collapsed' : ''}`}
                  />
                </button>
              )}
              {(collapsed || isExpanded) && visibleItems.map((item) => {
                const isExactMatch = location.pathname === item.key;
                const isSubRoute = location.pathname.startsWith(item.key + '/');
                const hasBetterMatch = isSubRoute && visibleItems.some(
                  (other) => other.key !== item.key && location.pathname.startsWith(other.key)
                    && other.key.length > item.key.length
                );
                const active = isExactMatch || (isSubRoute && !hasBetterMatch);
                return (
                  <button
                    type="button"
                    key={item.key}
                    className={`sb-item ${active ? 'sb-item--active' : ''}`}
                    onClick={() => navigate(item.key)}
                    title={collapsed ? item.label : undefined}
                    aria-current={active ? 'page' : undefined}
                  >
                    <span className="sb-item-icon" aria-hidden="true">{item.icon}</span>
                    {!collapsed && (
                      <span className="sb-item-label">
                        <span>{item.label}</span>
                        {item.hasBadge && unreadTotal > 0 && (
                          <span className="sb-unread-pill" aria-label={`${unreadTotal} tin nhắn chưa đọc`}>
                            {unreadTotal > 99 ? '99+' : unreadTotal}
                          </span>
                        )}
                      </span>
                    )}
                    {collapsed && item.hasBadge && unreadTotal > 0 && (
                      <span className="sb-unread-dot" aria-hidden="true" />
                    )}
                  </button>
                );
              })}
            </div>
          );
        })}
      </nav>

      {!isMobile && onToggleCollapse && (
        <div className="sb-footer">
          <button
            type="button"
            className="sb-collapse-btn"
            onClick={onToggleCollapse}
            aria-label={collapsed ? 'Mở rộng thanh điều hướng' : 'Thu gọn thanh điều hướng'}
            title={collapsed ? 'Mở rộng menu' : 'Thu gọn menu'}
          >
            {collapsed ? <MenuUnfoldOutlined /> : <MenuFoldOutlined />}
            {!collapsed && <span>Thu gọn</span>}
          </button>
        </div>
      )}
    </aside>
  );
}
