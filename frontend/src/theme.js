import { theme } from 'antd';

export function getThemeConfig(mode = 'light', primaryColor = '#154d86') {
  const isLight = mode === 'light';
  const effectivePrimary = isLight ? (primaryColor || '#154d86') : (primaryColor === '#154d86' || primaryColor === '#4361ee' ? '#58aaf0' : primaryColor);

  return {
    algorithm: isLight ? theme.defaultAlgorithm : theme.darkAlgorithm,
    token: {
      colorPrimary: effectivePrimary,
      colorBgContainer: isLight ? '#ffffff' : '#111b2e',
      colorBgElevated: isLight ? '#ffffff' : '#162338',
      colorBgLayout: isLight ? '#eef2f6' : '#0b1220',
      colorBorder: isLight ? '#dbe2eb' : '#22324b',
      colorBorderSecondary: isLight ? '#e8eef5' : '#1b2940',
      colorText: isLight ? '#111827' : '#f1f5f9',
      colorTextSecondary: isLight ? '#374151' : '#cbd5e1',
      colorTextTertiary: isLight ? '#4b5563' : '#93a6be',
      borderRadius: 6,
      borderRadiusLG: 8,
      borderRadiusSM: 4,
      fontFamily: "'Inter', -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif",
      fontSize: 13,
      colorSuccess: isLight ? '#0d736b' : '#2dd4bf',
      colorSuccessBg: isLight ? '#e9f6f4' : 'rgba(45, 212, 191, 0.14)',
      colorSuccessBorder: isLight ? '#99e2d8' : 'rgba(45, 212, 191, 0.36)',
      colorWarning: isLight ? '#b45309' : '#f59e0b',
      colorWarningBg: isLight ? '#fef6e7' : 'rgba(245, 158, 11, 0.14)',
      colorWarningBorder: isLight ? '#fcd38d' : 'rgba(245, 158, 11, 0.36)',
      colorError: isLight ? '#be123c' : '#fb7185',
      colorErrorBg: isLight ? '#fdf0f3' : 'rgba(251, 113, 133, 0.14)',
      colorErrorBorder: isLight ? '#fda4af' : 'rgba(251, 113, 133, 0.36)',
      colorInfo: effectivePrimary,
      controlHeight: 32,
      controlHeightSM: 27,
      controlHeightLG: 40,
      wireframe: false,
    },
    components: {
      Table: {
        headerBg: isLight ? '#f6f8fb' : '#162338',
        headerColor: isLight ? '#374151' : '#cbd5e1',
        rowHoverBg: isLight ? '#f3f6fa' : '#17253b',
        rowSelectedBg: isLight ? '#e8f1fb' : '#182e4c',
        borderColor: isLight ? '#dbe2eb' : '#22324b',
        cellPaddingBlock: 8,
        cellPaddingInline: 11,
        headerSplitColor: isLight ? '#dbe2eb' : '#22324b',
        headerBorderRadius: 6,
      },
      Button: {
        borderRadius: 6,
        controlHeight: 32,
        fontWeight: 600,
        primaryShadow: 'none',
      },
      Input: {
        controlHeight: 32,
        borderRadius: 6,
        activeShadow: isLight ? '0 0 0 2px rgba(21, 77, 134, 0.18)' : '0 0 0 2px rgba(88, 170, 240, 0.28)',
      },
      Select: {
        controlHeight: 32,
        borderRadius: 6,
      },
      DatePicker: {
        controlHeight: 32,
        borderRadius: 6,
      },
      Modal: {
        contentBg: isLight ? '#ffffff' : '#111b2e',
        headerBg: isLight ? '#ffffff' : '#111b2e',
        borderRadiusLG: 10,
      },
      Card: {
        colorBgContainer: isLight ? '#ffffff' : '#111b2e',
        borderRadiusLG: 8,
      },
      Tabs: {
        itemSelectedColor: effectivePrimary,
        inkBarColor: effectivePrimary,
      },
      Pagination: {
        itemActiveBg: isLight ? '#ffffff' : '#162338',
        borderRadius: 6,
      },
    },
  };
}
