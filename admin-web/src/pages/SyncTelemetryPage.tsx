import React from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  IconRefresh,
  IconPlay,
  IconDownload,
  IconWrench,
  IconCheckCircle,
  IconAlertTriangle,
} from '../components/MinimalistIcons';
import { adminApi } from '../lib/api';

interface SyncTelemetryPageProps {
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
}

export const SyncTelemetryPage: React.FC<SyncTelemetryPageProps> = ({ onToast }) => {
  const qc = useQueryClient();

  const { data: logs = [], isLoading, refetch, isFetching } = useQuery({
    queryKey: ['admin-sync-logs'],
    queryFn: () => adminApi.listSyncLogs(30),
    refetchInterval: 10_000,
  });

  const syncMut = useMutation({
    mutationFn: (job: 'all' | 'trending' | 'airing' | 'metadata') => adminApi.triggerSync(job),
    onSuccess: (res, job) => {
      qc.invalidateQueries({ queryKey: ['admin-sync-logs'] });
      qc.invalidateQueries({ queryKey: ['admin-analytics-overview'] });
      onToast(`Sync "${job}": ${res.message}`);
    },
    onError: () => onToast('Failed to trigger sync job', 'err'),
  });

  const repairMut = useMutation({
    mutationFn: () => adminApi.repairMissingAssets(20),
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-analytics-overview'] });
      qc.invalidateQueries({ queryKey: ['admin-catalog'] });
      onToast(`Scanned ${res.scanned} incomplete titles, repaired ${res.repaired}.`);
    },
    onError: () => onToast('Asset repair failed', 'err'),
  });

  const handleBackup = async () => {
    try {
      await adminApi.downloadBackup();
      onToast('SQLite database snapshot downloaded');
    } catch {
      onToast('Backup unavailable (supported on SQLite deployments)', 'err');
    }
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-bold tracking-tight">Sync Engine, Enrichment &amp; Disaster Recovery</h2>
          <p className="text-xs text-slate-500 dark:text-slate-400">
            Trigger targeted upstream ingestion workers, auto-repair artwork, and export DB snapshots.
          </p>
        </div>

        <button
          onClick={() => refetch()}
          className="w-full sm:w-auto inline-flex items-center justify-center gap-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] px-3.5 py-2 sm:py-1.5 text-xs font-medium hover:bg-slate-50 dark:hover:bg-white/5 transition"
        >
          <IconRefresh className={`h-3.5 w-3.5 ${isFetching ? 'animate-spin' : ''}`} />
          Poll Status
        </button>
      </div>

      {/* Job Trigger Cards */}
      <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-5 gap-3">
        {(
          [
            { job: 'all', title: 'Full Ingestion', desc: 'Trending + Airing + Metadata cycle' },
            { job: 'trending', title: 'Trending Sync', desc: 'Top trending AniList showcase' },
            { job: 'airing', title: 'Airing Schedule', desc: 'Next-episode broadcast times' },
            { job: 'metadata', title: 'Background Sweep', desc: 'Bulk catalog enrichment task' },
          ] as const
        ).map((item) => (
          <div
            key={item.job}
            className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 h-full flex flex-col justify-between gap-3 shadow-xs"
          >
            <div>
              <div className="text-sm font-semibold">{item.title}</div>
              <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">{item.desc}</p>
            </div>
            <button
              disabled={syncMut.isPending}
              onClick={() => syncMut.mutate(item.job)}
              className="inline-flex items-center justify-center gap-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 disabled:opacity-50 text-white py-1.5 text-xs font-semibold transition shadow-xs"
            >
              <IconPlay className="h-3.5 w-3.5 fill-white" /> Run Now
            </button>
          </div>
        ))}

        <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 h-full flex flex-col justify-between gap-3 shadow-xs">
          <div>
            <div className="text-sm font-semibold">Assets &amp; DB Backup</div>
            <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
              Heal missing covers/banners or download SQLite snapshot
            </p>
          </div>
          <div className="flex gap-2">
            <button
              disabled={repairMut.isPending}
              onClick={() => repairMut.mutate()}
              className="flex-1 inline-flex items-center justify-center gap-1 rounded-lg border border-orange-500/40 bg-orange-500/10 text-orange-600 dark:text-orange-300 py-1.5 text-xs font-semibold hover:bg-orange-500/20 transition"
            >
              <IconWrench className="h-3.5 w-3.5 text-orange-500" /> Repair
            </button>
            <button
              onClick={handleBackup}
              className="flex-1 inline-flex items-center justify-center gap-1 rounded-lg border border-sky-500/40 bg-sky-500/10 text-sky-600 dark:text-sky-300 py-1.5 text-xs font-semibold hover:bg-sky-500/20 transition"
            >
              <IconDownload className="h-3.5 w-3.5" /> Backup
            </button>
          </div>
        </div>
      </div>

      {/* Execution History */}
      <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] overflow-hidden shadow-xs">
        <div className="px-4 py-3 border-b border-slate-200 dark:border-white/10 text-sm font-semibold">
          Recent Sync Job Executions ({logs.length})
        </div>
        <div tabIndex={0} role="region" aria-label="Sync telemetry execution history table" className="overflow-x-auto focus:outline-none focus:ring-1 focus:ring-orange-500/50">
          <table className="w-full text-left border-collapse text-xs">
            <thead>
              <tr className="border-b border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02] text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                <th className="px-4 py-2.5">Job</th>
                <th className="px-4 py-2.5">Status</th>
                <th className="px-4 py-2.5">Items Synced</th>
                <th className="px-4 py-2.5">Started</th>
                <th className="px-4 py-2.5">Notes / Error</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100 dark:divide-white/5">
              {isLoading ? (
                <tr>
                  <td colSpan={5} className="px-4 py-8 text-center text-slate-400">
                    Loading sync telemetry...
                  </td>
                </tr>
              ) : (
                logs.map((log) => (
                  <tr key={log.id}>
                    <td className="px-4 py-2.5 font-mono font-semibold">{log.job_name}</td>
                    <td className="px-4 py-2.5">
                      {log.status === 'success' ? (
                        <span className="inline-flex items-center gap-1 text-emerald-500 font-semibold">
                          <IconCheckCircle className="h-3.5 w-3.5" /> success
                        </span>
                      ) : log.status === 'running' ? (
                        <span className="inline-flex items-center gap-1 text-sky-500 font-semibold">
                          <IconRefresh className="h-3.5 w-3.5 animate-spin" /> running
                        </span>
                      ) : (
                        <span className="inline-flex items-center gap-1 text-rose-500 font-semibold">
                          <IconAlertTriangle className="h-3.5 w-3.5" /> {log.status}
                        </span>
                      )}
                    </td>
                    <td className="px-4 py-2.5 font-mono tabular-nums">{log.items_synced}</td>
                    <td className="px-4 py-2.5 text-slate-400">
                      {new Date(log.started_at).toLocaleString()}
                    </td>
                    <td className="px-4 py-2.5 text-rose-400 max-w-xs truncate">
                      {log.error_msg || '—'}
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
};
