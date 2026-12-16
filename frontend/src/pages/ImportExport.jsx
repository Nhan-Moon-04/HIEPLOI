import { useState } from 'react';
import { Upload, Button, message, Modal, Tag, Divider, Alert, DatePicker, Table, Radio } from 'antd';
import dayjs from 'dayjs';
import {
  UploadOutlined,
  DownloadOutlined,
  CloudUploadOutlined,
  DatabaseOutlined,
  ThunderboltOutlined,
  ClockCircleOutlined,
  DeleteOutlined,
  EyeOutlined,
  ExclamationCircleOutlined,
  CheckCircleOutlined,
  FileExcelOutlined,
  CloseOutlined,
  CalendarOutlined,
  LockOutlined,
  WarningOutlined,
} from '@ant-design/icons';
import { useMutation, useQueryClient } from '@tanstack/react-query';
import api from '../api/client';
import { PageHeader } from '../components/Common/PageShell';

const { RangePicker } = DatePicker;

const TABLE_LABELS = {
  departments: 'Bộ phận',
  shift_templates: 'Ca làm việc',
  company_holidays: 'Ngày nghỉ lễ',
  tax_brackets: 'Bậc thuế TNCN',
  employees: 'Hồ sơ nhân viên',
  app_users: 'Tài khoản người dùng',
  holiday_exceptions: 'Ngoại lệ ngày lễ',
  holiday_target_employees: 'Đối tượng ngày lễ',
  work_schedules: 'Lịch làm tùy chỉnh',
  attendance_logs: 'Nhật ký quẹt thẻ',
  attendance_daily: 'Dữ liệu chấm công',
  attendance_details: 'Chi tiết chấm công',
  meal_approvals: 'Duyệt tiền ăn',
  x_overtime_configs: 'Cấu hình tăng ca X',
  monthly_workday_configs: 'Công chuẩn tháng',
  monthly_salaries: 'Bảng tính lương tháng',
  payroll_payment_statuses: 'Trạng thái chi trả lương',
  advance_loans: 'Khoản tạm ứng / Vay',
  advance_payments: 'Lịch sử trả tạm ứng',
  union_members: 'Đoàn viên công đoàn',
  union_transactions: 'Thu/Chi công đoàn',
  union_events: 'Sự kiện công đoàn',
  union_event_members: 'Tham gia sự kiện',
  conversations: 'Cuộc hội thoại chat',
  conversation_members: 'Thành viên hội thoại',
  messages: 'Tin nhắn nội bộ',
  message_read_receipts: 'Trạng thái đọc tin nhắn',
  audit_logs: 'Nhật ký hệ thống',
};

