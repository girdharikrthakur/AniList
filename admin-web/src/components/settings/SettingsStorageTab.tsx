import React, { useEffect, useId, useRef, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useDialogAccessibility } from '../../hooks/useDialogAccessibility';
import {
  IconCheckCircle,
  IconXCircle,
  IconLock,
  IconZap,
  IconSync,
  IconDownload,
  IconRefresh,
  IconCloud,
  IconServer,
  IconDatabase,
  IconX,
  IconCheck,
  IconPlay,
  IconStop,
} from '../MinimalistIcons';
import { AppButton } from '../ui';
import { SettingSwitch } from './SettingSwitch';
import { useActiveTabPolling } from '../../context/TabVisibilityContext';
import { adminApi } from '../../lib/api';
import { extractErrorMessage } from '../../lib/errorUtils';
import type {
  StorageBatchCacheResponse,
  StorageConfig,
  StorageTestRequest,
  StorageTestResponse,
} from '../../types/admin';

interface SettingsStorageTabProps {
  canWriteSettings: boolean;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
}

export const SettingsStorageTab: React.FC<SettingsStorageTabProps> = ({
  canWriteSettings,
  onToast,
}) => {
  const qc = useQueryClient();
  const activeTab = 'storage';
  const [storageProvider, setStorageProvider] = useState<'r2' | 's3' | 'local'>('r2');
  const [storageEnabled, setStorageEnabled] = useState(false);
  const [storageAccountId, setStorageAccountId] = useState('');
  const [storageEndpointUrl, setStorageEndpointUrl] = useState('');
  const [storageAccessKeyId, setStorageAccessKeyId] = useState('');
  const [storageSecretAccessKey, setStorageSecretAccessKey] = useState('');
  const [showSecretKey, setShowSecretKey] = useState(false);
  const [storageBucketName, setStorageBucketName] = useState('');
  const [storagePublicBaseUrl, setStoragePublicBaseUrl] = useState('');
  const [storageRegion, setStorageRegion] = useState('auto');
  const [storageAutoCacheOnSync, setStorageAutoCacheOnSync] = useState(true);
  const [storageTestResult, setStorageTestResult] = useState<StorageTestResponse | null>(null);
  const [storageBatchLimit, setStorageBatchLimit] = useState(100);
  const [storageBatchResult, setStorageBatchResult] = useState<StorageBatchCacheResponse | null>(null);
  const [backfillRpm, setBackfillRpm] = useState<number>(120);
  const [backfillMode, setBackfillMode] = useState<'continuous' | 'batch'>('continuous');
  const [showBatchDialog, setShowBatchDialog] = useState(false);
  const [batchDialogPhase, setBatchDialogPhase] = useState<'running' | 'done' | 'error'>('running');
  const [batchDialogLog, setBatchDialogLog] = useState<{ text: string; type: 'info' | 'ok' | 'err' | 'skip' }[]>([]);
  const batchTimerRef = useRef<any>(null);
  const storageHydratedRef = useRef(false);
  const batchDialogRef = useRef<HTMLDivElement>(null);
  const batchTitleId = useId();
  useDialogAccessibility({
    isOpen: showBatchDialog,
    onClose: () => {
      if (batchDialogPhase !== 'running') setShowBatchDialog(false);
    },
    closeOnEscape: batchDialogPhase !== 'running',
    containerRef: batchDialogRef,
  });

  useEffect(() => {
    return () => {
      if (batchTimerRef.current) {
        clearInterval(batchTimerRef.current);
        batchTimerRef.current = null;
      }
    };
  }, []);

  const storageConfigQuery = useQuery({
    queryKey: ['admin-storage-config'],
    queryFn: adminApi.getStorageConfig,
    enabled: true,
  });

  const pollStorageStats = useActiveTabPolling(8000, activeTab === 'storage');
  const pollBackfillFast = useActiveTabPolling(1500, activeTab === 'storage');
  const pollBackfillSlow = useActiveTabPolling(8000, activeTab === 'storage');

  const storageStatsQuery = useQuery({
    queryKey: ['admin-storage-stats'],
    queryFn: adminApi.getStorageStats,
    enabled: true,
    refetchInterval: pollStorageStats,
  });

  useEffect(() => {
    if (storageConfigQuery.data && !storageHydratedRef.current) {
      const cfg = storageConfigQuery.data;
      setStorageProvider(cfg.provider || 'r2');
      setStorageEnabled(Boolean(cfg.enabled));
      setStorageAccountId(cfg.account_id || '');
      setStorageEndpointUrl(cfg.endpoint_url || '');
      setStorageAccessKeyId(cfg.access_key_id || '');
      setStorageSecretAccessKey(cfg.secret_access_key || '');
      setStorageBucketName(cfg.bucket_name || '');
      setStoragePublicBaseUrl(cfg.public_base_url || '');
      setStorageRegion(cfg.region || 'auto');
      setStorageAutoCacheOnSync(cfg.auto_cache_on_sync !== false);
      storageHydratedRef.current = true;
    }
  }, [storageConfigQuery.data]);

  const testStorageMut = useMutation({
    mutationFn: (testReq: StorageTestRequest) => adminApi.testStorageConnection(testReq),
    onSuccess: (res) => {
      setStorageTestResult(res);
      if (res.success) {
        onToast(`Connection verified! Round-trip latency: ${res.latency_ms ?? 0}ms`, 'ok');
      } else {
        onToast(res.message || res.error_detail || 'Storage connection test failed', 'err');
      }
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Storage connection test failed');
      onToast(msg, 'err');
    },
  });

  const saveStorageConfigMut = useMutation({
    mutationFn: (payload: StorageConfig) => adminApi.updateStorageConfig(payload),
    onSuccess: () => {
      storageHydratedRef.current = false;
      qc.invalidateQueries({ queryKey: ['admin-storage-config'] });
      qc.invalidateQueries({ queryKey: ['admin-storage-stats'] });
      onToast('Storage configuration saved successfully!');
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Failed to save storage config');
      onToast(msg, 'err');
    },
  });

  const { data: backfillStatus } = useQuery({
    queryKey: ['admin-storage-backfill-status'],
    queryFn: adminApi.getStorageBackfillStatus,
    enabled: true,
    refetchInterval: (query) =>
      query.state.data?.is_running ? pollBackfillFast : pollBackfillSlow,
  });

  const startContinuousBackfillMut = useMutation({
    mutationFn: (rpm: number) => adminApi.startStorageBackfill({ rpm_limit: rpm, chunk_size: 20 }),
    onSuccess: (data) => {
      qc.invalidateQueries({ queryKey: ['admin-storage-backfill-status'] });
      onToast(`Continuous Auto-Backfill active (${data.rpm_limit} RPM safe throttling)`, 'ok');
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to start continuous backfill'), 'err');
    },
  });

  const stopContinuousBackfillMut = useMutation({
    mutationFn: adminApi.stopStorageBackfill,
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-storage-backfill-status'] });
      qc.invalidateQueries({ queryKey: ['admin-storage-stats'] });
      onToast('Continuous backfill halted', 'ok');
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to stop continuous backfill'), 'err');
    },
  });

  useEffect(() => {
    if (backfillStatus?.status === 'COMPLETED') {
      qc.invalidateQueries({ queryKey: ['admin-storage-stats'] });
    }
  }, [backfillStatus?.status, qc]);

  const batchCacheMut = useMutation({
    mutationFn: (params: { limit: number }) => adminApi.triggerStorageBatchCache(params),
    onMutate: () => {
      if (batchTimerRef.current) {
        clearInterval(batchTimerRef.current);
        batchTimerRef.current = null;
      }
      setBatchDialogPhase('running');
      setBatchDialogLog([
        { text: 'Connecting to storage engine...', type: 'info' },
      ]);
      setShowBatchDialog(true);

      const messages: { text: string; type: 'info' | 'ok' | 'err' | 'skip' }[] = [
        { text: 'Scanning uncached anime catalog...', type: 'info' },
        { text: 'Identifying titles with external image sources...', type: 'info' },
        { text: 'Downloading cover images from AniList CDN...', type: 'info' },
        { text: 'Writing cover assets to local storage...', type: 'ok' },
        { text: 'Downloading banner images...', type: 'info' },
        { text: 'Writing banner assets to local storage...', type: 'ok' },
        { text: 'Updating database URLs to cached paths...', type: 'info' },
        { text: 'Triggering background character & voice actor cache...', type: 'info' },
        { text: 'Triggering background franchise relations cache...', type: 'info' },
        { text: 'Committing database transaction...', type: 'info' },
      ];

      let msgIndex = 0;
      batchTimerRef.current = setInterval(() => {
        if (msgIndex < messages.length) {
          const nextMsg = messages[msgIndex];
          msgIndex++;
          if (nextMsg && nextMsg.text) {
            setBatchDialogLog((prev) => [...prev.filter(Boolean), nextMsg]);
          }
        } else {
          if (batchTimerRef.current) {
            clearInterval(batchTimerRef.current);
            batchTimerRef.current = null;
          }
        }
      }, 400);
    },
    onSuccess: (res) => {
      if (batchTimerRef.current) {
        clearInterval(batchTimerRef.current);
        batchTimerRef.current = null;
      }
      setStorageBatchResult(res);
      setBatchDialogPhase('done');
      const finalItems: { text: string; type: 'info' | 'ok' | 'err' | 'skip' }[] = [
        { text: `Scanned ${res.scanned} anime titles.`, type: 'info' },
        { text: `${res.cached} images successfully cached to storage.`, type: 'ok' },
      ];
      if (res.skipped > 0) {
        finalItems.push({ text: `${res.skipped} images already cached — skipped.`, type: 'skip' });
      }
      if (res.failed > 0) {
        finalItems.push({ text: `${res.failed} images failed to download.`, type: 'err' });
      }
      finalItems.push({ text: 'Batch complete. Storage index updated.', type: 'ok' });

      setBatchDialogLog((prev) => [...prev.filter(Boolean), ...finalItems]);
      qc.invalidateQueries({ queryKey: ['admin-storage-stats'] });
    },
    onError: (err: unknown) => {
      if (batchTimerRef.current) {
        clearInterval(batchTimerRef.current);
        batchTimerRef.current = null;
      }
      setBatchDialogPhase('error');
      const msg = extractErrorMessage(err, 'Batch image caching failed');
      setBatchDialogLog((prev) => [...prev.filter(Boolean), { text: `Error: ${msg}`, type: 'err' }]);
    },
  });

  const BatchCacheDialog = showBatchDialog ? (
    <div
      ref={batchDialogRef}
      role="dialog"
      aria-modal="true"
      aria-labelledby={batchTitleId}
      tabIndex={-1}
      className="fixed inset-0 z-[200] flex items-center justify-center bg-slate-950/70 backdrop-blur-sm"
    >
      <div className="glass-surface-overlay relative w-full max-w-lg mx-4 rounded-2xl border border-slate-200/80 dark:border-white/10 overflow-hidden animate-scale-in">
        {/* Top accent bar */}
        <div
          className={`h-1 w-full ${
            batchDialogPhase === 'running'
              ? 'bg-gradient-to-r from-orange-500 via-amber-400 to-orange-500 animate-pulse'
              : batchDialogPhase === 'done'
              ? 'bg-emerald-500'
              : 'bg-red-500'
          }`}
        />

        {/* Header */}
        <div className="flex items-start justify-between px-5 pt-5 pb-3">
          <div className="flex items-center gap-3">
            <div
              className={`flex h-9 w-9 items-center justify-center rounded-xl ${
                batchDialogPhase === 'running'
                  ? 'bg-orange-500/15'
                  : batchDialogPhase === 'done'
                  ? 'bg-emerald-500/15'
                  : 'bg-red-500/15'
              }`}
            >
              {batchDialogPhase === 'running' ? (
                <IconDownload className="h-4 w-4 text-orange-500 animate-bounce" />
              ) : batchDialogPhase === 'done' ? (
                <IconCheckCircle className="h-4 w-4 text-emerald-500" />
              ) : (
                <IconXCircle className="h-4 w-4 text-red-500" />
              )}
            </div>
            <div>
              <h3 id={batchTitleId} className="text-sm font-bold text-slate-900 dark:text-white">
                {batchDialogPhase === 'running'
                  ? 'Streaming Assets to Storage'
                  : batchDialogPhase === 'done'
                  ? 'Cache Batch Complete'
                  : 'Cache Batch Failed'}
              </h3>
              <p className="text-[11px] text-slate-500 dark:text-slate-400">
                {batchDialogPhase === 'running'
                  ? `Processing up to ${storageBatchLimit} uncached titles...`
                  : batchDialogPhase === 'done'
                  ? `${storageBatchResult?.cached ?? 0} images cached · ${storageBatchResult?.skipped ?? 0} skipped · ${storageBatchResult?.failed ?? 0} failed`
                  : 'An error occurred during the batch operation.'}
              </p>
            </div>
          </div>
          {batchDialogPhase !== 'running' && (
            <button
              type="button"
              aria-label="Close batch cache dialog"
              onClick={() => setShowBatchDialog(false)}
              className="rounded-lg p-1.5 text-slate-400 hover:bg-slate-100 dark:hover:bg-slate-800 hover:text-slate-700 dark:hover:text-slate-200 transition"
            >
              <IconX className="h-4 w-4" />
            </button>
          )}
        </div>

        {/* Live Log Stream */}
        <div className="mx-5 mb-4 rounded-xl bg-slate-950 border border-white/5 overflow-hidden">
          <div className="flex items-center gap-2 px-3 py-2 border-b border-white/5">
            <div className="h-2.5 w-2.5 rounded-full bg-red-500/70" />
            <div className="h-2.5 w-2.5 rounded-full bg-amber-500/70" />
            <div className="h-2.5 w-2.5 rounded-full bg-emerald-500/70" />
            <span className="ml-1 text-[10px] font-mono text-slate-500">cache-batch-log</span>
            {batchDialogPhase === 'running' && (
              <span className="ml-auto flex items-center gap-1 text-[10px] font-mono text-orange-400">
                <span className="inline-block h-1.5 w-1.5 rounded-full bg-orange-400 animate-pulse" />
                LIVE
              </span>
            )}
          </div>
          <div
            className="h-48 overflow-y-auto p-3 space-y-1.5 font-mono text-[11px] leading-relaxed"
            ref={(el) => { if (el) el.scrollTop = el.scrollHeight; }}
          >
            {batchDialogLog
              .filter((e): e is { text: string; type: 'info' | 'ok' | 'err' | 'skip' } => Boolean(e && e.type))
              .map((entry, i) => (
                <div key={i} className="flex items-start gap-2 animate-fade-in">
                  <span
                    className={`mt-px shrink-0 flex items-center justify-center ${
                      entry?.type === 'ok'
                        ? 'text-emerald-400'
                        : entry?.type === 'err'
                        ? 'text-red-400'
                        : entry?.type === 'skip'
                        ? 'text-blue-400'
                        : 'text-slate-400'
                    }`}
                  >
                    {entry?.type === 'ok' ? (
                      <IconCheck className="h-3 w-3" />
                    ) : entry?.type === 'err' ? (
                      <IconX className="h-3 w-3" />
                    ) : entry?.type === 'skip' ? (
                      <span className="font-mono text-xs">&rarr;</span>
                    ) : (
                      <span className="font-mono text-xs">&bull;</span>
                    )}
                  </span>
                  <span
                    className={
                      entry?.type === 'ok'
                        ? 'text-emerald-300'
                        : entry?.type === 'err'
                        ? 'text-red-300'
                        : entry?.type === 'skip'
                        ? 'text-blue-300'
                        : 'text-slate-300'
                    }
                  >
                    {entry?.text ?? ''}
                  </span>
                </div>
              ))}
            {batchDialogPhase === 'running' && (
              <div className="flex items-center gap-2 text-slate-500">
                <span>·</span>
                <span className="inline-flex gap-0.5">
                  <span className="animate-bounce [animation-delay:0ms]">.</span>
                  <span className="animate-bounce [animation-delay:150ms]">.</span>
                  <span className="animate-bounce [animation-delay:300ms]">.</span>
                </span>
              </div>
            )}
          </div>
        </div>

        {/* Summary Stats (done only) */}
        {batchDialogPhase === 'done' && storageBatchResult && (
          <div className="mx-5 mb-5 grid grid-cols-4 gap-2 text-center text-xs">
            <div className="rounded-lg bg-slate-50 dark:bg-white/[0.03] border border-slate-200 dark:border-white/5 p-2.5">
              <div className="text-[10px] text-slate-500 mb-0.5">Scanned</div>
              <div className="font-mono font-bold text-slate-800 dark:text-slate-100">{storageBatchResult.scanned}</div>
            </div>
            <div className="rounded-lg bg-emerald-500/10 border border-emerald-500/20 p-2.5">
              <div className="text-[10px] text-emerald-600 dark:text-emerald-400 mb-0.5">Cached</div>
              <div className="font-mono font-bold text-emerald-700 dark:text-emerald-300">{storageBatchResult.cached}</div>
            </div>
            <div className="rounded-lg bg-blue-500/10 border border-blue-500/20 p-2.5">
              <div className="text-[10px] text-blue-600 dark:text-blue-400 mb-0.5">Skipped</div>
              <div className="font-mono font-bold text-blue-700 dark:text-blue-300">{storageBatchResult.skipped}</div>
            </div>
            <div className={`rounded-lg p-2.5 border ${storageBatchResult.failed > 0 ? 'bg-red-500/10 border-red-500/20' : 'bg-slate-50 dark:bg-white/[0.03] border-slate-200 dark:border-white/5'}`}>
              <div className={`text-[10px] mb-0.5 ${storageBatchResult.failed > 0 ? 'text-red-600 dark:text-red-400' : 'text-slate-500'}`}>Failed</div>
              <div className={`font-mono font-bold ${storageBatchResult.failed > 0 ? 'text-red-700 dark:text-red-300' : 'text-slate-800 dark:text-slate-100'}`}>{storageBatchResult.failed}</div>
            </div>
          </div>
        )}

        {/* Close / Run Again */}
        {batchDialogPhase !== 'running' && (
          <div className="flex gap-2 mx-5 mb-5">
            <button
              onClick={() => setShowBatchDialog(false)}
              className="flex-1 rounded-lg border border-slate-200 dark:border-white/10 px-4 py-2 text-xs font-semibold text-slate-700 dark:text-slate-200 hover:bg-slate-50 dark:hover:bg-white/5 transition"
            >
              Close
            </button>
            <button
              onClick={() => {
                batchCacheMut.mutate({ limit: storageBatchLimit });
              }}
              className="flex-1 rounded-lg bg-orange-600 hover:bg-orange-500 px-4 py-2 text-xs font-semibold text-white transition"
            >
              Run Another Batch
            </button>
          </div>
        )}
      </div>
    </div>
  ) : null;

  return (
    <>
      {BatchCacheDialog}
        <div className="space-y-6 animate-tab-enter gpu-layer">
          {/* Storage Telemetry KPI Row */}
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Storage Engine
                </span>
                <IconCloud className="h-4 w-4 text-orange-500" />
              </div>
              <div className="mt-2 text-lg font-bold text-slate-900 dark:text-white capitalize">
                {storageProvider === 'r2' ? 'Cloudflare R2' : storageProvider === 's3' ? 'S3 Compatible' : 'Local Disk'}
              </div>
              <div className="mt-1 text-[11px] text-slate-500 dark:text-slate-400">
                {storageProvider === 'r2' ? 'Zero-Egress Object CDN' : storageProvider === 's3' ? 'Custom Object Store' : 'Direct Host Media'}
              </div>
            </div>

            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Zero-Hit Caching
                </span>
                <IconZap className={`h-4 w-4 ${storageEnabled ? 'text-emerald-500' : 'text-slate-400'}`} />
              </div>
              <div className="mt-2 flex items-center gap-2">
                <span
                  className={`inline-flex items-center px-2 py-0.5 rounded text-xs font-semibold ${
                    storageEnabled
                      ? 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border border-emerald-500/20'
                      : 'bg-slate-100 dark:bg-white/5 text-slate-600 dark:text-slate-400 border border-slate-200 dark:border-white/10'
                  }`}
                >
                  {storageEnabled ? 'ACTIVE (Protected)' : 'PASS-THROUGH'}
                </span>
              </div>
              <div className="mt-1 text-[11px] text-slate-500 dark:text-slate-400">
                {storageEnabled ? 'Original sources completely shielded' : 'Streaming directly from sources'}
              </div>
            </div>

            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Cached in Storage
                </span>
                <IconDatabase className="h-4 w-4 text-blue-500" />
              </div>
              <div className="mt-2 text-lg font-bold text-slate-900 dark:text-white">
                {(storageStatsQuery.data?.cached_covers ?? 0) + (storageStatsQuery.data?.cached_banners ?? 0)}
                <span className="text-xs font-normal text-slate-500 dark:text-slate-400 ml-1.5">assets</span>
              </div>
              <div className="mt-1 text-[11px] text-slate-500 dark:text-slate-400">
                {storageStatsQuery.data?.cached_covers ?? 0} covers &bull; {storageStatsQuery.data?.cached_banners ?? 0} banners
              </div>
            </div>

            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Uncached Catalog
                </span>
                <IconServer className="h-4 w-4 text-purple-500" />
              </div>
              <div className="mt-2 text-lg font-bold text-slate-900 dark:text-white">
                {storageStatsQuery.data?.uncached_anime ?? 0}
                <span className="text-xs font-normal text-slate-500 dark:text-slate-400 ml-1.5">
                  / {storageStatsQuery.data?.total_anime ?? 0} anime
                </span>
              </div>
              <div className="mt-1 text-[11px] text-slate-500 dark:text-slate-400">
                {storageStatsQuery.data && storageStatsQuery.data.total_anime > 0
                  ? `${Math.round(
                      ((storageStatsQuery.data.total_anime - storageStatsQuery.data.uncached_anime) /
                        storageStatsQuery.data.total_anime) *
                        100
                    )}% fully shielded`
                  : 'No catalog data yet'}
              </div>
            </div>
          </div>

          {/* Main Grid: Configuration + Batch Backfill */}
          <div className="grid grid-cols-1 xl:grid-cols-3 gap-6">
            {/* Storage Configuration Card */}
            <div className="xl:col-span-2 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-5 shadow-xs">
              <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pb-3 border-b border-slate-100 dark:border-white/5">
                <div>
                  <h3 className="text-sm font-semibold flex items-center gap-2">
                    <IconCloud className="h-4 w-4 text-orange-500" />
                    Storage Provider &amp; CDN Setup
                  </h3>
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                    Configure Cloudflare R2 or S3-compatible credentials to host media assets with zero egress costs.
                  </p>
                </div>

                {/* Master Enable Switch */}
                <div className="flex items-center gap-3">
                  <span className="text-xs font-medium text-slate-700 dark:text-slate-300">
                    Enable Object Storage
                  </span>
                  <SettingSwitch
                    checked={storageEnabled}
                    onChange={() => setStorageEnabled((prev) => !prev)}
                    disabled={!canWriteSettings}
                    ariaLabel="Enable Object Storage"
                    inactiveClassName="bg-slate-200 dark:bg-white/10"
                  />
                </div>
              </div>

              {/* Provider Selector Tabs */}
              <div className="space-y-1.5">
                <label className="text-xs font-semibold text-slate-700 dark:text-slate-300">
                  Storage Backend Engine
                </label>
                <div className="grid grid-cols-3 gap-2">
                  <button
                    type="button"
                    onClick={() => setStorageProvider('r2')}
                    className={`flex flex-col items-center justify-center p-3 rounded-lg border text-xs font-semibold transition ${
                      storageProvider === 'r2'
                        ? 'border-orange-500 bg-orange-500/10 text-orange-600 dark:text-orange-400'
                        : 'border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 text-slate-600 dark:text-slate-400'
                    }`}
                  >
                    <IconCloud className="h-4 w-4 mb-1" />
                    <span>Cloudflare R2</span>
                    <span className="text-[10px] font-normal text-slate-500 dark:text-slate-400 mt-0.5">
                      Zero-Egress (Best)
                    </span>
                  </button>

                  <button
                    type="button"
                    onClick={() => setStorageProvider('s3')}
                    className={`flex flex-col items-center justify-center p-3 rounded-lg border text-xs font-semibold transition ${
                      storageProvider === 's3'
                        ? 'border-orange-500 bg-orange-500/10 text-orange-600 dark:text-orange-400'
                        : 'border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 text-slate-600 dark:text-slate-400'
                    }`}
                  >
                    <IconServer className="h-4 w-4 mb-1" />
                    <span>S3 / Compatible</span>
                    <span className="text-[10px] font-normal text-slate-500 dark:text-slate-400 mt-0.5">
                      AWS, MinIO, Wasabi
                    </span>
                  </button>

                  <button
                    type="button"
                    onClick={() => setStorageProvider('local')}
                    className={`flex flex-col items-center justify-center p-3 rounded-lg border text-xs font-semibold transition ${
                      storageProvider === 'local'
                        ? 'border-orange-500 bg-orange-500/10 text-orange-600 dark:text-orange-400'
                        : 'border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 text-slate-600 dark:text-slate-400'
                    }`}
                  >
                    <IconDatabase className="h-4 w-4 mb-1" />
                    <span>Local Disk</span>
                    <span className="text-[10px] font-normal text-slate-500 dark:text-slate-400 mt-0.5">
                      Server Filesystem
                    </span>
                  </button>
                </div>
              </div>

              {/* Form Fields: Cloudflare R2 */}
              {storageProvider === 'r2' && (
                <div className="space-y-4 pt-1">
                  <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                    <div className="space-y-1">
                      <label htmlFor="storage-r2-account-id" className="text-xs font-medium text-slate-700 dark:text-slate-300">
                        Cloudflare Account ID <span className="text-orange-500">*</span>
                      </label>
                      <input
                        id="storage-r2-account-id"
                        type="text"
                        value={storageAccountId}
                        onChange={(e) => setStorageAccountId(e.target.value.trim())}
                        placeholder="e.g. 0123456789abcdef0123456789abcdef"
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                      <p className="text-[10px] text-slate-500 dark:text-slate-400">
                        From Cloudflare Dashboard &rarr; R2 Overview
                      </p>
                    </div>

                    <div className="space-y-1">
                      <label htmlFor="storage-r2-bucket" className="text-xs font-medium text-slate-700 dark:text-slate-300">
                        R2 Bucket Name <span className="text-orange-500">*</span>
                      </label>
                      <input
                        id="storage-r2-bucket"
                        type="text"
                        value={storageBucketName}
                        onChange={(e) => setStorageBucketName(e.target.value.trim())}
                        placeholder="e.g. anilist-media"
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                      <p className="text-[10px] text-slate-500 dark:text-slate-400">
                        Must exist in your Cloudflare R2 dashboard
                      </p>
                    </div>
                  </div>

                  <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                    <div className="space-y-1">
                      <label htmlFor="storage-r2-access-key" className="text-xs font-medium text-slate-700 dark:text-slate-300">
                        R2 Access Key ID <span className="text-orange-500">*</span>
                      </label>
                      <input
                        id="storage-r2-access-key"
                        type="text"
                        value={storageAccessKeyId}
                        onChange={(e) => setStorageAccessKeyId(e.target.value.trim())}
                        placeholder="e.g. 7f9b8c..."
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                      <p className="text-[10px] text-slate-500 dark:text-slate-400">
                        Created via R2 &rarr; Manage R2 API Tokens
                      </p>
                    </div>

                    <div className="space-y-1">
                      <div className="flex items-center justify-between">
                        <label htmlFor="storage-r2-secret-key" className="text-xs font-medium text-slate-700 dark:text-slate-300">
                          R2 Secret Access Key <span className="text-orange-500">*</span>
                        </label>
                        <button
                          type="button"
                          onClick={() => setShowSecretKey((prev) => !prev)}
                          className="text-[10px] text-orange-600 dark:text-orange-400 hover:underline"
                        >
                          {showSecretKey ? 'Hide' : 'Show'}
                        </button>
                      </div>
                      <input
                        id="storage-r2-secret-key"
                        type={showSecretKey ? 'text' : 'password'}
                        value={storageSecretAccessKey}
                        onChange={(e) => setStorageSecretAccessKey(e.target.value.trim())}
                        placeholder="••••••••••••••••••••••••••••••••"
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                      <p className="text-[10px] text-slate-500 dark:text-slate-400">
                        Leave masked (••••) to preserve existing key
                      </p>
                    </div>
                  </div>

                  <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                    <div className="space-y-1">
                      <label htmlFor="storage-r2-public-url" className="text-xs font-medium text-slate-700 dark:text-slate-300">
                        Public CDN Base URL
                      </label>
                      <input
                        id="storage-r2-public-url"
                        type="text"
                        value={storagePublicBaseUrl}
                        onChange={(e) => setStoragePublicBaseUrl(e.target.value.trim())}
                        placeholder="e.g. https://pub-xxx.r2.dev or https://media.yourdomain.com"
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                      <p className="text-[10px] text-slate-500 dark:text-slate-400">
                        Custom domain or r2.dev public URL for serving cached media
                      </p>
                    </div>

                    <div className="space-y-1">
                      <label className="text-xs font-medium text-slate-700 dark:text-slate-300">
                        Resolved Endpoint (Auto-calculated)
                      </label>
                      <div className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-100 dark:bg-white/5 px-3 py-2 text-xs font-mono text-slate-600 dark:text-slate-400 truncate select-all">
                        {storageAccountId
                          ? `https://${storageAccountId}.r2.cloudflarestorage.com`
                          : 'https://<account_id>.r2.cloudflarestorage.com'}
                      </div>
                      <p className="text-[10px] text-slate-500 dark:text-slate-400">
                        Region is locked to &ldquo;auto&rdquo; for global low latency
                      </p>
                    </div>
                  </div>
                </div>
              )}

              {/* Form Fields: S3 Compatible */}
              {storageProvider === 's3' && (
                <div className="space-y-4 pt-1">
                  <div className="grid grid-cols-1 md:grid-cols-2 gap-4">
                    <div className="space-y-1">
                      <label htmlFor="storage-s3-endpoint" className="text-xs font-medium text-slate-700 dark:text-slate-300">
                        S3 Endpoint URL <span className="text-orange-500">*</span>
                      </label>
                      <input
                        id="storage-s3-endpoint"
                        type="text"
                        value={storageEndpointUrl}
                        onChange={(e) => setStorageEndpointUrl(e.target.value.trim())}
                        placeholder="e.g. https://s3.wasabisys.com or https://minio.local:9000"
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                    </div>

                    <div className="space-y-1">
                      <label htmlFor="storage-s3-bucket" className="text-xs font-medium text-slate-700 dark:text-slate-300">
                        Bucket Name <span className="text-orange-500">*</span>
                      </label>
                      <input
                        id="storage-s3-bucket"
                        type="text"
                        value={storageBucketName}
                        onChange={(e) => setStorageBucketName(e.target.value.trim())}
                        placeholder="e.g. anilist-media"
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                    </div>
                  </div>

                  <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
                    <div className="space-y-1">
                      <label htmlFor="storage-s3-access-key" className="text-xs font-medium text-slate-700 dark:text-slate-300">
                        Access Key ID <span className="text-orange-500">*</span>
                      </label>
                      <input
                        id="storage-s3-access-key"
                        type="text"
                        value={storageAccessKeyId}
                        onChange={(e) => setStorageAccessKeyId(e.target.value.trim())}
                        placeholder="Access key"
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                    </div>

                    <div className="space-y-1">
                      <div className="flex items-center justify-between">
                        <label htmlFor="storage-s3-secret-key" className="text-xs font-medium text-slate-700 dark:text-slate-300">
                          Secret Key <span className="text-orange-500">*</span>
                        </label>
                        <button
                          type="button"
                          onClick={() => setShowSecretKey((prev) => !prev)}
                          className="text-[10px] text-orange-600 dark:text-orange-400 hover:underline"
                        >
                          {showSecretKey ? 'Hide' : 'Show'}
                        </button>
                      </div>
                      <input
                        id="storage-s3-secret-key"
                        type={showSecretKey ? 'text' : 'password'}
                        value={storageSecretAccessKey}
                        onChange={(e) => setStorageSecretAccessKey(e.target.value.trim())}
                        placeholder="••••••••••••••••"
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                    </div>

                    <div className="space-y-1">
                      <label htmlFor="storage-s3-region" className="text-xs font-medium text-slate-700 dark:text-slate-300">
                        Region
                      </label>
                      <input
                        id="storage-s3-region"
                        type="text"
                        value={storageRegion}
                        onChange={(e) => setStorageRegion(e.target.value.trim())}
                        placeholder="e.g. us-east-1"
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                    </div>
                  </div>

                  <div className="space-y-1">
                    <label htmlFor="storage-s3-public-url" className="text-xs font-medium text-slate-700 dark:text-slate-300">
                      Public Base URL (Optional)
                    </label>
                    <input
                      id="storage-s3-public-url"
                      type="text"
                      value={storagePublicBaseUrl}
                      onChange={(e) => setStoragePublicBaseUrl(e.target.value.trim())}
                      placeholder="e.g. https://cdn.example.com"
                      className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                    />
                  </div>
                </div>
              )}

              {/* Form Fields: Local Disk */}
              {storageProvider === 'local' && (
                <div className="space-y-4 pt-1">
                  <div className="rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] p-4 text-xs text-slate-600 dark:text-slate-400 space-y-2">
                    <div className="font-semibold text-slate-800 dark:text-slate-200">
                      Local Filesystem Storage Mode
                    </div>
                    <p>
                      Media files will be cached directly onto your backend server at <code className="px-1.5 py-0.5 rounded bg-slate-200 dark:bg-white/10 font-mono text-[11px]">backend/media/cached/</code>.
                    </p>
                    <p>
                      Images are served statically via <code className="px-1.5 py-0.5 rounded bg-slate-200 dark:bg-white/10 font-mono text-[11px]">/media/cached/...</code>.
                    </p>
                  </div>

                  <div className="space-y-1">
                    <label htmlFor="storage-local-public-url" className="text-xs font-medium text-slate-700 dark:text-slate-300">
                      Public Host Base URL (Optional)
                    </label>
                    <input
                      id="storage-local-public-url"
                      type="text"
                      value={storagePublicBaseUrl}
                      onChange={(e) => setStoragePublicBaseUrl(e.target.value.trim())}
                      placeholder="e.g. http://localhost:8000 or https://api.yourdomain.com"
                      className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                    />
                  </div>
                </div>
              )}

              {/* Auto Cache on Sync Checkbox */}
              <label className="flex items-center gap-2 pt-1 cursor-pointer select-none">
                <input
                  type="checkbox"
                  checked={storageAutoCacheOnSync}
                  onChange={(e) => setStorageAutoCacheOnSync(e.target.checked)}
                  className="rounded border-slate-300 text-orange-600 focus:ring-orange-500"
                />
                <span className="text-xs text-slate-700 dark:text-slate-300 font-medium">
                  Automatically cache anime images to storage during scheduled sync jobs
                </span>
              </label>

              {/* Action Toolbar */}
              <div className="flex flex-wrap items-center gap-3 pt-3 border-t border-slate-100 dark:border-white/5">
                <button
                  type="button"
                  disabled={testStorageMut.isPending}
                  onClick={() =>
                    testStorageMut.mutate({
                      provider: storageProvider,
                      account_id: storageAccountId || undefined,
                      endpoint_url: storageEndpointUrl || undefined,
                      access_key_id: storageAccessKeyId || undefined,
                      secret_access_key: storageSecretAccessKey || undefined,
                      bucket_name: storageBucketName || undefined,
                      region: storageRegion || undefined,
                    })
                  }
                  className="inline-flex items-center gap-2 px-3.5 py-2 rounded-lg border border-slate-300 dark:border-white/20 bg-slate-100 dark:bg-white/5 hover:bg-slate-200 dark:hover:bg-white/10 text-slate-800 dark:text-white text-xs font-semibold transition disabled:opacity-50"
                >
                  <IconZap className={`h-3.5 w-3.5 text-orange-500 ${testStorageMut.isPending ? 'animate-pulse' : ''}`} />
                  <span>{testStorageMut.isPending ? 'Testing Connection...' : 'Test & Verify Connection'}</span>
                </button>

                <AppButton
                  variant="primary"
                  size="md"
                  leftIcon={<IconCheck className="h-3.5 w-3.5" />}
                  isLoading={saveStorageConfigMut.isPending}
                  disabled={!canWriteSettings}
                  onClick={() =>
                    saveStorageConfigMut.mutate({
                      provider: storageProvider,
                      enabled: storageEnabled,
                      account_id: storageAccountId,
                      endpoint_url: storageEndpointUrl,
                      access_key_id: storageAccessKeyId,
                      secret_access_key: storageSecretAccessKey,
                      bucket_name: storageBucketName,
                      public_base_url: storagePublicBaseUrl,
                      region: storageRegion,
                      auto_cache_on_sync: storageAutoCacheOnSync,
                    })
                  }
                >
                  {saveStorageConfigMut.isPending ? 'Saving...' : 'Save Storage Configuration'}
                </AppButton>
              </div>

              {/* Diagnostic Test Results Box */}
              {storageTestResult && (
                <div
                  className={`mt-4 rounded-xl border p-4 space-y-3 ${
                    storageTestResult.success
                      ? 'border-emerald-500/20 bg-emerald-500/5'
                      : 'border-red-500/20 bg-red-500/5'
                  }`}
                >
                  <div className="flex items-center justify-between">
                    <div className="flex items-center gap-2">
                      {storageTestResult.success ? (
                        <IconCheckCircle className="h-4 w-4 text-emerald-500" />
                      ) : (
                        <IconXCircle className="h-4 w-4 text-red-500" />
                      )}
                      <span
                        className={`text-xs font-bold ${
                          storageTestResult.success
                            ? 'text-emerald-700 dark:text-emerald-400'
                            : 'text-red-700 dark:text-red-400'
                        }`}
                      >
                        {storageTestResult.success
                          ? 'Storage Connection & Full Lifecycle Verification Passed'
                          : 'Storage Diagnostic Failed'}
                      </span>
                    </div>

                    {storageTestResult.latency_ms != null && (
                      <span className="text-[11px] font-mono text-slate-500 dark:text-slate-400">
                        RTT: {storageTestResult.latency_ms} ms
                      </span>
                    )}
                  </div>

                  {/* 5-Phase Diagnostic Verification Badges */}
                  <div className="grid grid-cols-2 sm:grid-cols-5 gap-2 pt-1">
                    <div className="flex items-center gap-1.5 text-[11px]">
                      {storageTestResult.checks.endpoint_reachable ? (
                        <IconCheckCircle className="h-3.5 w-3.5 text-emerald-500 shrink-0" />
                      ) : (
                        <IconXCircle className="h-3.5 w-3.5 text-red-500 shrink-0" />
                      )}
                      <span className="truncate">Endpoint Ping</span>
                    </div>

                    <div className="flex items-center gap-1.5 text-[11px]">
                      {storageTestResult.checks.bucket_accessible ? (
                        <IconCheckCircle className="h-3.5 w-3.5 text-emerald-500 shrink-0" />
                      ) : (
                        <IconXCircle className="h-3.5 w-3.5 text-red-500 shrink-0" />
                      )}
                      <span className="truncate">Bucket Access</span>
                    </div>

                    <div className="flex items-center gap-1.5 text-[11px]">
                      {storageTestResult.checks.write_permission ? (
                        <IconCheckCircle className="h-3.5 w-3.5 text-emerald-500 shrink-0" />
                      ) : (
                        <IconXCircle className="h-3.5 w-3.5 text-red-500 shrink-0" />
                      )}
                      <span className="truncate">PutObject</span>
                    </div>

                    <div className="flex items-center gap-1.5 text-[11px]">
                      {storageTestResult.checks.read_permission ? (
                        <IconCheckCircle className="h-3.5 w-3.5 text-emerald-500 shrink-0" />
                      ) : (
                        <IconXCircle className="h-3.5 w-3.5 text-red-500 shrink-0" />
                      )}
                      <span className="truncate">GetObject</span>
                    </div>

                    <div className="flex items-center gap-1.5 text-[11px]">
                      {storageTestResult.checks.delete_permission ? (
                        <IconCheckCircle className="h-3.5 w-3.5 text-emerald-500 shrink-0" />
                      ) : (
                        <IconXCircle className="h-3.5 w-3.5 text-red-500 shrink-0" />
                      )}
                      <span className="truncate">Delete Cleanup</span>
                    </div>
                  </div>

                  {/* Error Diagnostic Message */}
                  {storageTestResult.error_detail && (
                    <div className="text-xs font-mono text-red-600 dark:text-red-400 bg-red-500/10 rounded p-2.5 break-all">
                      {storageTestResult.error_detail}
                    </div>
                  )}
                </div>
              )}
            </div>

            {/* Batch Backfill & Source Shield Card */}
            <div className="space-y-6">
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
                <div>
                  <div className="flex items-center justify-between">
                    <h3 className="text-sm font-semibold flex items-center gap-2">
                      <IconSync className="h-4 w-4 text-orange-500" />
                      Zero-Hit Storage Backfill
                    </h3>
                    {backfillStatus?.is_running && (
                      <span className="inline-flex items-center gap-1.5 px-2 py-0.5 rounded-full text-[10px] font-semibold bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border border-emerald-500/20">
                        <span className="h-1.5 w-1.5 rounded-full bg-emerald-500 animate-ping" />
                        RPM Safe Active
                      </span>
                    )}
                  </div>
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                    Stream external media assets into storage continuously until the entire catalog is cached without exceeding rate limits.
                  </p>
                </div>

                {/* Source Shield Guarantee Callout */}
                <div className="rounded-lg border border-orange-500/20 bg-orange-500/5 p-3.5 space-y-1.5">
                  <div className="flex items-center gap-1.5 text-xs font-semibold text-orange-700 dark:text-orange-400">
                    <IconLock className="h-3.5 w-3.5 text-orange-500" />
                    Zero-Hit Source Protection Guarantee
                  </div>
                  <p className="text-[11px] text-slate-600 dark:text-slate-400 leading-relaxed">
                    Once images are transferred to your R2 bucket, database URLs are rewritten to your custom CDN domain. Subsequent requests from Flutter mobile, desktop, web apps, or background sync jobs will <strong>never contact AniList, Kitsu, or MyAnimeList</strong> for those assets.
                  </p>
                </div>

                {/* Mode Selector Tabs */}
                <div className="flex rounded-lg bg-slate-100 dark:bg-white/5 p-1 text-xs font-medium">
                  <button
                    type="button"
                    onClick={() => setBackfillMode('continuous')}
                    className={`flex-1 py-1.5 px-3 rounded-md transition text-center ${
                      backfillMode === 'continuous'
                        ? 'bg-white dark:bg-white/10 text-orange-600 dark:text-orange-400 font-semibold shadow-xs'
                        : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
                    }`}
                  >
                    Continuous Auto-Run (RPM Safe)
                  </button>
                  <button
                    type="button"
                    onClick={() => setBackfillMode('batch')}
                    className={`flex-1 py-1.5 px-3 rounded-md transition text-center ${
                      backfillMode === 'batch'
                        ? 'bg-white dark:bg-white/10 text-orange-600 dark:text-orange-400 font-semibold shadow-xs'
                        : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
                    }`}
                  >
                    Single Batch Run
                  </button>
                </div>

                {backfillMode === 'continuous' ? (
                  /* Continuous Auto-Run Mode */
                  <div className="space-y-4 pt-1">
                    {/* RPM Throttle Selector */}
                    <div className="space-y-1.5">
                      <div className="flex items-center justify-between text-xs">
                        <label className="font-medium text-slate-700 dark:text-slate-300">
                          Rate-Limit Speed &amp; Throttling
                        </label>
                        <span className="font-mono text-[11px] text-orange-600 dark:text-orange-400">
                          {backfillRpm} requests/min
                        </span>
                      </div>
                      <div className="grid grid-cols-3 gap-2">
                        {[
                          { label: 'Safe', rpm: 90, sub: '1.5 req/s • Zero 429' },
                          { label: 'Balanced', rpm: 120, sub: '2.0 req/s • Recommended' },
                          { label: 'Turbo', rpm: 240, sub: '4.0 req/s • High Speed' },
                        ].map((preset) => (
                          <button
                            key={preset.rpm}
                            type="button"
                            disabled={backfillStatus?.is_running}
                            onClick={() => setBackfillRpm(preset.rpm)}
                            className={`p-2 rounded-lg border text-left transition ${
                              backfillRpm === preset.rpm
                                ? 'border-orange-500 bg-orange-500/10 text-orange-700 dark:text-orange-300 font-semibold'
                                : 'border-slate-200 dark:border-white/10 hover:border-slate-300 dark:hover:border-white/20'
                            } ${backfillStatus?.is_running ? 'opacity-50 cursor-not-allowed' : ''}`}
                          >
                            <div className="text-xs">{preset.label} ({preset.rpm})</div>
                            <div className="text-[10px] text-slate-500 dark:text-slate-400 mt-0.5">{preset.sub}</div>
                          </button>
                        ))}
                      </div>
                    </div>

                    {/* Live Progress Card when Running */}
                    {backfillStatus && backfillStatus.is_running && (
                      <div className="rounded-lg border border-emerald-500/20 bg-emerald-500/5 p-3.5 space-y-3">
                        <div className="flex items-center justify-between text-xs">
                          <div className="flex items-center gap-2 font-semibold text-emerald-700 dark:text-emerald-400">
                            <IconRefresh className="h-4 w-4 animate-spin text-emerald-500" />
                            Continuous Auto-Backfill Active
                          </div>
                          <span className="text-[11px] font-mono text-emerald-600 dark:text-emerald-400">
                            {backfillStatus.percent_complete.toFixed(1)}% Complete
                          </span>
                        </div>

                        {/* Progress Bar */}
                        <div className="w-full bg-slate-200 dark:bg-white/10 h-2 rounded-full overflow-hidden">
                          <div
                            className="bg-gradient-to-r from-emerald-500 to-orange-500 h-full rounded-full transition-all duration-500 ease-out"
                            style={{ width: `${Math.min(100, Math.max(0, backfillStatus.percent_complete))}%` }}
                          />
                        </div>

                        {/* Current Title Stream */}
                        {backfillStatus.current_title && (
                          <div className="text-[11px] text-slate-600 dark:text-slate-400 truncate">
                            <span className="text-slate-400 font-mono">Caching: </span>
                            <strong className="text-slate-700 dark:text-slate-200 font-medium">
                              {backfillStatus.current_title}
                            </strong>
                          </div>
                        )}

                        {/* Metrics Grid */}
                        <div className="grid grid-cols-3 gap-2 text-center text-xs pt-1">
                          <div className="rounded bg-white/60 dark:bg-white/5 p-2">
                            <div className="text-[10px] text-slate-500">Uncached Left</div>
                            <div className="font-mono font-bold text-orange-600 dark:text-orange-400">
                              {backfillStatus.uncached_remaining}
                            </div>
                          </div>
                          <div className="rounded bg-white/60 dark:bg-white/5 p-2">
                            <div className="text-[10px] text-slate-500">Cached Assets</div>
                            <div className="font-mono font-bold text-emerald-600 dark:text-emerald-400">
                              {backfillStatus.cached_count}
                            </div>
                          </div>
                          <div className="rounded bg-white/60 dark:bg-white/5 p-2">
                            <div className="text-[10px] text-slate-500">Failed / Retried</div>
                            <div className="font-mono font-bold text-slate-600 dark:text-slate-400">
                              {backfillStatus.failed_count}
                            </div>
                          </div>
                        </div>
                      </div>
                    )}

                    {/* Completion Notice */}
                    {backfillStatus?.status === 'COMPLETED' && !backfillStatus.is_running && (
                      <div className="rounded-lg border border-emerald-500/20 bg-emerald-500/10 p-3 text-xs text-emerald-700 dark:text-emerald-400 flex items-center gap-2">
                        <IconCheckCircle className="h-4 w-4 text-emerald-500 shrink-0" />
                        <span>
                          <strong>100% Backfill Complete!</strong> All catalog media assets are safely stored and shielded from upstream rate limits.
                        </span>
                      </div>
                    )}

                    {/* Action Button: Start / Stop */}
                    {backfillStatus?.is_running ? (
                      <button
                        type="button"
                        disabled={stopContinuousBackfillMut.isPending}
                        onClick={() => stopContinuousBackfillMut.mutate()}
                        className="w-full inline-flex items-center justify-center gap-2 px-4 py-2.5 rounded-lg bg-rose-600 hover:bg-rose-500 text-white text-xs font-semibold shadow-xs transition disabled:opacity-50"
                      >
                        <IconStop className="h-3.5 w-3.5" />
                        <span>
                          {stopContinuousBackfillMut.isPending
                            ? 'Stopping Auto-Backfill...'
                            : 'Pause / Stop Continuous Backfill'}
                        </span>
                      </button>
                    ) : (
                      <button
                        type="button"
                        disabled={startContinuousBackfillMut.isPending || !storageEnabled || (storageStatsQuery.data && storageStatsQuery.data.uncached_anime === 0)}
                        onClick={() => startContinuousBackfillMut.mutate(backfillRpm)}
                        className="w-full inline-flex items-center justify-center gap-2 px-4 py-2.5 rounded-lg bg-orange-600 hover:bg-orange-500 text-white text-xs font-semibold shadow-xs transition disabled:opacity-50"
                      >
                        <IconPlay className="h-3.5 w-3.5" />
                        <span>
                          {startContinuousBackfillMut.isPending
                            ? 'Initializing Continuous Runner...'
                            : storageStatsQuery.data && storageStatsQuery.data.uncached_anime === 0
                            ? 'All Anime Already 100% Shielded'
                            : `Start Continuous Auto-Backfill (${backfillRpm} RPM)`}
                        </span>
                      </button>
                    )}

                    {!storageEnabled && (
                      <p className="text-[10px] text-center text-amber-600 dark:text-amber-400">
                        Storage caching is currently disabled. Toggle &ldquo;Enable Object Storage&rdquo; above and save config first.
                      </p>
                    )}
                  </div>
                ) : (
                  /* Single Batch Mode */
                  <div className="space-y-3 pt-1">
                    <div className="space-y-1">
                      <label htmlFor="storage-batch-limit" className="text-xs font-medium text-slate-700 dark:text-slate-300">
                        Batch Processing Limit
                      </label>
                      <input
                        id="storage-batch-limit"
                        type="number"
                        min={1}
                        max={1000}
                        value={storageBatchLimit}
                        onChange={(e) => setStorageBatchLimit(Math.max(1, parseInt(e.target.value) || 1))}
                        className="w-full rounded-md border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-2 text-xs font-mono outline-none focus:border-orange-500"
                      />
                      <p className="text-[10px] text-slate-500 dark:text-slate-400">
                        Number of uncached anime titles to process per batch run (1 - 1000)
                      </p>
                    </div>

                    <button
                      type="button"
                      disabled={batchCacheMut.isPending || !storageEnabled}
                      onClick={() => batchCacheMut.mutate({ limit: storageBatchLimit })}
                      className="w-full inline-flex items-center justify-center gap-2 px-4 py-2.5 rounded-lg bg-orange-600 hover:bg-orange-500 text-white text-xs font-semibold shadow-xs transition disabled:opacity-50"
                    >
                      <IconDownload className={`h-3.5 w-3.5 ${batchCacheMut.isPending ? 'animate-bounce' : ''}`} />
                      <span>
                        {batchCacheMut.isPending
                          ? 'Streaming Assets to Storage...'
                          : 'Cache Anime Images to Storage'}
                      </span>
                    </button>

                    {!storageEnabled && (
                      <p className="text-[10px] text-center text-amber-600 dark:text-amber-400">
                        Storage caching is currently disabled. Toggle &ldquo;Enable Object Storage&rdquo; above and save config first.
                      </p>
                    )}

                    {/* Batch Result Report */}
                    {storageBatchResult && (
                      <div className="mt-4 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] p-3 space-y-2 text-xs">
                        <div className="font-semibold text-slate-800 dark:text-slate-200 flex items-center justify-between">
                          <span>Batch Execution Summary</span>
                          <span className="text-[10px] text-emerald-600 dark:text-emerald-400 font-mono">
                            {storageBatchResult.message}
                          </span>
                        </div>
                        <div className="grid grid-cols-4 gap-2 text-center pt-1">
                          <div className="rounded bg-white dark:bg-white/5 p-2">
                            <div className="text-[10px] text-slate-500">Scanned</div>
                            <div className="font-mono font-bold">{storageBatchResult.scanned}</div>
                          </div>
                          <div className="rounded bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 p-2">
                            <div className="text-[10px]">Cached</div>
                            <div className="font-mono font-bold">{storageBatchResult.cached}</div>
                          </div>
                          <div className="rounded bg-blue-500/10 text-blue-600 dark:text-blue-400 p-2">
                            <div className="text-[10px]">Skipped</div>
                            <div className="font-mono font-bold">{storageBatchResult.skipped}</div>
                          </div>
                          <div className="rounded bg-red-500/10 text-red-600 dark:text-red-400 p-2">
                            <div className="text-[10px]">Failed</div>
                            <div className="font-mono font-bold">{storageBatchResult.failed}</div>
                          </div>
                        </div>
                      </div>
                    )}
                  </div>
                )}
              </div>

              {/* R2 Setup Quick Reference Guide */}
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-3 shadow-xs">
                <h4 className="text-xs font-bold text-slate-800 dark:text-slate-200 uppercase tracking-wider flex items-center gap-1.5">
                  <IconCloud className="h-3.5 w-3.5 text-orange-500" />
                  Cloudflare R2 Quick Setup
                </h4>
                <ol className="text-[11px] text-slate-600 dark:text-slate-400 space-y-2 list-decimal list-inside leading-relaxed">
                  <li>
                    Log in to <strong className="text-slate-700 dark:text-slate-300">dash.cloudflare.com</strong> and click <strong className="text-slate-700 dark:text-slate-300">R2</strong>.
                  </li>
                  <li>
                    Click <strong className="text-slate-700 dark:text-slate-300">Create Bucket</strong> (e.g. <code className="font-mono text-orange-600 dark:text-orange-400">anilist-media</code>).
                  </li>
                  <li>
                    Under <strong className="text-slate-700 dark:text-slate-300">Settings</strong> &rarr; <strong className="text-slate-700 dark:text-slate-300">Public Access</strong>, enable Custom Domain or r2.dev URL.
                  </li>
                  <li>
                    Under <strong className="text-slate-700 dark:text-slate-300">Manage R2 API Tokens</strong>, create a token with <strong className="text-slate-700 dark:text-slate-300">Object Read &amp; Write</strong> permissions.
                  </li>
                  <li>
                    Paste the Account ID, Access Key ID, and Secret Access Key into the form above and click <strong className="text-slate-700 dark:text-slate-300">Test &amp; Verify Connection</strong>.
                  </li>
                </ol>
              </div>
            </div>
          </div>
        </div>
    </>
  );
};
