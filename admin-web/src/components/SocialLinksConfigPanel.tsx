import React, { useEffect, useState } from 'react';
import {
  IconCheck,
  IconExternalLink,
  IconFilm,
  IconGlobe,
  IconMusic,
  IconPlatformFacebook,
  IconPlatformInstagram,
  IconPlatformTikTok,
  IconPlatformX,
  IconPlatformYoutube,
  IconSend,
  IconTv,
  IconUsers,
} from './MinimalistIcons';
import { CustomSelect } from './CustomDropdown';
import { AppButton } from './ui';

export interface SocialLinkSlot {
  id: string;
  name: string;
  icon: string;
  url: string;
  enabled: boolean;
}

const DEFAULT_SLOTS: SocialLinkSlot[] = [
  { id: 'slot_1', name: 'Discord', icon: 'discord', url: 'https://discord.com', enabled: true },
  { id: 'slot_2', name: 'X / Twitter', icon: 'x', url: 'https://x.com', enabled: true },
  { id: 'slot_3', name: 'YouTube', icon: 'youtube', url: 'https://youtube.com', enabled: true },
  { id: 'slot_4', name: 'Instagram', icon: 'instagram', url: 'https://instagram.com', enabled: true },
  { id: 'slot_5', name: 'Reddit', icon: 'reddit', url: 'https://reddit.com', enabled: true },
  { id: 'slot_6', name: 'Telegram', icon: 'telegram', url: 'https://t.me', enabled: true },
];

const ICON_OPTIONS = [
  { value: 'discord', label: 'Discord / Community' },
  { value: 'x', label: 'X / Twitter' },
  { value: 'youtube', label: 'YouTube' },
  { value: 'instagram', label: 'Instagram' },
  { value: 'reddit', label: 'Reddit / Forum' },
  { value: 'telegram', label: 'Telegram / Chat' },
  { value: 'tiktok', label: 'TikTok' },
  { value: 'facebook', label: 'Facebook' },
  { value: 'twitch', label: 'Streaming / Live' },
  { value: 'music', label: 'Music / Sound' },
  { value: 'film', label: 'Video / Clips' },
  { value: 'globe', label: 'Website / Globe' },
];

export function renderSocialSlotIcon(iconKey: string, className = 'h-4 w-4') {
  switch (iconKey.toLowerCase()) {
    case 'youtube':
      return <IconPlatformYoutube className={className} />;
    case 'tiktok':
      return <IconPlatformTikTok className={className} />;
    case 'instagram':
      return <IconPlatformInstagram className={className} />;
    case 'x':
      return <IconPlatformX className={className} />;
    case 'facebook':
      return <IconPlatformFacebook className={className} />;
    case 'telegram':
      return <IconSend className={className} />;
    case 'discord':
    case 'reddit':
      return <IconUsers className={className} />;
    case 'twitch':
      return <IconTv className={className} />;
    case 'music':
      return <IconMusic className={className} />;
    case 'film':
      return <IconFilm className={className} />;
    default:
      return <IconGlobe className={className} />;
  }
}

interface SocialLinksConfigPanelProps {
  rawValue: unknown;
  canWrite: boolean;
  isSaving: boolean;
  onSave: (slots: SocialLinkSlot[]) => Promise<void>;
}