const formatFileSize = (bytes) => {
  if (!bytes && bytes !== 0) return '';
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(2)} MB`;
};

const formatDateListOrRanges = (dates = [], ranges = []) => {
  if (!dates.length) return '–';
  if (dates.length <= 7) {
    return dates.map((d) => dayjs(d).format('DD/MM')).join(', ');
  }
  return (ranges || [])
    .map((r) => (r.from === r.to ? dayjs(r.from).format('DD/MM') : `${dayjs(r.from).format('DD/MM')} – ${dayjs(r.to).format('DD/MM')}`))
    .join(', ');
};

export default function ImportExport() {
  const queryClient = useQueryClient();
  const [selectedFile, setSelectedFile] = useState(null);
  const [attPreview, setAttPreview] = useState(null);
  const [importResult, setImportResult] = useState(null);
  const [restoreResult, setRestoreResult] = useState(null);
  const [pendingRestoreFile, setPendingRestoreFile] = useState(null);
  const [restoreMode, setRestoreMode] = useState('replace');
  const [otRange, setOtRange] = useState([dayjs().startOf('month'), dayjs()]);
  const [previewData, setPreviewData] = useState(null);
  const [previewLoading, setPreviewLoading] = useState(false);
  const [deleteLoading, setDeleteLoading] = useState(false);
  const [backupLoading, setBackupLoading] = useState(false);

  // Step 1: Preview file to detect months, exact dates, duplicates, and locked months
  const previewAttMut = useMutation({
    mutationFn: (file) => {
      const fd = new FormData();
      fd.append('file', file);
      return api.post('/import-export/attendance/preview', fd, {
        headers: { 'Content-Type': 'multipart/form-data' },
        timeout: 60000,
      });
    },
    onSuccess: (res) => {
      setAttPreview(res.data);
    },
    onError: (e) => {
      message.error(e.response?.data?.detail || 'Không thể đọc dữ liệu file chấm công');
    },
  });

  // Step 2: Confirm & execute import (overwriting only detected dates, keeping shifts & OT untouched)
  const importAtt = useMutation({
    mutationFn: ({ file, confirmOverwrite }) => {
      const fd = new FormData();
      fd.append('file', file);
      fd.append('confirm_overwrite', confirmOverwrite ? 'true' : 'false');
      return api.post('/import-export/attendance', fd, {
        headers: { 'Content-Type': 'multipart/form-data' },
        timeout: 90000,
      });
    },
    onSuccess: (res) => {
      message.success(res.data.message);
      setImportResult(res.data);
      setAttPreview(null);
      setSelectedFile(null);
      queryClient.invalidateQueries({ queryKey: ['attendance'] });
      queryClient.invalidateQueries({ queryKey: ['attendance-range'] });
    },
    onError: (e) => message.error(e.response?.data?.detail || 'Lỗi import chấm công'),
  });

  const handleStartPreview = () => {
    if (!selectedFile) {
      message.warning('Vui lòng chọn file chấm công trước khi bấm Import');
      return;
    }
    previewAttMut.mutate(selectedFile);
  };

  const handleConfirmImport = () => {
    if (!selectedFile || !attPreview) return;
    if (attPreview.locked_months?.length > 0) return;
    importAtt.mutate({
      file: selectedFile,
      confirmOverwrite: Boolean(attPreview.has_duplicates),
    });
  };

  const restoreMut = useMutation({
    mutationFn: ({ file, mode }) => {
      const fd = new FormData();
      fd.append('file', file);
      fd.append('mode', mode || 'replace');
      return api.post('/import-export/restore', fd, {
        headers: { 'Content-Type': 'multipart/form-data' },
        timeout: 300000,
      });
    },
    onSuccess: (res) => {
      message.success(res.data.message);
      setRestoreResult(res.data);
      setPendingRestoreFile(null);
      queryClient.invalidateQueries();
    },
    onError: (e) => message.error(e.response?.data?.detail || 'Lỗi restore'),
  });

  const handleBackup = async () => {
    setBackupLoading(true);
    try {
      const res = await api.get('/import-export/backup', { responseType: 'blob', timeout: 120000 });
      const url = window.URL.createObjectURL(new Blob([res.data]));
      const link = document.createElement('a');
      link.href = url;
      const cd = res.headers['content-disposition'] || '';
      const matched = cd.match(/filename="?([^";]+)"?/i);
      const filename = matched ? matched[1] : `hieploi_backup_${dayjs().format('YYYYMMDD_HHmm')}.json`;
      link.setAttribute('download', filename);
      document.body.appendChild(link);
      link.click();
      link.remove();
      setTimeout(() => window.URL.revokeObjectURL(url), 10000);
      message.success('Đã tải tệp sao lưu thành công');
    } catch (e) {
      message.error(e.response?.data?.detail || 'Lỗi khi sao lưu dữ liệu');
    } finally {
      setBackupLoading(false);
    }
  };

  const handlePreviewOT = async () => {
    if (!otRange[0] || !otRange[1]) return;
    setPreviewLoading(true);
    try {
      const res = await api.get('/schedules/x-overtime/range-preview', {
        params: { start_date: otRange[0].format('YYYY-MM-DD'), end_date: otRange[1].format('YYYY-MM-DD') },
      });
      setPreviewData(res.data);
    } catch (e) {
      message.error(e.response?.data?.detail || 'Lỗi khi tải dữ liệu tăng ca');
    } finally {
      setPreviewLoading(false);
    }
  };

  const handleDeleteOTRange = () => {
    if (!previewData || previewData.count === 0) {
      message.info('Không có config tăng ca nào trong khoảng này');
      return;
    }
    Modal.confirm({
      title: `Xóa ${previewData.count} config tăng ca X?`,
      icon: <ExclamationCircleOutlined style={{ color: 'var(--hl-red)' }} />,
      content: (
        <div style={{ marginTop: 8 }}>
          <div style={{ color: 'var(--text-secondary)', fontSize: 13, marginBottom: 8 }}>
            Từ <b>{otRange[0]?.format('DD/MM/YYYY')}</b> đến <b>{otRange[1]?.format('DD/MM/YYYY')}</b>
          </div>
          <Alert
            type="warning" showIcon
            title="Hành động này không thể hoàn tác. Chỉ xóa config tăng ca, KHÔNG xóa dữ liệu chấm công."
            style={{ fontSize: 12 }}
          />
        </div>
      ),
      okText: `Xóa ${previewData.count} config`,
      okType: 'danger',
      cancelText: 'Hủy',
      onOk: async () => {
        setDeleteLoading(true);
        try {
          const res = await api.delete('/schedules/x-overtime/range', {
            params: { start_date: otRange[0].format('YYYY-MM-DD'), end_date: otRange[1].format('YYYY-MM-DD') },
          });
          message.success(res.data.message);
          setPreviewData(null);
        } catch (e) {
          message.error(e.response?.data?.detail || 'Lỗi khi xóa cấu hình tăng ca');
        } finally {
          setDeleteLoading(false);
        }
      },
    });
  };

  const previewColumns = [
    { title: 'Ngày', dataIndex: 'work_date', key: 'date', width: 120, render: (v) => dayjs(v).format('DD/MM/YYYY') },
    { title: 'NV ID', dataIndex: 'employee_id', key: 'emp', width: 80 },
    { title: 'Giờ OT', dataIndex: 'ot_hours', key: 'ot', width: 100, render: (v) => v > 0 ? <Tag color="orange">{v}h</Tag> : '–' },
    { title: 'Số bữa OT', dataIndex: 'meal_count', key: 'meal', width: 100, render: (v) => v > 0 ? <Tag color="green">{v} bữa</Tag> : '–' },
  ];

  const hasLockedMonths = (attPreview?.locked_months?.length || 0) > 0;

  return (
    <div className="hl-page">
      <PageHeader
        title="Import / Export & Sao lưu"
        subtitle="Nhập dữ liệu máy chấm công, sao lưu / khôi phục toàn bộ cơ sở dữ liệu và dọn cấu hình tăng ca"
        prefix={<DatabaseOutlined style={{ color: 'var(--brand-primary)', fontSize: 18 }} />}
      />

      {/* Top 2-column grid */}
      <div className="ie-grid-2">

        {/* ── Import chấm công (Tự động nhận diện nhiều tháng/ngày) ── */}
        <div className="ed-section">
          <div className="ed-section-title">
            <ClockCircleOutlined style={{ color: 'var(--brand-primary)', marginRight: 7 }} />
            Import Chấm Công
          </div>
          <div className="ie-section-body">
            <p className="ie-desc">
              Upload file từ máy chấm công — không cần chọn tháng trước. Hệ thống tự động:
            </p>
            <ul className="ie-list">
              <li>Nhận diện đúng tất cả tháng &amp; ngày có trong file (hỗ trợ cả file xuyên nhiều tháng)</li>
              <li>Hiển thị tháng/ngày &amp; cảnh báo ngày trùng để bạn xác nhận trước khi ghi đè</li>
              <li>Chỉ cập nhật giờ quẹt thẻ — <b>không ảnh hưởng ca làm việc hay cấu hình tăng ca</b></li>
            </ul>

            <Alert
              type="info"
              showIcon
              title="Định dạng: Mã NV | Tên | Bộ phận | Thời gian scan (.xlsx, .xls hoặc .csv)"
              style={{ marginBottom: 14, fontSize: 11.5 }}
            />

            {/* Step 1: Select file */}
            {!selectedFile ? (
              <Upload.Dragger
                accept=".xlsx,.xls,.csv"
                showUploadList={false}
                multiple={false}
                beforeUpload={(file) => {
                  setSelectedFile(file);
                  setImportResult(null);
                  return false;
                }}
                className="ie-dropzone"
              >
                <p style={{ marginBottom: 6 }}>
                  <UploadOutlined style={{ fontSize: 22, color: 'var(--brand-primary)' }} />
                </p>
                <p className="ie-dropzone-title">Kéo thả file vào đây hoặc bấm để chọn file</p>
                <p className="ie-dropzone-sub">Hỗ trợ .xlsx, .xls, .csv từ máy chấm công</p>
              </Upload.Dragger>
            ) : (
              <div className="ie-selected-file">
                <div className="ie-selected-file-info">
                  <FileExcelOutlined className="ie-selected-file-icon" />
                  <div className="ie-selected-file-meta">
                    <div className="ie-selected-file-name" title={selectedFile.name}>
                      {selectedFile.name}
                    </div>
                    <div className="ie-selected-file-size">{formatFileSize(selectedFile.size)}</div>
                  </div>
                </div>
                <div className="ie-selected-file-actions">
                  <Upload
                    accept=".xlsx,.xls,.csv"
                    showUploadList={false}
                    beforeUpload={(file) => {
                      setSelectedFile(file);
                      setImportResult(null);
                      return false;
                    }}
                  >
                    <Button size="small">Đổi file</Button>
                  </Upload>
                  <Button
                    size="small"
                    type="text"
                    icon={<CloseOutlined />}
                    aria-label="Xóa file đã chọn"
                    onClick={() => setSelectedFile(null)}
                  />
                </div>
              </div>
            )}

            {/* Step 2: Click Import to scan & confirm */}
            <Button
              type="primary"
              icon={<UploadOutlined />}
              loading={previewAttMut.isPending}
              disabled={!selectedFile}
              onClick={handleStartPreview}
              size="large"
              block
              style={{ marginTop: 12, borderRadius: 8 }}
            >
              {previewAttMut.isPending ? 'Đang kiểm tra ngày trong file…' : 'Import chấm công'}
            </Button>

            {importResult && (
              <div className="ie-result ie-result--green">
                <div className="ie-result-title">
                  <CheckCircleOutlined /> Kết quả import
                </div>
                <div className="ie-result-rows">
                  <div>File: <b>{importResult.filename}</b></div>
                  {importResult.date_from && importResult.date_to && (
                    <div>
                      Khoảng ngày: <b>{dayjs(importResult.date_from).format('DD/MM/YYYY')} – {dayjs(importResult.date_to).format('DD/MM/YYYY')}</b>
                      {' '}({importResult.total_days} ngày)
                    </div>
                  )}
                  {importResult.months?.length > 0 && (
                    <div style={{ display: 'flex', flexWrap: 'wrap', gap: 4, alignItems: 'center', margin: '2px 0' }}>
                      <span>Tháng đã nhập:</span>
                      {importResult.months.map((m) => (
                        <Tag key={m.month_key} color="blue" style={{ margin: 0 }}>
                          T{dayjs(`${m.month_key}-01`).format('MM/YYYY')} ({m.days_count} ngày)
                        </Tag>
                      ))}
                    </div>
                  )}
                  <div>Tổng dòng quẹt thẻ: <b>{importResult.total_raw_rows}</b> · NV xử lý: <b>{importResult.employees_processed}</b></div>
                  <div style={{ display: 'flex', gap: 8, marginTop: 2 }}>
                    <span>Mới thêm: <Tag color="green" style={{ margin: 0 }}>{importResult.days_created}</Tag></span>
                    <span>Ghi đè: <Tag color="orange" style={{ margin: 0 }}>{importResult.days_updated}</Tag></span>
                  </div>
                  {importResult.skipped_employees?.length > 0 && (
                    <div style={{ color: 'var(--hl-orange)', marginTop: 4 }}>
                      NV không nhận diện: {importResult.skipped_employees.join(', ')}
                    </div>
                  )}
                </div>
              </div>
            )}
          </div>
        </div>

        {/* ── Backup & Restore ── */}
        <div className="ed-section">
          <div className="ed-section-title">
            <DatabaseOutlined style={{ color: 'var(--hl-purple)', marginRight: 7 }} />
            Backup &amp; Restore
          </div>
          <div className="ie-section-body">
            <p className="ie-desc">
              Sao lưu toàn bộ dữ liệu (nhân viên, ca, lịch làm, chấm công, ngày lễ) thành file JSON.
              Restore sẽ khôi phục dữ liệu từ file backup.
            </p>

            <div className="ie-action-stack">
              <Button
                type="primary"
                icon={<DownloadOutlined />}
                loading={backupLoading}
                onClick={handleBackup}
                size="large" block
                style={{ borderRadius: 8 }}
              >
                {backupLoading ? 'Đang tạo tệp sao lưu...' : 'Tải Backup (.json)'}
              </Button>

              <Divider style={{ margin: '10px 0', fontSize: 11, color: 'var(--text-muted)' }}>hoặc</Divider>

              <Upload
                accept=".json"
                showUploadList={false}
                beforeUpload={(file) => {
                  setRestoreMode('replace');
                  setPendingRestoreFile(file);
                  return false;
                }}
              >
                <Button icon={<CloudUploadOutlined />} loading={restoreMut.isPending} size="large" block style={{ borderRadius: 8 }}>
                  Restore từ Backup (.json)
                </Button>
              </Upload>
            </div>

            {restoreResult && (
              <div className="ie-result ie-result--purple">
                <div className="ie-result-title">
                  <CheckCircleOutlined /> Kết quả Khôi phục dữ liệu (Restore)
                </div>
                <div className="ie-result-rows">
                  <div style={{ marginBottom: 6 }}>
                    Thời gian Backup: <b>{restoreResult.backup_date ? dayjs(restoreResult.backup_date).format('DD/MM/YYYY HH:mm:ss') : 'N/A'}</b>
                    {restoreResult.total_records !== undefined && (
                      <span style={{ marginLeft: 12 }}>
                        Tổng bản ghi khôi phục: <Tag color="purple" style={{ fontWeight: 700 }}>{restoreResult.total_records}</Tag>
                      </span>
                    )}
                  </div>
                  {restoreResult.restored && Object.keys(restoreResult.restored).length > 0 ? (
                    <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '4px 12px', marginTop: 8, fontSize: 12 }}>
                      {Object.entries(restoreResult.restored).map(([k, v]) => (
                        <div key={k} style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                          <span>• {TABLE_LABELS[k] || k}:</span>
                          <Tag color="purple" style={{ margin: 0, fontWeight: 600 }}>+{v}</Tag>
                        </div>
                      ))}
                    </div>
                  ) : (
                    <div style={{ color: 'var(--text-muted)', fontSize: 12, marginTop: 4 }}>
                      Dữ liệu trong file đã tồn tại đầy đủ trong hệ thống (0 bản ghi mới).
                    </div>
                  )}
                </div>
              </div>
            )}
          </div>
        </div>
      </div>

      {/* ── X Overtime Management ── */}
      <div className="ed-section">
        <div className="ed-section-title">
          <ThunderboltOutlined style={{ color: 'var(--hl-orange)', marginRight: 7 }} />
          Quản lý Config Tăng Ca X
          <span className="ie-section-sub">— Xem &amp; xóa có chọn lọc theo khoảng ngày</span>
        </div>
        <div className="ie-section-body">
          <Alert
            type="info" showIcon
            title="Chỉ xóa config tăng ca X (giờ ra, giờ OT, số bữa OT đã nhập). KHÔNG ảnh hưởng dữ liệu chấm công bình thường."
            style={{ marginBottom: 16, fontSize: 12 }}
          />

          <div className="ie-ot-bar">
            <div className="ie-ot-range">
              <div className="ie-field-label">Khoảng ngày:</div>
              <RangePicker
                value={otRange}
                onChange={(dates) => { if (dates) { setOtRange(dates); setPreviewData(null); } }}
                format="DD/MM/YYYY"
                style={{ width: '100%' }}
                allowClear={false}
                size="middle"
              />
            </div>
            <Button
              icon={<EyeOutlined />}
              onClick={handlePreviewOT}
              loading={previewLoading}
              size="middle"
              style={{ alignSelf: 'flex-end' }}
            >
              Xem trước
            </Button>
          </div>

          {previewData !== null && (
            <div style={{ marginTop: 16 }}>
              <div className="ie-preview-header">
                <div>
                  Tìm thấy&nbsp;
                  <Tag color={previewData.count > 0 ? 'orange' : 'default'} style={{ fontSize: 13 }}>
                    {previewData.count} config tăng ca
                  </Tag>
                  &nbsp;từ <b>{dayjs(previewData.start_date).format('DD/MM/YYYY')}</b> đến&nbsp;
                  <b>{dayjs(previewData.end_date).format('DD/MM/YYYY')}</b>
                </div>
                {previewData.count > 0 && (
                  <Button danger icon={<DeleteOutlined />} loading={deleteLoading} onClick={handleDeleteOTRange}>
                    Xóa {previewData.count} config này
                  </Button>
                )}
              </div>

              {previewData.count > 0 ? (
                <Table
                  dataSource={previewData.items}
                  columns={previewColumns}
                  rowKey={(r) => `${r.employee_id}_${r.work_date}`}
                  size="small"
                  pagination={{ pageSize: 10, showSizeChanger: false }}
                  scroll={{ y: 260 }}
                />
              ) : (
                <div className="ie-empty-state">
                  ✓ Không có config tăng ca nào trong khoảng ngày này
                </div>
              )}
            </div>
          )}
        </div>
      </div>

      {/* ── MODAL XÁC NHẬN IMPORT CHẤM CÔNG ── */}
      <Modal
        open={!!attPreview}
        onCancel={() => !importAtt.isPending && setAttPreview(null)}
        title={
          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <CalendarOutlined style={{ color: 'var(--brand-primary)' }} />
            <span>Xác nhận dữ liệu Import chấm công</span>
          </div>
        }
        width={620}
        centered
        mask={{ closable: !importAtt.isPending }}
        footer={[
          <Button key="cancel" disabled={importAtt.isPending} onClick={() => setAttPreview(null)}>
            Hủy
          </Button>,
          <Button
            key="confirm"
            type="primary"
            danger={Boolean(!hasLockedMonths && attPreview?.has_duplicates)}
            loading={importAtt.isPending}
            disabled={hasLockedMonths}
            onClick={handleConfirmImport}
          >
            {attPreview?.has_duplicates ? 'Đồng ý ghi đè & Import' : 'Đồng ý Import'}
          </Button>,
        ]}
      >
        {attPreview && (
          <div className="ie-confirm-body">
            {/* Overview bar */}
            <div className="ie-confirm-meta">
              <div>
                <div className="ie-confirm-file">{attPreview.filename}</div>
                <div className="ie-confirm-sub">
                  Từ <b>{dayjs(attPreview.date_from).format('DD/MM/YYYY')}</b> đến{' '}
                  <b>{dayjs(attPreview.date_to).format('DD/MM/YYYY')}</b> ·{' '}
                  <b>{attPreview.total_days} ngày</b> ·{' '}
                  <b>{attPreview.employees_count} nhân viên</b> ·{' '}
                  <b>{attPreview.total_raw_rows.toLocaleString()} dòng quẹt</b>
                </div>
              </div>
            </div>

            {/* Detected months & exact dates */}
            <div className="ie-confirm-section-label">
              Tháng &amp; ngày phát hiện trong file ({attPreview.months?.length || 0} tháng)
            </div>
            <div className="ie-confirm-months">
              {(attPreview.months || []).map((m) => (
                <div
                  key={m.month_key}
                  className={`ie-month-card ${
                    m.is_locked
                      ? 'ie-month-card--locked'
                      : m.existing_days_count > 0
                        ? 'ie-month-card--dup'
                        : ''
                  }`}
                >
                  <div className="ie-month-card-top">
                    <div className="ie-month-card-title">
                      Tháng {dayjs(`${m.month_key}-01`).format('MM/YYYY')}
                      <span className="ie-month-card-days">({m.days_count} ngày)</span>
                    </div>
                    {m.is_locked ? (
                      <Tag color="red" icon={<LockOutlined />} style={{ margin: 0 }}>
                        Đã chốt sổ
                      </Tag>
                    ) : m.existing_days_count > 0 ? (
                      <Tag color="orange" icon={<WarningOutlined />} style={{ margin: 0 }}>
                        Trùng {m.existing_days_count} ngày · Sẽ ghi đè
                      </Tag>
                    ) : (
                      <Tag color="green" style={{ margin: 0 }}>
                        Dữ liệu mới
                      </Tag>
                    )}
                  </div>

                  <div className="ie-month-card-dates">
                    Ngày trong file: <b>{formatDateListOrRanges(m.dates, m.date_ranges)}</b>
                  </div>

                  {m.existing_days_count > 0 && (
                    <div className="ie-month-card-dup-note">
                      Trùng dữ liệu ({m.existing_records_count} bản ghi):{' '}
                      <b>{formatDateListOrRanges(m.existing_dates, m.existing_date_ranges)}</b>
                      {m.new_days_count > 0 && (
                        <span> · Thêm mới {m.new_days_count} ngày chưa có</span>
                      )}
                    </div>
                  )}
                </div>
              ))}
            </div>

            {attPreview.new_employees?.length > 0 && (
              <div className="ie-confirm-new-emps">
                Phát hiện <b>{attPreview.new_employees.length} nhân viên mới</b> chưa có trong hệ thống:{' '}
                {attPreview.new_employees
                  .slice(0, 6)
                  .map((e) => `#${e.employee_code}${e.full_name ? ` (${e.full_name})` : ''}`)
                  .join(', ')}
                {attPreview.new_employees.length > 6 ? ` và ${attPreview.new_employees.length - 6} người khác…` : ''}
              </div>
            )}

            {/* Status alert: locked / duplicate / safe */}
            {hasLockedMonths ? (
              <Alert
                type="error"
                showIcon
                title={`Không thể import vì tháng ${attPreview.locked_months
                  .map((mk) => dayjs(`${mk}-01`).format('MM/YYYY'))
                  .join(', ')} đã bị chốt sổ`}
                description="Vui lòng mở khóa tháng tương ứng trong mục Lương trước khi import lại."
              />
            ) : attPreview.has_duplicates ? (
              <Alert
                type="warning"
                showIcon
                title={`Trùng dữ liệu chấm công ở ${attPreview.duplicate_dates.length} ngày (${attPreview.duplicate_records_count} bản ghi)`}
                description="Khi bấm “Đồng ý ghi đè & Import”, hệ thống sẽ ghi đè dữ liệu quẹt thẻ của các ngày trùng và thêm mới các ngày chưa có. Ca làm việc (phân ca) và cấu hình tăng ca sẽ được giữ nguyên, không bị ảnh hưởng."
              />
            ) : (
              <Alert
                type="info"
                showIcon
                title="Dữ liệu hợp lệ — không có ngày trùng lặp"
                description="Hệ thống sẽ thêm dữ liệu quẹt thẻ vào đúng các tháng & ngày nêu trên. Ca làm việc và cấu hình tăng ca không bị ảnh hưởng."
              />
            )}
          </div>
        )}
      </Modal>
      {/* ── MODAL XÁC NHẬN RESTORE BACKUP ── */}
      <Modal
        open={!!pendingRestoreFile}
        onCancel={() => !restoreMut.isPending && setPendingRestoreFile(null)}
        title={
          <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <DatabaseOutlined style={{ color: 'var(--hl-purple)' }} />
            <span>Xác nhận khôi phục dữ liệu (Restore)</span>
          </div>
        }
        width={540}
        centered
        mask={{ closable: !restoreMut.isPending }}
        footer={[
          <Button key="cancel" disabled={restoreMut.isPending} onClick={() => setPendingRestoreFile(null)}>
            Hủy
          </Button>,
          <Button
            key="confirm"
            type="primary"
            danger={restoreMode === 'replace'}
            loading={restoreMut.isPending}
            onClick={() => restoreMut.mutate({ file: pendingRestoreFile, mode: restoreMode })}
          >
            {restoreMode === 'replace' ? 'Ghi đè & Khôi phục toàn bộ' : 'Thêm dữ liệu còn thiếu'}
          </Button>,
        ]}
      >
        {pendingRestoreFile && (
          <div style={{ display: 'flex', flexDirection: 'column', gap: 14, marginTop: 8 }}>
            <div style={{ fontSize: 13 }}>
              File backup: <b>{pendingRestoreFile.name}</b>{' '}
              <span style={{ color: 'var(--text-muted)' }}>({formatFileSize(pendingRestoreFile.size)})</span>
            </div>

            <Radio.Group
              value={restoreMode}
              onChange={(e) => setRestoreMode(e.target.value)}
              disabled={restoreMut.isPending}
              style={{ display: 'flex', flexDirection: 'column', gap: 10 }}
            >
              <Radio value="replace" style={{ alignItems: 'flex-start' }}>
                <div>
                  <div style={{ fontWeight: 600 }}>
                    Ghi đè toàn bộ dữ liệu <Tag color="orange" style={{ marginLeft: 4 }}>Khuyên dùng</Tag>
                  </div>
                  <div style={{ fontSize: 12, color: 'var(--text-muted)', marginTop: 2 }}>
                    Xóa dữ liệu cũ (ca làm, nhân viên, lịch làm, chấm công, lương, công đoàn...) và khôi phục chính xác 100% theo file backup. Tài khoản đăng nhập được cập nhật mà không làm mất phiên hiện tại.
                  </div>
                </div>
              </Radio>
              <Radio value="merge" style={{ alignItems: 'flex-start' }}>
                <div>
                  <div style={{ fontWeight: 600 }}>Chỉ thêm dữ liệu còn thiếu (Merge)</div>
                  <div style={{ fontSize: 12, color: 'var(--text-muted)', marginTop: 2 }}>
                    Giữ nguyên toàn bộ dữ liệu hiện có trên máy chủ, chỉ chèn thêm các bản ghi chưa tồn tại.
                  </div>
                </div>
              </Radio>
            </Radio.Group>

            {restoreMode === 'replace' && (
              <Alert
                type="warning"
                showIcon
                title="Toàn bộ dữ liệu nghiệp vụ hiện tại trên máy chủ sẽ được thay thế bằng dữ liệu trong file backup (chạy trong 1 transaction — nếu có lỗi sẽ tự động hoàn tác)."
                style={{ fontSize: 12 }}
              />
            )}
          </div>
        )}
      </Modal>
    </div>
  );
}
