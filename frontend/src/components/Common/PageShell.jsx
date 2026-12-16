import React from 'react';

/**
 * Chuẩn hóa chuỗi tiếng Việt không dấu, chữ thường để tìm kiếm nhanh & chính xác
 */
export function normalizeSearchText(str = '') {
  return String(str || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/đ/g, 'd')
    .replace(/Đ/g, 'D')
    .toLowerCase()
    .trim();
}

export function PageHeader({ title, subtitle, chips, extra, prefix }) {
  return (
    <div className="hl-header">
      <div className="hl-header-left">
        <div className="hl-header-title-row">
          {prefix}
          <h2 className="hl-header-title">{title}</h2>
          {chips && <div className="hl-header-chips">{chips}</div>}
        </div>
        {subtitle && <div className="hl-header-sub">{subtitle}</div>}
      </div>
      {extra && <div className="hl-header-actions">{extra}</div>}
    </div>
  );
}

export function FilterToolbar({ children, right }) {
  return (
    <div className="hl-toolbar">
      <div className="hl-toolbar-group">{children}</div>
      {right && <div className="hl-toolbar-group">{right}</div>}
    </div>
  );
}

export function KpiGrid({ cols = 4, children, style }) {
  return (
    <div className="hl-kpi-grid" style={{ '--kpi-cols': cols, ...style }}>
      {children}
    </div>
  );
}

export function KpiCard({ label, value, sub, icon, tone = 'blue', onClick }) {
  return (
    <div
      className={`hl-kpi-card hl-kpi-card--${tone}`}
      onClick={onClick}
      style={onClick ? { cursor: 'pointer' } : undefined}
    >
      <div className="hl-kpi-body">
        <span className="hl-kpi-label">{label}</span>
        <span className="hl-kpi-value">{value}</span>
        {sub && <span className="hl-kpi-sub">{sub}</span>}
      </div>
      {icon && <div className="hl-kpi-icon">{icon}</div>}
    </div>
  );
}

export function QuickFilterPills({ options = [], value, onChange }) {
  return (
    <div className="hl-pill-group" role="group">
      {options.map((opt) => {
        const active = value === opt.value;
        return (
          <button
            key={opt.value}
            type="button"
            className={`hl-pill${active ? ' hl-pill--active' : ''}`}
            onClick={() => onChange(opt.value)}
          >
            {opt.icon}
            <span>{opt.label}</span>
            {opt.count !== undefined && <span className="hl-pill-count">{opt.count}</span>}
          </button>
        );
      })}
    </div>
  );
}
