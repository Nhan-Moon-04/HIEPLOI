import { create } from 'zustand';
import { persist } from 'zustand/middleware';

const DEFAULT_PRIMARY = '#154d86';

const useThemeStore = create(
  persist(
    (set, get) => ({
      mode: 'light', // 'light' | 'dark'
      primaryColor: DEFAULT_PRIMARY, // XNK Precision Maritime Deep Blue
      sidebarTheme: 'navy', // 'navy' | 'light' | 'blue' | 'slate' | 'teal' | 'indigo'
      toggle: () => set({ mode: get().mode === 'light' ? 'dark' : 'light' }),
      setMode: (mode) => set({ mode }),
      setPrimaryColor: (color) => set({ primaryColor: color }),
      setSidebarTheme: (sidebarTheme) => set({ sidebarTheme }),
      setTheme: (mode, primaryColor, sidebarTheme) =>
        set((state) => ({
          mode: mode ?? state.mode,
          primaryColor: primaryColor ?? state.primaryColor,
          sidebarTheme: sidebarTheme ?? state.sidebarTheme,
        })),
    }),
    {
      name: 'hieploi-theme',
      version: 2,
      migrate: (persistedState, version) => {
        if (!persistedState) return persistedState;
        const next = { ...persistedState };
        if (version < 2) {
          // Reset legacy purple/indigo primary colors to Maritime Blue once
          const prev = String(next.primaryColor || '').toLowerCase();
          if (!prev || prev === '#7209b7' || prev === '#4361ee') {
            next.primaryColor = DEFAULT_PRIMARY;
          }
          if (!next.sidebarTheme) {
            next.sidebarTheme = 'navy';
          }
        }
        return next;
      },
    }
  )
);

export default useThemeStore;
