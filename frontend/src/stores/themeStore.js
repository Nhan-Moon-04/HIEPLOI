import { create } from 'zustand';
import { persist } from 'zustand/middleware';

const DEFAULT_PRIMARY = '#2563eb';

const useThemeStore = create(
  persist(
    (set, get) => ({
      mode: 'light', // 'light' | 'dark'
      primaryColor: DEFAULT_PRIMARY, // Clean Enterprise Blue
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
      version: 3,
      migrate: (persistedState, version) => {
        if (!persistedState) return persistedState;
        const next = { ...persistedState };
        if (version < 3) {
          // Reset gaudy legacy colors (purple/red/amber) to Clean Enterprise Blue
          const allowed = ['#2563eb', '#154d86', '#0f766e', '#334155'];
          const prev = String(next.primaryColor || '').toLowerCase();
          if (!allowed.includes(prev)) {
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
