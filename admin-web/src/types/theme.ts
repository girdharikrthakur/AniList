export type ThemeMode = 'light' | 'dark' | 'oled' | 'system';

export type DarkTintOption = 'neutral' | 'charcoal' | 'slate-blue' | 'oled';

export interface DarkTintDefinition {
  id: DarkTintOption;
  label: string;
  description: string;
  bgHex: string;
  fgHex: string;
}

export const DARK_TINT_OPTIONS: Record<DarkTintOption, DarkTintDefinition> = {
  neutral: {
    id: 'neutral',
    label: 'Neutral Black',
    description: 'Pure black canvas with neutral gray cards',
    bgHex: '#0a0a0a',
    fgHex: '#18181b',
  },
  charcoal: {
    id: 'charcoal',
    label: 'Deep Charcoal',
    description: 'Soft graphite black with warm gray surfaces',
    bgHex: '#111113',
    fgHex: '#1e1e22',
  },
  'slate-blue': {
    id: 'slate-blue',
    label: 'Midnight Blue',
    description: 'Deep navy-slate canvas with cool slate cards',
    bgHex: '#090d14',
    fgHex: '#141b29',
  },
  oled: {
    id: 'oled',
    label: 'OLED Black',
    description: 'Pitch #000000 canvas with dark gray cards',
    bgHex: '#000000',
    fgHex: '#0e0e11',
  },
};

export type AccentColor =
  | 'orange'
  | 'indigo'
  | 'cyan'
  | 'emerald'
  | 'rose'
  | 'amber'
  | 'slate'
  | 'custom';

export type DensityMode = 'compact' | 'comfortable' | 'spacious';

export type FontOption = 'inter' | 'mono' | 'system';

export type RadiusOption = 'sharp' | 'standard' | 'pill';

export type ContentWidthOption = 'contained' | 'full';

export interface AccentDefinition {
  id: AccentColor;
  label: string;
  description: string;
  primary: string;
  hover: string;
  mutedBg: string;
  borderColor: string;
}

export interface WorkspaceThemeConfig {
  mode: ThemeMode;
  darkTint: DarkTintOption;
  accent: AccentColor;
  customHexAccent: string;
  density: DensityMode;
  font: FontOption;
  radius: RadiusOption;
  contentWidth: ContentWidthOption;
  enableBackdropBlur: boolean;
  glassTransparency: number;
  enableTabularNums: boolean;
  enableReducedMotion: boolean;
  highContrast: boolean;
  defaultTab: string;
}

export interface ThemePreset {
  id: string;
  name: string;
  description: string;
  config: Partial<WorkspaceThemeConfig>;
}

export const ACCENT_PALETTES: Record<Exclude<AccentColor, 'custom'>, AccentDefinition> = {
  orange: {
    id: 'orange',
    label: 'AniTrack Solar',
    description: 'Flagship energetic amber-orange',
    primary: '#ea580c',
    hover: '#c2410c',
    mutedBg: 'rgba(234, 88, 12, 0.14)',
    borderColor: 'rgba(234, 88, 12, 0.35)',
  },
  indigo: {
    id: 'indigo',
    label: 'Linear Tokyo',
    description: 'Deep electric indigo and violet',
    primary: '#6366f1',
    hover: '#4f46e5',
    mutedBg: 'rgba(99, 102, 241, 0.14)',
    borderColor: 'rgba(99, 102, 241, 0.35)',
  },
  cyan: {
    id: 'cyan',
    label: 'Nordic Frost',
    description: 'Crisp arctic cyan and ice blue',
    primary: '#06b6d4',
    hover: '#0891b2',
    mutedBg: 'rgba(6, 182, 212, 0.14)',
    borderColor: 'rgba(6, 182, 212, 0.35)',
  },
  emerald: {
    id: 'emerald',
    label: 'Cyber Matrix',
    description: 'Terminal emerald and neon mint',
    primary: '#10b981',
    hover: '#059669',
    mutedBg: 'rgba(16, 185, 129, 0.14)',
    borderColor: 'rgba(16, 185, 129, 0.35)',
  },
  rose: {
    id: 'rose',
    label: 'Crimson Velvet',
    description: 'Sophisticated vivid rose and ruby',
    primary: '#f43f5e',
    hover: '#e11d48',
    mutedBg: 'rgba(244, 63, 94, 0.14)',
    borderColor: 'rgba(244, 63, 94, 0.35)',
  },
  amber: {
    id: 'amber',
    label: 'Solar Gold',
    description: 'Warm executive amber and honey gold',
    primary: '#f59e0b',
    hover: '#d97706',
    mutedBg: 'rgba(245, 158, 11, 0.14)',
    borderColor: 'rgba(245, 158, 11, 0.35)',
  },
  slate: {
    id: 'slate',
    label: 'Steel Monolith',
    description: 'Neutral cold slate and carbon',
    primary: '#64748b',
    hover: '#475569',
    mutedBg: 'rgba(100, 116, 139, 0.14)',
    borderColor: 'rgba(100, 116, 139, 0.35)',
  },
};

