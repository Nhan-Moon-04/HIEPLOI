import { useState, useEffect } from 'react';
import { Table, Input, Select, Tag, Space, Button, Modal, Descriptions, Badge, message } from 'antd';
import {
  AuditOutlined,
  SearchOutlined,
  EyeOutlined,
  ReloadOutlined,
  CopyOutlined,
} from '@ant-design/icons';
import { useQuery } from '@tanstack/react-query';
import dayjs from 'dayjs';
import api from '../api/client';
import { PageHeader, FilterToolbar } from '../components/Common/PageShell';

const AUDIT_TABLE_OPTIONS = [
  { value: 'app_users', label: 'Tài khoản người dùng' },
  { value: 'user_sessions', label: 'Phiên đăng nhập' },
  { value: 'employees', label: 'Hồ sơ nhân viên' },
  { value: 'departments', label: 'Bộ phận' },
  { value: 'shift_templates', label: 'Mã ca làm việc' },
  { value: 'work_schedules', label: 'Lịch làm việc' },
  { value: 'attendance_daily', label: 'Chấm công ngày' },
  { value: 'attendance_logs', label: 'Log quẹt thẻ' },
  { value: 'x_overtime_configs', label: 'Cấu hình tăng ca X' },
  { value: 'meal_approvals', label: 'Duyệt tiền ăn' },
  { value: 'monthly_salaries', label: 'Bảng lương tháng' },
  { value: 'advance_loans', label: 'Tạm ứng / Vay' },
  { value: 'company_holidays', label: 'Ngày nghỉ lễ' },
  { value: 'union_transactions', label: 'Quỹ công đoàn' },
  { value: 'system', label: 'Hệ thống / Sao lưu' },
];

const TABLE_LABEL_MAP = Object.fromEntries(AUDIT_TABLE_OPTIONS.map((o) => [o.value, o.label]));

function getActionColor(a) {
  if (!a) return 'default';
  const up = String(a).toUpperCase();
  if (up === 'CREATE' || up === 'APPROVE' || up === 'LOGIN') return 'green';
  if (up.startsWith('UPDATE') || up === 'EDIT' || up === 'LOCK' || up === 'UNLOCK' || up === 'TOGGLE') return 'orange';
  if (up === 'DELETE' || up === 'REJECT' || up === 'LOCKOUT' || up === 'CANCEL' || up === 'REVOKE' || up === 'REVOKE_ALL') return 'red';
  if (up.startsWith('IMPORT') || up === 'BACKUP' || up === 'RESTORE' || up === 'CHANGE_PASSWORD' || up === 'RESET_PASSWORD') return 'purple';
  if (up === 'LOGOUT') return 'blue';
  return 'default';
}

function formatAuditJson(val) {
  if (val === null || val === undefined) return 'Không có dữ liệu';
  if (typeof val === 'string') return val.trim() || 'Không có dữ liệu';
  try {
    return JSON.stringify(val, null, 2);
  } catch {
    return String(val);
  }
}

