import React from 'react';
import { useMutation, useQuery, useQueryClient, type UseMutationResult, type UseQueryResult } from '@tanstack/react-query';
import {
  IconSliders,
  IconBell,
  IconCheckCircle,
  IconLock,
  IconLayers,
  IconZap,
  IconSync,
  IconDownload,
  IconRefresh,
  IconServer,
  IconDatabase,
  IconShield,
  IconEditMinimal,
} from '../MinimalistIcons';
import { AppButton } from '../ui';
import { SettingSwitch } from './SettingSwitch';
import { adminApi } from '../../lib/api';
import { extractErrorMessage } from '../../lib/errorUtils';
import type { SystemSettingItem } from '../../types/admin';

interface SettingsOperationsTabProps {
  canBackup: boolean;
  canWriteSettings: boolean;
  settingsQuery: UseQueryResult<SystemSettingItem[], Error>;
  settingsMap: Map<string, SystemSettingItem>;
  getSetting: (key: string) => SystemSettingItem | undefined;
  draftStrings: Record<string, string>;
  setDraftStrings: React.Dispatch<React.SetStateAction<Record<string, string>>>;
  handleSaveStringSetting: (key: string) => void;
  handleSaveNumberSetting: (key: string, num: number) => void;
  updateSettingMut: UseMutationResult<SystemSettingItem, unknown, { key: string; value: unknown }>;
  unmappedSettings: SystemSettingItem[];
  openObjectEditor: (key: string, value: unknown) => void;
  openLaunchAdModal: (targetKey?: 'launch_ad_payload' | 'detail_sidebar_ad_payload' | 'detail_sidebar_ad_secondary_payload') => void;
  onSelectTab: (tab: 'features' | 'operations' | 'storage' | 'redis' | 'auth-security' | 'ai-llm' | 'broadcast') => void;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
}