export const DEFAULT_THEME_CONFIG: WorkspaceThemeConfig = {
  mode: 'dark',
  darkTint: 'neutral',
  accent: 'orange',
  customHexAccent: '#ea580c',
  density: 'comfortable',
  font: 'inter',
  radius: 'standard',
  contentWidth: 'contained',
  enableBackdropBlur: true,
  glassTransparency: 48,
  enableTabularNums: true,
  enableReducedMotion: false,
  highContrast: false,
  defaultTab: 'overview',
};

export const CURATED_PRESETS: ThemePreset[] = [
  {
    id: 'flagship_solar',
    name: 'Solar Enterprise',
    description: 'Flagship AniTrack dark slate canvas with energetic solar orange highlights.',
    config: {
      mode: 'dark',
      accent: 'orange',
      density: 'comfortable',
      font: 'inter',
      radius: 'standard',
      contentWidth: 'contained',
      enableBackdropBlur: true,
      highContrast: false,
    },
  },
  {
    id: 'linear_tokyo',
    name: 'Linear Tokyo',
    description: 'Carbon dark aesthetic with precision electric indigo accents and compact information density.',
    config: {
      mode: 'dark',
      accent: 'indigo',
      density: 'compact',
      font: 'inter',
      radius: 'standard',
      contentWidth: 'contained',
      enableBackdropBlur: true,
      highContrast: false,
    },
  },
  {
    id: 'obsidian_terminal',
    name: 'Obsidian Terminal',
    description: 'Pitch black OLED canvas, emerald matrix telemetry highlights, and JetBrains monospaced typography.',
    config: {
      mode: 'oled',
      accent: 'emerald',
      density: 'compact',
      font: 'mono',
      radius: 'sharp',
      contentWidth: 'full',
      enableBackdropBlur: false,
      highContrast: true,
      enableTabularNums: true,
    },
  },
  {
    id: 'nordic_cyan',
    name: 'Nordic Frost',
    description: 'Cool slate background with clean arctic cyan tones and comfortable readability.',
    config: {
      mode: 'dark',
      accent: 'cyan',
      density: 'comfortable',
      font: 'inter',
      radius: 'standard',
      contentWidth: 'contained',
      enableBackdropBlur: true,
      highContrast: false,
    },
  },
  {
    id: 'clean_daylight',
    name: 'Clean Daylight',
    description: 'Crisp white enterprise light mode with balanced contrast and warm amber-orange accents.',
    config: {
      mode: 'light',
      accent: 'orange',
      density: 'comfortable',
      font: 'inter',
      radius: 'standard',
      contentWidth: 'contained',
      enableBackdropBlur: true,
      highContrast: false,
    },
  },
  {
    id: 'crimson_executive',
    name: 'Crimson Executive',
    description: 'Spacious presentation layout with pill geometry and vivid rose ruby indicators.',
    config: {
      mode: 'dark',
      accent: 'rose',
      density: 'spacious',
      font: 'inter',
      radius: 'pill',
      contentWidth: 'contained',
      enableBackdropBlur: true,
      highContrast: false,
    },
  },
];
