import React, { createContext, useContext, useEffect, useState, useCallback, useMemo } from 'react';
import {
  WorkspaceThemeConfig,
  DEFAULT_THEME_CONFIG,
  ACCENT_PALETTES,
  AccentColor,
  ThemePreset,
  CURATED_PRESETS,
} from '../types/theme';

const STORAGE_KEY = 'anitrack_admin_workspace_theme';
const LEGACY_THEME_KEY = 'anitrack_admin_theme';

interface ThemeCustomizerContextValue {
  config: WorkspaceThemeConfig;
  updateConfig: (partial: Partial<WorkspaceThemeConfig>) => void;
  resetDefaults: () => void;
  applyPreset: (preset: ThemePreset) => void;
  isCustomizerOpen: boolean;
  setIsCustomizerOpen: (open: boolean) => void;
  toggleQuickThemeMode: () => void;
  exportThemeJson: () => string;
  importThemeJson: (jsonString: string) => boolean;
}

const ThemeCustomizerContext = createContext<ThemeCustomizerContextValue | null>(null);

export function ThemeCustomizerProvider({ children }: { children: React.ReactNode }) {
  const [config, setConfig] = useState<WorkspaceThemeConfig>(() => {
    try {
      const stored = localStorage.getItem(STORAGE_KEY);
      if (stored) {
        const parsed = JSON.parse(stored);
        return { ...DEFAULT_THEME_CONFIG, ...parsed };
      }
      // Migrate legacy theme if found
      const legacy = localStorage.getItem(LEGACY_THEME_KEY);
      if (legacy) {
        return {
          ...DEFAULT_THEME_CONFIG,
          mode: legacy === 'light' ? 'light' : 'dark',
        };
      }
    } catch {
      // Fallback on corrupt JSON
    }
    return DEFAULT_THEME_CONFIG;
  });

  const [isCustomizerOpen, setIsCustomizerOpen] = useState(false);

  // Sync state to localStorage
  useEffect(() => {
    try {
      localStorage.setItem(STORAGE_KEY, JSON.stringify(config));
      // Keep legacy key synced for compatibility with existing scripts
      const isDarkish = config.mode === 'dark' || config.mode === 'oled';
      localStorage.setItem(LEGACY_THEME_KEY, isDarkish ? 'dark' : 'light');
    } catch {
      // Ignore quota errors
    }
  }, [config]);

  // Apply DOM attributes, CSS variables, and classes dynamically
  useEffect(() => {
    const root = document.documentElement;
    const meta = document.querySelector('meta[name="color-scheme"]');

    // 1. Resolve Effective Dark Mode (Light, Dark, OLED, or System)
    let isDarkEffective = true;
    if (config.mode === 'light') {
      isDarkEffective = false;
    } else if (config.mode === 'dark' || config.mode === 'oled') {
      isDarkEffective = true;
    } else if (config.mode === 'system') {
      isDarkEffective = window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches;
    }

    if (isDarkEffective) {
      root.classList.add('dark');
      if (meta) meta.setAttribute('content', 'dark');
    } else {
      root.classList.remove('dark');
      if (meta) meta.setAttribute('content', 'light');
    }

    // OLED Dark class
    if (config.mode === 'oled' || config.darkTint === 'oled') {
      root.classList.add('oled-dark');
    } else {
      root.classList.remove('oled-dark');
    }

    // 2. Set Data Attributes for Global Tailwind / CSS Cascading
    root.setAttribute('data-theme-mode', config.mode);
    root.setAttribute('data-dark-tint', config.mode === 'oled' ? 'oled' : (config.darkTint || 'neutral'));
    root.setAttribute('data-accent', config.accent);
    root.setAttribute('data-density', config.density);
    root.setAttribute('data-font', config.font);
    root.setAttribute('data-radius', config.radius);
    root.setAttribute('data-width', config.contentWidth);
    root.setAttribute('data-tabular-nums', String(config.enableTabularNums));
    root.setAttribute('data-reduced-motion', String(config.enableReducedMotion));
    root.setAttribute('data-backdrop-blur', String(config.enableBackdropBlur));
    root.setAttribute('data-high-contrast', String(config.highContrast));

    // Resolve Glassmorphism Transparency & Depth Tokens (15..85%, default 48%)
    const rawTransparency =
      typeof config.glassTransparency === 'number' && Number.isFinite(config.glassTransparency)
        ? config.glassTransparency
        : DEFAULT_THEME_CONFIG.glassTransparency;
    const clampedTransparency = Math.max(15, Math.min(85, rawTransparency));
    const tNorm = clampedTransparency / 100;
    root.setAttribute('data-glass-transparency', String(Math.round(clampedTransparency)));

    const alphaStart = config.enableBackdropBlur
      ? isDarkEffective
        ? Math.max(0.18, Math.min(0.90, 0.96 - tNorm * 0.80))
        : Math.max(0.24, Math.min(0.92, 0.98 - tNorm * 0.72))
      : 1.0;
    const alphaMid = config.enableBackdropBlur ? Math.max(0.14, alphaStart - 0.03) : 1.0;
    const alphaEnd = config.enableBackdropBlur ? Math.max(0.12, alphaStart - 0.06) : 1.0;
    const secondaryAlpha = config.enableBackdropBlur
      ? Math.max(0.10, alphaStart - 0.14)
      : 1.0;
    const overlayStart = config.enableBackdropBlur
      ? isDarkEffective
        ? Math.max(0.56, Math.min(0.94, 0.97 - tNorm * 0.42))
        : Math.max(0.64, Math.min(0.96, 0.98 - tNorm * 0.36))
      : 1.0;
    const overlayEnd = config.enableBackdropBlur ? Math.max(0.50, overlayStart - 0.05) : 1.0;
    const glassBlur = config.enableBackdropBlur ? '12px' : '0px';
    const overlayBlur = config.enableBackdropBlur ? '14px' : '0px';
    const glassBorder = isDarkEffective
      ? 'rgba(255, 255, 255, 0.08)'
      : 'rgba(15, 23, 42, 0.09)';
    const glassNestedBg = isDarkEffective
      ? 'rgba(255, 255, 255, 0.03)'
      : 'rgba(248, 250, 252, 0.50)';
    const glassShadowCard = isDarkEffective
      ? '0 5px 14px -3px rgba(0, 0, 0, 0.22), 0 2px 5px -1px rgba(0, 0, 0, 0.10)'
      : '0 5px 14px -3px rgba(15, 23, 42, 0.042), 0 1px 5px -1px rgba(15, 23, 42, 0.022)';
    const glassShadowOverlay = isDarkEffective
      ? '0 8px 20px -4px rgba(0, 0, 0, 0.30), 0 2px 6px -1px rgba(0, 0, 0, 0.16)'
      : '0 8px 20px -4px rgba(15, 23, 42, 0.075), 0 2px 6px -1px rgba(15, 23, 42, 0.04)';
    const glassShadowChrome = isDarkEffective
      ? '0 2px 10px -2px rgba(0, 0, 0, 0.16)'
      : '0 2px 10px -2px rgba(15, 23, 42, 0.03)';

    // 3. Resolve Accent Color Tokens
    let primary = '#ea580c';
    let hover = '#c2410c';
    let mutedBg = 'rgba(234, 88, 12, 0.14)';
    let borderColor = 'rgba(234, 88, 12, 0.35)';

    if (config.accent === 'custom' && /^#[0-9a-fA-F]{6}$/.test(config.customHexAccent || '')) {
      primary = config.customHexAccent;
      hover = config.customHexAccent;
      mutedBg = `${config.customHexAccent}22`;
      borderColor = `${config.customHexAccent}55`;
    } else if (config.accent !== 'custom' && ACCENT_PALETTES[config.accent]) {
      const p = ACCENT_PALETTES[config.accent];
      primary = p.primary;
      hover = p.hover;
      mutedBg = p.mutedBg;
      borderColor = p.borderColor;
    }

    // 4. Inject Dynamic CSS Variables for Seamless Global Color Cascading
    let styleTag = document.getElementById('anitrack-theme-customizer-vars') as HTMLStyleElement | null;
    if (!styleTag) {
      styleTag = document.createElement('style');
      styleTag.id = 'anitrack-theme-customizer-vars';
      document.head.appendChild(styleTag);
    }

    styleTag.textContent = `
      :root {
        --brand-primary: ${primary};
        --brand-primary-hover: ${hover};
        --brand-primary-muted: ${mutedBg};
        --brand-primary-border: ${borderColor};
        --glass-alpha-start: ${alphaStart.toFixed(3)};
        --glass-alpha-mid: ${alphaMid.toFixed(3)};
        --glass-alpha-end: ${alphaEnd.toFixed(3)};
        --glass-secondary-alpha: ${secondaryAlpha.toFixed(3)};
        --glass-overlay-alpha-start: ${overlayStart.toFixed(3)};
        --glass-overlay-alpha-end: ${overlayEnd.toFixed(3)};
        --glass-blur: ${glassBlur};
        --glass-overlay-blur: ${overlayBlur};
        --glass-border: ${glassBorder};
        --glass-nested-bg: ${glassNestedBg};
        --glass-shadow-card: ${glassShadowCard};
        --glass-shadow-overlay: ${glassShadowOverlay};
        --glass-shadow-chrome: ${glassShadowChrome};
      }
    `;

    // 5. System Theme Listener if mode === 'system'
    if (config.mode === 'system') {
      const media = window.matchMedia('(prefers-color-scheme: dark)');
      const listener = (e: MediaQueryListEvent) => {
        if (e.matches) {
          root.classList.add('dark');
          if (meta) meta.setAttribute('content', 'dark');
        } else {
          root.classList.remove('dark');
          if (meta) meta.setAttribute('content', 'light');
        }
      };
      media.addEventListener('change', listener);
      return () => media.removeEventListener('change', listener);
    }
  }, [config]);

  const updateConfig = useCallback((partial: Partial<WorkspaceThemeConfig>) => {
    setConfig((prev) => ({ ...prev, ...partial }));
  }, []);

  const resetDefaults = useCallback(() => {
    setConfig(DEFAULT_THEME_CONFIG);
  }, []);

  const applyPreset = useCallback((preset: ThemePreset) => {
    setConfig((prev) => ({
      ...prev,
      ...preset.config,
    }));
  }, []);

  const toggleQuickThemeMode = useCallback(() => {
    setConfig((prev) => {
      // Cycle: dark -> light -> dark
      const nextMode = prev.mode === 'light' ? 'dark' : 'light';
      return { ...prev, mode: nextMode };
    });
  }, []);

  const exportThemeJson = useCallback((): string => {
    return JSON.stringify(config, null, 2);
  }, [config]);

  const importThemeJson = useCallback((jsonString: string): boolean => {
    try {
      const parsed = JSON.parse(jsonString);
      if (typeof parsed === 'object' && parsed !== null) {
        setConfig((prev) => ({
          ...prev,
          ...parsed,
        }));
        return true;
      }
    } catch {
      // Invalid JSON
    }
    return false;
  }, []);

  const value = useMemo(
    () => ({
      config,
      updateConfig,
      resetDefaults,
      applyPreset,
      isCustomizerOpen,
      setIsCustomizerOpen,
      toggleQuickThemeMode,
      exportThemeJson,
      importThemeJson,
    }),
    [
      config,
      updateConfig,
      resetDefaults,
      applyPreset,
      isCustomizerOpen,
      setIsCustomizerOpen,
      toggleQuickThemeMode,
      exportThemeJson,
      importThemeJson,
    ]
  );

  return (
    <ThemeCustomizerContext.Provider value={value}>
      {children}
    </ThemeCustomizerContext.Provider>
  );
}

export function useThemeCustomizer(): ThemeCustomizerContextValue {
  const ctx = useContext(ThemeCustomizerContext);
  if (!ctx) {
    throw new Error('useThemeCustomizer must be used within a ThemeCustomizerProvider');
  }
  return ctx;
}