export const SettingsOperationsTab: React.FC<SettingsOperationsTabProps> = ({
  canBackup,
  canWriteSettings,
  settingsQuery,
  settingsMap,
  getSetting,
  draftStrings,
  setDraftStrings,
  handleSaveStringSetting,
  handleSaveNumberSetting,
  updateSettingMut,
  unmappedSettings,
  openObjectEditor,
  openLaunchAdModal,
  onSelectTab,
  onToast,
}) => {
  const qc = useQueryClient();

  const backupsQuery = useQuery({
    queryKey: ['admin-backups'],
    queryFn: adminApi.getBackups,
    enabled: canBackup,
  });

  const integrityQuery = useQuery({
    queryKey: ['admin-backup-integrity'],
    queryFn: adminApi.getDatabaseIntegrity,
    enabled: canBackup,
  });

  const createBackupMut = useMutation({
    mutationFn: adminApi.createManagedBackup,
    onSuccess: (data) => {
      qc.invalidateQueries({ queryKey: ['admin-backups'] });
      qc.invalidateQueries({ queryKey: ['admin-backup-integrity'] });
      onToast(`Snapshot ${data.filename} (${data.size_mb} MB) created successfully. Integrity: ${data.integrity}`);
    },
    onError: (err: unknown) => {
      onToast(`Failed to create snapshot: ${extractErrorMessage(err)}`, 'err');
    },
  });

  return (
        <div className="space-y-6 animate-tab-enter gpu-layer">
          <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
            {/* Maintenance Mode */}
            {(() => {
              const s = getSetting('maintenance_mode');
              const val = Boolean(s?.value);
              return (
                <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 flex flex-col justify-between shadow-xs">
                  <div>
                    <div className="flex items-center justify-between">
                      <span className="text-sm font-semibold flex items-center gap-2">
                        <IconLock className="h-4 w-4 text-orange-500" />
                        Maintenance Mode
                      </span>
                      <span
                        className={`rounded px-2 py-0.5 text-[10px] font-mono font-bold uppercase ${
                          val ? 'bg-rose-500/15 text-rose-500' : 'bg-emerald-500/15 text-emerald-500'
                        }`}
                      >
                        {val ? 'Active' : 'Disabled'}
                      </span>
                    </div>
                    <p className="text-xs text-slate-500 dark:text-slate-400 mt-1.5 leading-relaxed">
                      {s?.description ||
                        'Displays a system maintenance banner on client devices and blocks state mutations.'}
                    </p>
                  </div>

                  <div className="pt-4 mt-4 border-t border-slate-100 dark:border-white/5 flex items-center justify-between">
                    <span className="text-xs font-mono text-slate-400">maintenance_mode</span>
                    <button
                      type="button"
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      onClick={() => updateSettingMut.mutate({ key: 'maintenance_mode', value: !val })}
                      className={`px-3 py-1.5 rounded-lg text-xs font-semibold shadow-xs transition disabled:opacity-50 ${
                        val
                          ? 'bg-emerald-600 hover:bg-emerald-500 text-white'
                          : 'bg-rose-600 hover:bg-rose-500 text-white'
                      }`}
                    >
                      {val ? 'Deactivate Maintenance' : 'Activate Maintenance'}
                    </button>
                  </div>
                </div>
              );
            })()}

            {/* User Registration Toggle */}
            {(() => {
              const s = getSetting('allow_registration');
              const val = typeof s?.value === 'boolean' ? s.value : true;
              return (
                <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 flex flex-col justify-between shadow-xs">
                  <div>
                    <div className="flex items-center justify-between">
                      <span className="text-sm font-semibold flex items-center gap-2">
                        <IconLock className="h-4 w-4 text-orange-500" />
                        Public User Registrations
                      </span>
                      <span
                        className={`rounded px-2 py-0.5 text-[10px] font-mono font-bold uppercase ${
                          val ? 'bg-emerald-500/15 text-emerald-500' : 'bg-amber-500/15 text-amber-500'
                        }`}
                      >
                        {val ? 'Open' : 'Restricted'}
                      </span>
                    </div>
                    <p className="text-xs text-slate-500 dark:text-slate-400 mt-1.5 leading-relaxed">
                      {s?.description ||
                        'Controls whether new visitors can register fresh accounts on the client platform.'}
                    </p>
                  </div>

                  <div className="pt-4 mt-4 border-t border-slate-100 dark:border-white/5 flex items-center justify-between">
                    <span className="text-xs font-mono text-slate-400">allow_registration</span>
                    <button
                      type="button"
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      onClick={() => updateSettingMut.mutate({ key: 'allow_registration', value: !val })}
                      className={`px-3 py-1.5 rounded-lg text-xs font-semibold shadow-xs transition disabled:opacity-50 ${
                        val
                          ? 'bg-amber-600 hover:bg-amber-500 text-white'
                          : 'bg-emerald-600 hover:bg-emerald-500 text-white'
                      }`}
                    >
                      {val ? 'Close Registration' : 'Open Registration'}
                    </button>
                  </div>
                </div>
              );
            })()}

            {/* AniTrack Community Ratings Toggle */}
            {(() => {
              const s = getSetting('anitrack_ratings_enabled');
              const val = typeof s?.value === 'boolean' ? s.value : true;
              return (
                <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 flex flex-col justify-between shadow-xs">
                  <div>
                    <div className="flex items-center justify-between">
                      <span className="text-sm font-semibold flex items-center gap-2">
                        <IconZap className="h-4 w-4 text-orange-500" />
                        Community Ratings
                      </span>
                      <span
                        className={`rounded px-2 py-0.5 text-[10px] font-mono font-bold uppercase ${
                          val ? 'bg-emerald-500/15 text-emerald-500' : 'bg-slate-500/15 text-slate-400'
                        }`}
                      >
                        {val ? 'Enabled' : 'Disabled'}
                      </span>
                    </div>
                    <p className="text-xs text-slate-500 dark:text-slate-400 mt-1.5 leading-relaxed">
                      {s?.description ||
                        'Allows users to rate anime entries on a 1-10 scale and calculate aggregate AniTrack scores.'}
                    </p>
                  </div>

                  <div className="pt-4 mt-4 border-t border-slate-100 dark:border-white/5 flex items-center justify-between">
                    <span className="text-xs font-mono text-slate-400">anitrack_ratings_enabled</span>
                    <button
                      type="button"
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      onClick={() =>
                        updateSettingMut.mutate({ key: 'anitrack_ratings_enabled', value: !val })
                      }
                      className={`px-3 py-1.5 rounded-lg text-xs font-semibold shadow-xs transition disabled:opacity-50 ${
                        val
                          ? 'bg-slate-200 dark:bg-white/10 text-slate-800 dark:text-slate-200'
                          : 'bg-orange-600 hover:bg-orange-500 text-white'
                      }`}
                    >
                      {val ? 'Disable Ratings' : 'Enable Ratings'}
                    </button>
                  </div>
                </div>
              );
            })()}

            {/* Guest Watchlist Limit (Numeric Input) */}
            {(() => {
              const s = getSetting('max_watchlist_guest_preview');
              const currentVal = typeof s?.value === 'number' ? s.value : 15;
              const draftVal = draftStrings['max_watchlist_guest_preview'] ?? String(currentVal);
              return (
                <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 flex flex-col justify-between shadow-xs">
                  <div>
                    <div className="flex items-center justify-between">
                      <span className="text-sm font-semibold flex items-center gap-2">
                        <IconLock className="h-4 w-4 text-orange-500" />
                        Guest Preview Threshold
                      </span>
                      <span className="rounded bg-sky-500/15 text-sky-600 dark:text-sky-400 px-2 py-0.5 text-[10px] font-mono font-bold">
                        {currentVal} items
                      </span>
                    </div>
                    <p className="text-xs text-slate-500 dark:text-slate-400 mt-1.5 leading-relaxed">
                      {s?.description ||
                        'Maximum number of watchlist and catalog items non-logged in users can inspect.'}
                    </p>
                  </div>

                  <div className="pt-4 mt-4 border-t border-slate-100 dark:border-white/5 flex items-center justify-between gap-3">
                    <span className="text-xs font-mono text-slate-400">max_watchlist_guest_preview</span>
                    <div className="inline-flex items-center gap-1.5">
                      <input
                        type="number"
                        aria-label="Max watchlist guest preview count"
                        min={1}
                        max={100}
                        value={draftVal}
                        onChange={(e) =>
                          setDraftStrings((prev) => ({
                            ...prev,
                            max_watchlist_guest_preview: e.target.value,
                          }))
                        }
                        className="w-16 rounded border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2 py-1 text-xs font-mono outline-none focus:border-orange-500 text-center"
                      />
                      <button
                        type="button"
                        onClick={() =>
                          handleSaveNumberSetting('max_watchlist_guest_preview', Number(draftVal))
                        }
                        disabled={Number(draftVal) === currentVal}
                        className="px-2.5 py-1 rounded bg-orange-600 hover:bg-orange-500 disabled:opacity-40 text-white text-xs font-semibold transition"
                      >
                        Save
                      </button>
                    </div>
                  </div>
                </div>
              );
            })()}

            {/* Scheduled AniList & Jikan Background Sync Worker */}
            {(() => {
              const s = getSetting('anilist_sync_enabled');
              const val = typeof s?.value === 'boolean' ? s.value : true;
              return (
                <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 flex flex-col justify-between shadow-xs">
                  <div>
                    <div className="flex items-center justify-between">
                      <span className="text-sm font-semibold flex items-center gap-2">
                        <IconSync className="h-4 w-4 text-orange-500" />
                        AniList &amp; Jikan Ingestion Worker
                      </span>
                      <span
                        className={`rounded px-2 py-0.5 text-[10px] font-mono font-bold uppercase ${
                          val ? 'bg-emerald-500/15 text-emerald-500' : 'bg-rose-500/15 text-rose-500'
                        }`}
                      >
                        {val ? 'Running' : 'Paused'}
                      </span>
                    </div>
                    <p className="text-xs text-slate-500 dark:text-slate-400 mt-1.5 leading-relaxed">
                      {s?.description ||
                        'Controls scheduled automated background ingestion of airing schedules, trending stats, and external media.'}
                    </p>
                  </div>

                  <div className="pt-4 mt-4 border-t border-slate-100 dark:border-white/5 flex items-center justify-between">
                    <span className="text-xs font-mono text-slate-400">anilist_sync_enabled</span>
                    <button
                      type="button"
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      onClick={() =>
                        updateSettingMut.mutate({ key: 'anilist_sync_enabled', value: !val })
                      }
                      className={`px-3 py-1.5 rounded-lg text-xs font-semibold shadow-xs transition disabled:opacity-50 ${
                        val
                          ? 'bg-rose-600/90 hover:bg-rose-600 text-white'
                          : 'bg-emerald-600 hover:bg-emerald-500 text-white'
                      }`}
                    >
                      {val ? 'Pause Sync Worker' : 'Resume Sync Worker'}
                    </button>
                  </div>
                </div>
              );
            })()}

            {/* Automated Social Broadcast Workers */}
            {(() => {
              const s = getSetting('social_webhooks_enabled');
              const val = typeof s?.value === 'boolean' ? s.value : true;
              return (
                <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 flex flex-col justify-between shadow-xs">
                  <div>
                    <div className="flex items-center justify-between">
                      <span className="text-sm font-semibold flex items-center gap-2">
                        <IconBell className="h-4 w-4 text-orange-500" />
                        Social Webhooks Dispatcher
                      </span>
                      <span
                        className={`rounded px-2 py-0.5 text-[10px] font-mono font-bold uppercase ${
                          val ? 'bg-emerald-500/15 text-emerald-500' : 'bg-slate-500/15 text-slate-400'
                        }`}
                      >
                        {val ? 'Active' : 'Muted'}
                      </span>
                    </div>
                    <p className="text-xs text-slate-500 dark:text-slate-400 mt-1.5 leading-relaxed">
                      {s?.description ||
                        'Master switch controlling automated release announcements and curation notifications to Discord and Telegram.'}
                    </p>
                  </div>

                  <div className="pt-4 mt-4 border-t border-slate-100 dark:border-white/5 flex items-center justify-between">
                    <span className="text-xs font-mono text-slate-400">social_webhooks_enabled</span>
                    <button
                      type="button"
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      onClick={() =>
                        updateSettingMut.mutate({ key: 'social_webhooks_enabled', value: !val })
                      }
                      className={`px-3 py-1.5 rounded-lg text-xs font-semibold shadow-xs transition disabled:opacity-50 ${
                        val
                          ? 'bg-slate-200 dark:bg-white/10 text-slate-800 dark:text-slate-200'
                          : 'bg-orange-600 hover:bg-orange-500 text-white'
                      }`}
                    >
                      {val ? 'Mute Webhooks' : 'Enable Webhooks'}
                    </button>
                  </div>
                </div>
              );
            })()}
          </div>

          {/* Runtime Infrastructure, Sync Cadence & Budget Guardrails */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
            <div>
              <h3 className="text-sm font-semibold flex items-center gap-2">
                <IconServer className="h-4 w-4 text-orange-500" />
                Runtime Infrastructure, Sync Cadence &amp; Budget Guardrails
              </h3>
              <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                Live operational overrides applied immediately across throttling middleware, catalog schedulers, Jikan fallback, and daily cost ceilings.
              </p>
            </div>

            <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
              {(() => {
                const s = getSetting('rate_limit_enabled');
                const val = typeof s?.value === 'boolean' ? s.value : true;
                return (
                  <div className="rounded-xl border border-slate-200 dark:border-white/10 p-3.5 flex items-center justify-between gap-3 bg-slate-50/50 dark:bg-white/[0.02]">
                    <div className="min-w-0">
                      <div className="text-xs font-semibold text-slate-800 dark:text-slate-200">
                        Distributed API Rate Limiting
                      </div>
                      <div className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                        Enforce sliding-window IP throttling across auth &amp; public endpoints (rate_limit_enabled)
                      </div>
                    </div>
                    <SettingSwitch
                      checked={val}
                      onChange={() => updateSettingMut.mutate({ key: 'rate_limit_enabled', value: !val })}
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      ariaLabel="Toggle Distributed API Rate Limiting"
                    />
                  </div>
                );
              })()}

              {(() => {
                const s = getSetting('jikan_enabled');
                const val = typeof s?.value === 'boolean' ? s.value : false;
                return (
                  <div className="rounded-xl border border-slate-200 dark:border-white/10 p-3.5 flex items-center justify-between gap-3 bg-slate-50/50 dark:bg-white/[0.02]">
                    <div className="min-w-0">
                      <div className="text-xs font-semibold text-slate-800 dark:text-slate-200">
                        Jikan (MAL) Fallback Adapter
                      </div>
                      <div className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                        Enable secondary Jikan metadata &amp; episode enrichment lookups (jikan_enabled)
                      </div>
                    </div>
                    <SettingSwitch
                      checked={val}
                      onChange={() => updateSettingMut.mutate({ key: 'jikan_enabled', value: !val })}
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      ariaLabel="Toggle Jikan Fallback Adapter"
                    />
                  </div>
                );
              })()}
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3 pt-1">
              {[
                { key: 'sync_airing_hours', label: 'Airing Sync Interval (hrs)', min: 1, max: 168, fallback: 6 },
                { key: 'sync_finished_days', label: 'Finished Re-sync (days)', min: 1, max: 90, fallback: 7 },
                { key: 'max_daily_llm_tokens', label: 'Daily LLM Token Cap', min: 1000, max: 50000000, fallback: 500000 },
                { key: 'max_daily_email_dispatches', label: 'Daily Email Dispatch Cap', min: 10, max: 100000, fallback: 1000 },
              ].map((cfg) => {
                const s = getSetting(cfg.key);
                const currentNum = typeof s?.value === 'number' ? s.value : cfg.fallback;
                const draft = draftStrings[cfg.key] ?? String(currentNum);
                return (
                  <div
                    key={cfg.key}
                    className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/50 dark:bg-white/[0.02] p-3 space-y-2"
                  >
                    <div className="text-[11px] font-semibold text-slate-700 dark:text-slate-200 truncate">
                      {cfg.label}
                    </div>
                    <div className="flex items-center gap-1.5">
                      <input
                        type="number"
                        aria-label={cfg.label}
                        min={cfg.min}
                        max={cfg.max}
                        value={draft}
                        onChange={(e) =>
                          setDraftStrings((prev) => ({ ...prev, [cfg.key]: e.target.value }))
                        }
                        className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-2.5 py-1 text-xs font-mono"
                      />
                      <AppButton
                        variant="primary"
                        size="sm"
                        onClick={() => handleSaveNumberSetting(cfg.key, Number(draft))}
                        disabled={!canWriteSettings || updateSettingMut.isPending}
                        className="shrink-0"
                      >
                        Save
                      </AppButton>
                    </div>
                    <div className="text-[10px] font-mono text-slate-400 truncate">{cfg.key}</div>
                  </div>
                );
              })}
            </div>
          </div>

          {/* Dynamic Catch-All for Any Custom / Unmapped System Settings */}
          {unmappedSettings.length > 0 && (
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
              <div>
                <h3 className="text-sm font-semibold flex items-center gap-2">
                  <IconSliders className="h-4 w-4 text-orange-500" />
                  Additional System Parameters ({unmappedSettings.length})
                </h3>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                  Dynamic parameters detected in the system settings registry that have no dedicated widget above.
                </p>
              </div>

              <div className="grid grid-cols-1 md:grid-cols-2 gap-3">
                {unmappedSettings.map((s) => {
                  const isBool = typeof s.value === 'boolean';
                  const isNum = typeof s.value === 'number';
                  const isStr = typeof s.value === 'string';

                  return (
                    <div
                      key={s.key}
                      className="rounded-xl border border-slate-200 dark:border-white/10 p-3.5 bg-slate-50/50 dark:bg-white/[0.02] flex flex-col justify-between gap-3"
                    >
                      <div>
                        <div className="flex items-center justify-between">
                          <span className="text-xs font-mono font-bold text-slate-800 dark:text-slate-200">
                            {s.key}
                          </span>
                          <span className="text-[10px] font-mono text-slate-400 uppercase">
                            {typeof s.value}
                          </span>
                        </div>
                        {s.description && (
                          <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1">
                            {s.description}
                          </p>
                        )}
                      </div>

                      <div className="pt-2 border-t border-slate-100 dark:border-white/5 flex items-center justify-between gap-2">
                        {isBool ? (
                          <>
                            <span className="text-xs text-slate-500">
                              {s.value ? 'Enabled' : 'Disabled'}
                            </span>
                            <SettingSwitch
                              checked={Boolean(s.value)}
                              onChange={() =>
                                updateSettingMut.mutate({ key: s.key, value: !s.value })
                              }
                              disabled={!canWriteSettings || updateSettingMut.isPending}
                              ariaLabel={`Toggle ${s.key}`}
                            />
                          </>
                        ) : isNum ? (
                          <div className="flex items-center gap-1.5 w-full justify-between">
                            <input
                              type="number"
                              aria-label={`Numeric value for ${s.key}`}
                              value={draftStrings[s.key] ?? String(s.value)}
                              onChange={(e) =>
                                setDraftStrings((prev) => ({ ...prev, [s.key]: e.target.value }))
                              }
                              className="w-20 rounded border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2 py-1 text-xs font-mono outline-none focus:border-orange-500"
                            />
                            <AppButton
                              variant="primary"
                              size="sm"
                              disabled={!canWriteSettings || updateSettingMut.isPending}
                              onClick={() =>
                                handleSaveNumberSetting(
                                  s.key,
                                  Number(draftStrings[s.key] ?? s.value)
                                )
                              }
                            >
                              Save
                            </AppButton>
                          </div>
                        ) : isStr ? (
                          <div className="flex items-center gap-1.5 w-full">
                            <input
                              aria-label={`Value for ${s.key}`}
                              value={draftStrings[s.key] ?? String(s.value)}
                              onChange={(e) =>
                                setDraftStrings((prev) => ({ ...prev, [s.key]: e.target.value }))
                              }
                              className="flex-1 rounded border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2 py-1 text-xs font-mono outline-none focus:border-orange-500"
                            />
                            <AppButton
                              variant="primary"
                              size="sm"
                              disabled={!canWriteSettings || updateSettingMut.isPending}
                              onClick={() => handleSaveStringSetting(s.key)}
                            >
                              Save
                            </AppButton>
                          </div>
                        ) : s.key === 'auth_email_config' || s.key === 'auth_oauth_config' ? (
                          <div className="flex items-center justify-between w-full gap-2">
                            <span className="text-[11px] font-mono text-slate-400 truncate max-w-[180px]">
                              {JSON.stringify(s.value)}
                            </span>
                            <button
                              type="button"
                              onClick={() => onSelectTab('auth-security')}
                              className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg border border-orange-500/30 bg-orange-500/10 hover:bg-orange-500/20 text-orange-600 dark:text-orange-400 text-xs font-semibold transition shrink-0 cursor-pointer"
                            >
                              <IconShield className="h-3.5 w-3.5" />
                              <span>Auth Settings</span>
                            </button>
                          </div>
                        ) : s.key === 'launch_ad_payload' ? (
                          <div className="flex items-center justify-between w-full gap-2">
                            <span className="text-[11px] font-mono text-slate-400 truncate max-w-[180px]">
                              {JSON.stringify(s.value)}
                            </span>
                            <button
                              type="button"
                              onClick={() => openLaunchAdModal('launch_ad_payload')}
                              className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg border border-orange-500/30 bg-orange-500/10 hover:bg-orange-500/20 text-orange-600 dark:text-orange-400 text-xs font-semibold transition shrink-0 cursor-pointer"
                            >
                              <IconEditMinimal className="h-3.5 w-3.5" />
                              <span>Edit Sponsor Card</span>
                            </button>
                          </div>
                        ) : (
                          <div className="flex items-center justify-between w-full gap-2">
                            <span className="text-[11px] font-mono text-slate-400 truncate max-w-[200px]">
                              {JSON.stringify(s.value)}
                            </span>
                            <button
                              type="button"
                              onClick={() => openObjectEditor(s.key, s.value)}
                              className="inline-flex items-center gap-1 px-2.5 py-1 rounded bg-orange-600 hover:bg-orange-500 text-white text-xs font-semibold shrink-0 cursor-pointer"
                            >
                              <IconEditMinimal className="h-3 w-3" />
                              <span>Edit JSON</span>
                            </button>
                          </div>
                        )}
                      </div>
                    </div>
                  );
                })}
              </div>
            </div>
          )}

          {/* Database Snapshots & Disaster Recovery Management */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
            <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3">
              <div>
                <h3 className="text-sm font-semibold flex items-center gap-2">
                  <IconDatabase className="h-4 w-4 text-orange-500" />
                  Database Snapshots &amp; Disaster Recovery
                </h3>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                  Automated 7-day rolling SQLite WAL snapshots with online integrity verification and cold storage recovery.
                </p>
              </div>

              <div className="flex items-center gap-2">
                <AppButton
                  variant="primary"
                  size="sm"
                  leftIcon={<IconRefresh className={`h-3.5 w-3.5 ${createBackupMut.isPending ? 'animate-spin' : ''}`} />}
                  onClick={() => createBackupMut.mutate()}
                  disabled={!canBackup || createBackupMut.isPending}
                >
                  {createBackupMut.isPending ? 'Creating...' : 'Create Snapshot'}
                </AppButton>
              </div>
            </div>

            {/* Health and Integrity KPI Ribbon */}
            <div className="grid grid-cols-1 sm:grid-cols-3 gap-3 pt-2">
              <div className="rounded-lg border border-slate-200/80 dark:border-white/5 bg-slate-50 dark:bg-white/[0.02] p-3 flex items-center justify-between">
                <div>
                  <div className="text-[10px] font-semibold text-slate-400 uppercase tracking-wider">PRAGMA Integrity</div>
                  <div className="text-sm font-mono font-bold text-emerald-600 dark:text-emerald-400 mt-0.5">
                    {integrityQuery.data?.integrity === 'ok' ? 'Verified (ok)' : integrityQuery.isLoading ? 'Checking...' : 'Unverified'}
                  </div>
                </div>
                <IconCheckCircle className="h-5 w-5 text-emerald-500 shrink-0" />
              </div>

              <div className="rounded-lg border border-slate-200/80 dark:border-white/5 bg-slate-50 dark:bg-white/[0.02] p-3 flex items-center justify-between">
                <div>
                  <div className="text-[10px] font-semibold text-slate-400 uppercase tracking-wider">Indexed Anime Rows</div>
                  <div className="text-sm font-mono font-bold text-slate-900 dark:text-white mt-0.5">
                    {integrityQuery.data?.anime_count != null
                      ? integrityQuery.data.anime_count.toLocaleString()
                      : integrityQuery.isLoading
                        ? '...'
                        : '—'}
                  </div>
                </div>
                <IconLayers className="h-5 w-5 text-orange-500 shrink-0" />
              </div>

              <div className="rounded-lg border border-slate-200/80 dark:border-white/5 bg-slate-50 dark:bg-white/[0.02] p-3 flex items-center justify-between">
                <div>
                  <div className="text-[10px] font-semibold text-slate-400 uppercase tracking-wider">Stored Snapshots</div>
                  <div className="text-sm font-mono font-bold text-slate-900 dark:text-white mt-0.5">
                    {backupsQuery.data?.backups ? `${backupsQuery.data.backups.length} / 7 active` : '0 / 7 active'}
                  </div>
                </div>
                <IconServer className="h-5 w-5 text-sky-500 shrink-0" />
              </div>
            </div>

            {/* Stored Snapshots Table */}
            <div className="pt-2 border-t border-slate-100 dark:border-white/5">
              <div className="text-xs font-semibold text-slate-700 dark:text-slate-300 mb-2">Available Recovery Replicas</div>
              {backupsQuery.isLoading ? (
                <div className="text-xs text-slate-400 py-3">Loading backup catalog...</div>
              ) : !backupsQuery.data?.backups || backupsQuery.data.backups.length === 0 ? (
                <div className="text-xs text-slate-400 py-3">No snapshots found. Click &quot;Create Snapshot&quot; to take a point-in-time recovery image.</div>
              ) : (
                <div className="divide-y divide-slate-100 dark:divide-white/5 border border-slate-200 dark:border-white/10 rounded-lg overflow-hidden">
                  {backupsQuery.data.backups.map((b) => (
                    <div key={b.filename} className="p-3 flex items-center justify-between gap-3 text-xs bg-white dark:bg-[#141b29] hover:bg-slate-50/50 dark:hover:bg-white/[0.02] transition">
                      <div className="min-w-0">
                        <div className="font-mono font-medium text-slate-900 dark:text-slate-100 truncate">{b.filename}</div>
                        <div className="text-[10px] text-slate-400 flex items-center gap-2 mt-0.5">
                          <span>{b.size_mb} MB</span>
                          <span>•</span>
                          <span>{new Date(b.created_at).toLocaleString()}</span>
                        </div>
                      </div>
                      <div className="flex items-center gap-2 shrink-0">
                        <button
                          type="button"
                          onClick={async () => {
                            try {
                              await adminApi.downloadNamedBackup(b.filename);
                              onToast(`Downloaded snapshot ${b.filename}`, 'ok');
                            } catch (err) {
                              onToast(extractErrorMessage(err, 'Failed to download backup snapshot.'), 'err');
                            }
                          }}
                          className="inline-flex items-center gap-1 px-2.5 py-1 rounded bg-slate-100 dark:bg-white/5 hover:bg-slate-200 dark:hover:bg-white/10 text-slate-700 dark:text-slate-300 text-[11px] font-semibold transition cursor-pointer"
                        >
                          <IconDownload className="h-3 w-3" />
                          <span>Download</span>
                        </button>
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </div>
          </div>
        </div>
  );
};