export const SocialLinksConfigPanel: React.FC<SocialLinksConfigPanelProps> = ({
  rawValue,
  canWrite,
  isSaving,
  onSave,
}) => {
  const [slots, setSlots] = useState<SocialLinkSlot[]>(DEFAULT_SLOTS);
  const [dirty, setDirty] = useState(false);

  useEffect(() => {
    if (Array.isArray(rawValue) && rawValue.length > 0) {
      const normalized: SocialLinkSlot[] = DEFAULT_SLOTS.map((fallback, idx) => {
        const entry = rawValue[idx];
        if (!entry || typeof entry !== 'object') return fallback;
        const obj = entry as Record<string, unknown>;
        return {
          id: String(obj.id || fallback.id),
          name: String(obj.name ?? fallback.name),
          icon: String(obj.icon || fallback.icon),
          url: String(obj.url ?? fallback.url),
          enabled: typeof obj.enabled === 'boolean' ? obj.enabled : true,
        };
      });
      setSlots(normalized);
      setDirty(false);
    }
  }, [rawValue]);

  const updateSlot = (index: number, patch: Partial<SocialLinkSlot>) => {
    setSlots((prev) => prev.map((s, i) => (i === index ? { ...s, ...patch } : s)));
    setDirty(true);
  };

  return (
    <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div>
          <h3 className="text-sm font-semibold flex items-center gap-2">
            <IconGlobe className="h-4 w-4 text-orange-500" />
            Our Social Links (3x2 Grid — 6 Slots)
          </h3>
          <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
            Configure the 6 social links shown below recommendations on the Anime Detail right sidebar (and bottom on mobile).
          </p>
        </div>
        <AppButton
          variant="primary"
          size="sm"
          disabled={!canWrite || !dirty}
          isLoading={isSaving}
          leftIcon={<IconCheck className="h-3.5 w-3.5" />}
          onClick={() => onSave(slots)}
        >
          Save Social Links
        </AppButton>
      </div>

      {/* 3x2 Editor Grid */}
      <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-3">
        {slots.map((slot, idx) => (
          <div
            key={slot.id}
            className="rounded-xl border border-slate-200/80 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02] p-3.5 space-y-2.5"
          >
            <div className="flex items-center justify-between gap-2">
              <div className="flex items-center gap-2 min-w-0">
                <span className="w-7 h-7 rounded-lg bg-orange-500/10 border border-orange-500/20 text-orange-500 flex items-center justify-center shrink-0">
                  {renderSocialSlotIcon(slot.icon, 'h-3.5 w-3.5')}
                </span>
                <span className="text-xs font-bold text-slate-800 dark:text-slate-200">
                  Slot {idx + 1}
                </span>
              </div>
              <label className="inline-flex items-center gap-1.5 text-[11px] text-slate-500 dark:text-slate-400 cursor-pointer select-none">
                <span>{slot.enabled ? 'Visible' : 'Hidden'}</span>
                <input
                  type="checkbox"
                  checked={slot.enabled}
                  disabled={!canWrite}
                  onChange={(e) => updateSlot(idx, { enabled: e.target.checked })}
                  className="rounded border-slate-300 dark:border-white/20 text-orange-600 focus:ring-orange-500"
                />
              </label>
            </div>

            <div className="space-y-2">
              <div>
                <label className="block text-[10px] font-semibold uppercase tracking-wider text-slate-400 mb-1">
                  Icon
                </label>
                <CustomSelect
                  value={slot.icon}
                  onChange={(v) => updateSlot(idx, { icon: v })}
                  options={ICON_OPTIONS}
                  className="w-full"
                />
              </div>

              <div>
                <label htmlFor={`social-slot-name-${idx}`} className="block text-[10px] font-semibold uppercase tracking-wider text-slate-400 mb-1">
                  Display Name
                </label>
                <input
                  id={`social-slot-name-${idx}`}
                  type="text"
                  maxLength={40}
                  disabled={!canWrite}
                  value={slot.name}
                  onChange={(e) => updateSlot(idx, { name: e.target.value })}
                  placeholder={`Social ${idx + 1}`}
                  className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0f141f] px-2.5 py-1.5 text-xs text-slate-900 dark:text-slate-100 outline-none focus:border-orange-500"
                />
              </div>

              <div>
                <label htmlFor={`social-slot-url-${idx}`} className="block text-[10px] font-semibold uppercase tracking-wider text-slate-400 mb-1">
                  Link URL
                </label>
                <input
                  id={`social-slot-url-${idx}`}
                  type="url"
                  disabled={!canWrite}
                  value={slot.url}
                  onChange={(e) => updateSlot(idx, { url: e.target.value })}
                  placeholder="https://..."
                  className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0f141f] px-2.5 py-1.5 text-xs font-mono text-slate-900 dark:text-slate-100 outline-none focus:border-orange-500"
                />
              </div>
            </div>
          </div>
        ))}
      </div>

      {/* Live 3x2 Preview Strip */}
      <div className="rounded-xl border border-dashed border-slate-200 dark:border-white/10 p-3 bg-slate-50/40 dark:bg-white/[0.01]">
        <p className="text-[10px] font-semibold uppercase tracking-wider text-slate-400 mb-2">
          Sidebar 3x2 Preview
        </p>
        <div className="grid grid-cols-3 gap-2 max-w-sm">
          {slots.map((slot) => (
            <div
              key={`prev-${slot.id}`}
              className={`rounded-lg border px-2 py-2 flex flex-col items-center justify-center gap-1 text-center ${
                slot.enabled
                  ? 'border-slate-200 dark:border-white/10 bg-white dark:bg-[#0f141f] text-slate-700 dark:text-slate-200'
                  : 'border-slate-200/50 dark:border-white/5 opacity-40 text-slate-400'
              }`}
            >
              <span className="text-orange-500">{renderSocialSlotIcon(slot.icon, 'h-4 w-4')}</span>
              <span className="text-[11px] font-medium truncate w-full flex items-center justify-center gap-1">
                <span className="truncate">{slot.name || 'Link'}</span>
                <IconExternalLink className="h-2.5 w-2.5 shrink-0 opacity-60" />
              </span>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
};
