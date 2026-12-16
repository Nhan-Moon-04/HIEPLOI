import { useState, useEffect, useMemo } from 'react';
import { useNavigate } from 'react-router-dom';
import {
  DatePicker, Select, Spin, Tooltip, Button, Space, Modal, Input,
  InputNumber, Form, message, Popconfirm, Table as AntTable, Tag, Segmented,
} from 'antd';
import {
  DollarCircleOutlined,
  DownloadOutlined,
  CalendarOutlined,
  SettingOutlined,
  TeamOutlined,
  SearchOutlined,
  MoonOutlined,
  ThunderboltOutlined,
  DeleteOutlined,
  EditOutlined,
  CheckCircleOutlined,
  ExclamationCircleOutlined,
  ClockCircleOutlined,
  EyeInvisibleOutlined,
  EyeOutlined,
  CoffeeOutlined,
  FilterOutlined,
} from '@ant-design/icons';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import dayjs from 'dayjs';
import api from '../api/client';
import useAuthStore from '../stores/authStore';
import useThemeStore from '../stores/themeStore';
import {
  PageHeader,
  FilterToolbar,
  KpiGrid,
  KpiCard,
  QuickFilterPills,
  normalizeSearchText,
} from '../components/Common/PageShell';

const { RangePicker } = DatePicker;

let mealAllowanceFilters = null;

const getInitialFilters = () => {
  const defaultStart = dayjs().startOf('month');
  const defaultEnd = dayjs().endOf('month');

  if (!mealAllowanceFilters) {
    return {
      monthKey: dayjs().format('YYYY-MM'),
      dateRange: [defaultStart, defaultEnd],
    };
  }

  const start = mealAllowanceFilters.start_date ? dayjs(mealAllowanceFilters.start_date) : defaultStart;
  const end = mealAllowanceFilters.end_date ? dayjs(mealAllowanceFilters.end_date) : defaultEnd;

  return {
    monthKey: mealAllowanceFilters.month_key || start.format('YYYY-MM'),
    dateRange: [start, end],
  };
};

