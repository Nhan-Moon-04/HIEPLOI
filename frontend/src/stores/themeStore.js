import { create } from 'zustand';
import { persist } from 'zustand/middleware';

const useThemeStore = create(
  persist(
    (set, get) => ({
      mode: 'light', // 'light' | 'dark'
      primaryColor: '#154d86', // XNK Precision Maritime Deep Blue
      toggle: () => set({ mode: get().mode === 'light' ? 'dark' : 'light' }),
      setMode: (mode) => set({ mode }),
      setPrimaryColor: (color) => set({ primaryColor: color }),
      setTheme: (mode, primaryColor) =>
        set((state) => ({
          mode: mode ?? state.mode,
          primaryColor: primaryColor ?? state.primaryColor,
        })),
    }),
    { name: 'hieploi-theme' }
  )
);

export default useThemeStore;
