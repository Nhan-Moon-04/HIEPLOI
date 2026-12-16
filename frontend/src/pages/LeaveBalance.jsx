import { useState, useMemo } from 'react';
import { Table, DatePicker, Button, Modal, Tag, Tabs, Input, Select } from 'antd';
import {
  CalendarOutlined, EyeOutlined, HistoryOutlined, SearchOutlined,
  TeamOutlined, CheckCircleOutlined, ClockCircleOutlined,
} from '@ant-design/icons';
import { useQuery } from '@tanstack/react-query';
import dayjs from 'dayjs';
import api from '../api/client';
import useAuthStore from '../stores/authStore';
import {
  PageHeader,
  FilterToolbar,
  KpiGrid,
  KpiCard,
  QuickFilterPills,
  normalizeSearchText,
} from '../components/Common/PageShell';

export default function LeaveBalance() {
  const { user } = useAuthStore();
  const isWorker = user?.role === 'worker';
  const [year, setYear] = useState(dayjs().year());
  const [detailModal, setDetailModal] = useState(null);
  const [search, setSearch] = useState('');
  const [dept, setDept] = useState(null);
  const [balanceFilter, setBalanceFilter] = useState('all'); // all | exhausted | low | unused

  const { data: summary = [], isLoading } = useQuery({
    queryKey: ['leave-summary', year],
    queryFn: () => api.get('/leave/summary', { params: { year } }).then((r) => r.data),
  });

  const { data: departmentsList = [] } = useQuery({
    queryKey: ['departments_list'],
    queryFn: () => api.get('/departments').then((r) => r.data),
    enabled: !isWorker,
  });
  const departments = departmentsList.map((d) => d.name);

  const { data: details = [], isLoading: isLoadingDetails } = useQuery({
    queryKey: ['leave-details', detailModal?.id, year],
    queryFn: () => api.get(`/leave/details/${detailModal.id}`, { params: { year } }).then((r) => r.data),
    enabled: !!detailModal,
  });

  const paidLeaves = details.filter((item) => item.shift_code !== 'N');
  const unpaidLeaves = details.filter((item) => item.shift_code === 'N');

  const deptOrderMap = useMemo(() => {
    const map = {};
    departmentsList.forEach((d, idx) => { map[d.name] = idx; });
    return map;
  }, [departmentsList]);

  const counts = useMemo(() => ({
    all: summary.length,
    exhausted: summary.filter((x) => (x.remaining || 0) <= 0).length,
    low: summary.filter((x) => (x.remaining || 0) > 0 && (x.remaining || 0) <= 2).length,
    unused: summary.filter((x) => (x.used || 0) === 0).length,
  }), [summary]);

  const filteredSummary = useMemo(() => {
    const q = normalizeSearchText(search);
    return summary
      .filter((item) => {
        if (dept && item.department !== dept) return false;
        if (balanceFilter === 'exhausted' && (item.remaining || 0) > 0) return false;
        if (balanceFilter === 'low' && !((item.remaining || 0) > 0 && (item.remaining || 0) <= 2)) return false;
        if (balanceFilter === 'unused' && (item.used || 0) !== 0) return false;
        if (q) {
          const hay = normalizeSearchText(`${item.employee_code} ${item.full_name} ${item.department || ''}`);
          if (!hay.includes(q)) return false;
        }
        return true;
      })
      .sort((a, b) => {
        const orderA = deptOrderMap[a.department] !== undefined ? deptOrderMap[a.department] : 9999;
        const orderB = deptOrderMap[b.department] !== undefined ? deptOrderMap[b.department] : 9999;
        if (orderA !== orderB) return orderA - orderB;
        return String(a.employee_code || '').localeCompare(String(b.employee_code || ''), undefined, { numeric: true });
      });
  }, [summary, search, dept, balanceFilter, deptOrderMap]);

  const columns = [
    {
      title: 'Mã NV',
      dataIndex: 'employee_code',
      width: 92,
      fixed: 'left',
      sorter: (a, b) => String(a.employee_code || '').localeCompare(String(b.employee_code || ''), undefined, { numeric: true }),
      render: (t) => <span className="emp-code">#{t}</span>,
    },
    {
      title: 'Họ tên',
      dataIndex: 'full_name',
      width: 210,
      fixed: 'left',
      render: (t) => <span style={{ fontWeight: 600 }}>{t}</span>,
      sorter: (a, b) => String(a.full_name || '').localeCompare(String(b.full_name || ''), 'vi'),
    },
    {
      title: 'Bộ phận',
      dataIndex: 'department',
      width: 155,
      sorter: (a, b) => (deptOrderMap[a.department] ?? 9999) - (deptOrderMap[b.department] ?? 9999),
      render: (t) => t ? <span className="emp-dept">{t}</span> : '–',
    },
    {
      title: 'Tiêu chuẩn',
      dataIndex: 'entitlement',
      width: 120,
      align: 'center',
      render: (v) => <Tag color="blue">{v} ngày</Tag>,
      sorter: (a, b) => (a.entitlement || 0) - (b.entitlement || 0),
    },
    {
      title: 'Đã nghỉ',
      dataIndex: 'used',
      width: 120,
      align: 'center',
      render: (v) => <Tag color="orange">{v} ngày</Tag>,
      sorter: (a, b) => (a.used || 0) - (b.used || 0),
    },
    {
      title: 'Còn lại',
      dataIndex: 'remaining',
      width: 120,
      align: 'center',
      render: (v) => <Tag color={v > 2 ? 'green' : v > 0 ? 'warning' : 'red'} style={{ fontWeight: 700 }}>{v} ngày</Tag>,
      sorter: (a, b) => (a.remaining || 0) - (b.remaining || 0),
    },
    {
      title: 'Thao tác',
      width: 104,
      fixed: 'right',
      align: 'center',
      render: (_, r) => (
        <Button size="small" icon={<EyeOutlined />} onClick={() => setDetailModal(r)}>
          Chi tiết
        </Button>
      ),
    },
  ];

  const totalUsed = filteredSummary.reduce((acc, curr) => acc + (curr.used || 0), 0);
  const totalRemaining = filteredSummary.reduce((acc, curr) => acc + (curr.remaining || 0), 0);

  return (
    <div className="hl-page">
      <PageHeader
        title="Quản lý phép năm"
        subtitle="Theo dõi tiêu chuẩn phép, số ngày đã nghỉ và số phép còn lại theo từng năm"
        chips={<span className="emp-stat-chip"><CalendarOutlined style={{ fontSize: 10 }} /> Năm {year}</span>}
      />

      <KpiGrid cols={3}>
        <KpiCard
          label={isWorker ? 'Tiêu chuẩn phép năm' : 'Nhân sự đang hiển thị'}
          value={isWorker ? `${filteredSummary[0]?.entitlement || 0} ngày` : filteredSummary.length}
          sub={isWorker ? `Năm ${year}` : `Tổng toàn công ty ${summary.length} NV`}
          icon={<HistoryOutlined />}
          tone="blue"
        />
        <KpiCard
          label={isWorker ? 'Đã sử dụng' : 'Tổng ngày phép đã nghỉ'}
          value={`${isWorker ? (filteredSummary[0]?.used || 0) : totalUsed} ngày`}
          sub={dept ? `Bộ phận ${dept}` : 'Theo bộ lọc hiện tại'}
          icon={<ClockCircleOutlined />}
          tone="orange"
        />
        <KpiCard
          label={isWorker ? 'Phép năm còn lại' : 'Tổng ngày phép còn lại'}
          value={`${isWorker ? (filteredSummary[0]?.remaining || 0) : totalRemaining} ngày`}
          sub={`${counts.exhausted} NV đã hết phép`}
          icon={<CheckCircleOutlined />}
          tone="green"
        />
      </KpiGrid>

      <FilterToolbar
        right={
          !isWorker && (
            <QuickFilterPills
              value={balanceFilter}
              onChange={setBalanceFilter}
              options={[
                { value: 'all', label: 'Tất cả', count: counts.all },
                { value: 'exhausted', label: 'Hết phép', count: counts.exhausted },
                { value: 'low', label: 'Sắp hết (≤2)', count: counts.low },
                { value: 'unused', label: 'Chưa nghỉ', count: counts.unused },
              ]}
            />
          )
        }
      >
        <DatePicker
          picker="year"
          value={dayjs().year(year)}
          onChange={(d) => d && setYear(d.year())}
          allowClear={false}
          style={{ width: 125 }}
          format="[Năm] YYYY"
        />
        {!isWorker && (
          <>
            <Select
              placeholder="Tất cả bộ phận"
              allowClear
              showSearch
              style={{ width: 170 }}
              value={dept}
              onChange={setDept}
              options={departments.map((d) => ({ value: d, label: d }))}
              suffixIcon={<TeamOutlined style={{ color: 'var(--text-muted)' }} />}
            />
            <Input
              placeholder="Tìm mã NV, họ tên..."
              prefix={<SearchOutlined style={{ color: 'var(--text-muted)' }} />}
              style={{ width: 220 }}
              value={search}
              onChange={(e) => setSearch(e.target.value)}
              allowClear
            />
            {(dept || search || balanceFilter !== 'all') && (
              <Button size="small" onClick={() => { setDept(null); setSearch(''); setBalanceFilter('all'); }}>
                Xóa lọc
              </Button>
            )}
          </>
        )}
      </FilterToolbar>

      <div className="hl-surface-card">
        <Table
          columns={columns}
          dataSource={filteredSummary}
          rowKey="id"
          loading={isLoading}
          size="small"
          pagination={{ pageSize: 50, showSizeChanger: true, showTotal: (t) => `Tổng ${t} nhân viên` }}
          scroll={{ x: 920 }}
        />
      </div>

      <Modal
        title={`Chi tiết nghỉ phép — ${detailModal?.full_name} (Năm ${year})`}
        open={!!detailModal}
        onCancel={() => setDetailModal(null)}
        footer={[<Button key="close" onClick={() => setDetailModal(null)}>Đóng</Button>]}
        width={760}
      >
        {detailModal && (
          <div style={{ display: 'flex', gap: 8, marginBottom: 12, flexWrap: 'wrap' }}>
            <Tag color="blue">Tiêu chuẩn: {detailModal.entitlement} ngày</Tag>
            <Tag color="orange">Đã nghỉ: {detailModal.used} ngày</Tag>
            <Tag color={detailModal.remaining > 0 ? 'green' : 'red'}>Còn lại: {detailModal.remaining} ngày</Tag>
          </div>
        )}
        <Tabs
          defaultActiveKey="paid"
          items={[
            {
              key: 'paid',
              label: `Ngày xin nghỉ phép (${paidLeaves.length})`,
              children: (
                <Table
                  dataSource={paidLeaves}
                  rowKey="work_date"
                  loading={isLoadingDetails}
                  columns={[
                    { title: 'Ngày nghỉ', dataIndex: 'work_date', render: (d) => dayjs(d).format('DD/MM/YYYY'), width: 140 },
                    {
                      title: 'Loại phép',
                      dataIndex: 'shift_code',
                      width: 150,
                      render: (c) => {
                        if (c === 'P') return <Tag color="blue">Cả ngày (1.0)</Tag>;
                        if (c === 'S') return <Tag color="cyan">Sáng (0.5)</Tag>;
                        if (c === 'C') return <Tag color="geekblue">Chiều (0.5)</Tag>;
                        return <Tag>{c}</Tag>;
                      },
                    },
                    { title: 'Ghi chú', dataIndex: 'notes', render: (n) => n || '–' },
                  ]}
                  pagination={{ pageSize: 10 }}
                  size="small"
                />
              ),
            },
            {
              key: 'unpaid',
              label: `Nghỉ không phép (${unpaidLeaves.length})`,
              children: (
                <Table
                  dataSource={unpaidLeaves}
                  rowKey="work_date"
                  loading={isLoadingDetails}
                  columns={[
                    { title: 'Ngày nghỉ', dataIndex: 'work_date', render: (d) => dayjs(d).format('DD/MM/YYYY'), width: 140 },
                    { title: 'Loại', dataIndex: 'shift_code', width: 150, render: () => <Tag color="red">Nghỉ không phép</Tag> },
                    { title: 'Ghi chú', dataIndex: 'notes', render: (n) => n || '–' },
                  ]}
                  pagination={{ pageSize: 10 }}
                  size="small"
                />
              ),
            },
          ]}
        />
      </Modal>
    </div>
  );
}