export default function MealAllowance() {
  const navigate = useNavigate();
  const { user } = useAuthStore();
  const isWorker = user?.role === 'worker';
  const isDark = useThemeStore((s) => s.mode) === 'dark';
  const queryClient = useQueryClient();
  const initialFilters = useMemo(() => getInitialFilters(), []);

  const [monthKey, setMonthKey] = useState(initialFilters.monthKey);
  const [dept, setDept] = useState(null);
  const [searchTerm, setSearchTerm] = useState('');
  const [quickFilter, setQuickFilter] = useState('all'); // all | has_ot_eligible | has_manual | has_issue
  const [dateRange, setDateRange] = useState(initialFilters.dateRange);
  const [nightModal, setNightModal] = useState(false);
  const [nightAllowanceRate, setNightAllowanceRate] = useState(0);
  const [nightOtTarget, setNightOtTarget] = useState(null); // { cell, employeeId, employeeName }
  const [nightOtSaving, setNightOtSaving] = useState(false);

  // ─── Modal Quản lý tăng ca (nâng cấp tìm kiếm, lọc BP, ẩn tạm NV, sửa/xóa trực tiếp) ───
  const [quickModal, setQuickModal] = useState(false);
  const [quickTab, setQuickTab] = useState('eligible');
  const [selectedRowKeys, setSelectedRowKeys] = useState([]);
  const [selectedDeleteKeys, setSelectedDeleteKeys] = useState([]);
  const [quickSaving, setQuickSaving] = useState(false);
  const [quickDeleting, setQuickDeleting] = useState(false);
  const [otSearch, setOtSearch] = useState('');
  const [otDeptFilter, setOtDeptFilter] = useState(null);
  const [otShiftFilter, setOtShiftFilter] = useState(null);
  const [otTypeFilter, setOtTypeFilter] = useState('all'); // all | day18 | night23 | xnu_double | has_night | no_night
  const [excludedEmpIds, setExcludedEmpIds] = useState([]); // tạm ẩn NV lặp lại nhiều khỏi danh sách rà soát
  const [deletingSingleKey, setDeletingSingleKey] = useState(null);

  // State cho Chỉnh sửa Tăng ca Thủ công (Double Click hoặc bấm Sửa trong Đã thêm)
  const [editManualModal, setEditManualModal] = useState(false);
  const [editManualTarget, setEditManualTarget] = useState(null); // { cell, row }
  const [editManualMealCount, setEditManualMealCount] = useState(0);
  const [editManualWithNight, setEditManualWithNight] = useState(false);
  const [editManualSaving, setEditManualSaving] = useState(false);

  // State cho duyệt giờ bất thường
  const [approvalModal, setApprovalModal] = useState(false);
  const [approvalTab, setApprovalTab] = useState('pending');
  const [selectedApprovalKeys, setSelectedApprovalKeys] = useState([]);
  const [approvalSaving, setApprovalSaving] = useState(false);
  const [approvalReason, setApprovalReason] = useState('');
  const [approvalSearch, setApprovalSearch] = useState('');

  useEffect(() => {
    const saved = localStorage.getItem('nightAllowanceRate');
    setNightAllowanceRate(saved ? Number(saved) : 100000);
  }, []);

  useEffect(() => {
    if (!dateRange?.[0] || !dateRange?.[1]) return;
    mealAllowanceFilters = {
      month_key: monthKey,
      start_date: dateRange[0].format('YYYY-MM-DD'),
      end_date: dateRange[1].format('YYYY-MM-DD'),
    };
  }, [monthKey, dateRange]);

  const handleSaveNightAllowance = (val) => {
    setNightAllowanceRate(val);
    localStorage.setItem('nightAllowanceRate', val);
    setNightModal(false);
    message.success('Đã lưu mức phụ cấp ca đêm');
  };

  const handleNightOtSave = async (withNightPccd) => {
    if (!nightOtTarget) return;
    const { cell, employeeId } = nightOtTarget;
    setNightOtSaving(true);
    try {
      const payload = { employee_id: employeeId, work_date: cell.work_date, meal_count: 1 };
      if (withNightPccd) payload.ot_end_time = '23:30';
      await api.put('/schedules/x-overtime', payload);
      message.success(withNightPccd ? 'Đã thêm bữa ăn và PC ca đêm' : 'Đã thêm bữa ăn');
      setNightOtTarget(null);
      queryClient.invalidateQueries({ queryKey: ['attendance'] });
    } catch (e) {
      message.error(e.response?.data?.detail || 'Lỗi khi lưu');
    } finally {
      setNightOtSaving(false);
    }
  };

  // ─── XỬ LÝ MỞ CHỈNH SỬA TĂNG CA THỦ CÔNG ──────────────────────────────────
  const openManualEdit = (cell, row) => {
    if (!cell || cell.status === 'no_data') return;
    setEditManualTarget({ cell, row });
    if (cell.has_manual_xot) {
      setEditManualMealCount(cell.manual_meal_count ?? 1);
      const hasNightTime = cell.manual_ot_end_time && cell.manual_ot_end_time >= '23:00';
      setEditManualWithNight(Boolean(hasNightTime || cell.night_allowance > 0));
    } else {
      setEditManualMealCount(cell.meal_count || 1);
      setEditManualWithNight(cell.night_allowance > 0);
    }
    setEditManualModal(true);
  };

  const handleSaveManualOverride = async () => {
    if (!editManualTarget) return;
    const { cell, row } = editManualTarget;
    setEditManualSaving(true);
    try {
      const payload = {
        employee_id: row.employee_id,
        work_date: cell.work_date,
        meal_count: editManualMealCount,
        ot_end_time: editManualWithNight ? '23:30' : null,
      };
      await api.put('/schedules/x-overtime', payload);
      message.success('Đã cập nhật tăng ca thủ công');
      setEditManualModal(false);
      setEditManualTarget(null);
      queryClient.invalidateQueries({ queryKey: ['attendance'] });
    } catch (e) {
      message.error(e.response?.data?.detail || 'Lỗi khi lưu');
    } finally {
      setEditManualSaving(false);
    }
  };

  const handleDeleteManualOverride = async () => {
    if (!editManualTarget) return;
    const { cell, row } = editManualTarget;
    setEditManualSaving(true);
    try {
      await api.delete('/schedules/x-overtime', {
        params: {
          employee_id: row.employee_id,
          work_date: cell.work_date,
        },
      });
      message.success('Đã xóa tăng ca thủ công (khôi phục tính tự động)');
      setEditManualModal(false);
      setEditManualTarget(null);
      queryClient.invalidateQueries({ queryKey: ['attendance'] });
    } catch (e) {
      message.error(e.response?.data?.detail || 'Lỗi khi xóa tăng ca');
    } finally {
      setEditManualSaving(false);
    }
  };

  const handleDeleteSingleAddedOt = async (record) => {
    setDeletingSingleKey(record.key);
    try {
      await api.delete('/schedules/x-overtime', {
        params: { employee_id: record.employee_id, work_date: record.cell.work_date },
      });
      setSelectedDeleteKeys((prev) => prev.filter((k) => k !== record.key));
      message.success(`Đã xóa tăng ca ngày ${dayjs(record.cell.work_date).format('DD/MM')} của ${record.full_name}`);
      queryClient.invalidateQueries({ queryKey: ['attendance'] });
    } catch (e) {
      message.error(e.response?.data?.detail || 'Lỗi khi xóa tăng ca');
    } finally {
      setDeletingSingleKey(null);
    }
  };

  const { data: att, isLoading } = useQuery({
    queryKey: ['attendance', monthKey, dept, dateRange[0]?.format('YYYY-MM-DD'), dateRange[1]?.format('YYYY-MM-DD'), nightAllowanceRate],
    queryFn: () =>
      api.get('/attendance', {
        params: {
          month_key: monthKey,
          department: dept || undefined,
          start_date: dateRange[0]?.format('YYYY-MM-DD'),
          end_date: dateRange[1]?.format('YYYY-MM-DD'),
          night_allowance_rate: nightAllowanceRate,
        },
      }).then((r) => r.data),
  });

  const { data: departments = [] } = useQuery({
    queryKey: ['departments'],
    queryFn: () => api.get('/employees/departments').then((r) => r.data),
    enabled: !isWorker,
  });

  const s = att || { rows: [], days_in_month: 30 };

  // ─── Danh sách OT cần thêm (kèm department để lọc bộ phận) ──────────────────
  const eligibleList = useMemo(() => {
    const result = [];
    for (const row of att?.rows || []) {
      for (const cell of row.days || []) {
        if (cell.ot_eligible || cell.night_eligible || cell.xnu_double_eligible) {
          result.push({
            key: `${row.employee_id}_${cell.work_date}`,
            employee_id: row.employee_id,
            employee_code: row.employee_code,
            full_name: row.full_name,
            department: row.department || '',
            row,
            cell,
            is_night: !!cell.night_eligible,
            is_xnu_double: !!cell.xnu_double_eligible,
          });
        }
      }
    }
    return result.sort((a, b) => a.cell.work_date.localeCompare(b.cell.work_date));
  }, [att]);

  // ─── Danh sách OT đã thêm (manual XOT) ─────────────────────────────────────
  const addedOtList = useMemo(() => {
    const result = [];
    for (const row of att?.rows || []) {
      for (const cell of row.days || []) {
        if (cell.has_manual_xot) {
          result.push({
            key: `${row.employee_id}_${cell.work_date}`,
            employee_id: row.employee_id,
            employee_code: row.employee_code,
            full_name: row.full_name,
            department: row.department || '',
            row,
            cell,
            has_night: Boolean(cell.night_allowance > 0 && cell.manual_ot_end_time >= '23:00'),
          });
        }
      }
    }
    return result.sort((a, b) => a.cell.work_date.localeCompare(b.cell.work_date));
  }, [att]);

  // Thống kê số ngày theo từng nhân viên (giúp phát hiện nhanh ai xuất hiện nhiều để tạm ẩn)
  const employeeMetaMap = useMemo(() => {
    const map = new Map();
    const list = quickTab === 'eligible' ? eligibleList : addedOtList;
    list.forEach((item) => {
      const prev = map.get(item.employee_id);
      if (prev) {
        prev.count += 1;
      } else {
        map.set(item.employee_id, {
          employee_id: item.employee_id,
          employee_code: item.employee_code,
          full_name: item.full_name,
          department: item.department,
          count: 1,
        });
      }
    });
    return map;
  }, [quickTab, eligibleList, addedOtList]);

  const frequentEmployees = useMemo(() => {
    return Array.from(employeeMetaMap.values())
      .filter((e) => !excludedEmpIds.includes(e.employee_id))
      .sort((a, b) => b.count - a.count)
      .slice(0, 6);
  }, [employeeMetaMap, excludedEmpIds]);

  const uniqueShiftCodes = useMemo(() => {
    const codes = new Set();
    eligibleList.forEach((r) => r.cell.shift_code && codes.add(r.cell.shift_code));
    addedOtList.forEach((r) => r.cell.shift_code && codes.add(r.cell.shift_code));
    return Array.from(codes).sort();
  }, [eligibleList, addedOtList]);

  const modalDepartments = useMemo(() => {
    const set = new Set();
    eligibleList.forEach((r) => r.department && set.add(r.department));
    addedOtList.forEach((r) => r.department && set.add(r.department));
    return Array.from(set).sort();
  }, [eligibleList, addedOtList]);

  const toggleExcludeEmployee = (empId) => {
    setExcludedEmpIds((prev) => {
      if (prev.includes(empId)) {
        return prev.filter((id) => id !== empId);
      }
      // Tự bỏ chọn các dòng của nhân viên vừa bị tạm ẩn để không áp dụng nhầm
      const keysToDrop = new Set(
        [...eligibleList, ...addedOtList]
          .filter((item) => item.employee_id === empId)
          .map((item) => item.key)
      );
      setSelectedRowKeys((curr) => curr.filter((k) => !keysToDrop.has(k)));
      setSelectedDeleteKeys((curr) => curr.filter((k) => !keysToDrop.has(k)));
      return [...prev, empId];
    });
  };

  const filterOtRows = (list, tab) => {
    const q = normalizeSearchText(otSearch);
    return list.filter((r) => {
      if (excludedEmpIds.includes(r.employee_id)) return false;
      if (otDeptFilter && r.department !== otDeptFilter) return false;
      if (otShiftFilter && r.cell.shift_code !== otShiftFilter) return false;
      if (tab === 'eligible') {
        if (otTypeFilter === 'day18' && (r.is_night || r.is_xnu_double)) return false;
        if (otTypeFilter === 'night23' && !r.is_night) return false;
        if (otTypeFilter === 'xnu_double' && !r.is_xnu_double) return false;
      } else {
        if (otTypeFilter === 'has_night' && !r.has_night) return false;
        if (otTypeFilter === 'no_night' && r.has_night) return false;
      }
      if (q) {
        const hay = normalizeSearchText(
          `${r.employee_code} ${r.full_name} ${r.department} ${r.cell.shift_code || ''} ${dayjs(r.cell.work_date).format('DD/MM/YYYY')}`
        );
        if (!hay.includes(q)) return false;
      }
      return true;
    });
  };

  const filteredEligibleList = useMemo(
    () => filterOtRows(eligibleList, 'eligible'),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [eligibleList, otSearch, otDeptFilter, otShiftFilter, otTypeFilter, excludedEmpIds]
  );

  const filteredAddedOtList = useMemo(
    () => filterOtRows(addedOtList, 'added'),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [addedOtList, otSearch, otDeptFilter, otShiftFilter, otTypeFilter, excludedEmpIds]
  );

  const handleQuickOtSave = async () => {
    if (selectedRowKeys.length === 0) return;
    setQuickSaving(true);
    try {
      const selected = eligibleList.filter(
        (r) => selectedRowKeys.includes(r.key) && !excludedEmpIds.includes(r.employee_id)
      );
      if (selected.length === 0) return;
      await Promise.all(
        selected.map((r) =>
          api.put('/schedules/x-overtime', {
            employee_id: r.employee_id,
            work_date: r.cell.work_date,
            meal_count: 1,
            ...(r.is_night ? { ot_end_time: '23:30' } : {}),
          })
        )
      );
      message.success(`Đã áp dụng tăng ca cho ${selected.length} ngày`);
      setSelectedRowKeys([]);
      queryClient.invalidateQueries({ queryKey: ['attendance'] });
    } catch (e) {
      message.error(e.response?.data?.detail || 'Lỗi khi lưu hàng loạt');
    } finally {
      setQuickSaving(false);
    }
  };

  const handleBulkDeleteOt = async () => {
    if (selectedDeleteKeys.length === 0) return;
    setQuickDeleting(true);
    try {
      const selected = addedOtList.filter((r) => selectedDeleteKeys.includes(r.key));
      await Promise.all(
        selected.map((r) =>
          api.delete('/schedules/x-overtime', {
            params: { employee_id: r.employee_id, work_date: r.cell.work_date },
          })
        )
      );
      message.success(`Đã xóa ${selected.length} ngày tăng ca`);
      setSelectedDeleteKeys([]);
      queryClient.invalidateQueries({ queryKey: ['attendance'] });
    } catch (e) {
      message.error(e.response?.data?.detail || 'Lỗi khi xóa tăng ca');
    } finally {
      setQuickDeleting(false);
    }
  };

  // ─── DANH SÁCH GIỜ LÀM BẤT THƯỜNG ────────────────────────────
  const irregularList = useMemo(() => {
    const result = [];
    for (const row of att?.rows || []) {
      for (const cell of row.days || []) {
        if (cell.is_irregular) {
          result.push({
            key: `${row.employee_id}_${cell.work_date}`,
            employee_id: row.employee_id,
            employee_code: row.employee_code,
            full_name: row.full_name,
            department: row.department || '',
            cell,
            approval_id: cell.meal_approval_id,
            approval_status: cell.meal_approval_status || 'pending',
          });
        }
      }
    }
    return result.sort((a, b) => a.cell.work_date.localeCompare(b.cell.work_date));
  }, [att]);

  const pendingIrregulars = useMemo(() => irregularList.filter((r) => r.approval_status === 'pending'), [irregularList]);
  const approvedIrregulars = useMemo(() => irregularList.filter((r) => r.approval_status === 'approved'), [irregularList]);

  const filteredPendingIrregulars = useMemo(() => {
    const q = normalizeSearchText(approvalSearch);
    if (!q) return pendingIrregulars;
    return pendingIrregulars.filter((r) =>
      normalizeSearchText(`${r.employee_code} ${r.full_name} ${r.department}`).includes(q)
    );
  }, [pendingIrregulars, approvalSearch]);

  const filteredApprovedIrregulars = useMemo(() => {
    const q = normalizeSearchText(approvalSearch);
    if (!q) return approvedIrregulars;
    return approvedIrregulars.filter((r) =>
      normalizeSearchText(`${r.employee_code} ${r.full_name} ${r.department}`).includes(q)
    );
  }, [approvedIrregulars, approvalSearch]);

  const handleApproveIrregular = async () => {
    if (selectedApprovalKeys.length === 0) return;
    setApprovalSaving(true);
    try {
      const selected = irregularList.filter((r) => selectedApprovalKeys.includes(r.key));
      const ids = selected.map((r) => r.approval_id).filter(Boolean);
      if (ids.length === 0) {
        message.warning('Không có bản ghi để duyệt');
        return;
      }
      await api.put('/meal-approvals/approve', {
        ids,
        meal_count: 1,
        reason: approvalReason || 'Sếp duyệt',
      });
      message.success(`Đã duyệt ${ids.length} ngày`);
      setSelectedApprovalKeys([]);
      setApprovalReason('');
      queryClient.invalidateQueries({ queryKey: ['attendance'] });
    } catch (e) {
      message.error(e.response?.data?.detail || 'Lỗi khi duyệt');
    } finally {
      setApprovalSaving(false);
    }
  };

  const handleRejectIrregular = async () => {
    if (selectedApprovalKeys.length === 0) return;
    setApprovalSaving(true);
    try {
      const selected = irregularList.filter((r) => selectedApprovalKeys.includes(r.key));
      const ids = selected.map((r) => r.approval_id).filter(Boolean);
      if (ids.length === 0) return;
      await api.put('/meal-approvals/reject', {
        ids,
        reason: approvalReason || 'Từ chối',
      });
      message.success(`Đã từ chối ${ids.length} ngày`);
      setSelectedApprovalKeys([]);
      setApprovalReason('');
      queryClient.invalidateQueries({ queryKey: ['attendance'] });
    } catch (e) {
      message.error(e.response?.data?.detail || 'Lỗi khi từ chối');
    } finally {
      setApprovalSaving(false);
    }
  };

  const handleDeleteApproval = async (approvalId) => {
    if (!approvalId) return;
    setApprovalSaving(true);
    try {
      await api.delete(`/meal-approvals/${approvalId}`);
      message.success('Đã xóa lượt duyệt');
      queryClient.invalidateQueries({ queryKey: ['attendance'] });
    } catch (e) {
      message.error(e.response?.data?.detail || 'Lỗi khi xóa lượt duyệt');
    } finally {
      setApprovalSaving(false);
    }
  };

  // ─── Cột cho Modal Quản lý tăng ca ─────────────────────────────────────────
  const quickOtColumns = [
    {
      title: 'Nhân viên',
      dataIndex: 'full_name',
      width: 220,
      render: (v, r) => {
        const empCount = employeeMetaMap.get(r.employee_id)?.count || 1;
        return (
          <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 6 }}>
            <div style={{ minWidth: 0 }}>
              <div style={{ fontWeight: 700, fontSize: 12.5, color: 'var(--text-main)' }}>{v}</div>
              <div style={{ fontSize: 11, color: 'var(--text-muted)' }}>
                #{r.employee_code} {r.department ? `· ${r.department}` : ''}
                {empCount > 1 && (
                  <span style={{ marginLeft: 5, color: 'var(--brand-primary)', fontWeight: 600 }}>
                    ({empCount} ngày)
                  </span>
                )}
              </div>
            </div>
            <Tooltip title={`Ẩn tạm tất cả ${empCount} dòng của ${v}`}>
              <Button
                type="text"
                size="small"
                icon={<EyeInvisibleOutlined />}
                onClick={(e) => {
                  e.stopPropagation();
                  toggleExcludeEmployee(r.employee_id);
                }}
                style={{ color: 'var(--text-muted)', flexShrink: 0 }}
              />
            </Tooltip>
          </div>
        );
      },
    },
    {
      title: 'Ca',
      key: 'shift',
      width: 68,
      align: 'center',
      render: (_, r) => <Tag style={{ fontSize: 11, margin: 0 }}>{r.cell.shift_code || '–'}</Tag>,
    },
    {
      title: 'Ngày',
      key: 'date',
      width: 90,
      sorter: (a, b) => a.cell.work_date.localeCompare(b.cell.work_date),
      render: (_, r) => (
        <span style={{ fontWeight: 600 }}>
          {dayjs(r.cell.work_date).format('DD/MM')} <span style={{ color: 'var(--text-muted)', fontWeight: 400 }}>({r.cell.dow})</span>
        </span>
      ),
    },
    {
      title: 'Giờ ra',
      key: 'checkout',
      width: 72,
      align: 'center',
      render: (_, r) =>
        r.cell.check_out ? (
          <b style={{ color: r.is_night ? 'var(--brand-primary)' : 'var(--hl-orange)' }}>
            {dayjs(r.cell.check_out).format('HH:mm')}
          </b>
        ) : '–',
    },
    {
      title: 'Loại OT',
      key: 'type',
      width: 148,
      render: (_, r) => {
        if (r.is_xnu_double) return <Tag color="volcano">2 ca liên tục (XNU)</Tag>;
        return r.is_night
          ? <Tag color="blue">OT sau 23h</Tag>
          : <Tag color="orange">OT từ 18h (≥17h46)</Tag>;
      },
    },
    {
      title: 'Sẽ cộng thêm',
      key: 'action_preview',
      render: (_, r) => {
        if (r.is_xnu_double) return <span style={{ fontSize: 12, color: 'var(--hl-orange)', fontWeight: 600 }}>+1 phần cơm tăng ca</span>;
        return r.is_night
          ? <span style={{ fontSize: 12, color: 'var(--brand-primary)', fontWeight: 600 }}>+1 bữa &amp; PC đêm</span>
          : <span style={{ fontSize: 12, color: 'var(--hl-orange)', fontWeight: 600 }}>+1 bữa ăn tăng ca</span>;
      },
    },
  ];

  const addedOtColumns = [
    {
      title: 'Nhân viên',
      dataIndex: 'full_name',
      width: 220,
      render: (v, r) => (
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 6 }}>
          <div style={{ minWidth: 0 }}>
            <div style={{ fontWeight: 700, fontSize: 12.5, color: 'var(--text-main)' }}>{v}</div>
            <div style={{ fontSize: 11, color: 'var(--text-muted)' }}>
              #{r.employee_code} {r.department ? `· ${r.department}` : ''}
            </div>
          </div>
          <Tooltip title={`Ẩn tạm ${v} khỏi bảng lọc`}>
            <Button
              type="text"
              size="small"
              icon={<EyeInvisibleOutlined />}
              onClick={(e) => {
                e.stopPropagation();
                toggleExcludeEmployee(r.employee_id);
              }}
              style={{ color: 'var(--text-muted)', flexShrink: 0 }}
            />
          </Tooltip>
        </div>
      ),
    },
    {
      title: 'Ca',
      key: 'shift',
      width: 68,
      align: 'center',
      render: (_, r) => <Tag style={{ fontSize: 11, margin: 0 }}>{r.cell.shift_code || '–'}</Tag>,
    },
    {
      title: 'Ngày',
      key: 'date',
      width: 90,
      sorter: (a, b) => a.cell.work_date.localeCompare(b.cell.work_date),
      render: (_, r) => (
        <span style={{ fontWeight: 600 }}>
          {dayjs(r.cell.work_date).format('DD/MM')} <span style={{ color: 'var(--text-muted)', fontWeight: 400 }}>({r.cell.dow})</span>
        </span>
      ),
    },
    {
      title: 'Bữa OT',
      key: 'meals',
      width: 72,
      align: 'center',
      render: (_, r) => <Tag color="orange">{r.cell.manual_meal_count ?? 0} bữa</Tag>,
    },
    {
      title: 'PC Đêm',
      key: 'night',
      width: 90,
      align: 'center',
      render: (_, r) =>
        r.has_night
          ? <Tag color="blue">Có PC đêm</Tag>
          : <span style={{ color: 'var(--text-muted)', fontSize: 12 }}>Không</span>,
    },
    {
      title: 'Giờ ra OT',
      key: 'ot_end',
      width: 82,
      align: 'center',
      render: (_, r) =>
        r.cell.manual_ot_end_time
          ? <b style={{ color: r.has_night ? 'var(--brand-primary)' : 'var(--hl-orange)' }}>{r.cell.manual_ot_end_time}</b>
          : <span style={{ color: 'var(--text-muted)' }}>–</span>,
    },
    {
      title: 'Thao tác',
      key: 'row_actions',
      width: 112,
      align: 'center',
      render: (_, r) => (
        <Space size={4}>
          <Tooltip title="Chỉnh sửa số bữa & PC ca đêm">
            <Button
              size="small"
              icon={<EditOutlined />}
              onClick={() => openManualEdit(r.cell, r.row)}
            >
              Sửa
            </Button>
          </Tooltip>
          <Popconfirm
            title={`Xóa tăng ca ngày ${dayjs(r.cell.work_date).format('DD/MM')}?`}
            description="Khôi phục tính toán tự động cho ngày này."
            onConfirm={() => handleDeleteSingleAddedOt(r)}
            okText="Xóa"
            cancelText="Hủy"
            okButtonProps={{ danger: true }}
          >
            <Tooltip title="Xóa dòng tăng ca này">
              <Button
                size="small"
                danger
                type="text"
                loading={deletingSingleKey === r.key}
                icon={<DeleteOutlined />}
              />
            </Tooltip>
          </Popconfirm>
        </Space>
      ),
    },
  ];

  // ─── Days & Cell Render (giữ nguyên 100% logic hiển thị nghiệp vụ) ─────────
  let days = [];
  if (dateRange[0] && dateRange[1]) {
    const totalDays = dateRange[1].diff(dateRange[0], 'day') + 1;
    days = Array.from({ length: totalDays }, (_, i) => {
      const d = dateRange[0].add(i, 'day');
      return { day: d.date(), dateStr: d.format('YYYY-MM-DD'), month: d.month() };
    });
  } else {
    days = Array.from({ length: s.days_in_month }, (_, i) => ({
      day: i + 1,
      dateStr: dayjs(monthKey).date(i + 1).format('YYYY-MM-DD'),
      month: dayjs(monthKey).month(),
    }));
  }

  const renderMealCell = (cell, employeeId, employeeName) => {
    if (cell.status === 'no_data') return <span className="ma-cell-dot">·</span>;

    if (cell.is_irregular) {
      const approvalStatus = cell.meal_approval_status || 'pending';
      const isApproved = approvalStatus === 'approved';
      const isRejected = approvalStatus === 'rejected';
      const amount = cell.meal_allowance || 0;
      const shortAmount = amount >= 1000 ? `${amount / 1000}k` : (amount ? String(amount) : '0');

      let bgColor, textColor, borderColor, statusLabel;
      if (isApproved) {
        bgColor = isDark ? 'rgba(45,212,191,0.16)' : '#dcfce7';
        textColor = isDark ? '#5eead4' : '#15803d';
        borderColor = isDark ? 'rgba(45,212,191,0.35)' : '#86efac';
        statusLabel = '✓ Đã duyệt';
      } else if (isRejected) {
        bgColor = isDark ? 'rgba(251,113,133,0.16)' : '#fef2f2';
        textColor = isDark ? '#fda4af' : '#991b1b';
        borderColor = isDark ? 'rgba(251,113,133,0.34)' : '#fca5a5';
        statusLabel = '✗ Đã từ chối';
      } else {
        bgColor = isDark ? 'rgba(245,158,11,0.16)' : '#fef3c7';
        textColor = isDark ? '#fcd34d' : '#92400e';
        borderColor = isDark ? 'rgba(251,191,36,0.36)' : '#fcd34d';
        statusLabel = '⏳ Chờ duyệt';
      }

      return (
        <Tooltip title={
          <div className="ma-tooltip">
            <div style={{ color: isApproved ? '#22c55e' : (isRejected ? '#ef4444' : '#f59e0b'), fontWeight: 700, marginBottom: 4 }}>
              {statusLabel}
            </div>
            <div style={{ fontSize: 12, color: '#d1d5db', marginBottom: 4 }}>Giờ làm không đủ ca</div>
            {cell.check_in && <div className="ma-tooltip-row">Vào: <b>{dayjs(cell.check_in).format('HH:mm')}</b></div>}
            {cell.check_out && <div className="ma-tooltip-row">Ra: <b>{dayjs(cell.check_out).format('HH:mm')}</b></div>}
            {cell.shift_code && <div className="ma-tooltip-row">Ca: <b>{cell.shift_code}</b> {cell.shift_name}</div>}
            {isApproved && amount > 0 && <div className="ma-tooltip-amount meal">Tiền ăn: <b>{amount.toLocaleString()} đ</b></div>}
            {!isWorker && !isApproved && (
              <div style={{ color: '#fbbf24', fontSize: 11, marginTop: 4, borderTop: '1px dashed #374151', paddingTop: 4 }}>
                Mở "Duyệt giờ bất thường" để xử lý
              </div>
            )}
          </div>
        }>
          <div style={{
            display: 'inline-flex', alignItems: 'center', justifyContent: 'center',
            minWidth: 32, padding: '1px 5px', borderRadius: 5,
            fontSize: 11, fontWeight: 700,
            background: bgColor, color: textColor, border: `1px solid ${borderColor}`,
            animation: (!isApproved && !isRejected) ? 'ma-irregular-pulse 2s ease-in-out infinite' : 'none',
          }}>
            {isApproved ? shortAmount : '⚠'}
          </div>
        </Tooltip>
      );
    }

    if (cell.status === 'forgot_scan') {
      const amount = cell.meal_allowance || 0;
      const shortAmount = amount >= 1000 ? `${amount / 1000}k` : (amount ? String(amount) : '?');
      return (
        <Tooltip title={
          <div className="ma-tooltip">
            <div style={{ color: '#f87171', fontWeight: 700, marginBottom: 4 }}>⚠ Quên chấm công</div>
            {!cell.check_in && <div style={{ color: '#fca5a5' }}>Thiếu giờ vào</div>}
            {!cell.check_out && <div style={{ color: '#fca5a5' }}>Thiếu giờ ra</div>}
            {cell.check_in && <div className="ma-tooltip-row">Vào: <b>{dayjs(cell.check_in).format('HH:mm')}</b></div>}
            {cell.check_out && <div className="ma-tooltip-row">Ra: <b>{dayjs(cell.check_out).format('HH:mm')}</b></div>}
            {amount > 0 && <div className="ma-tooltip-amount meal">Tiền ăn tạm tính: <b>{amount.toLocaleString()} đ</b></div>}
          </div>
        }>
          <div style={{
            display: 'inline-flex', alignItems: 'center', justifyContent: 'center',
            minWidth: 32, padding: '1px 5px', borderRadius: 5,
            fontSize: 11, fontWeight: 700,
            background: isDark ? 'rgba(251,113,133,0.16)' : '#fee2e2',
            color: isDark ? '#fda4af' : '#b91c1c',
            border: `1px solid ${isDark ? 'rgba(251,113,133,0.34)' : '#fca5a5'}`,
          }}>
            {shortAmount || '!'}
          </div>
        </Tooltip>
      );
    }

    if (cell.night_eligible) {
      const amount = cell.meal_allowance || 0;
      const shortAmount = amount >= 1000 ? `${amount / 1000}k` : String(amount || '0');
      return (
        <Tooltip title={isWorker ? `Ra ${cell.check_out ? dayjs(cell.check_out).format('HH:mm') : ''} — quá 23h` : `Ra ${cell.check_out ? dayjs(cell.check_out).format('HH:mm') : ''} — quá 23h, click để xử lý`}>
          <div
            className="ma-cell-val ma-cell-val--night-eligible"
            onClick={() => !isWorker && setNightOtTarget({ cell, employeeId, employeeName })}
            style={{ cursor: isWorker ? 'default' : 'pointer' }}
          >
            {shortAmount}
          </div>
        </Tooltip>
      );
    }

    if (cell.xnu_double_eligible) {
      const amount = cell.meal_allowance || 0;
      const shortAmount = amount >= 1000 ? `${amount / 1000}k` : String(amount || '0');
      const doubleTooltipContent = (
        <div className="ma-tooltip">
          <div className="ma-tooltip-hd">
            <span className="ma-tooltip-code" style={{ color: '#fb923c' }}>XNU</span>
            <span className="ma-tooltip-name">2 ca liên tục (Tăng ca)</span>
          </div>
          {cell.xnu_double_desc && (
            <div className="ma-tooltip-row" style={{ color: '#fdba74', fontWeight: 600 }}>
              {cell.xnu_double_desc}
            </div>
          )}
          {cell.check_in && <div className="ma-tooltip-row">Vào: <b>{dayjs(cell.check_in).format('HH:mm')}</b></div>}
          {cell.check_out && <div className="ma-tooltip-row">Ra: <b>{dayjs(cell.check_out).format('HH:mm')}</b></div>}
          <div className="ma-tooltip-row">Thời gian làm: <b>{cell.actual_hours || 16} tiếng (2 ca)</b></div>
          <div className="ma-tooltip-amount meal">Tiền ăn hiện tại: <b>{amount.toLocaleString()} đ (1 bữa)</b></div>
          {!isWorker && (
            <div style={{ color: '#fb923c', fontSize: 11, marginTop: 4, borderTop: '1px dashed rgba(255,255,255,0.2)', paddingTop: 4 }}>
              Làm 2 ca liên tục (Click để thêm phần cơm)
            </div>
          )}
        </div>
      );

      if (isWorker) {
        return (
          <Tooltip title={doubleTooltipContent}>
            <div className="ma-cell-val ma-cell-val--xnu-double-eligible" style={{ cursor: 'default' }}>
              {shortAmount}
            </div>
          </Tooltip>
        );
      }

      return (
        <Popconfirm
          title="Thêm phần cơm tăng ca (2 ca liên tục)?"
          description={`Ngày ${dayjs(cell.work_date).format('DD/MM')} — Làm 2 ca liên tục (${cell.xnu_double_desc || '16 tiếng'}). Thêm 1 suất ăn tăng ca (35k)?`}
          onConfirm={async () => {
            try {
              await api.put('/schedules/x-overtime', {
                employee_id: employeeId,
                work_date: cell.work_date,
                meal_count: 1,
              });
              message.success('Đã thêm phần cơm cho 2 ca liên tục');
              queryClient.invalidateQueries({ queryKey: ['attendance'] });
            } catch {
              message.error('Lỗi khi thêm phần cơm tăng ca');
            }
          }}
          okText="Thêm cơm"
          cancelText="Bỏ qua"
        >
          <Tooltip title={doubleTooltipContent}>
            <div className="ma-cell-val ma-cell-val--xnu-double-eligible">
              {shortAmount}
            </div>
          </Tooltip>
        </Popconfirm>
      );
    }

    if (cell.ot_eligible) {
      const amount = cell.meal_allowance || 0;
      const shortAmount = amount >= 1000 ? `${amount / 1000}k` : String(amount || '0');
      const otTooltipContent = (
        <div className="ma-tooltip">
          <div className="ma-tooltip-hd">
            <span className="ma-tooltip-code">{cell.shift_code}</span>
            <span className="ma-tooltip-name">{cell.shift_name}</span>
          </div>
          {cell.check_in && <div className="ma-tooltip-row">Vào: <b>{dayjs(cell.check_in).format('HH:mm')}</b></div>}
          {cell.check_out && <div className="ma-tooltip-row">Ra: <b>{dayjs(cell.check_out).format('HH:mm')}</b></div>}
          <div className="ma-tooltip-amount meal">Tiền ăn: <b>{amount.toLocaleString()} đ</b></div>
          {!isWorker && (
            <div style={{ color: '#fbbf24', fontSize: 11, marginTop: 4, borderTop: '1px dashed rgba(255,255,255,0.2)', paddingTop: 4 }}>
              Có dấu hiệu tăng ca (Click để thêm bữa)
            </div>
          )}
        </div>
      );

      if (isWorker) {
        return (
          <Tooltip title={otTooltipContent}>
            <div className="ma-cell-val ma-cell-val--ot-eligible" style={{ cursor: 'default' }}>
              {shortAmount}
            </div>
          </Tooltip>
        );
      }

      return (
        <Popconfirm
          title="Thêm bữa tăng ca?"
          description={`Ngày ${dayjs(cell.work_date).format('DD/MM')} — OT từ 18h (≥ 17h46 làm tròn) hoặc ≥ 3h`}
          onConfirm={async () => {
            try {
              await api.put('/schedules/x-overtime', {
                employee_id: employeeId,
                work_date: cell.work_date,
                meal_count: 1,
              });
              message.success('Đã thêm bữa tăng ca');
              queryClient.invalidateQueries({ queryKey: ['attendance'] });
            } catch {
              message.error('Lỗi khi thêm bữa tăng ca');
            }
          }}
          okText="Thêm bữa"
          cancelText="Bỏ qua"
        >
          <Tooltip title={otTooltipContent}>
            <div className="ma-cell-val ma-cell-val--ot-eligible">
              {shortAmount}
            </div>
          </Tooltip>
        </Popconfirm>
      );
    }

    if (!cell.meal_allowance) return <span className="ma-cell-zero">0</span>;

    const amount = cell.meal_allowance;
    const shortAmount = amount >= 1000 ? `${amount / 1000}k` : amount;

    const isXnuDoubleConfirmed = cell.xnu_double_confirmed;
    const isManualNight = cell.has_manual_xot && cell.night_allowance > 0;
    const isManualMeal = cell.has_manual_xot && (cell.manual_meal_count || 0) > 0;
    const hasActiveManual = isManualNight || isManualMeal;

    const extraClass = isXnuDoubleConfirmed
      ? 'ma-cell-val--xnu-double-confirmed'
      : hasActiveManual
        ? (isManualNight ? 'ma-cell-val--manual-night' : 'ma-cell-val--manual-meal')
        : cell.night_allowance > 0
          ? 'ma-cell-val--night'
          : (cell.meal_count >= 2 ? 'ma-cell-val--double' : '');

    return (
      <Tooltip title={
        <div className="ma-tooltip">
          <div className="ma-tooltip-hd">
            <span className="ma-tooltip-code">{cell.shift_code}</span>
            <span className="ma-tooltip-name">{cell.shift_name}</span>
          </div>
          {cell.check_in && <div className="ma-tooltip-row">Vào: <b>{dayjs(cell.check_in).format('HH:mm')}</b></div>}
          {cell.check_out && <div className="ma-tooltip-row">Ra: <b>{dayjs(cell.check_out).format('HH:mm')}</b></div>}
          <div className="ma-tooltip-amount meal">Tiền ăn: <b>{amount.toLocaleString()} đ</b></div>
          {cell.meal_count >= 2 && <div className="ma-tooltip-row" style={{ color: '#60a5fa' }}>Bữa ăn: <b>{cell.meal_count} bữa</b></div>}
          {cell.night_allowance > 0 && <div className="ma-tooltip-amount night">PC Đêm: <b>{cell.night_allowance.toLocaleString()} đ</b></div>}
          {isXnuDoubleConfirmed && (
            <div className="ma-tooltip-row" style={{ color: '#34d399', fontWeight: 700, marginTop: 2 }}>
              ★ Ca XNU: Làm 2 ca liên tục ({cell.xnu_double_desc || '16h'})
            </div>
          )}
          {hasActiveManual && !isXnuDoubleConfirmed && (
            <div className="ma-tooltip-row" style={{ color: '#a78bfa', fontWeight: 600, marginTop: 2 }}>
              ★ Tăng ca thủ công
            </div>
          )}
          {!isWorker && cell.status !== 'no_data' && (
            <div style={{ color: '#9ca3af', fontSize: 10, marginTop: 4, borderTop: '1px dashed #475569', paddingTop: 4 }}>
              Double-click để chỉnh sửa thủ công
            </div>
          )}
        </div>
      }>
        <div className={`ma-cell-val ${extraClass}`}>
          {shortAmount}
        </div>
      </Tooltip>
    );
  };

  // ─── Filter & Aggregates ───────────────────────────────────────────────────
  const rowStats = useMemo(() => {
    const rows = s.rows || [];
    let withOtEligible = 0;
    let withManual = 0;
    let withIssue = 0;
    rows.forEach((r) => {
      const ds = r.days || [];
      if (ds.some((c) => c.ot_eligible || c.night_eligible || c.xnu_double_eligible)) withOtEligible++;
      if (ds.some((c) => c.has_manual_xot)) withManual++;
      if (ds.some((c) => c.status === 'forgot_scan' || c.is_irregular)) withIssue++;
    });
    return { total: rows.length, withOtEligible, withManual, withIssue };
  }, [s.rows]);

  const filteredRows = useMemo(() => {
    const q = normalizeSearchText(searchTerm);
    const numericNeedle = searchTerm.trim().replace(/[^0-9]/g, '');
    return (s.rows || []).filter((row) => {
      if (quickFilter === 'has_ot_eligible' && !(row.days || []).some((c) => c.ot_eligible || c.night_eligible || c.xnu_double_eligible)) {
        return false;
      }
      if (quickFilter === 'has_manual' && !(row.days || []).some((c) => c.has_manual_xot)) {
        return false;
      }
      if (quickFilter === 'has_issue' && !(row.days || []).some((c) => c.status === 'forgot_scan' || c.is_irregular)) {
        return false;
      }
      if (!q) return true;
      const hay = normalizeSearchText(`${row.employee_code} ${row.full_name} ${row.department || ''}`);
      if (hay.includes(q)) return true;
      if (numericNeedle) {
        const mealStr = String(Math.round(row.summary?.total_meal_allowance || 0));
        const totalStr = String(Math.round((row.summary?.total_meal_allowance || 0) + (row.summary?.total_night_allowance || 0)));
        return mealStr.includes(numericNeedle) || totalStr.includes(numericNeedle);
      }
      return false;
    });
  }, [s.rows, searchTerm, quickFilter]);

  const totalMeal = filteredRows.reduce((sum, r) => sum + (r.summary?.total_meal_allowance || 0), 0);
  const totalNight = filteredRows.reduce((sum, r) => sum + (r.summary?.total_night_allowance || 0), 0);
  const totalMealsCount = filteredRows.reduce((sum, r) => sum + (r.summary?.total_meal_count || 0), 0);

  const handleExport = async () => {
    const hide = message.loading('Đang xuất file Excel...', 0);
    try {
      const res = await api.get('/import-export/export-meal-allowance', {
        params: {
          start_date: dateRange[0]?.format('YYYY-MM-DD'),
          end_date: dateRange[1]?.format('YYYY-MM-DD'),
          night_allowance: nightAllowanceRate,
          department: dept || undefined,
        },
        responseType: 'blob',
      });
      const url = window.URL.createObjectURL(new Blob([res.data]));
      const a = document.createElement('a');
      a.href = url;
      a.setAttribute('download', `TienAn_${dateRange[0]?.format('YYYY-MM-DD')}_${dateRange[1]?.format('YYYY-MM-DD')}.xlsx`);
      document.body.appendChild(a);
      a.click();
      a.remove();
      window.URL.revokeObjectURL(url);
      message.success('Xuất file Excel thành công');
    } catch {
      message.error('Lỗi khi xuất file Excel');
    } finally {
      hide();
    }
  };

  const openOtManagerModal = (tab) => {
    setQuickTab(tab);
    setOtTypeFilter('all');
    if (tab === 'eligible') {
      setSelectedRowKeys(
        eligibleList.filter((r) => !excludedEmpIds.includes(r.employee_id)).map((r) => r.key)
      );
    } else {
      setSelectedDeleteKeys([]);
    }
    setQuickModal(true);
  };

  const isPeriod1 =
    dateRange[0]?.date() === 1 && dateRange[1]?.date() === 15 && dateRange[0]?.isSame(dateRange[1], 'month');
  const isPeriod2 =
    dateRange[0]?.date() === 16 && dateRange[1]?.isSame(dateRange[0]?.endOf('month'), 'day');
  const isFullMonth =
    dateRange[0]?.date() === 1 && dateRange[1]?.isSame(dateRange[0]?.endOf('month'), 'day');

  return (
    <div className="hl-page">
      <PageHeader
        title="Tiền ăn & Phụ cấp ca đêm"
        chips={
          <>
            <span className="emp-stat-chip">
              <CalendarOutlined style={{ fontSize: 10 }} />
              {dateRange[0]?.format('DD/MM')} – {dateRange[1]?.format('DD/MM/YYYY')}
            </span>
            <span className="emp-stat-chip">
              Mức PC đêm: <strong>{nightAllowanceRate.toLocaleString('vi-VN')} đ</strong>
            </span>
          </>
        }
        extra={
          !isWorker && (
            <>
              <Button
                icon={<ThunderboltOutlined />}
                onClick={() => openOtManagerModal('eligible')}
                type={eligibleList.length > 0 ? 'default' : 'default'}
                style={
                  eligibleList.length > 0
                    ? { borderColor: 'var(--hl-orange)', color: 'var(--hl-orange)', background: 'var(--hl-orange-light)' }
                    : undefined
                }
              >
                Quản lý OT{eligibleList.length > 0 ? ` (${eligibleList.length})` : ''}
              </Button>
              {addedOtList.length > 0 && (
                <Button
                  icon={<CheckCircleOutlined />}
                  onClick={() => openOtManagerModal('added')}
                  style={{ borderColor: 'var(--hl-green)', color: 'var(--hl-green)', background: 'var(--hl-green-light)' }}
                >
                  Đã thêm ({addedOtList.length})
                </Button>
              )}
              {irregularList.length > 0 && (
                <Button
                  icon={<ExclamationCircleOutlined />}
                  onClick={() => {
                    setApprovalTab('pending');
                    setApprovalSearch('');
                    setSelectedApprovalKeys(pendingIrregulars.map((r) => r.key));
                    setApprovalModal(true);
                  }}
                  style={
                    pendingIrregulars.length > 0
                      ? { borderColor: 'var(--hl-red)', color: 'var(--hl-red)', background: 'var(--hl-red-light)' }
                      : { borderColor: 'var(--hl-green)', color: 'var(--hl-green)', background: 'var(--hl-green-light)' }
                  }
                >
                  {pendingIrregulars.length > 0
                    ? `Duyệt giờ BT (${pendingIrregulars.length})`
                    : `Giờ BT đã duyệt (${approvedIrregulars.length})`}
                </Button>
              )}
              {user?.role === 'admin' && (
                <Tooltip title="Cấu hình mức phụ cấp ca đêm">
                  <Button icon={<SettingOutlined />} onClick={() => setNightModal(true)} />
                </Tooltip>
              )}
              <Button icon={<DownloadOutlined />} type="primary" onClick={handleExport}>
                Xuất Excel
              </Button>
            </>
          )
        }
      />

      <KpiGrid cols={4}>
        <KpiCard
          label="Tổng tiền ăn"
          value={`${totalMeal.toLocaleString('vi-VN')} đ`}
          sub={`${totalMealsCount.toLocaleString('vi-VN')} suất cơm`}
          icon={<CoffeeOutlined />}
          tone="green"
        />
        <KpiCard
          label="Tổng phụ cấp ca đêm"
          value={`${totalNight.toLocaleString('vi-VN')} đ`}
          sub={`Mức ${nightAllowanceRate.toLocaleString('vi-VN')} đ/ca`}
          icon={<MoonOutlined />}
          tone="purple"
        />
        <KpiCard
          label="Tổng thực chi kỳ này"
          value={`${(totalMeal + totalNight).toLocaleString('vi-VN')} đ`}
          sub={`${filteredRows.length} / ${rowStats.total} nhân sự`}
          icon={<DollarCircleOutlined />}
          tone="blue"
        />
        <KpiCard
          label="Cần rà soát OT / Bất thường"
          value={`${eligibleList.length + pendingIrregulars.length}`}
          sub={`${eligibleList.length} ngày OT · ${pendingIrregulars.length} giờ bất thường`}
          icon={<ThunderboltOutlined />}
          tone={eligibleList.length + pendingIrregulars.length > 0 ? 'orange' : 'green'}
          onClick={!isWorker ? () => openOtManagerModal('eligible') : undefined}
        />
      </KpiGrid>

      <FilterToolbar
        right={
          !isWorker && (
            <QuickFilterPills
              value={quickFilter}
              onChange={setQuickFilter}
              options={[
                { value: 'all', label: 'Tất cả', count: rowStats.total },
                { value: 'has_ot_eligible', label: 'Có OT cần thêm', count: rowStats.withOtEligible },
                { value: 'has_manual', label: 'Đã thêm OT', count: rowStats.withManual },
                { value: 'has_issue', label: 'Bất thường / Quên quẹt', count: rowStats.withIssue },
              ]}
            />
          )
        }
      >
        <Space.Compact>
          <Button
            type={isPeriod1 ? 'primary' : 'default'}
            onClick={() => {
              const start = dayjs(monthKey).startOf('month');
              setDateRange([start, start.add(14, 'day')]);
            }}
          >
            Đợt 1 (1–15)
          </Button>
          <Button
            type={isPeriod2 ? 'primary' : 'default'}
            onClick={() => {
              const start = dayjs(monthKey).startOf('month').add(15, 'day');
              setDateRange([start, dayjs(monthKey).endOf('month')]);
            }}
          >
            Đợt 2 (16–cuối)
          </Button>
          <Button
            type={isFullMonth ? 'primary' : 'default'}
            onClick={() => {
              const start = dayjs(monthKey).startOf('month');
              setDateRange([start, dayjs(monthKey).endOf('month')]);
            }}
          >
            Cả tháng
          </Button>
        </Space.Compact>

        <RangePicker
          value={dateRange}
          onChange={(dates) => {
            if (dates) {
              setDateRange(dates);
              setMonthKey(dates[0].format('YYYY-MM'));
            }
          }}
          format="DD/MM/YYYY"
          style={{ width: 224 }}
          allowClear={false}
        />

        {!isWorker && (
          <Select
            placeholder="Tất cả bộ phận"
            allowClear
            showSearch
            style={{ width: 165 }}
            value={dept}
            onChange={setDept}
            options={departments.map((d) => ({ value: d, label: d }))}
            suffixIcon={<TeamOutlined style={{ color: 'var(--text-muted)' }} />}
          />
        )}

        <Input
          placeholder="Tìm mã NV, họ tên, số tiền..."
          allowClear
          value={searchTerm}
          onChange={(e) => setSearchTerm(e.target.value)}
          prefix={<SearchOutlined style={{ color: 'var(--text-muted)' }} />}
          style={{ width: 220 }}
        />

        {(dept || searchTerm || quickFilter !== 'all') && (
          <Button
            size="small"
            onClick={() => {
              setDept(null);
              setSearchTerm('');
              setQuickFilter('all');
            }}
          >
            Xóa lọc
          </Button>
        )}
      </FilterToolbar>

      {/* Main Meal Matrix Table */}
      <div className="ma-table-card">
        {isLoading ? (
          <div className="ma-loading"><Spin size="large" /></div>
        ) : (
          <div className="ma-scroll">
            <table className="ma-table">
              <thead>
                <tr>
                  <th className="ma-th ma-th--s0">Mã</th>
                  <th className="ma-th ma-th--s1">Họ tên</th>
                  {days.map((d) => {
                    const cell = s.rows?.[0]?.days?.find((c) => c.work_date === d.dateStr);
                    const dow = cell?.dow || '';
                    const isSun = dow === 'CN';
                    const isHol = cell?.is_holiday;
                    return (
                      <th
                        key={d.dateStr}
                        className={`ma-th ma-th--day ${isSun ? 'ma-th--sun' : ''} ${isHol ? 'ma-th--hol' : ''}`}
                      >
                        <div className="ma-th-num">{d.day}</div>
                        <div className="ma-th-dow">{dow}</div>
                      </th>
                    );
                  })}
                  <th className="ma-th ma-th--sum ma-th--blue">Bữa</th>
                  <th className="ma-th ma-th--sum ma-th--purple">PC Đêm</th>
                  <th className="ma-th ma-th--sum ma-th--green">Tổng (đ)</th>
                </tr>
              </thead>
              <tbody>
                {filteredRows.map((row, idx) => (
                  <tr key={row.employee_id} className={idx % 2 === 1 ? 'ma-row--alt' : ''}>
                    <td className="ma-td ma-td--s0 ma-td--code">{row.employee_code}</td>
                    <td className="ma-td ma-td--s1 ma-td--name">
                      <div
                        className="ma-name-cell"
                        onClick={() => {
                          const params = new URLSearchParams({
                            month_key: monthKey,
                            start_date: dateRange[0]?.format('YYYY-MM-DD'),
                            end_date: dateRange[1]?.format('YYYY-MM-DD'),
                            night_rate: nightAllowanceRate,
                          });
                          navigate(`/meal-allowance/${row.employee_id}?${params.toString()}`);
                        }}
                      >
                        <div className="ma-avatar">{(row.full_name || '?')[0].toUpperCase()}</div>
                        <span className="ma-name-text">{row.full_name}</span>
                      </div>
                    </td>
                    {days.map((d) => {
                      const cell = row.days?.find((c) => c.work_date === d.dateStr);
                      const canEditCell =
                        !isWorker &&
                        cell &&
                        cell.has_manual_xot &&
                        (cell.night_allowance > 0 || (cell.manual_meal_count || 0) > 0);
                      return (
                        <td
                          key={d.dateStr}
                          className="ma-td ma-td--cell"
                          onDoubleClick={() => {
                            if (canEditCell) openManualEdit(cell, row);
                          }}
                          style={{
                            cursor: canEditCell ? 'pointer' : 'default',
                            backgroundColor:
                              cell?.status === 'forgot_scan'
                                ? isDark
                                  ? 'rgba(251,113,133,0.10)'
                                  : 'rgba(254,226,226,0.55)'
                                : undefined,
                          }}
                        >
                          {cell ? renderMealCell(cell, row.employee_id, row.full_name) : <span className="ma-cell-dot">·</span>}
                        </td>
                      );
                    })}
                    <td className="ma-td ma-td--sum ma-td--blue">{row.summary?.total_meal_count || 0}</td>
                    <td className="ma-td ma-td--sum ma-td--purple">
                      {row.summary?.total_night_allowance > 0
                        ? row.summary.total_night_allowance.toLocaleString('vi-VN')
                        : <span className="ma-cell-dot">–</span>}
                    </td>
                    <td className="ma-td ma-td--sum ma-td--green ma-td--total">
                      {((row.summary?.total_meal_allowance || 0) + (row.summary?.total_night_allowance || 0)).toLocaleString('vi-VN')}
                    </td>
                  </tr>
                ))}
                {filteredRows.length === 0 && (
                  <tr>
                    <td colSpan={3 + days.length} className="ma-empty">Không có dữ liệu phù hợp bộ lọc hiện tại</td>
                  </tr>
                )}
              </tbody>
            </table>
          </div>
        )}
      </div>

      <div className="ma-footer-hint">
        * Click vào tên nhân viên để xem phiếu chi tiết tiền ăn &amp; chụp ảnh gửi Zalo · Double-click ô đã thêm OT thủ công để chỉnh sửa nhanh.
      </div>

      {/* ═══════════════════════════════════════════════════════════════════════
          MODAL QUẢN LÝ TĂNG CA — TÌM KIẾM, LỌC BỘ PHẬN, ẨN TẠM NV, SỬA/XÓA TRỰC TIẾP
         ═══════════════════════════════════════════════════════════════════════ */}
      <Modal
        title={
          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <ThunderboltOutlined style={{ color: 'var(--hl-orange)' }} />
            <span>Quản lý tăng ca &amp; Phụ cấp đêm</span>
          </div>
        }
        open={quickModal}
        onCancel={() => setQuickModal(false)}
        width={980}
        centered
        footer={
          quickTab === 'eligible'
            ? [
                <Button key="cancel" onClick={() => setQuickModal(false)}>Đóng</Button>,
                <Button
                  key="submit"
                  type="primary"
                  loading={quickSaving}
                  disabled={selectedRowKeys.length === 0}
                  onClick={handleQuickOtSave}
                >
                  Áp dụng cho {selectedRowKeys.length} ngày đã chọn
                </Button>,
              ]
            : [
                <Button key="cancel" onClick={() => setQuickModal(false)}>Đóng</Button>,
                <Popconfirm
                  key="delete-confirm"
                  title={`Xóa ${selectedDeleteKeys.length} ngày tăng ca đã chọn?`}
                  description="Hệ thống sẽ tự động tính toán lại tiền cơm cho các ngày này."
                  onConfirm={handleBulkDeleteOt}
                  okText="Xóa"
                  cancelText="Hủy"
                  okButtonProps={{ danger: true }}
                  disabled={selectedDeleteKeys.length === 0}
                >
                  <Button
                    key="delete"
                    danger
                    loading={quickDeleting}
                    disabled={selectedDeleteKeys.length === 0}
                    icon={<DeleteOutlined />}
                  >
                    Xóa {selectedDeleteKeys.length} ngày đã chọn
                  </Button>
                </Popconfirm>,
              ]
        }
      >
        <Segmented
          value={quickTab}
          onChange={(val) => {
            setQuickTab(val);
            setOtTypeFilter('all');
          }}
          options={[
            { value: 'eligible', label: `Cần thêm (${eligibleList.length})`, icon: <ThunderboltOutlined /> },
            { value: 'added', label: `Đã thêm (${addedOtList.length})`, icon: <CheckCircleOutlined /> },
          ]}
          block
          style={{ marginBottom: 12 }}
        />

        {/* Bộ lọc thông minh cho cả 2 tab */}
        <div
          style={{
            display: 'flex',
            flexWrap: 'wrap',
            gap: 8,
            alignItems: 'center',
            padding: '10px 12px',
            marginBottom: 10,
            borderRadius: 8,
            background: 'var(--bg-subtle)',
            border: '1px solid var(--border-color)',
          }}
        >
          <Input
            placeholder="Tìm mã NV, họ tên, bộ phận, ngày..."
            prefix={<SearchOutlined style={{ color: 'var(--text-muted)' }} />}
            value={otSearch}
            onChange={(e) => setOtSearch(e.target.value)}
            allowClear
            style={{ width: 240 }}
          />
          <Select
            placeholder="Lọc theo bộ phận"
            allowClear
            showSearch
            filterOption={(input, option) =>
              normalizeSearchText(option?.label || '').includes(normalizeSearchText(input))
            }
            value={otDeptFilter}
            onChange={(v) => setOtDeptFilter(v ?? null)}
            style={{ width: 170 }}
            options={modalDepartments.map((d) => ({ value: d, label: d }))}
          />
          <Select
            placeholder="Lọc theo ca"
            allowClear
            value={otShiftFilter}
            onChange={(v) => setOtShiftFilter(v ?? null)}
            style={{ width: 125 }}
            options={uniqueShiftCodes.map((c) => ({ value: c, label: `Ca ${c}` }))}
          />
          <Select
            value={otTypeFilter}
            onChange={setOtTypeFilter}
            style={{ width: 180 }}
            options={
              quickTab === 'eligible'
                ? [
                    { value: 'all', label: 'Tất cả loại OT' },
                    { value: 'day18', label: 'OT từ 18h (≥17h46)' },
                    { value: 'night23', label: 'OT sau 23h (+PC đêm)' },
                    { value: 'xnu_double', label: '2 ca liên tục (XNU)' },
                  ]
                : [
                    { value: 'all', label: 'Tất cả đã thêm' },
                    { value: 'has_night', label: 'Có phụ cấp ca đêm' },
                    { value: 'no_night', label: 'Chỉ có bữa ăn OT' },
                  ]
            }
          />
          {(otSearch || otDeptFilter || otShiftFilter || otTypeFilter !== 'all') && (
            <Button
              size="small"
              onClick={() => {
                setOtSearch('');
                setOtDeptFilter(null);
                setOtShiftFilter(null);
                setOtTypeFilter('all');
              }}
            >
              Xóa bộ lọc
            </Button>
          )}
        </div>

        {/* Thanh hiện nhân viên xuất hiện nhiều nhất → 1 click lọc hoặc ẩn tạm */}
        {frequentEmployees.length > 0 && (
          <div style={{ display: 'flex', flexWrap: 'wrap', alignItems: 'center', gap: 6, marginBottom: 8, fontSize: 12 }}>
            <span style={{ color: 'var(--text-muted)', fontWeight: 600 }}>
              <FilterOutlined style={{ marginRight: 4 }} />
              Xuất hiện nhiều:
            </span>
            {frequentEmployees.map((emp) => (
              <Tag
                key={emp.employee_id}
                style={{
                  margin: 0,
                  display: 'inline-flex',
                  alignItems: 'center',
                  gap: 6,
                  padding: '2px 8px',
                  cursor: 'pointer',
                }}
              >
                <span
                  title="Bấm để lọc chỉ xem nhân viên này"
                  onClick={() => setOtSearch(emp.full_name)}
                >
                  {emp.full_name} <b>({emp.count})</b>
                </span>
                <Tooltip title={`Ẩn tạm tất cả ${emp.count} ngày của ${emp.full_name}`}>
                  <EyeInvisibleOutlined
                    style={{ color: 'var(--hl-orange)', cursor: 'pointer' }}
                    onClick={() => toggleExcludeEmployee(emp.employee_id)}
                  />
                </Tooltip>
              </Tag>
            ))}
          </div>
        )}

        {/* Thanh nhân viên đang bị tạm ẩn (1 click khôi phục) */}
        {excludedEmpIds.length > 0 && (
          <div className="hl-excluded-bar">
            <EyeInvisibleOutlined style={{ color: 'var(--hl-orange)' }} />
            <strong>Đang tạm ẩn {excludedEmpIds.length} NV:</strong>
            {excludedEmpIds.map((empId) => {
              const info =
                eligibleList.find((x) => x.employee_id === empId) ||
                addedOtList.find((x) => x.employee_id === empId);
              return (
                <Tag
                  key={empId}
                  closable
                  onClose={() => toggleExcludeEmployee(empId)}
                  color="warning"
                  style={{ margin: 0 }}
                >
                  {info ? `${info.full_name} (#${info.employee_code})` : `NV #${empId}`}
                </Tag>
              );
            })}
            <Button
              size="small"
              type="link"
              icon={<EyeOutlined />}
              onClick={() => setExcludedEmpIds([])}
              style={{ padding: '0 4px', fontWeight: 600 }}
            >
              Hiện lại tất cả
            </Button>
          </div>
        )}

        {quickTab === 'eligible' ? (
          <>
            <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: 8, flexWrap: 'wrap', gap: 6 }}>
              <span style={{ fontSize: 12, color: 'var(--text-muted)' }}>
                Hiển thị <b>{filteredEligibleList.length}</b> / {eligibleList.length} ngày · Bấm biểu tượng <EyeInvisibleOutlined /> trên dòng để tạm ẩn nhân viên hay lặp.
              </span>
              <Space size={6}>
                <Button
                  size="small"
                  onClick={() => {
                    const visibleKeys = filteredEligibleList.map((r) => r.key);
                    setSelectedRowKeys((prev) => Array.from(new Set([...prev, ...visibleKeys])));
                  }}
                  disabled={filteredEligibleList.length === 0}
                >
                  Chọn hết đang lọc ({filteredEligibleList.length})
                </Button>
                <Button
                  size="small"
                  onClick={() => {
                    const visibleSet = new Set(filteredEligibleList.map((r) => r.key));
                    setSelectedRowKeys((prev) => prev.filter((k) => !visibleSet.has(k)));
                  }}
                  disabled={selectedRowKeys.length === 0}
                >
                  Bỏ chọn đang lọc
                </Button>
              </Space>
            </div>
            {filteredEligibleList.length === 0 ? (
              <div style={{ textAlign: 'center', padding: '36px 0', color: 'var(--text-muted)', fontSize: 13 }}>
                Không có ngày tăng ca nào phù hợp bộ lọc hiện tại.
              </div>
            ) : (
              <AntTable
                dataSource={filteredEligibleList}
                columns={quickOtColumns}
                rowSelection={{
                  selectedRowKeys,
                  onChange: setSelectedRowKeys,
                  preserveSelectedRowKeys: true,
                }}
                size="small"
                pagination={{ pageSize: 50, showSizeChanger: true, showTotal: (t) => `${t} ngày` }}
                scroll={{ x: 780, y: 360 }}
              />
            )}
          </>
        ) : (
          <>
            <div style={{ fontSize: 12, color: 'var(--text-muted)', marginBottom: 8 }}>
              Hiển thị <b>{filteredAddedOtList.length}</b> / {addedOtList.length} ngày đã thêm thủ công. Bạn có thể bấm <b>Sửa</b> hoặc <b>Xóa</b> trực tiếp từng dòng ngay tại đây.
            </div>
            {filteredAddedOtList.length === 0 ? (
              <div style={{ textAlign: 'center', padding: '36px 0', color: 'var(--text-muted)', fontSize: 13 }}>
                Chưa có ngày tăng ca thủ công nào phù hợp bộ lọc.
              </div>
            ) : (
              <AntTable
                dataSource={filteredAddedOtList}
                columns={addedOtColumns}
                rowSelection={{
                  selectedRowKeys: selectedDeleteKeys,
                  onChange: setSelectedDeleteKeys,
                  preserveSelectedRowKeys: true,
                }}
                size="small"
                pagination={{ pageSize: 50, showSizeChanger: true, showTotal: (t) => `${t} ngày` }}
                scroll={{ x: 780, y: 360 }}
              />
            )}
          </>
        )}
      </Modal>

      {/* Night OT action modal */}
      <Modal
        title={<><MoonOutlined style={{ color: 'var(--brand-primary)', marginRight: 8 }} />Xử lý tăng ca qua 23h</>}
        open={!!nightOtTarget}
        onCancel={() => setNightOtTarget(null)}
        footer={[
          <Button key="cancel" onClick={() => setNightOtTarget(null)}>Hủy</Button>,
          <Button key="meal" loading={nightOtSaving} onClick={() => handleNightOtSave(false)}>
            Chỉ thêm bữa ăn
          </Button>,
          <Button key="meal-pccd" type="primary" loading={nightOtSaving} onClick={() => handleNightOtSave(true)}>
            Thêm bữa + PC đêm
          </Button>,
        ]}
        centered
        width={420}
      >
        {nightOtTarget && (
          <div style={{ padding: '6px 0' }}>
            <div style={{ marginBottom: 10 }}>
              <span style={{ color: 'var(--text-muted)', fontSize: 13 }}>Nhân viên: </span>
              <b>{nightOtTarget.employeeName || `#${nightOtTarget.employeeId}`}</b>
              {' — '}
              <span style={{ color: 'var(--text-muted)', fontSize: 13 }}>Ngày: </span>
              <b>{dayjs(nightOtTarget.cell.work_date).format('DD/MM/YYYY')}</b>
            </div>
            <div style={{ marginBottom: 12 }}>
              <span style={{ color: 'var(--text-muted)', fontSize: 13 }}>Giờ ra: </span>
              <b style={{ color: 'var(--brand-primary)' }}>
                {nightOtTarget.cell.check_out ? dayjs(nightOtTarget.cell.check_out).format('HH:mm') : '--'}
              </b>
            </div>
            <div className="hl-notice-bar hl-notice-bar--info" style={{ flexDirection: 'column', alignItems: 'flex-start' }}>
              <div><b>Chỉ thêm bữa ăn</b> — cộng 1 suất ăn tăng ca (35k), không cộng PC đêm.</div>
              <div><b>Thêm bữa + PC đêm</b> — cộng 1 suất ăn tăng ca và phụ cấp ca đêm ({nightAllowanceRate.toLocaleString('vi-VN')}đ).</div>
            </div>
          </div>
        )}
      </Modal>

      {/* Night allowance modal */}
      <Modal
        title={<><MoonOutlined style={{ color: 'var(--hl-purple)', marginRight: 8 }} />Cấu hình phụ cấp ca đêm</>}
        open={nightModal}
        onCancel={() => setNightModal(false)}
        footer={null}
        centered
        width={400}
      >
        <Form
          layout="vertical"
          initialValues={{ rate: nightAllowanceRate }}
          onFinish={(v) => handleSaveNightAllowance(v.rate)}
          style={{ marginTop: 14 }}
        >
          <Form.Item name="rate" label="Số tiền phụ cấp cho 1 ca đêm (VND)">
            <InputNumber
              style={{ width: '100%' }}
              min={0}
              step={1000}
              formatter={(v) => `${v}`.replace(/\B(?=(\d{3})+(?!\d))/g, ',')}
              parser={(v) => v.replace(/\$\s?|(,*)/g, '')}
            />
          </Form.Item>
          <Button type="primary" htmlType="submit" block size="large">
            Lưu cấu hình
          </Button>
        </Form>
      </Modal>

      {/* Modal Chỉnh sửa Tăng ca Thủ công */}
      <Modal
        title={
          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <EditOutlined style={{ color: 'var(--brand-primary)' }} />
            <span>Chỉnh sửa tăng ca thủ công</span>
          </div>
        }
        open={editManualModal}
        onCancel={() => {
          setEditManualModal(false);
          setEditManualTarget(null);
        }}
        footer={[
          editManualTarget?.cell?.has_manual_xot && (
            <Popconfirm
              key="delete-confirm"
              title="Xóa tăng ca thủ công?"
              description="Hệ thống sẽ tự động tính toán lại công và tiền cơm dựa trên chấm công thực tế."
              onConfirm={handleDeleteManualOverride}
              okText="Xóa"
              cancelText="Hủy"
              okButtonProps={{ danger: true }}
            >
              <Button key="delete" danger style={{ float: 'left' }}>
                Xóa tăng ca
              </Button>
            </Popconfirm>
          ),
          <Button key="cancel" onClick={() => { setEditManualModal(false); setEditManualTarget(null); }}>Hủy</Button>,
          <Button key="submit" type="primary" loading={editManualSaving} onClick={handleSaveManualOverride}>
            Lưu thay đổi
          </Button>,
        ].filter(Boolean)}
        centered
        width={430}
      >
        {editManualTarget && (
          <div style={{ padding: '6px 0' }}>
            <div
              style={{
                background: 'var(--bg-subtle)',
                borderRadius: 8,
                padding: 12,
                marginBottom: 14,
                border: '1px solid var(--border-color)',
              }}
            >
              <div style={{ marginBottom: 6 }}>
                <span style={{ color: 'var(--text-muted)', fontSize: 12.5 }}>Nhân viên: </span>
                <strong style={{ color: 'var(--text-main)' }}>
                  [{editManualTarget.row.employee_code}] {editManualTarget.row.full_name}
                </strong>
              </div>
              <div style={{ marginBottom: 6 }}>
                <span style={{ color: 'var(--text-muted)', fontSize: 12.5 }}>Ngày làm việc: </span>
                <strong style={{ color: 'var(--text-main)' }}>
                  {dayjs(editManualTarget.cell.work_date).format('DD/MM/YYYY')} ({editManualTarget.cell.dow})
                </strong>
              </div>
              <div>
                <span style={{ color: 'var(--text-muted)', fontSize: 12.5 }}>Trạng thái: </span>
                {editManualTarget.cell.has_manual_xot
                  ? <Tag color="purple">Tăng ca thủ công</Tag>
                  : <Tag>Tính toán tự động</Tag>}
              </div>
            </div>

            <Form layout="vertical">
              <Form.Item label="Số bữa ăn tăng ca">
                <InputNumber
                  min={0}
                  max={5}
                  value={editManualMealCount}
                  onChange={(v) => setEditManualMealCount(v ?? 0)}
                  style={{ width: '100%' }}
                />
              </Form.Item>

              <Form.Item label="Phụ cấp ca đêm (PCCD)">
                <Select
                  value={editManualWithNight ? 'yes' : 'no'}
                  onChange={(val) => setEditManualWithNight(val === 'yes')}
                  style={{ width: '100%' }}
                  options={[
                    { value: 'no', label: 'Không có phụ cấp ca đêm (0 đ)' },
                    { value: 'yes', label: `Có phụ cấp ca đêm (+${nightAllowanceRate.toLocaleString('vi-VN')} đ)` },
                  ]}
                />
                <div style={{ color: 'var(--text-muted)', fontSize: 11.5, marginTop: 6 }}>
                  * Khi bật phụ cấp ca đêm, hệ thống tự gán giờ ra OT 23:30 để cộng tiền PC đêm.
                </div>
              </Form.Item>
            </Form>
          </div>
        )}
      </Modal>

      {/* Modal Duyệt giờ bất thường */}
      <Modal
        title={
          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <ExclamationCircleOutlined style={{ color: 'var(--hl-orange)' }} />
            <span>Duyệt giờ làm bất thường</span>
          </div>
        }
        open={approvalModal}
        onCancel={() => setApprovalModal(false)}
        width={800}
        centered
        footer={
          approvalTab === 'pending'
            ? [
                <Button key="cancel" onClick={() => setApprovalModal(false)}>Đóng</Button>,
                <Popconfirm
                  key="reject-confirm"
                  title={`Từ chối ${selectedApprovalKeys.length} ngày?`}
                  description="Nhân viên sẽ không được tính tiền ăn cho các ngày này."
                  onConfirm={handleRejectIrregular}
                  okText="Từ chối"
                  cancelText="Hủy"
                  okButtonProps={{ danger: true }}
                  disabled={selectedApprovalKeys.length === 0}
                >
                  <Button
                    key="reject"
                    danger
                    loading={approvalSaving}
                    disabled={selectedApprovalKeys.length === 0}
                    icon={<DeleteOutlined />}
                  >
                    Từ chối ({selectedApprovalKeys.length})
                  </Button>
                </Popconfirm>,
                <Button
                  key="approve"
                  type="primary"
                  loading={approvalSaving}
                  disabled={selectedApprovalKeys.length === 0}
                  icon={<CheckCircleOutlined />}
                  onClick={handleApproveIrregular}
                >
                  Duyệt ({selectedApprovalKeys.length})
                </Button>,
              ]
            : [<Button key="cancel" onClick={() => setApprovalModal(false)}>Đóng</Button>]
        }
      >
        <Segmented
          value={approvalTab}
          onChange={setApprovalTab}
          options={[
            { value: 'pending', label: `Chờ duyệt (${pendingIrregulars.length})`, icon: <ClockCircleOutlined /> },
            { value: 'approved', label: `Đã duyệt (${approvedIrregulars.length})`, icon: <CheckCircleOutlined /> },
          ]}
          block
          style={{ marginBottom: 12 }}
        />

        <div style={{ display: 'flex', gap: 8, marginBottom: 10, flexWrap: 'wrap' }}>
          <Input
            placeholder="Tìm mã NV, họ tên, bộ phận..."
            prefix={<SearchOutlined style={{ color: 'var(--text-muted)' }} />}
            value={approvalSearch}
            onChange={(e) => setApprovalSearch(e.target.value)}
            allowClear
            style={{ width: 240 }}
          />
          {approvalTab === 'pending' && (
            <Input
              placeholder="Lý do duyệt / từ chối (VD: Hết hàng, sếp cho về sớm...)"
              value={approvalReason}
              onChange={(e) => setApprovalReason(e.target.value)}
              style={{ flex: 1, minWidth: 220 }}
            />
          )}
        </div>

        {approvalTab === 'pending' ? (
          filteredPendingIrregulars.length === 0 ? (
            <div style={{ textAlign: 'center', padding: '36px 0', color: 'var(--text-muted)', fontSize: 13 }}>
              Không có ngày bất thường nào cần duyệt.
            </div>
          ) : (
            <AntTable
              dataSource={filteredPendingIrregulars}
              columns={[
                {
                  title: 'Họ tên',
                  dataIndex: 'full_name',
                  render: (v, r) => (
                    <div>
                      <div style={{ fontWeight: 700, fontSize: 12.5 }}>{v}</div>
                      <div style={{ fontSize: 11, color: 'var(--text-muted)' }}>#{r.employee_code} {r.department ? `· ${r.department}` : ''}</div>
                    </div>
                  ),
                },
                { title: 'Ca', key: 'shift', width: 62, render: (_, r) => <Tag style={{ margin: 0 }}>{r.cell.shift_code || '–'}</Tag> },
                { title: 'Ngày', key: 'date', width: 78, render: (_, r) => dayjs(r.cell.work_date).format('DD/MM') },
                { title: 'Vào', key: 'checkin', width: 64, render: (_, r) => r.cell.check_in ? <b style={{ color: 'var(--hl-green)' }}>{dayjs(r.cell.check_in).format('HH:mm')}</b> : '–' },
                { title: 'Ra', key: 'checkout', width: 64, render: (_, r) => r.cell.check_out ? <b style={{ color: 'var(--hl-red)' }}>{dayjs(r.cell.check_out).format('HH:mm')}</b> : '–' },
                {
                  title: 'Giờ làm',
                  key: 'hours',
                  width: 72,
                  render: (_, r) => {
                    const hours = r.cell.actual_hours || 0;
                    return <span style={{ fontWeight: 700, color: hours < 6 ? 'var(--hl-red)' : 'var(--hl-green)' }}>{hours.toFixed(1)}h</span>;
                  },
                },
                { title: 'Trạng thái', key: 'status', width: 92, render: () => <Tag color="warning">Chờ duyệt</Tag> },
              ]}
              rowSelection={{
                selectedRowKeys: selectedApprovalKeys,
                onChange: setSelectedApprovalKeys,
                preserveSelectedRowKeys: true,
              }}
              size="small"
              pagination={false}
              scroll={{ y: 340 }}
            />
          )
        ) : filteredApprovedIrregulars.length === 0 ? (
          <div style={{ textAlign: 'center', padding: '36px 0', color: 'var(--text-muted)', fontSize: 13 }}>
            Chưa có ngày nào được duyệt.
          </div>
        ) : (
          <AntTable
            dataSource={filteredApprovedIrregulars}
            columns={[
              {
                title: 'Họ tên',
                dataIndex: 'full_name',
                render: (v, r) => (
                  <div>
                    <div style={{ fontWeight: 700, fontSize: 12.5 }}>{v}</div>
                    <div style={{ fontSize: 11, color: 'var(--text-muted)' }}>#{r.employee_code}</div>
                  </div>
                ),
              },
              { title: 'Ca', key: 'shift', width: 62, render: (_, r) => <Tag style={{ margin: 0 }}>{r.cell.shift_code || '–'}</Tag> },
              { title: 'Ngày', key: 'date', width: 78, render: (_, r) => dayjs(r.cell.work_date).format('DD/MM') },
              {
                title: 'Giờ',
                key: 'time',
                width: 112,
                render: (_, r) => (
                  <span style={{ fontSize: 12 }}>
                    {r.cell.check_in ? dayjs(r.cell.check_in).format('HH:mm') : '–'} → {r.cell.check_out ? dayjs(r.cell.check_out).format('HH:mm') : '–'}
                  </span>
                ),
              },
              { title: 'Tiền ăn', key: 'meal', width: 92, render: (_, r) => <b style={{ color: 'var(--hl-green)' }}>{(r.cell.meal_allowance || 0).toLocaleString('vi-VN')} đ</b> },
              { title: 'Trạng thái', key: 'status', width: 94, render: () => <Tag color="success">✓ Đã duyệt</Tag> },
              {
                title: '',
                key: 'action',
                width: 52,
                align: 'center',
                render: (_, r) => (
                  <Popconfirm
                    title="Xóa lượt duyệt này?"
                    description="Khôi phục trạng thái chờ duyệt."
                    onConfirm={() => handleDeleteApproval(r.approval_id)}
                    okText="Xóa"
                    cancelText="Hủy"
                    okButtonProps={{ danger: true }}
                  >
                    <Button type="text" danger icon={<DeleteOutlined />} size="small" />
                  </Popconfirm>
                ),
              },
            ]}
            size="small"
            pagination={false}
            scroll={{ y: 340 }}
          />
        )}
      </Modal>
    </div>
  );
}
