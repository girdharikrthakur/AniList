import React, { useId, useRef, useState } from 'react';
import { useDialogAccessibility } from '../hooks/useDialogAccessibility';
import { useThemeCustomizer } from '../context/ThemeCustomizerContext';
import {
  ACCENT_PALETTES,
  AccentColor,
  DARK_TINT_OPTIONS,
  DarkTintOption,
  ThemeMode,
  DensityMode,
  FontOption,
  RadiusOption,
  ContentWidthOption,
  CURATED_PRESETS,
} from '../types/theme';
import {
  IconCheck,
  IconCopy,
  IconEye,
  IconLayers,
  IconMaximize,
  IconMonitor,
  IconMoon,
  IconPalette,
  IconRotateCcw,
  IconSliders,
  IconSmartphone,
  IconSun,
  IconType,
  IconUpload,
  IconX,
  IconZap,
} from './MinimalistIcons';
import { CustomSelect } from './CustomDropdown';
import { AppButton } from './ui';
import { copyTextToClipboard } from '../lib/clipboard';

interface ThemeCustomizerModalProps {
  open: boolean;
  onClose: () => void;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
}

type TabKey = 'appearance' | 'layout' | 'typography' | 'presets';

export const ThemeCustomizerModal: React.FC<ThemeCustomizerModalProps> = ({
  open,
  onClose,
  onToast,
}) => {
  const {
    config,
    updateConfig,
    resetDefaults,
    applyPreset,
    exportThemeJson,
    importThemeJson,
  } = useThemeCustomizer();

  const [activeTab, setActiveTab] = useState<TabKey>('appearance');
  const [importJsonInput, setImportJsonInput] = useState('');
  const [showImportBox, setShowImportBox] = useState(false);
  const drawerRef = useRef<HTMLDivElement>(null);
  const titleId = useId();

  useDialogAccessibility({
    isOpen: open,
    onClose,
    containerRef: drawerRef,
  });

  if (!open) return null;

  const handleCopyJson = async () => {
    const jsonStr = exportThemeJson();
    await copyTextToClipboard(jsonStr, {
      onSuccess: () => onToast('Workspace theme JSON copied to clipboard', 'ok'),
      onError: () => onToast('Clipboard access unavailable — copy JSON manually', 'err'),
    });
  };

  const handleApplyImportedJson = () => {
    if (!importJsonInput.trim()) return;
    const ok = importThemeJson(importJsonInput.trim());
    if (ok) {
      onToast('Custom theme imported and applied successfully', 'ok');
      setShowImportBox(false);
      setImportJsonInput('');
    } else {
      onToast('Invalid theme JSON structure', 'err');
    }
  };

  return (
    <div
      className="fixed inset-0 z-[120] flex justify-end animate-fade-in-backdrop bg-black/60 backdrop-blur-xs"
      onMouseDown={(e) => {
        if (e.target === e.currentTarget) onClose();
      }}
    >
      <div
        ref={drawerRef}
        role="dialog"
        aria-modal="true"
        aria-labelledby={titleId}
        tabIndex={-1}
        className="glass-surface-overlay relative w-full max-w-md sm:max-w-lg h-full border-l border-slate-200 dark:border-white/10 flex flex-col overflow-hidden animate-drawer-slide"
      >
        {/* Drawer Header */}
        <div className="p-4 sm:p-5 border-b border-slate-200/80 dark:border-white/10 flex items-center justify-between shrink-0">
          <div className="flex items-center gap-2.5">
            <div className="p-2 rounded-xl bg-orange-500/10 text-orange-600 dark:text-orange-400">
              <IconPalette size={18} />
            </div>
            <div>
              <h2 id={titleId} className="text-base font-bold tracking-tight text-slate-900 dark:text-white">
                Workspace &amp; Theme Studio
              </h2>
              <p className="text-[11px] text-slate-500 dark:text-slate-400">
                Personalize visual accents, information density, and layout controls
              </p>
            </div>
          </div>
          <AppButton
            type="button"
            variant="icon"
            size="sm"
            onClick={onClose}
            aria-label="Close customizer"
          >
            <IconX size={16} />
          </AppButton>
        </div>

        {/* Live Interactive Preview Box */}
        <div className="p-4 border-b border-slate-200/70 dark:border-white/[0.08] shrink-0">
          <div className="flex items-center justify-between mb-2">
            <span className="text-[11px] font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
              Live Interactive Preview
            </span>
            <span className="text-[10px] font-mono px-2 py-0.5 rounded-md bg-slate-200/80 dark:bg-white/10 text-slate-700 dark:text-slate-300">
              {config.mode} · {config.density} · {config.accent}
            </span>
          </div>

          <div className="glass-nested-plain p-3.5 rounded-xl border border-slate-200/80 dark:border-white/10 space-y-3">
            <div className="flex items-center justify-between gap-2">
              <div className="flex items-center gap-2">
                <button
                  type="button"
                  style={{ backgroundColor: 'var(--brand-primary)' }}
                  className="px-3 py-1.5 rounded-xl text-white font-semibold text-xs shadow-xs transition"
                >
                  Action Button
                </button>
                <span
                  style={{
                    backgroundColor: 'var(--brand-primary-muted)',
                    color: 'var(--brand-primary)',
                    borderColor: 'var(--brand-primary-border)',
                  }}
                  className="px-2.5 py-1 rounded-xl border text-[11px] font-semibold"
                >
                  Active Status
                </span>
              </div>
              <div className="text-right">
                <div className="text-[10px] text-slate-400">Active Streams</div>
                <div className="text-xs font-bold text-slate-900 dark:text-white font-mono">
                  14,892 <span className="text-[10px] text-emerald-500 font-sans">+8.4%</span>
                </div>
              </div>
            </div>

            {/* Mini Simulated Data Row */}
            <div className="pt-2 border-t border-slate-100 dark:border-white/5 flex items-center justify-between text-[11px]">
              <span className="text-slate-600 dark:text-slate-300 font-medium truncate max-w-[200px]">
                #104 · Re:Zero - Season 3 Episode 08
              </span>
              <span className="text-slate-400 text-[10px]">99.8% Healthy</span>
            </div>
          </div>
        </div>

        {/* Tab Navigation */}
        <div className="px-3 pt-2 border-b border-slate-200/80 dark:border-white/10 grid grid-cols-4 gap-1 shrink-0 text-[11px]">
          {(
            [
              { id: 'appearance', label: 'Appearance', icon: IconSun },
              { id: 'layout', label: 'Layout', icon: IconSliders },
              { id: 'typography', label: 'Type & FX', icon: IconType },
              { id: 'presets', label: 'Presets', icon: IconLayers },
            ] as const
          ).map((tab) => {
            const Icon = tab.icon;
            const active = activeTab === tab.id;
            return (
              <button
                key={tab.id}
                type="button"
                onClick={() => setActiveTab(tab.id)}
                style={active ? { borderColor: 'var(--brand-primary)', color: 'var(--brand-primary)' } : undefined}
                className={`flex items-center justify-center gap-1.5 px-2 py-2 border-b-2 font-semibold transition whitespace-nowrap ${
                  active
                    ? ''
                    : 'border-transparent text-slate-500 hover:text-slate-900 dark:hover:text-slate-200'
                }`}
              >
                <Icon size={13} />
                <span>{tab.label}</span>
              </button>
            );
          })}
        </div>

        {/* Drawer Content Body */}
        <div className="flex-1 overflow-y-auto p-4 sm:p-5 space-y-6 text-xs">
          {/* TAB 1: APPEARANCE & ACCENTS */}
          {activeTab === 'appearance' && (
            <div className="space-y-5">
              {/* Theme Mode Selector */}
              <div>
                <label className="block font-bold text-slate-800 dark:text-slate-200 mb-2">
                  Theme Appearance Mode
                </label>
                <div className="grid grid-cols-2 sm:grid-cols-4 gap-2">
                  {(
                    [
                      { id: 'dark', label: 'Dark Mode', icon: IconMoon },
                      { id: 'light', label: 'Light Mode', icon: IconSun },
                      { id: 'oled', label: 'OLED Black', icon: IconSmartphone },
                      { id: 'system', label: 'System OS', icon: IconMonitor },
                    ] as const
                  ).map((m) => {
                    const Icon = m.icon;
                    const selected = config.mode === m.id;
                    return (
                      <button
                        key={m.id}
                        type="button"
                        onClick={() => updateConfig({ mode: m.id as ThemeMode })}
                        className={`p-3 rounded-xl border flex flex-col items-center justify-center gap-1.5 text-center transition ${
                          selected
                            ? 'bg-orange-500/10 border-orange-500 text-orange-600 dark:text-orange-400 font-bold shadow-xs'
                            : 'border-slate-200 dark:border-white/10 hover:border-slate-300 dark:hover:border-white/20 text-slate-600 dark:text-slate-400'
                        }`}
                      >
                        <Icon size={18} />
                        <span className="text-[11px]">{m.label}</span>
                      </button>
                    );
                  })}
                </div>
              </div>

              {/* Dark Mode Surface Tint Selector */}
              <div>
                <div className="flex items-center justify-between mb-2">
                  <label className="block font-bold text-slate-800 dark:text-slate-200">
                    Dark Mode Surface Tint
                  </label>
                  <span className="text-[11px] text-slate-400">
                    {DARK_TINT_OPTIONS[config.darkTint || 'neutral']?.label}
                  </span>
                </div>
                <div className="grid grid-cols-2 gap-2">
                  {(Object.keys(DARK_TINT_OPTIONS) as DarkTintOption[]).map((tintKey) => {
                    const tint = DARK_TINT_OPTIONS[tintKey];
                    const selected = (config.darkTint || 'neutral') === tintKey;
                    return (
                      <button
                        key={tintKey}
                        type="button"
                        onClick={() =>
                          updateConfig({
                            darkTint: tintKey,
                            mode: tintKey === 'oled' ? 'oled' : config.mode === 'oled' ? 'dark' : config.mode,
                          })
                        }
                        className={`p-2.5 rounded-xl border flex items-center gap-2.5 text-left transition ${
                          selected
                            ? 'border-slate-900 dark:border-white shadow-xs font-semibold ring-1 ring-slate-900 dark:ring-white'
                            : 'border-slate-200 dark:border-white/10 hover:border-slate-300 dark:hover:border-white/20'
                        }`}
                      >
                        <div className="flex items-center shrink-0">
                          <span
                            className="w-4 h-4 rounded-l-md border border-white/15"
                            style={{ backgroundColor: tint.bgHex }}
                            title={`Background ${tint.bgHex}`}
                          />
                          <span
                            className="w-4 h-4 rounded-r-md border border-l-0 border-white/15"
                            style={{ backgroundColor: tint.fgHex }}
                            title={`Surface ${tint.fgHex}`}
                          />
                        </div>
                        <div className="min-w-0 flex-1">
                          <div className="text-[11px] font-semibold text-slate-800 dark:text-slate-200 truncate">
                            {tint.label}
                          </div>
                          <div className="text-[10px] text-slate-400 truncate">
                            {tint.description}
                          </div>
                        </div>
                      </button>
                    );
                  })}
                </div>
              </div>

              {/* Accent Color Palette Selection */}
              <div>
                <div className="flex items-center justify-between mb-2">
                  <label className="block font-bold text-slate-800 dark:text-slate-200">
                    Primary Accent Color
                  </label>
                  <span className="text-[11px] text-slate-400">
                    {config.accent === 'custom'
                      ? `Custom (${config.customHexAccent})`
                      : ACCENT_PALETTES[config.accent]?.label}
                  </span>
                </div>

                <div className="grid grid-cols-2 sm:grid-cols-3 gap-2">
                  {(Object.keys(ACCENT_PALETTES) as Exclude<AccentColor, 'custom'>[]).map((key) => {
                    const pal = ACCENT_PALETTES[key];
                    const selected = config.accent === key;
                    return (
                      <button
                        key={key}
                        type="button"
                        onClick={() => updateConfig({ accent: key })}
                        className={`p-2.5 rounded-xl border flex items-center gap-2 text-left transition ${
                          selected
                            ? 'border-slate-900 dark:border-white shadow-xs font-semibold ring-1 ring-slate-900 dark:ring-white'
                            : 'border-slate-200 dark:border-white/10 hover:border-slate-300 dark:hover:border-white/20'
                        }`}
                      >
                        <span
                          className="w-4 h-4 rounded-full shrink-0 shadow-xs flex items-center justify-center"
                          style={{ backgroundColor: pal.primary }}
                        >
                          {selected && <IconCheck size={10} className="text-white" />}
                        </span>
                        <div className="min-w-0">
                          <div className="text-[11px] font-medium text-slate-800 dark:text-slate-200 truncate">
                            {pal.label}
                          </div>
                        </div>
                      </button>
                    );
                  })}
                </div>

                {/* Custom Hex Color Picker */}
                <div className="mt-3 p-3 rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] flex items-center justify-between gap-3">
                  <div>
                    <div className="font-semibold text-slate-800 dark:text-slate-200">
                      Custom Corporate Hex Color
                    </div>
                    <div className="text-[10px] text-slate-400">
                      Input brand hex code for exact whitelabeling
                    </div>
                  </div>
                  <div className="flex items-center gap-2">
                    <input
                      type="color"
                      aria-label="Pick custom corporate hex color"
                      value={config.customHexAccent || '#ea580c'}
                      onChange={(e) =>
                        updateConfig({ accent: 'custom', customHexAccent: e.target.value })
                      }
                      className="w-8 h-8 rounded-lg cursor-pointer border border-slate-200 dark:border-white/20 bg-transparent p-0.5"
                      title="Pick custom hex color"
                    />
                    <input
                      type="text"
                      aria-label="Custom corporate hex color value"
                      value={config.customHexAccent}
                      onChange={(e) =>
                        updateConfig({ accent: 'custom', customHexAccent: e.target.value })
                      }
                      placeholder="#ea580c"
                      className="w-20 px-2 py-1 rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 text-[11px] font-mono uppercase"
                    />
                  </div>
                </div>
              </div>

              {/* High Contrast Accessibility Toggle */}
              <div className="p-3.5 rounded-xl border border-slate-200 dark:border-white/10 flex items-center justify-between">
                <div>
                  <div className="font-semibold text-slate-800 dark:text-slate-200 flex items-center gap-1.5">
                    <IconEye size={14} className="text-orange-500" />
                    <span>High Contrast Mode (WCAG AAA)</span>
                  </div>
                  <div className="text-[11px] text-slate-500 mt-0.5">
                    Reinforces component borders and enhances contrast in bright environments
                  </div>
                </div>
                <input
                  type="checkbox"
                  aria-label="High Contrast Mode (WCAG AAA)"
                  checked={config.highContrast}
                  onChange={(e) => updateConfig({ highContrast: e.target.checked })}
                  className="h-4 w-4 rounded accent-orange-600 cursor-pointer"
                />
              </div>
            </div>
          )}

          {/* TAB 2: LAYOUT & DENSITY */}
          {activeTab === 'layout' && (
            <div className="space-y-5">
              {/* Density Mode */}
              <div>
                <label className="block font-bold text-slate-800 dark:text-slate-200 mb-2">
                  Information Density
                </label>
                <div className="grid grid-cols-3 gap-2">
                  {(
                    [
                      {
                        id: 'compact',
                        label: 'Compact',
                        desc: 'Tighter table rows and dense spacing for multi-monitor power users.',
                      },
                      {
                        id: 'comfortable',
                        label: 'Comfortable',
                        desc: 'Balanced spacing and standard ergonomics for daily administration.',
                      },
                      {
                        id: 'spacious',
                        label: 'Spacious',
                        desc: 'Generous padding and larger click targets for executive dashboards.',
                      },
                    ] as const
                  ).map((d) => {
                    const selected = config.density === d.id;
                    return (
                      <button
                        key={d.id}
                        type="button"
                        onClick={() => updateConfig({ density: d.id as DensityMode })}
                        className={`p-3 rounded-xl border text-left transition ${
                          selected
                            ? 'bg-orange-500/10 border-orange-500 text-orange-600 dark:text-orange-400 font-bold shadow-xs'
                            : 'border-slate-200 dark:border-white/10 hover:border-slate-300 dark:hover:border-white/20 text-slate-600 dark:text-slate-400'
                        }`}
                      >
                        <div className="text-xs font-semibold">{d.label}</div>
                        <div className="text-[10px] text-slate-400 mt-1 line-clamp-2 leading-tight">
                          {d.desc}
                        </div>
                      </button>
                    );
                  })}
                </div>
              </div>

              {/* Corner Radius & Geometry */}
              <div>
                <label className="block font-bold text-slate-800 dark:text-slate-200 mb-2">
                  Corner Geometry &amp; Border Radius
                </label>
                <div className="grid grid-cols-3 gap-2">
                  {(
                    [
                      { id: 'sharp', label: 'Sharp Technical', desc: 'Precision 2px corners' },
                      { id: 'standard', label: 'Modern Enterprise', desc: 'Balanced 12px corners' },
                      { id: 'pill', label: 'Fluid Pill', desc: 'Full curved geometry' },
                    ] as const
                  ).map((r) => {
                    const selected = config.radius === r.id;
                    return (
                      <button
                        key={r.id}
                        type="button"
                        onClick={() => updateConfig({ radius: r.id as RadiusOption })}
                        className={`p-3 rounded-xl border text-left transition ${
                          selected
                            ? 'bg-orange-500/10 border-orange-500 text-orange-600 dark:text-orange-400 font-bold shadow-xs'
                            : 'border-slate-200 dark:border-white/10 hover:border-slate-300 dark:hover:border-white/20 text-slate-600 dark:text-slate-400'
                        }`}
                      >
                        <div className="text-xs font-semibold">{r.label}</div>
                        <div className="text-[10px] text-slate-400 mt-1">{r.desc}</div>
                      </button>
                    );
                  })}
                </div>
              </div>

              {/* Content Width Constraint */}
              <div>
                <label className="block font-bold text-slate-800 dark:text-slate-200 mb-2">
                  Content Canvas Max-Width
                </label>
                <div className="grid grid-cols-2 gap-2">
                  {(
                    [
                      {
                        id: 'contained',
                        label: 'Contained (1600px)',
                        desc: 'Centers content on ultra-wide screens for focused scanning.',
                        icon: IconMaximize,
                      },
                      {
                        id: 'full',
                        label: 'Fluid Full-Bleed (100%)',
                        desc: 'Fills entire monitor width for massive catalog grids and logs.',
                        icon: IconMaximize,
                      },
                    ] as const
                  ).map((w) => {
                    const selected = config.contentWidth === w.id;
                    return (
                      <button
                        key={w.id}
                        type="button"
                        onClick={() =>
                          updateConfig({ contentWidth: w.id as ContentWidthOption })
                        }
                        className={`p-3 rounded-xl border text-left transition ${
                          selected
                            ? 'bg-orange-500/10 border-orange-500 text-orange-600 dark:text-orange-400 font-bold shadow-xs'
                            : 'border-slate-200 dark:border-white/10 hover:border-slate-300 dark:hover:border-white/20 text-slate-600 dark:text-slate-400'
                        }`}
                      >
                        <div className="text-xs font-semibold">{w.label}</div>
                        <div className="text-[10px] text-slate-400 mt-1">{w.desc}</div>
                      </button>
                    );
                  })}
                </div>
              </div>
              {/* Default Launch Section */}
              <div>
                <label className="block font-bold text-slate-800 dark:text-slate-200 mb-1">
                  Default Launch Workspace Tab
                </label>
                <p className="text-[11px] text-slate-500 mb-2">
                  Used when opening the console without a URL hash or prior saved tab.
                </p>
                <CustomSelect
                  value={config.defaultTab}
                  onChange={(val) => updateConfig({ defaultTab: val as any })}
                  size="md"
                  searchable={true}
                  className="w-full"
                  options={[
                    { value: 'overview', label: 'Executive Overview' },
                    { value: 'analytics', label: 'Analytics & BI' },
                    { value: 'catalog', label: 'Catalog Grid' },
                    { value: 'discover', label: 'Discover Rails & Shelves' },
                    { value: 'curations', label: 'Spotlights & Pins' },
                    { value: 'posts', label: 'Feed & Post Studio' },
                    { value: 'content-studio', label: 'Content Studio' },
                    { value: 'users', label: 'Users & Permissions' },
                    { value: 'user-analytics', label: 'User & Telemetry Analytics' },
                    { value: 'reports', label: 'Issue Reports' },
                    { value: 'sync', label: 'Sync & Backups' },
                    { value: 'api-telemetry', label: 'API Gateway Telemetry' },
                    { value: 'security-incidents', label: 'Security Incident Flow' },
                    { value: 'audit', label: 'Audit Logs & Telemetry' },
                    { value: 'settings', label: 'System Settings' },
                  ]}
                />
              </div>
            </div>
          )}

          {/* TAB 3: TYPOGRAPHY & FX */}
          {activeTab === 'typography' && (
            <div className="space-y-5">
              {/* Font Family Selection */}
              <div>
                <label className="block font-bold text-slate-800 dark:text-slate-200 mb-2">
                  Interface Typography Family
                </label>
                <div className="grid grid-cols-3 gap-2">
                  {(
                    [
                      { id: 'inter', label: 'Inter (Sans)', desc: 'Clean, neutral modern UI' },
                      { id: 'mono', label: 'JetBrains Mono', desc: 'Technical developer look' },
                      { id: 'system', label: 'System Native', desc: 'OS default fonts' },
                    ] as const
                  ).map((f) => {
                    const selected = config.font === f.id;
                    return (
                      <button
                        key={f.id}
                        type="button"
                        onClick={() => updateConfig({ font: f.id as FontOption })}
                        className={`p-3 rounded-xl border text-left transition ${
                          selected
                            ? 'bg-orange-500/10 border-orange-500 text-orange-600 dark:text-orange-400 font-bold shadow-xs'
                            : 'border-slate-200 dark:border-white/10 hover:border-slate-300 dark:hover:border-white/20 text-slate-600 dark:text-slate-400'
                        }`}
                      >
                        <div className="text-xs font-semibold">{f.label}</div>
                        <div className="text-[10px] text-slate-400 mt-1">{f.desc}</div>
                      </button>
                    );
                  })}
                </div>
              </div>

              {/* Tabular Numerals Toggle */}
              <div className="p-3.5 rounded-xl border border-slate-200 dark:border-white/10 flex items-center justify-between">
                <div>
                  <div className="font-semibold text-slate-800 dark:text-slate-200 flex items-center gap-1.5">
                    <IconType size={14} className="text-orange-500" />
                    <span>Tabular Numerals (Equal-width figures)</span>
                  </div>
                  <div className="text-[11px] text-slate-500 mt-0.5">
                    Locks numbers to equal widths to prevent layout shifting during real-time updates
                  </div>
                </div>
                <input
                  type="checkbox"
                  aria-label="Tabular Numerals"
                  checked={config.enableTabularNums}
                  onChange={(e) => updateConfig({ enableTabularNums: e.target.checked })}
                  className="h-4 w-4 rounded accent-orange-600 cursor-pointer"
                />
              </div>

              {/* Glassmorphism / Backdrop Blur Toggle & Transparency Slider */}
              <div className="p-3.5 rounded-xl border border-slate-200 dark:border-white/10 space-y-3">
                <div className="flex items-center justify-between">
                  <div>
                    <div className="font-semibold text-slate-800 dark:text-slate-200 flex items-center gap-1.5">
                      <IconZap size={14} className="text-orange-500" />
                      <span>Frosted Glassmorphism (Backdrop Blur)</span>
                    </div>
                    <div className="text-[11px] text-slate-500 mt-0.5">
                      Soft dark-to-light translucent cards with backdrop blur; disable for opaque surfaces
                    </div>
                  </div>
                  <input
                    type="checkbox"
                    aria-label="Frosted Glassmorphism (Backdrop Blur)"
                    checked={config.enableBackdropBlur}
                    onChange={(e) => updateConfig({ enableBackdropBlur: e.target.checked })}
                    className="h-4 w-4 rounded accent-orange-600 cursor-pointer"
                  />
                </div>

                <div className="pt-2.5 border-t border-slate-200/70 dark:border-white/[0.06] space-y-2">
                  <div className="flex items-center justify-between gap-2">
                    <div>
                      <div className="font-semibold text-slate-800 dark:text-slate-200 flex items-center gap-1.5">
                        <IconSliders size={13} className="text-orange-500" />
                        <span>Glass Transparency</span>
                      </div>
                      <div className="text-[11px] text-slate-500 mt-0.5">
                        {config.enableBackdropBlur
                          ? 'Controls glass surface translucency across panels, cards, and overlays'
                          : 'Turn on Frosted Glassmorphism above to apply live transparency'}
                      </div>
                    </div>
                    <div className="flex items-center gap-1.5 shrink-0">
                      {(config.glassTransparency ?? 48) !== 48 && (
                        <button
                          type="button"
                          onClick={() => updateConfig({ glassTransparency: 48 })}
                          className="text-[11px] font-semibold text-orange-600 dark:text-orange-400 hover:underline"
                        >
                          Reset
                        </button>
                      )}
                      <span className="px-2 py-0.5 rounded-md bg-orange-500/15 text-orange-600 dark:text-orange-400 font-mono text-[11px] font-bold">
                        {Math.round(config.glassTransparency ?? 48)}%
                      </span>
                    </div>
                  </div>
                  <input
                    type="range"
                    aria-label="Glass Transparency"
                    min={15}
                    max={85}
                    step={1}
                    value={config.glassTransparency ?? 48}
                    onChange={(e) => updateConfig({ glassTransparency: Number(e.target.value) })}
                    className="w-full accent-orange-600 cursor-pointer h-1.5 rounded-lg"
                  />
                </div>
              </div>

              {/* Reduced Motion Toggle */}
              <div className="p-3.5 rounded-xl border border-slate-200 dark:border-white/10 flex items-center justify-between">
                <div>
                  <div className="font-semibold text-slate-800 dark:text-slate-200 flex items-center gap-1.5">
                    <IconZap size={14} className="text-orange-500" />
                    <span>Instant Mode (Reduced Motion)</span>
                  </div>
                  <div className="text-[11px] text-slate-500 mt-0.5">
                    Disables spring keyframe animations for instant snappy page transitions
                  </div>
                </div>
                <input
                  type="checkbox"
                  aria-label="Instant Mode (Reduced Motion)"
                  checked={config.enableReducedMotion}
                  onChange={(e) => updateConfig({ enableReducedMotion: e.target.checked })}
                  className="h-4 w-4 rounded accent-orange-600 cursor-pointer"
                />
              </div>
            </div>
          )}

          {/* TAB 4: PRESETS & EXPORT */}
          {activeTab === 'presets' && (
            <div className="space-y-5">
              <div>
                <label className="block font-bold text-slate-800 dark:text-slate-200 mb-1">
                  1-Click Curated Presets
                </label>
                <p className="text-[11px] text-slate-400 mb-3">
                  Instantly configure cohesive aesthetic setups tailored for specific workflows.
                </p>

                <div className="grid grid-cols-1 sm:grid-cols-2 gap-2.5">
                  {CURATED_PRESETS.map((preset) => (
                    <button
                      key={preset.id}
                      type="button"
                      onClick={() => {
                        applyPreset(preset);
                        onToast(`Applied preset: ${preset.name}`, 'ok');
                      }}
                      className="p-3 rounded-xl border border-slate-200 dark:border-white/10 hover:border-orange-500/50 bg-slate-50/60 dark:bg-white/[0.02] text-left transition hover:shadow-xs group"
                    >
                      <div className="flex items-center justify-between">
                        <span className="font-bold text-slate-900 dark:text-white group-hover:text-orange-500 transition">
                          {preset.name}
                        </span>
                        <span className="text-[10px] font-mono px-2 py-0.5 rounded-md bg-slate-200/60 dark:bg-white/10 text-slate-600 dark:text-slate-400">
                          {preset.config.mode}
                        </span>
                      </div>
                      <p className="text-[11px] text-slate-500 mt-1 leading-normal">
                        {preset.description}
                      </p>
                    </button>
                  ))}
                </div>
              </div>

              {/* JSON Theme Export & Import Section */}
              <div className="p-3.5 rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] space-y-3">
                <div className="flex items-center justify-between">
                  <div>
                    <div className="font-bold text-slate-800 dark:text-slate-200">
                      Shareable Theme JSON
                    </div>
                    <div className="text-[11px] text-slate-500">
                      Export your setup to clipboard or import a colleague&apos;s theme configuration.
                    </div>
                  </div>
                  <AppButton
                    type="button"
                    variant="secondary"
                    size="sm"
                    onClick={handleCopyJson}
                    leftIcon={<IconCopy size={13} />}
                  >
                    Copy JSON
                  </AppButton>
                </div>

                {showImportBox ? (
                  <div className="space-y-2 pt-2 border-t border-slate-200/80 dark:border-white/10">
                    <textarea
                      rows={3}
                      aria-label="Import theme configuration JSON"
                      value={importJsonInput}
                      onChange={(e) => setImportJsonInput(e.target.value)}
                      placeholder='Paste theme configuration JSON here (e.g. {"mode":"dark","accent":"indigo",...})'
                      className="w-full p-2.5 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 font-mono text-[11px] text-slate-900 dark:text-slate-100"
                    />
                    <div className="flex items-center justify-end gap-2">
                      <button
                        type="button"
                        onClick={() => setShowImportBox(false)}
                        className="px-3 py-1 rounded-lg text-slate-500 hover:text-slate-900 dark:hover:text-white"
                      >
                        Cancel
                      </button>
                      <button
                        type="button"
                        onClick={handleApplyImportedJson}
                        className="px-3.5 py-1 rounded-lg bg-orange-600 text-white font-semibold transition"
                      >
                        Apply JSON
                      </button>
                    </div>
                  </div>
                ) : (
                  <button
                    type="button"
                    onClick={() => setShowImportBox(true)}
                    className="inline-flex items-center gap-1.5 text-xs text-orange-600 dark:text-orange-400 font-semibold hover:underline"
                  >
                    <IconUpload size={13} />
                    <span>Import from Theme JSON string...</span>
                  </button>
                )}
              </div>
            </div>
          )}
        </div>

        {/* Drawer Footer Actions */}
        <div className="p-4 border-t border-slate-200/80 dark:border-white/10 flex items-center justify-between shrink-0">
          <AppButton
            type="button"
            variant="ghost"
            size="sm"
            onClick={() => {
              resetDefaults();
              onToast('Reset workspace settings to default values', 'ok');
            }}
            leftIcon={<IconRotateCcw size={13} />}
            className="hover:text-rose-500"
          >
            Reset to Defaults
          </AppButton>

          <AppButton
            type="button"
            variant="primary"
            size="md"
            onClick={onClose}
          >
            Done
          </AppButton>
        </div>
      </div>
    </div>
  );
};
