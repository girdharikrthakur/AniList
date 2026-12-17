import React, { createContext, useContext, useEffect, useState, useCallback, useMemo } from 'react';
import {
  WorkspaceThemeConfig,
  DEFAULT_THEME_CONFIG,
  ACCENT_PALETTES,
  ThemePreset,
} from '../types/theme';

const STORAGE_KEY = 'anitrack_admin_workspace_theme';
const LEGACY_THEME_KEY = 'anitrack_admin_theme';

const VALID_MODES = new Set(['light', 'dark', 'oled', 'system']);
const VALID_TINTS = new Set(['neutral', 'charcoal', 'slate-blue', 'oled']);
const VALID_ACCENTS = new Set(['orange', 'indigo', 'cyan', 'emerald', 'rose', 'amber', 'slate', 'custom']);
const VALID_DENSITIES = new Set(['compact', 'comfortable', 'spacious']);
const VALID_FONTS = new Set(['inter', 'mono', 'system']);
const VALID_RADII = new Set(['sharp', 'standard', 'pill']);
const VALID_WIDTHS = new Set(['contained', 'full']);
const HEX_COLOR_RE = /^#[0-9a-fA-F]{6}$/;

export function sanitizeThemeConfig(raw: unknown): Partial<WorkspaceThemeConfig> | null {
  if (typeof raw !== 'object' || raw === null || Array.isArray(raw)) {
    return null;
  }
  const obj = raw as Record<string, unknown>;
  const safe: Partial<WorkspaceThemeConfig> = {};

  if (typeof obj.mode === 'string' && VALID_MODES.has(obj.mode)) {
    safe.mode = obj.mode as WorkspaceThemeConfig['mode'];
  }
  if (typeof obj.darkTint === 'string' && VALID_TINTS.has(obj.darkTint)) {
    safe.darkTint = obj.darkTint as WorkspaceThemeConfig['darkTint'];
  }
  if (typeof obj.accent === 'string' && VALID_ACCENTS.has(obj.accent)) {
    safe.accent = obj.accent as WorkspaceThemeConfig['accent'];
  }
  if (typeof obj.customHexAccent === 'string' && HEX_COLOR_RE.test(obj.customHexAccent)) {
    safe.customHexAccent = obj.customHexAccent;
  }
  if (typeof obj.density === 'string' && VALID_DENSITIES.has(obj.density)) {
    safe.density = obj.density as WorkspaceThemeConfig['density'];
  }
  if (typeof obj.font === 'string' && VALID_FONTS.has(obj.font)) {
    safe.font = obj.font as WorkspaceThemeConfig['font'];
  }
  if (typeof obj.radius === 'string' && VALID_RADII.has(obj.radius)) {
    safe.radius = obj.radius as WorkspaceThemeConfig['radius'];
  }
  if (typeof obj.contentWidth === 'string' && VALID_WIDTHS.has(obj.contentWidth)) {
    safe.contentWidth = obj.contentWidth as WorkspaceThemeConfig['contentWidth'];
  }
  if (typeof obj.enableBackdropBlur === 'boolean') {
    safe.enableBackdropBlur = obj.enableBackdropBlur;
  }
  if (typeof obj.glassTransparency === 'number' && Number.isFinite(obj.glassTransparency)) {
    safe.glassTransparency = Math.max(15, Math.min(85, Math.round(obj.glassTransparency)));
  }
  if (typeof obj.enableTabularNums === 'boolean') {
    safe.enableTabularNums = obj.enableTabularNums;
  }
  if (typeof obj.enableReducedMotion === 'boolean') {
    safe.enableReducedMotion = obj.enableReducedMotion;
  }
  if (typeof obj.highContrast === 'boolean') {
    safe.highContrast = obj.highContrast;
  }
  if (
    typeof obj.defaultTab === 'string' &&
    /^[a-z0-9-]{2,40}$/.test(obj.defaultTab)
  ) {
    safe.defaultTab = obj.defaultTab;
  }

  return Object.keys(safe).length > 0 ? safe : null;
}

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
        const sanitized = sanitizeThemeConfig(JSON.parse(stored));
        if (sanitized) {
          return { ...DEFAULT_THEME_CONFIG, ...sanitized };
        }
      }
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

  useEffect(() => {
    try {
      localStorage.setItem(STORAGE_KEY, JSON.stringify(config));
      const isDarkish = config.mode === 'dark' || config.mode === 'oled';
      localStorage.setItem(LEGACY_THEME_KEY, isDarkish ? 'dark' : 'light');
    } catch {
      // Ignore quota errors
    }
  }, [config]);

  useEffect(() => {
    const root = document.documentElement;
    const meta = document.querySelector('meta[name="color-scheme"]');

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

    if (config.mode === 'oled' || config.darkTint === 'oled') {
      root.classList.add('oled-dark');
    } else {
      root.classList.remove('oled-dark');
    }

    root.setAttribute('data-theme-mode', config.mode);
    root.setAttribute('data-dark-tint', config.mode === 'oled' ? 'oled' : config.darkTint || 'neutral');
    root.setAttribute('data-accent', config.accent);
    root.setAttribute('data-density', config.density);
    root.setAttribute('data-font', config.font);
    root.setAttribute('data-radius', config.radius);
    root.setAttribute('data-width', config.contentWidth);
    root.setAttribute('data-tabular-nums', String(config.enableTabularNums));
    root.setAttribute('data-reduced-motion', String(config.enableReducedMotion));
    root.setAttribute('data-backdrop-blur', String(config.enableBackdropBlur));
    root.setAttribute('data-high-contrast', String(config.highContrast));

    const rawTransparency =
      typeof config.glassTransparency === 'number' && Number.isFinite(config.glassTransparency)
        ? config.glassTransparency
        : DEFAULT_THEME_CONFIG.glassTransparency;
    const clampedTransparency = Math.max(15, Math.min(85, rawTransparency));
    const tNorm = clampedTransparency / 100;
    root.setAttribute('data-glass-transparency', String(Math.round(clampedTransparency)));

    const alphaStart = config.enableBackdropBlur
      ? isDarkEffective
        ? Math.max(0.18, Math.min(0.9, 0.96 - tNorm * 0.8))
        : Math.max(0.24, Math.min(0.92, 0.98 - tNorm * 0.72))
      : 1.0;
    const alphaMid = config.enableBackdropBlur ? Math.max(0.14, alphaStart - 0.03) : 1.0;
    const alphaEnd = config.enableBackdropBlur ? Math.max(0.12, alphaStart - 0.06) : 1.0;
    const secondaryAlpha = config.enableBackdropBlur ? Math.max(0.1, alphaStart - 0.14) : 1.0;
    const overlayStart = config.enableBackdropBlur
      ? isDarkEffective
        ? Math.max(0.56, Math.min(0.94, 0.97 - tNorm * 0.42))
        : Math.max(0.64, Math.min(0.96, 0.98 - tNorm * 0.36))
      : 1.0;
    const overlayEnd = config.enableBackdropBlur ? Math.max(0.5, overlayStart - 0.05) : 1.0;
    const glassBlur = config.enableBackdropBlur ? '12px' : '0px';
    const overlayBlur = config.enableBackdropBlur ? '14px' : '0px';
    const glassBorder = isDarkEffective ? 'rgba(255, 255, 255, 0.08)' : 'rgba(15, 23, 42, 0.09)';
    const glassNestedBg = isDarkEffective ? 'rgba(255, 255, 255, 0.03)' : 'rgba(248, 250, 252, 0.50)';
    const glassShadowCard = isDarkEffective
      ? '0 5px 14px -3px rgba(0, 0, 0, 0.22), 0 2px 5px -1px rgba(0, 0, 0, 0.10)'
      : '0 5px 14px -3px rgba(15, 23, 42, 0.042), 0 1px 5px -1px rgba(15, 23, 42, 0.022)';
    const glassShadowOverlay = isDarkEffective
      ? '0 8px 20px -4px rgba(0, 0, 0, 0.30), 0 2px 6px -1px rgba(0, 0, 0, 0.16)'
      : '0 8px 20px -4px rgba(15, 23, 42, 0.075), 0 2px 6px -1px rgba(15, 23, 42, 0.04)';
    const glassShadowChrome = isDarkEffective
      ? '0 2px 10px -2px rgba(0, 0, 0, 0.16)'
      : '0 2px 10px -2px rgba(15, 23, 42, 0.03)';

    let primary = '#ea580c';
    let hover = '#c2410c';
    let mutedBg = 'rgba(234, 88, 12, 0.14)';
    let borderColor = 'rgba(234, 88, 12, 0.35)';

    if (config.accent === 'custom' && HEX_COLOR_RE.test(config.customHexAccent || '')) {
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

    // Apply tokens directly via CSS custom properties without injecting <style> tags
    const cssVars: Record<string, string> = {
      '--brand-primary': primary,
      '--brand-primary-hover': hover,
      '--brand-primary-muted': mutedBg,
      '--brand-primary-border': borderColor,
      '--glass-alpha-start': alphaStart.toFixed(3),
      '--glass-alpha-mid': alphaMid.toFixed(3),
      '--glass-alpha-end': alphaEnd.toFixed(3),
      '--glass-secondary-alpha': secondaryAlpha.toFixed(3),
      '--glass-overlay-alpha-start': overlayStart.toFixed(3),
      '--glass-overlay-alpha-end': overlayEnd.toFixed(3),
      '--glass-blur': glassBlur,
      '--glass-overlay-blur': overlayBlur,
      '--glass-border': glassBorder,
      '--glass-nested-bg': glassNestedBg,
      '--glass-shadow-card': glassShadowCard,
      '--glass-shadow-overlay': glassShadowOverlay,
      '--glass-shadow-chrome': glassShadowChrome,
    };
    for (const [prop, val] of Object.entries(cssVars)) {
      root.style.setProperty(prop, val);
    }

    const legacyStyleTag = document.getElementById('anitrack-theme-customizer-vars');
    if (legacyStyleTag) {
      legacyStyleTag.remove();
    }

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
    setConfig((prev) => ({
      ...prev,
      mode: prev.mode === 'light' ? 'dark' : 'light',
    }));
  }, []);

  const exportThemeJson = useCallback((): string => {
    return JSON.stringify(config, null, 2);
  }, [config]);

  const importThemeJson = useCallback((jsonString: string): boolean => {
    try {
      const parsed = JSON.parse(jsonString);
      const sanitized = sanitizeThemeConfig(parsed);
      if (sanitized) {
        setConfig((prev) => ({
          ...prev,
          ...sanitized,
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
      toggleQuickThemeMode,
      exportThemeJson,
      importThemeJson,
    ]
  );

  return <ThemeCustomizerContext.Provider value={value}>{children}</ThemeCustomizerContext.Provider>;
}

export function useThemeCustomizer(): ThemeCustomizerContextValue {
  const ctx = useContext(ThemeCustomizerContext);
  if (!ctx) {
    throw new Error('useThemeCustomizer must be used within a ThemeCustomizerProvider');
  }
  return ctx;
}
