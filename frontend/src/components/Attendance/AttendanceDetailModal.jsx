import React from 'react';
import { Modal, Table, Row, Col, Typography } from 'antd';
import { 
  CalendarOutlined, 
  CheckCircleOutlined, 
  CloseCircleOutlined, 
  ClockCircleOutlined, 
  RiseOutlined, 
  WarningOutlined,
  UserOutlined
} from '@ant-design/icons';
import dayjs from 'dayjs';

const { Text, Title } = Typography;

export default function AttendanceDetailModal({ visible, onClose, data }) {
  if (!data) return null;

  // Tinh tong hop ca cho data
  const shiftSummary = {};
  data.days.forEach(cell => {
    if (cell.status === 'no_data') return;
    const key = cell.shift_code || (cell.status === 'absent' ? 'N' : '?');
    if (!shiftSummary[key]) {
      shiftSummary[key] = {
        code: key,
        name: cell.shift_name || (cell.status === 'absent' ? 'Nghi không phép' : ''),
        days: 0,
        hours: 0,
        ot: 0
      };
    }
    shiftSummary[key].days += 1;
    shiftSummary[key].hours += (cell.actual_hours || 0);
    shiftSummary[key].ot += (cell.ot_hours || 0);
  });

  const shiftSummaryData = Object.values(shiftSummary);

  const dayColumns = [
    { 
      title: 'Ngày', 
      dataIndex: 'work_date', 
      key: 'work_date', 
      width: 90,
      render: (text, record) => (
        <div className="date-cell">
          <span className="date-num">{dayjs(text).format('DD/MM')}</span>
          <span className={`date-dow ${record.dow === 'CN' ? 'is-sunday' : ''}`}>
            {record.dow}
          </span>
        </div>
      )
    },
    { 
      title: 'Ca', 
      dataIndex: 'shift_code', 
      key: 'shift_code', 
      width: 60,
      render: (code, record) => (
        <div className={`shift-tag ${record.status === 'absent' ? 'absent' : 'present'}`}>
          {code || (record.status === 'absent' ? 'N' : '-')}
        </div>
      )
    },
    { 
      title: 'Vào - Ra', 
      key: 'times', 
      width: 120,
      render: (_, r) => {
        if (r.status === 'absent') return <span className="status-absent">Vắng mặt</span>;
        const inTime = r.check_in ? dayjs(r.check_in).format('HH:mm') : '--:--';
        const outTime = r.check_out ? dayjs(r.check_out).format('HH:mm') : '--:--';
        return (
          <div className="time-range">
            <span className="time">{inTime}</span>
            <span className="arrow">→</span>
            <span className="time">{outTime}</span>
          </div>
        );
      }
    },
    { 
      title: 'Giờ làm', 
      dataIndex: 'actual_hours', 
      key: 'actual_hours', 
      width: 70, 
      align: 'center', 
      render: v => v > 0 ? <span className="hours-val">{v.toFixed(1)}</span> : <span className="empty-val">-</span>
    },
    { 
      title: 'Tăng ca', 
      dataIndex: 'ot_hours', 
      key: 'ot_hours', 
      width: 70, 
      align: 'center', 
      render: v => v > 0 ? <span className="ot-val">{v.toFixed(1)}</span> : <span className="empty-val">-</span>
    },
    { 
      title: 'Trạng thái', 
      dataIndex: 'notes', 
      key: 'notes',
      width: 250,
      render: (text, record) => {
        let statusClass = 'status-default';
        if (record.status === 'absent') statusClass = 'status-danger';
        if (record.status === 'forgot_scan') statusClass = 'status-warning';
        if (record.status === 'early_leave') statusClass = 'status-warning';
        return <span className={`note-text ${statusClass}`}>{text || '-'}</span>;
      }
    },
  ];

  return (
    <Modal
      title={
        <div className="modal-header-custom">
          <div className="user-info">
            <div className="avatar-mini">
              <UserOutlined />
            </div>
            <div>
              <Title level={4} style={{ margin: 0, color: 'var(--p-slate-900)', fontSize: 18 }}>
                Chi tiết chấm công: {data.full_name}
              </Title>
              <Text type="secondary" style={{ fontSize: 13 }}>
                Mã nhân viên: <span style={{ color: 'var(--p-blue)', fontWeight: 600 }}>{data.employee_code}</span>
              </Text>
            </div>
          </div>
        </div>
      }
      open={visible}
      onCancel={onClose}
      footer={null}
      width={1200}
      centered
      className="premium-modal"
      styles={{ body: { padding: '20px 24px 24px' } }}
    >
      <div className="stats-grid">
        <div className="stat-p-card">
          <div className="icon-box"><CalendarOutlined /></div>
          <div className="content">
            <div className="label">NGÀY CÔNG</div>
            <div className="value">{data.summary.total_present || 0}</div>
          </div>
        </div>
        <div className="stat-p-card blue">
          <div className="icon-box"><RiseOutlined /></div>
          <div className="content">
            <div className="label">GIỜ THỰC LÀM</div>
            <div className="value">{data.summary.total_hours?.toFixed(1) || 0}</div>
          </div>
        </div>
        <div className="stat-p-card orange">
          <div className="icon-box"><ClockCircleOutlined /></div>
          <div className="content">
            <div className="label">GIỜ TĂNG CA</div>
            <div className="value">{data.summary.total_ot?.toFixed(1) || 0}</div>
          </div>
        </div>
        <div className="stat-p-card red">
          <div className="icon-box"><CloseCircleOutlined /></div>
          <div className="content">
            <div className="label">VẮNG MẶT</div>
            <div className="value">{data.summary.total_absent || 0}</div>
          </div>
        </div>
        <div className="stat-p-card warning">
          <div className="icon-box"><WarningOutlined /></div>
          <div className="content">
            <div className="label">VỀ SỚM/QUÊN</div>
            <div className="value">{(data.summary.total_early_leave || 0) + (data.summary.total_forgot_scan || 0)}</div>
          </div>
        </div>
        <div className="stat-p-card green highlight">
          <div className="icon-box"><CheckCircleOutlined /></div>
          <div className="content">
            <div className="label">TỶ LỆ CHUYÊN CẦN</div>
            <div className="value">
                {data.summary.total_present > 0 
                    ? Math.round((data.summary.total_present / (data.summary.total_present + data.summary.total_absent)) * 100)
                    : 0}%
            </div>
          </div>
        </div>
      </div>

      <Row gutter={24} style={{ marginTop: 24 }}>
        <Col span={6}>
          <div className="section-title">
            <div className="dot blue" />
            TỔNG HỢP THEO CA
          </div>
          <Table
            dataSource={shiftSummaryData}
            rowKey="code"
            pagination={false}
            size="small"
            className="p-table-compact"
            columns={[
              { 
                title: 'Ca', 
                dataIndex: 'code', 
                key: 'code', 
                width: 60,
                render: v => <span style={{ fontWeight: 700, color: 'var(--p-slate-700)' }}>{v}</span>
              },
              { 
                title: 'Công', 
                dataIndex: 'days', 
                key: 'days', 
                width: 60, 
                align: 'center',
                render: v => <span style={{ fontWeight: 600 }}>{v}</span>
              },
              { 
                title: 'Giờ làm', 
                dataIndex: 'hours', 
                key: 'hours', 
                align: 'right', 
                render: v => <span style={{ fontWeight: 700, color: 'var(--p-blue)' }}>{v.toFixed(1)}h</span> 
              },
            ]}
          />
        </Col>
        <Col span={18}>
          <div className="section-title">
            <div className="dot green" />
            CHI TIẾT CHẤM CÔNG HẰNG NGÀY
          </div>
          <Table
            dataSource={data.days}
            rowKey="work_date"
            pagination={false}
            size="small"
            scroll={{ x: 'max-content', y: 500 }}
            columns={dayColumns}
            className="p-table-main"
            rowClassName={(record) => {
              if (record.status === 'absent') return 'row-p-absent';
              if (record.dow === 'CN') return 'row-p-sunday';
              return '';
            }}
          />
        </Col>
      </Row>

      <style>{`
        .premium-modal .ant-modal-content {
          border-radius: var(--radius-lg);
          overflow: hidden;
        }
        .premium-modal .modal-header-custom { padding-bottom: 10px; }
        .premium-modal .user-info { display: flex; align-items: center; gap: 14px; }
        .premium-modal .avatar-mini {
          width: 42px; height: 42px;
          background: var(--brand-primary-light);
          color: var(--brand-primary);
          border-radius: 10px;
          display: flex; align-items: center; justify-content: center;
          font-size: 19px;
          border: 1px solid var(--border-color);
        }
        .premium-modal .stats-grid {
          display: grid;
          grid-template-columns: repeat(6, minmax(0, 1fr));
          gap: 10px;
        }
        @media (max-width: 960px) {
          .premium-modal .stats-grid { grid-template-columns: repeat(3, minmax(0, 1fr)); }
        }
        @media (max-width: 600px) {
          .premium-modal .stats-grid { grid-template-columns: repeat(2, minmax(0, 1fr)); }
        }
        .premium-modal .stat-p-card {
          background: var(--bg-subtle);
          border: 1px solid var(--border-color);
          border-radius: var(--radius-md);
          padding: 11px 12px;
          display: flex; align-items: flex-start; gap: 10px;
          transition: border-color 0.14s ease;
        }
        .premium-modal .stat-p-card:hover { border-color: var(--brand-primary); }
        .premium-modal .stat-p-card .icon-box {
          width: 30px; height: 30px; border-radius: 8px;
          background: var(--bg-surface); color: var(--text-secondary);
          display: flex; align-items: center; justify-content: center;
          font-size: 15px; flex-shrink: 0;
        }
        .premium-modal .stat-p-card.blue .icon-box { background: var(--brand-primary-light); color: var(--brand-primary); }
        .premium-modal .stat-p-card.red .icon-box { background: var(--hl-red-light); color: var(--hl-red); }
        .premium-modal .stat-p-card.orange .icon-box { background: var(--hl-orange-light); color: var(--hl-orange); }
        .premium-modal .stat-p-card.warning .icon-box { background: var(--hl-orange-light); color: var(--hl-orange); }
        .premium-modal .stat-p-card.green .icon-box { background: var(--hl-green-light); color: var(--hl-green); }
        .premium-modal .stat-p-card.highlight {
          background: var(--brand-primary);
          border-color: var(--brand-primary);
        }
        .premium-modal .stat-p-card.highlight .icon-box { background: rgba(255,255,255,0.2); color: #fff; }
        .premium-modal .stat-p-card.highlight .label { color: rgba(255,255,255,0.85); }
        .premium-modal .stat-p-card.highlight .value { color: #fff; }
        .premium-modal .stat-p-card .label { font-size: 10px; font-weight: 700; color: var(--text-muted); margin-bottom: 3px; }
        .premium-modal .stat-p-card .value { font-size: 18px; font-weight: 800; color: var(--text-main); line-height: 1.1; font-variant-numeric: tabular-nums; }
        .premium-modal .section-title {
          font-size: 11.5px; font-weight: 800; color: var(--text-secondary);
          margin-bottom: 10px; display: flex; align-items: center; gap: 8px; letter-spacing: 0.04em;
        }
        .premium-modal .section-title .dot { width: 8px; height: 8px; border-radius: 50%; }
        .premium-modal .section-title .dot.blue { background: var(--brand-primary); box-shadow: 0 0 0 3px var(--brand-primary-light); }
        .premium-modal .section-title .dot.green { background: var(--hl-green); box-shadow: 0 0 0 3px var(--hl-green-light); }
        .premium-modal .row-p-absent > td { background: var(--hl-red-light) !important; }
        .premium-modal .row-p-sunday > td { background: var(--hl-orange-light) !important; }
        .premium-modal .date-cell { display: flex; flex-direction: column; }
        .premium-modal .date-num { font-weight: 700; color: var(--text-main); font-size: 12.5px; }
        .premium-modal .date-dow { font-size: 11px; color: var(--text-muted); font-weight: 600; }
        .premium-modal .date-dow.is-sunday { color: var(--hl-red); }
        .premium-modal .shift-tag { display: inline-block; padding: 1px 6px; border-radius: 5px; font-size: 10.5px; font-weight: 700; }
        .premium-modal .shift-tag.present { background: var(--brand-primary-light); color: var(--brand-primary); }
        .premium-modal .shift-tag.absent { background: var(--hl-red-light); color: var(--hl-red); }
        .premium-modal .time-range { display: flex; align-items: center; gap: 4px; font-size: 11.5px; font-variant-numeric: tabular-nums; }
        .premium-modal .time-range .time { font-weight: 600; color: var(--text-main); }
        .premium-modal .time-range .arrow { color: var(--text-muted); }
        .premium-modal .hours-val { font-weight: 700; color: var(--text-main); font-size: 12px; }
        .premium-modal .ot-val { font-weight: 700; color: var(--hl-orange); font-size: 12px; }
        .premium-modal .empty-val { color: var(--border-strong); }
        .premium-modal .status-absent { font-style: italic; color: var(--text-muted); font-size: 11px; }
        .premium-modal .note-text { font-size: 11px; font-weight: 500; display: block; max-width: 100%; word-break: break-word; line-height: 1.35; }
        .premium-modal .status-danger { color: var(--hl-red); }
        .premium-modal .status-warning { color: var(--hl-orange); }
        .premium-modal .status-default { color: var(--text-muted); }
      `}</style>
    </Modal>
  );
}
