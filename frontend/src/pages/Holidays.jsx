import { useState, useMemo } from 'react';
import { Table, Button, Modal, Switch, Space, message, Tag, Popconfirm, Tooltip, DatePicker, Input } from 'antd';
import { PlusOutlined, DeleteOutlined, CalendarOutlined, ThunderboltOutlined, UserAddOutlined, EditOutlined, SearchOutlined } from '@ant-design/icons';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import dayjs from 'dayjs';
import api from '../api/client';
import useMonthStore from '../stores/monthStore';
import { PageHeader, FilterToolbar, normalizeSearchText } from '../components/Common/PageShell';
import HolidayExceptionsModal from '../components/Holidays/HolidayExceptionsModal';
import HolidayFormModal from '../components/Holidays/HolidayFormModal';

const typeColors = { national: 'red', company: 'blue', custom: 'orange' };
const typeLabels = { national: 'Lễ quốc gia', company: 'Công ty', custom: 'Tùy chỉnh' };

export default function Holidays() {
  const [genModal, setGenModal] = useState(false);
  const { monthKey, setMonthKey } = useMonthStore();
  const [search, setSearch] = useState('');
  const qc = useQueryClient();
  const [selectedHoliday, setSelectedHoliday] = useState(null);
  const [exceptionModalVisible, setExceptionModalVisible] = useState(false);
  const [formModalVisible, setFormModalVisible] = useState(false);

  const { data: holidays = [], isLoading } = useQuery({
    queryKey: ['holidays', monthKey],
    queryFn: () => api.get('/holidays', { params: { month_key: monthKey } }).then((r) => r.data),
  });

  const toggleMut = useMutation({
    mutationFn: (id) => api.patch(`/holidays/${id}/toggle`),
    onSuccess: (res) => {
      const h = res.data;
      message.success(h.is_active ? 'Đã bật nghỉ - không tính lương ngày này' : 'Đã mở lại - tính lương bình thường');
      qc.invalidateQueries(['holidays']);
      qc.invalidateQueries(['attendance']);
      qc.invalidateQueries(['overtime']);
      qc.invalidateQueries(['meal-allowance']);
    },
    onError: (e) => message.error(e.response?.data?.detail || 'Không thể cập nhật trạng thái ngày nghỉ'),
  });

  const delMut = useMutation({
    mutationFn: (id) => api.delete(`/holidays/${id}`),
    onSuccess: () => {
      message.success('Đã xóa ngày nghỉ thành công!');
      qc.invalidateQueries(['holidays']);
      qc.invalidateQueries(['attendance']);
      qc.invalidateQueries(['overtime']);
      qc.invalidateQueries(['meal-allowance']);
    },
    onError: (e) => message.error(e.response?.data?.detail || 'Không thể xóa ngày nghỉ'),
  });

  const genMut = useMutation({
    mutationFn: (month_key) => api.post('/holidays/generate-vn', { month_key }),
    onSuccess: (res) => {
      message.success(res.data.message);
      qc.invalidateQueries(['holidays']);
      qc.invalidateQueries(['attendance']);
      qc.invalidateQueries(['overtime']);
      qc.invalidateQueries(['meal-allowance']);
      setGenModal(false);
    },
    onError: (e) => message.error(e.response?.data?.detail || 'Lỗi'),
  });

  const handleEdit = (record) => {
    setSelectedHoliday(record);
    setFormModalVisible(true);
  };

  const columns = [
    {
      title: 'Ngày', dataIndex: 'holiday_date', width: 110,
      render: (d) => {
        const dd = dayjs(d);
        const dow = ['CN', 'T2', 'T3', 'T4', 'T5', 'T6', 'T7'][dd.day()];
        return <span><b>{dd.format('DD/MM/YYYY')}</b> <span style={{ color: '#9ba8bf', fontSize: 11 }}>({dow})</span></span>;
      },
    },
    { title: 'Tên ngày nghỉ', dataIndex: 'name', width: 180, render: (t) => <span style={{ fontWeight: 500 }}>{t}</span> },
    {
      title: 'Loại', dataIndex: 'holiday_type', width: 110,
      render: (t) => <Tag color={typeColors[t] || 'default'}>{typeLabels[t] || t}</Tag>,
    },
    {
      title: 'Thời lượng', dataIndex: 'duration', width: 110,
      render: (d) => d === 'half' ? <Tag color="orange">Nửa ngày</Tag> : <Tag color="blue">Cả ngày</Tag>,
    },
    {
      title: 'Phạm vi áp dụng', dataIndex: 'scope', width: 220,
      render: (s, r) => {
        if (s === 'department') {
          return <Tag color="geekblue">Bộ phận: {r.departments}</Tag>;
        }
        if (s === 'employee') {
          return <Tag color="purple">Cá nhân ({r.target_employee_ids?.length || 0} NV)</Tag>;
        }
        return <Tag color="cyan">Toàn công ty</Tag>;
      }
    },
    {
      title: 'Trạng thái', dataIndex: 'is_active', width: 110, align: 'center',
      render: (active, record) => (
        <Switch
          checked={active}
          onChange={() => toggleMut.mutate(record.id)}
          checkedChildren="Nghỉ"
          unCheckedChildren="Làm"
          style={{ background: active ? '#ef4444' : '#22c55e' }}
        />
      ),
    },
    {
      title: 'Hiệu lực', key: 'effect', width: 160,
      render: (_, r) => r.is_active
        ? <span style={{ color: '#ef4444', fontSize: 12 }}>{r.duration === 'half' ? 'Tính 8h công nếu đi làm' : 'Ko tính công & tiền ăn'}</span>
        : <span style={{ color: '#22c55e', fontSize: 12 }}>Tính lương bình thường</span>,
    },
    { title: 'Ghi chú', dataIndex: 'notes', ellipsis: true },
    {
      title: 'Thao tác', width: 130, fixed: 'right', align: 'center',
      render: (_, r) => (
        <Space size="middle">
          {r.is_active && (
            <Tooltip title="Nhân viên ngoại lệ đi làm">
              <Button 
                type="text" 
                size="small" 
                icon={<UserAddOutlined style={{ color: '#f59e0b', fontSize: '15px' }} />} 
                onClick={() => { setSelectedHoliday(r); setExceptionModalVisible(true); }} 
              />
            </Tooltip>
          )}
          <Tooltip title="Chỉnh sửa ngày nghỉ">
            <Button 
              type="text" 
              size="small" 
              icon={<EditOutlined style={{ color: '#1677ff', fontSize: '15px' }} />} 
              onClick={() => handleEdit(r)} 
            />
          </Tooltip>
          <Popconfirm title="Xóa ngày lễ này?" onConfirm={() => delMut.mutate(r.id)} okText="Xóa" cancelText="Hủy">
            <Button type="text" size="small" icon={<DeleteOutlined />} danger />
          </Popconfirm>
        </Space>
      ),
    },
  ];

  const activeCount = holidays.filter((h) => h.is_active).length;
  const filteredHolidays = useMemo(() => {
    const q = normalizeSearchText(search);
    if (!q) return holidays;
    return holidays.filter((h) => normalizeSearchText(`${h.name} ${h.notes || ''} ${h.departments || ''}`).includes(q));
  }, [holidays, search]);

  return (
    <div className="hl-page">
      <PageHeader
        title="Ngày OFF & Lễ"
        subtitle={`Tháng ${dayjs(monthKey).format('MM/YYYY')}: ${activeCount} ngày đang áp dụng nghỉ / ${holidays.length} tổng số`}
        extra={
          <>
            <Button icon={<ThunderboltOutlined />} onClick={() => setGenModal(true)}>
              Tạo lễ VN
            </Button>
            <Button type="primary" icon={<PlusOutlined />} onClick={() => { setSelectedHoliday(null); setFormModalVisible(true); }}>
              Thêm ngày nghỉ
            </Button>
          </>
        }
      />

      <FilterToolbar>
        <DatePicker
          picker="month"
          value={dayjs(monthKey)}
          onChange={(d) => d && setMonthKey(d.format('YYYY-MM'))}
          format="[Tháng] MM/YYYY"
          style={{ width: 155 }}
          allowClear={false}
        />
        <Input
          placeholder="Tìm tên ngày lễ, bộ phận, ghi chú..."
          prefix={<SearchOutlined style={{ color: 'var(--text-muted)' }} />}
          value={search}
          onChange={(e) => setSearch(e.target.value)}
          allowClear
          style={{ width: 250 }}
        />
      </FilterToolbar>

      <div className="hl-notice-bar">
        <span>
          <b>Lưu ý:</b> Khi ngày nghỉ <b>BẬT Nghỉ</b> (đỏ) = Áp dụng quy tắc nghỉ theo phạm vi cấu hình.
          Khi <b>TẮT Nghỉ</b> (xanh) = Đi làm bình thường, chấm công không bị ảnh hưởng.
        </span>
      </div>

      <div className="hl-surface-card">
        <Table columns={columns} dataSource={filteredHolidays} rowKey="id" loading={isLoading}
          size="small" pagination={false} scroll={{ x: 1000 }}
          locale={{ emptyText: 'Chưa có ngày lễ nào trong tháng này' }} />
      </div>

      {/* Holiday form modal for Create/Edit */}
      <HolidayFormModal
        visible={formModalVisible}
        onClose={() => { setFormModalVisible(false); setSelectedHoliday(null); }}
        holiday={selectedHoliday}
        onSaveSuccess={() => {
          qc.invalidateQueries(['holidays']);
          qc.invalidateQueries(['attendance']);
          qc.invalidateQueries(['overtime']);
          qc.invalidateQueries(['meal-allowance']);
        }}
      />

      {/* Generate VN holidays modal */}
      <Modal title={`Tạo ngày lễ tháng ${dayjs(monthKey).format('M/YYYY')}`} open={genModal} onCancel={() => setGenModal(false)}
        onOk={() => genMut.mutate(monthKey)} confirmLoading={genMut.isPending} okText="Tạo" cancelText="Hủy">
        <p style={{ marginBottom: 16, color: '#6b7a99' }}>
          Hệ thống sẽ tự động tìm và tạo các ngày lễ cố định của Việt Nam (nếu có) trong tháng <b>{dayjs(monthKey).format('M/YYYY')}</b> này. Các ngày lễ đã tồn tại sẽ được bỏ qua.
        </p>
      </Modal>

      <HolidayExceptionsModal
        visible={exceptionModalVisible}
        onClose={() => { setExceptionModalVisible(false); setSelectedHoliday(null); }}
        holiday={selectedHoliday}
        onSaveSuccess={() => {
          qc.invalidateQueries(['holidays']);
          qc.invalidateQueries(['attendance']);
          qc.invalidateQueries(['overtime']);
          qc.invalidateQueries(['meal-allowance']);
        }}
      />
    </div>
  );
}
