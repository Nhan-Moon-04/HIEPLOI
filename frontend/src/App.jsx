import { useEffect } from 'react';
import { Routes, Route, Navigate } from 'react-router-dom';
import { ConfigProvider } from 'antd';
import viVN from 'antd/locale/vi_VN';
import useAuthStore from './stores/authStore';
import useThemeStore from './stores/themeStore';
import { getThemeConfig } from './theme';
import MainLayout from './components/Layout/MainLayout';
import Login from './pages/Login';
import Dashboard from './pages/Dashboard';
import Shifts from './pages/Shifts';
import Employees from './pages/Employees';
import Departments from './pages/Departments';
import EmployeeDetail from './pages/EmployeeDetail';
import Holidays from './pages/Holidays';
import Schedules from './pages/Schedules';
import Overtime from './pages/Overtime';
import Attendance from './pages/Attendance';
import ImportExport from './pages/ImportExport';
import MealAllowance from './pages/MealAllowance';
import MealAllowanceDetail from './pages/MealAllowanceDetail';
import BaseSalary from './pages/BaseSalary';
import PayrollTable from './pages/PayrollTable';
import Advances from './pages/Advances';
import Audit from './pages/Audit';
import LeaveBalance from './pages/LeaveBalance';
import Settings from './pages/Settings';
import Union from './pages/Union';
import UserManagement from './pages/UserManagement';
import ResetPassword from './pages/ResetPassword';
import SetupWizard from './pages/SetupWizard';
import Chat from './pages/Chat';

function PrivateRoute({ children }) {
  const isAuthenticated = useAuthStore((s) => s.isAuthenticated);
  const user = useAuthStore((s) => s.user);

  if (!isAuthenticated) {
    return <Navigate to="/login" replace />;
  }

  if (user?.role === 'worker' && !user?.is_setup_completed) {
    return <SetupWizard />;
  }

  return children;
}

export default function App() {
  const { mode, primaryColor, sidebarTheme } = useThemeStore();

  useEffect(() => {
    document.documentElement.setAttribute('data-theme', mode);
    document.documentElement.setAttribute('data-sidebar-theme', sidebarTheme || 'navy');
    document.body.className = mode === 'dark' ? 'dark' : '';
    if (primaryColor) {
      document.documentElement.style.setProperty('--hl-primary', primaryColor);
      const low = primaryColor.toLowerCase();
      document.documentElement.style.setProperty(
        '--hl-primary-dark',
        low === '#154d86' || low === '#2563eb' || low === '#334155' ? '#60a5fa' : primaryColor
      );
    }
    const metaTheme = document.querySelector('meta[name="theme-color"]');
    if (metaTheme) {
      metaTheme.setAttribute('content', mode === 'dark' ? '#0b1220' : '#eef2f6');
    }
  }, [mode, primaryColor, sidebarTheme]);

  return (
    <ConfigProvider theme={getThemeConfig(mode, primaryColor)} locale={viVN}>
      <Routes>
        <Route path="/login" element={<Login />} />
        <Route path="/reset-password" element={<ResetPassword />} />
        <Route
          path="/*"
          element={
            <PrivateRoute>
              <MainLayout>
                <Routes>
                  <Route path="/" element={<Navigate to="/dashboard" replace />} />
                  <Route path="/dashboard" element={<Dashboard />} />
                  <Route path="/shifts" element={<Shifts />} />
                  <Route path="/employees" element={<Employees />} />
                  <Route path="/departments" element={<Departments />} />
                  <Route path="/employees/:id" element={<EmployeeDetail />} />
                  <Route path="/holidays" element={<Holidays />} />
                  <Route path="/import-export" element={<ImportExport />} />
                  <Route path="/schedules" element={<Schedules />} />
                  <Route path="/overtime" element={<Overtime />} />
                  <Route path="/attendance" element={<Attendance />} />
                  <Route path="/meal-allowance" element={<MealAllowance />} />
                  <Route path="/meal-allowance/:id" element={<MealAllowanceDetail />} />
                  <Route path="/salaries" element={<BaseSalary />} />
                  <Route path="/salaries/payroll" element={<PayrollTable />} />
                  <Route path="/advances" element={<Advances />} />
                  <Route path="/audit" element={<Audit />} />
                  <Route path="/leave" element={<LeaveBalance />} />
                  <Route path="/settings" element={<Settings />} />
                  <Route path="/union" element={<Union />} />
                  <Route path="/user-management" element={<UserManagement />} />
                  <Route path="/chat" element={<Chat />} />
                </Routes>
              </MainLayout>
            </PrivateRoute>
          }
        />
      </Routes>
    </ConfigProvider>
  );
}