export default function Audit() {
  const [page, setPage] = useState(1);
  const [pageSize, setPageSize] = useState(20);
  const [searchInput, setSearchInput] = useState('');
  const [debouncedSearch, setDebouncedSearch] = useState('');
  const [tableFilter, setTableFilter] = useState(undefined);
  const [detailModal, setDetailModal] = useState(null);

  useEffect(() => {
    const t = setTimeout(() => {
      setDebouncedSearch(searchInput.trim());
      setPage(1);
    }, 300);
    return () => clearTimeout(t);
  }, [searchInput]);

  const { data, isLoading, isFetching, refetch } = useQuery({
    queryKey: ['audit', page, pageSize, debouncedSearch, tableFilter],
    queryFn: () =>
      api
        .get('/audit', {
          params: {
            page,
            page_size: pageSize,
            search: debouncedSearch || undefined,
            table_name: tableFilter || undefined,
          },
        })
        .then((r) => r.data),
  });

  const handleCopyJson = async () => {
    if (!detailModal) return;
    const payload = JSON.stringify(
      {
        id: detailModal.id,
        changed_at: detailModal.changed_at,
        changed_by: detailModal.changed_by,
        action: detailModal.action,
        table_name: detailModal.table_name,
        record_id: detailModal.record_id,
        notes: detailModal.notes,
        before_data: detailModal.before_data,
        after_data: detailModal.after_data,
      },
      null,
      2
    );
    try {
      await navigator.clipboard.writeText(payload);
      message.success('Đã sao chép JSON nhật ký');
    } catch {
      message.error('Trình duyệt không hỗ trợ sao chép nhanh');
    }
  };

  const columns = [
    {
      title: 'Thời gian',
      dataIndex: 'changed_at',
      width: 158,
      render: (d) => <span style={{ fontVariantNumeric: 'tabular-nums' }}>{dayjs(d).format('DD/MM/YYYY HH:mm:ss')}</span>,
    },
    {
      title: 'Người thực hiện',
      dataIndex: 'changed_by',
      width: 140,
      render: (u) => <Tag color="blue" style={{ margin: 0 }}>{u || '—'}</Tag>,
    },
    {
      title: 'Hành động',
      dataIndex: 'action',
      width: 130,
      render: (a) => <Tag color={getActionColor(a)} style={{ margin: 0 }}>{a}</Tag>,
    },
    {
      title: 'Đối tượng',
      dataIndex: 'table_name',
      width: 170,
      render: (t) => (
        <Badge
          status="processing"
          text={
            <span title={t}>
              {TABLE_LABEL_MAP[t] || t}
            </span>
          }
        />
      ),
    },
    {
      title: 'ID bản ghi',
      dataIndex: 'record_id',
      width: 110,
      render: (id) => <span style={{ fontVariantNumeric: 'tabular-nums', color: 'var(--text-secondary)' }}>{id || '—'}</span>,
    },
    {
      title: 'Ghi chú',
      dataIndex: 'notes',
      render: (n) => n || <span style={{ color: 'var(--text-muted)' }}>—</span>,
    },
    {
      title: 'Chi tiết',
      width: 84,
      fixed: 'right',
      align: 'center',
      render: (_, r) => (
        <Button size="small" icon={<EyeOutlined />} onClick={() => setDetailModal(r)}>
          Xem
        </Button>
      ),
    },
  ];

  return (
    <div className="hl-page">
      <PageHeader
        title="Nhật ký hệ thống"
        subtitle="Theo dõi mọi thao tác bảo mật và thay đổi dữ liệu trên máy chủ"
        prefix={<AuditOutlined style={{ color: 'var(--brand-primary)', fontSize: 18 }} />}
        chips={
          <span className="emp-stat-chip">
            {(data?.total || 0).toLocaleString('vi-VN')} bản ghi
          </span>
        }
        extra={
          <Button icon={<ReloadOutlined spin={isFetching} />} onClick={() => refetch()}>
            Làm mới
          </Button>
        }
      />

      <FilterToolbar>
        <Input
          placeholder="Tìm người thực hiện, mã bản ghi, ghi chú..."
          prefix={<SearchOutlined style={{ color: 'var(--text-muted)' }} />}
          style={{ width: 290 }}
          value={searchInput}
          onChange={(e) => setSearchInput(e.target.value)}
          allowClear
        />
        <Select
          placeholder="Lọc theo phân hệ / bảng"
          style={{ width: 210 }}
          value={tableFilter}
          onChange={(v) => {
            setTableFilter(v);
            setPage(1);
          }}
          allowClear
          showSearch
          optionFilterProp="label"
          options={AUDIT_TABLE_OPTIONS}
        />
      </FilterToolbar>

      <div className="hl-surface-card">
        <Table
          columns={columns}
          dataSource={data?.items || []}
          rowKey="id"
          loading={isLoading}
          size="small"
          scroll={{ x: 1000 }}
          pagination={{
            current: page,
            pageSize,
            total: data?.total || 0,
            showSizeChanger: true,
            pageSizeOptions: ['20', '50', '100'],
            onChange: (p, ps) => {
              setPage(p);
              if (ps !== pageSize) setPageSize(ps);
            },
            showTotal: (t) => `Tổng ${t.toLocaleString('vi-VN')} nhật ký`,
          }}
        />
      </div>

      <Modal
        title="Chi tiết thay đổi"
        open={!!detailModal}
        onCancel={() => setDetailModal(null)}
        footer={
          <Space>
            <Button icon={<CopyOutlined />} onClick={handleCopyJson}>
              Sao chép JSON
            </Button>
            <Button type="primary" onClick={() => setDetailModal(null)}>
              Đóng
            </Button>
          </Space>
        }
        width={820}
      >
        {detailModal && (
          <div style={{ maxHeight: 560, overflow: 'auto' }}>
            <Descriptions bordered column={2} size="small" style={{ marginBottom: 14 }}>
              <Descriptions.Item label="Thời gian">
                {dayjs(detailModal.changed_at).format('DD/MM/YYYY HH:mm:ss')}
              </Descriptions.Item>
              <Descriptions.Item label="Người thực hiện">
                <Tag color="blue" style={{ margin: 0 }}>{detailModal.changed_by}</Tag>
              </Descriptions.Item>
              <Descriptions.Item label="Hành động">
                <Tag color={getActionColor(detailModal.action)} style={{ margin: 0 }}>{detailModal.action}</Tag>
              </Descriptions.Item>
              <Descriptions.Item label="Bảng dữ liệu">
                {TABLE_LABEL_MAP[detailModal.table_name] || detailModal.table_name} ({detailModal.table_name})
              </Descriptions.Item>
              <Descriptions.Item label="ID bản ghi" span={2}>
                {detailModal.record_id || '—'}
              </Descriptions.Item>
            </Descriptions>

            <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 14 }}>
              <div>
                <div style={{ fontWeight: 700, marginBottom: 8, color: 'var(--hl-red)', fontSize: 12.5 }}>
                  Dữ liệu trước (Before)
                </div>
                <pre className="hl-audit-pre hl-audit-pre--before">
                  {formatAuditJson(detailModal.before_data)}
                </pre>
              </div>
              <div>
                <div style={{ fontWeight: 700, marginBottom: 8, color: 'var(--hl-green)', fontSize: 12.5 }}>
                  Dữ liệu sau (After)
                </div>
                <pre className="hl-audit-pre hl-audit-pre--after">
                  {formatAuditJson(detailModal.after_data)}
                </pre>
              </div>
            </div>

            {detailModal.notes && (
              <div style={{ marginTop: 14 }}>
                <div style={{ fontWeight: 700, marginBottom: 6, fontSize: 12.5 }}>Ghi chú thêm</div>
                <div className="hl-audit-note">{detailModal.notes}</div>
              </div>
            )}
          </div>
        )}
      </Modal>
    </div>
  );
}
