import { useState, useMemo } from 'react';
import { DatePicker, Button, Table, message, Modal, Upload, Tag, Alert, Popconfirm, Input, Select } from 'antd';
import {
  DollarOutlined, UploadOutlined, LockOutlined, UnlockOutlined,
  FileExcelOutlined, DownloadOutlined, SearchOutlined, CalendarOutlined,
  TeamOutlined, WalletOutlined,
} from '@ant-design/icons';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import dayjs from 'dayjs';
import api from '../api/client';
import useAuthStore from '../stores/authStore';
import useMonthStore from '../stores/monthStore';
import { PageHeader, FilterToolbar, KpiGrid, KpiCard, normalizeSearchText } from '../components/Common/PageShell';

export default function BaseSalary() {
  const { user } = useAuthStore();
  const isAdmin = user?.role === 'admin';
  const isWorker = user?.role === 'worker';
  const { monthKey, setMonthKey } = useMonthStore();
  const [importModal, setImportModal] = useState(false);
  const [search, setSearch] = useState('');
  const [dept, setDept] = useState(null);
  const qc = useQueryClient();

  const { data, isLoading } = useQuery({
    queryKey: ['base-salaries', monthKey],
    queryFn: () => api.get('/salaries/base', { params: { month_key: monthKey } }).then((r) => r.data),
  });

  const importMut = useMutation({
    mutationFn: (file) => {
      const fd = new FormData();
      fd.append('file', file);
      fd.append('month_key', monthKey);
      return api.post('/salaries/import-base', fd, { headers: { 'Content-Type': 'multipart/form-data' } });
    },
    onSuccess: (res) => {
      message.success(res.data.message);
      setImportModal(false);
      qc.invalidateQueries({ queryKey: ['base-salaries', monthKey] });
    },
    onError: (e) => message.error(e.response?.data?.detail || 'Lỗi import'),
  });

  const handleDownloadTemplate = async () => {
    try {
      const response = await api.get('/salaries/export-template', {
        params: { month_key: monthKey },
        responseType: 'blob',
      });
      const url = window.URL.createObjectURL(new Blob([response.data]));
      const link = document.createElement('a');
      link.href = url;
      link.setAttribute('download', `Mau_nhap_luong_${monthKey}.xlsx`);
      document.body.appendChild(link);
      link.click();
      link.remove();
      window.URL.revokeObjectURL(url);
      message.success('Tải file mẫu thành công!');
    } catch (e) {
      message.error('Lỗi tải file mẫu: ' + (e.response?.data?.detail || e.message));
    }
  };

  const toggleLockMut = useMutation({
    mutationFn: (action) => {
      const fd = new FormData();
      fd.append('month_key', monthKey);
      fd.append('action', action);
      return api.post('/salaries/lock-month', fd, { headers: { 'Content-Type': 'multipart/form-data' } });
    },
    onSuccess: (res) => {
      message.success(res.data.message);
      qc.invalidateQueries({ queryKey: ['base-salaries', monthKey] });
    },
    onError: (e) => message.error(e.response?.data?.detail || 'Lỗi'),
  });

  const formatMoney = (v) => (v ? Number(v).toLocaleString('vi-VN') + ' đ' : '0 đ');
  const rows = useMemo(() => data?.rows || [], [data]);
  const departments = useMemo(() => Array.from(new Set(rows.map((r) => r.department).filter(Boolean))).sort(), [rows]);

  const filteredRows = useMemo(() => {
    const q = normalizeSearchText(search);
    return rows.filter((r) => {
      if (dept && r.department !== dept) return false;
      if (q) {
        const hay = normalizeSearchText(`${r.employee_code} ${r.full_name} ${r.department || ''}`);
        if (!hay.includes(q)) return false;
      }
      return true;
    });
  }, [rows, search, dept]);

  const totalBase = filteredRows.reduce((s, r) => s + (Number(r.base_salary) || 0), 0);
  const totalAllowance = filteredRows.reduce((s, r) => s + (Number(r.allowance) || 0), 0);
  const isLocked = data?.is_locked;

  const columns = [
    {
      title: 'Mã NV',
      dataIndex: 'employee_code',
      width: 96,
      fixed: 'left',
      sorter: (a, b) => String(a.employee_code || '').localeCompare(String(b.employee_code || ''), undefined, { numeric: true }),
      render: (t) => <span className="emp-code">#{t}</span>,
    },
    {
      title: 'Họ tên',
      dataIndex: 'full_name',
      width: 220,
      fixed: 'left',
      sorter: (a, b) => String(a.full_name || '').localeCompare(String(b.full_name || ''), 'vi'),
      render: (t) => <span style={{ fontWeight: 600 }}>{t}</span>,
    },
    {
      title: 'Bộ phận',
      dataIndex: 'department',
      width: 165,
      render: (t) => t ? <span className="emp-dept">{t}</span> : '–',
    },
    {
      title: 'Lương cơ bản',
      dataIndex: 'base_salary',
      width: 160,
      align: 'right',
      sorter: (a, b) => (a.base_salary || 0) - (b.base_salary || 0),
      render: (v) => <span style={{ color: 'var(--hl-green)', fontWeight: 700 }}>{formatMoney(v)}</span>,
    },
    {
      title: 'Phụ cấp',
      dataIndex: 'allowance',
      width: 150,
      align: 'right',
      sorter: (a, b) => (a.allowance || 0) - (b.allowance || 0),
      render: (v) => <span style={{ color: 'var(--hl-purple)', fontWeight: 600 }}>{formatMoney(v)}</span>,
    },
    {
      title: 'Tổng cố định',
      key: 'total_fixed',
      width: 165,
      align: 'right',
      render: (_, r) => <b style={{ color: 'var(--brand-primary)' }}>{formatMoney((r.base_salary || 0) + (r.allowance || 0))}</b>,
    },
  ];

  return (
    <div className="hl-page">
      <PageHeader
        title="Lương cơ bản & Phụ cấp cố định"
        chips={
          <>
            <span className="emp-stat-chip">
              <CalendarOutlined style={{ fontSize: 10 }} /> Tháng {dayjs(monthKey).format('MM/YYYY')}
            </span>
            {isLocked && <Tag color="red" icon={<LockOutlined />} style={{ margin: 0 }}>Đã chốt tháng</Tag>}
          </>
        }
        extra={
          isAdmin && (
            <>
              {isLocked ? (
                <Popconfirm title="Mở khóa sẽ cho phép cập nhật lại lương. Tiếp tục?" onConfirm={() => toggleLockMut.mutate('unlock')}>
                  <Button icon={<UnlockOutlined />}>Mở khóa tháng</Button>
                </Popconfirm>
              ) : (
                <>
                  <Button icon={<DownloadOutlined />} onClick={handleDownloadTemplate}>Tải file mẫu</Button>
                  <Button icon={<UploadOutlined />} type="primary" onClick={() => setImportModal(true)}>Import Excel</Button>
                  <Popconfirm title="Chốt tháng sẽ khóa dữ liệu lương, không cho phép import đè. Bạn chắc chắn?" onConfirm={() => toggleLockMut.mutate('lock')}>
                    <Button icon={<LockOutlined />} danger>Chốt tháng</Button>
                  </Popconfirm>
                </>
              )}
            </>
          )
        }
      />

      {isLocked && (
        <Alert
          title={`Dữ liệu lương cơ bản tháng ${dayjs(monthKey).format('MM/YYYY')} đã được chốt sổ.`}
          description="Hệ thống đang ở chế độ chỉ đọc cho tháng này. Mọi thao tác import hoặc thay đổi đều bị khóa."
          type="warning"
          showIcon
          icon={<LockOutlined />}
        />
      )}

      <KpiGrid cols={4}>
        <KpiCard
          label="Ngày công chuẩn"
          value={`${data?.standard_days || '26.0'} ngày`}
          sub={`Tháng ${dayjs(monthKey).format('MM/YYYY')}`}
          icon={<CalendarOutlined />}
          tone="blue"
        />
        <KpiCard
          label={isWorker ? 'Nhân viên' : 'Nhân sự hiển thị'}
          value={isWorker ? (rows[0]?.full_name || '–') : filteredRows.length}
          sub={isWorker ? `#${rows[0]?.employee_code || ''}` : `Tổng ${rows.length} nhân sự`}
          icon={<TeamOutlined />}
          tone="purple"
        />
        <KpiCard
          label="Tổng lương cơ bản"
          value={formatMoney(totalBase)}
          sub="Theo bộ lọc hiện tại"
          icon={<DollarOutlined />}
          tone="green"
        />
        <KpiCard
          label="Tổng phụ cấp"
          value={formatMoney(totalAllowance)}
          sub={`Tổng cộng: ${formatMoney(totalBase + totalAllowance)}`}
          icon={<WalletOutlined />}
          tone="orange"
        />
      </KpiGrid>

      <FilterToolbar>
        <DatePicker
          picker="month"
          value={dayjs(monthKey)}
          onChange={(d) => d && setMonthKey(d.format('YYYY-MM'))}
          format="[Tháng] MM/YYYY"
          style={{ width: 155 }}
          allowClear={false}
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
            />
            <Input
              placeholder="Tìm mã NV, họ tên..."
              prefix={<SearchOutlined style={{ color: 'var(--text-muted)' }} />}
              value={search}
              onChange={(e) => setSearch(e.target.value)}
              allowClear
              style={{ width: 225 }}
            />
            {(dept || search) && (
              <Button size="small" onClick={() => { setDept(null); setSearch(''); }}>Xóa lọc</Button>
            )}
          </>
        )}
      </FilterToolbar>

      <div className="hl-surface-card">
        <Table
          columns={columns}
          dataSource={filteredRows}
          rowKey="employee_code"
          loading={isLoading}
          size="small"
          pagination={{ pageSize: 50, showSizeChanger: true, showTotal: (t) => `Tổng ${t} nhân viên` }}
          scroll={{ x: 860 }}
          locale={{ emptyText: 'Chưa có dữ liệu lương tháng này. Vui lòng import file Excel.' }}
        />
      </div>

      {/* Modal Import */}
      <Modal
        title={`Import Bảng Lương — Tháng ${dayjs(monthKey).format('MM/YYYY')}`}
        open={importModal}
        onCancel={() => setImportModal(false)}
        footer={null}
      >
        <Alert
          type="info"
          showIcon
          title="Lưu ý cấu trúc file Excel"
          description={
            <ul style={{ paddingLeft: 20, marginTop: 8, fontSize: 13 }}>
              <li>Tên sheet: <b>Bang Luong</b> (nếu không thấy sẽ lấy sheet đầu tiên).</li>
              <li>Dữ liệu bắt đầu từ <b>Dòng 3</b>.</li>
              <li><b>Cột B (Mã NV):</b> Hệ thống tự động tạo/cập nhật nhân viên theo mã này.</li>
              <li><b>Cột C:</b> Họ tên · <b>Cột D:</b> Lương cơ bản · <b>Cột E:</b> Phụ cấp.</li>
              <li><b>Hệ số lương:</b> Đọc tự động từ ô chứa chữ 'He so luong' (VD: Ô G2: 26).</li>
            </ul>
          }
          style={{ marginBottom: 14 }}
        />
        <Button icon={<DownloadOutlined />} onClick={handleDownloadTemplate} style={{ marginBottom: 10 }} block>
          Tải file mẫu Excel nhân viên hiện tại
        </Button>
        <Upload
          accept=".xlsx,.xls"
          showUploadList={false}
          beforeUpload={(file) => { importMut.mutate(file); return false; }}
        >
          <Button type="primary" icon={<FileExcelOutlined />} loading={importMut.isPending} size="large" block>
            Chọn file Excel để Import
          </Button>
        </Upload>
      </Modal>
    </div>
  );
}
