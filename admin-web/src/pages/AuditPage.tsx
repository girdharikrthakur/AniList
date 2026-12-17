import React, { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import {
  IconAudit,
  IconAlertTriangle,
  IconChevronLeft,
  IconChevronRight,
  IconSearchMinimal,
  IconRefresh,
  IconDownload,
} from '../components/MinimalistIcons';
import { adminApi } from '../lib/api';
import { useActiveTabPolling } from '../context/TabVisibilityContext';

interface AuditPageProps {
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
  onNavigate?: (tab: string) => void;
}

type AuditTab = 'audit' | 'server-logs';

export const AuditPage: React.FC<AuditPageProps> = ({ onToast }) => {
  const [activeTab, setActiveTab] = useState<AuditTab>('audit');
  const [page, setPage] = useState(1);

  // Server Logs & Crash Telemetry State
  const [logLevel, setLogLevel] = useState<'ALL' | 'INFO' | 'WARNING' | 'ERROR'>('ALL');
  const [logType, setLogType] = useState<'app' | 'error'>('app');
  const [logSearch, setLogSearch] = useState('');
  const [autoRefresh, setAutoRefresh] = useState(true);
  const [refreshInterval] = useState(4000);
  const [expandedTracebackId, setExpandedTracebackId] = useState<string | null>(null);

  const auditQuery = useQuery({
    queryKey: ['admin-audit-logs', page],
    queryFn: () => adminApi.listAuditLogs({ page, per_page: 25 }),
    enabled: activeTab === 'audit',
  });

  const pollServerLogs = useActiveTabPolling(refreshInterval, activeTab === 'server-logs' && autoRefresh);

  const serverLogsQuery = useQuery({
    queryKey: ['admin-server-logs', logLevel, logType, logSearch],
    queryFn: () =>
      adminApi.getServerLogs({
        level: logLevel === 'ALL' ? undefined : logLevel,
        log_type: logType,
        search: logSearch.trim() || undefined,
        limit: 150,
      }),
    enabled: activeTab === 'server-logs',
    refetchInterval: pollServerLogs,
  });

  const handleDownloadLog = async () => {
    try {
      await adminApi.downloadServerLog(logType);
      onToast(`Downloaded ${logType}.log successfully.`);
    } catch {
      onToast(`Failed to download ${logType}.log`, 'err');
    }
  };

  return (
    <div className="space-y-6">
      {/* Header & Semantic Sub-Navigation */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-bold tracking-tight">Audit Logs &amp; Telemetry</h2>
          <p className="text-xs text-slate-500 dark:text-slate-400">
            Inspect immutable administrative audit trails, live server log streams, and diagnostic crash tracebacks.
          </p>
        </div>

        <div className="inline-flex items-center rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] p-1 shrink-0 overflow-x-auto">
          <button
            type="button"
            onClick={() => setActiveTab('audit')}
            className={`inline-flex items-center gap-1.5 px-3 py-1.5 rounded-md text-xs font-semibold transition ${
              activeTab === 'audit'
                ? 'bg-white dark:bg-[#1c2436] text-orange-600 dark:text-orange-400 shadow-xs'
                : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
            }`}
          >
            <IconAudit className="h-3.5 w-3.5" />
            <span>Audit Trail</span>
          </button>
          <button
            type="button"
            onClick={() => setActiveTab('server-logs')}
            className={`inline-flex items-center gap-1.5 px-3 py-1.5 rounded-md text-xs font-semibold transition ${
              activeTab === 'server-logs'
                ? 'bg-white dark:bg-[#1c2436] text-orange-600 dark:text-orange-400 shadow-xs'
                : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
            }`}
          >
            <IconAlertTriangle className="h-3.5 w-3.5" />
            <span>Server Logs &amp; Telemetry</span>
          </button>
        </div>
      </div>

      {/* Tab 1: Immutable Administrative Audit Trail */}
      {activeTab === 'audit' && (
        <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] overflow-hidden shadow-xs animate-tab-enter gpu-layer">
          <div className="px-4 py-3 border-b border-slate-200 dark:border-white/10 flex items-center justify-between">
            <div className="flex items-center gap-2 text-sm font-semibold">
              <IconAudit className="h-4 w-4 text-sky-500" />
              Administrative Audit Trail
            </div>
            <span className="text-xs text-slate-400 font-mono">
              Total Recorded: {auditQuery.data?.total?.toLocaleString() ?? 0}
            </span>
          </div>

          <div tabIndex={0} role="region" aria-label="Administrative audit trail table" className="overflow-x-auto focus:outline-none focus:ring-1 focus:ring-sky-500/50">
            <table className="w-full text-left border-collapse text-xs">
              <thead>
                <tr className="border-b border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02] text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  <th className="px-4 py-2.5">Actor</th>
                  <th className="px-4 py-2.5">Action</th>
                  <th className="px-4 py-2.5">Target</th>
                  <th className="px-4 py-2.5">Summary</th>
                  <th className="px-4 py-2.5">IP</th>
                  <th className="px-4 py-2.5">Timestamp</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100 dark:divide-white/5">
                {auditQuery.data?.items.map((log) => (
                  <tr key={log.id} className="hover:bg-slate-50 dark:hover:bg-white/[0.02] transition">
                    <td className="px-4 py-2.5 font-semibold text-slate-900 dark:text-slate-100">
                      {log.actor_username}
                    </td>
                    <td className="px-4 py-2.5">
                      <span className="rounded bg-orange-500/15 text-orange-600 dark:text-orange-400 px-2 py-0.5 font-mono text-[11px] font-semibold">
                        {log.action}
                      </span>
                    </td>
                    <td className="px-4 py-2.5 font-mono text-slate-500 dark:text-slate-400">
                      {log.target_type}
                      {log.target_id ? `#${log.target_id}` : ''}
                    </td>
                    <td className="px-4 py-2.5 text-slate-700 dark:text-slate-300 max-w-md">
                      {log.summary}
                    </td>
                    <td className="px-4 py-2.5 font-mono text-slate-400">{log.ip_address || '—'}</td>
                    <td className="px-4 py-2.5 text-slate-400 whitespace-nowrap">
                      {new Date(log.created_at).toLocaleString()}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>

          {auditQuery.data && (
            <div className="border-t border-slate-200 dark:border-white/10 px-4 py-2.5 flex items-center justify-between text-xs text-slate-400">
              <span>
                Page {auditQuery.data.page} of {auditQuery.data.total_pages} ({auditQuery.data.total} events)
              </span>
              <div className="flex gap-1.5">
                <button
                  disabled={page <= 1}
                  onClick={() => setPage((p) => Math.max(1, p - 1))}
                  className="inline-flex items-center gap-1 rounded border border-slate-200 dark:border-white/10 px-2.5 py-1 disabled:opacity-40 hover:bg-slate-50 dark:hover:bg-white/5 transition"
                >
                  <IconChevronLeft className="h-3.5 w-3.5" /> Prev
                </button>
                <button
                  disabled={page >= auditQuery.data.total_pages}
                  onClick={() => setPage((p) => p + 1)}
                  className="inline-flex items-center gap-1 rounded border border-slate-200 dark:border-white/10 px-2.5 py-1 disabled:opacity-40 hover:bg-slate-50 dark:hover:bg-white/5 transition"
                >
                  Next <IconChevronRight className="h-3.5 w-3.5" />
                </button>
              </div>
            </div>
          )}
        </div>
      )}

      {/* Tab 2: Live Server Logs & Crash Telemetry */}
      {activeTab === 'server-logs' && (
        <div className="space-y-4 animate-tab-enter gpu-layer">
          {/* Top Status & File Metadata Bar */}
          <div className="grid grid-cols-1 md:grid-cols-3 gap-3">
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between text-xs text-slate-500 mb-1">
                <span className="font-semibold uppercase tracking-wider text-[10px]">App Event Log</span>
                <span className="font-mono text-[11px]">{serverLogsQuery.data?.stats.app_log.size_human ?? '0 KB'}</span>
              </div>
              <div className="text-sm font-bold text-slate-800 dark:text-slate-100 font-mono">
                backend/logs/app.log
              </div>
              <div className="text-[11px] text-slate-400 mt-1">
                Last modified: {serverLogsQuery.data?.stats.app_log.last_modified ?? 'Pending write'}
              </div>
            </div>

            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between text-xs text-slate-500 mb-1">
                <span className="font-semibold uppercase tracking-wider text-[10px] text-rose-500">Error &amp; Crash Log</span>
                <span className="font-mono text-[11px] text-rose-500">{serverLogsQuery.data?.stats.error_log.size_human ?? '0 KB'}</span>
              </div>
              <div className="text-sm font-bold text-slate-800 dark:text-slate-100 font-mono">
                backend/logs/error.log
              </div>
              <div className="text-[11px] text-slate-400 mt-1">
                Last modified: {serverLogsQuery.data?.stats.error_log.last_modified ?? 'No errors recorded'}
              </div>
            </div>

            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs flex flex-col justify-between">
              <div className="flex items-center justify-between text-xs text-slate-500 mb-1">
                <span className="font-semibold uppercase tracking-wider text-[10px]">Live Memory Buffer</span>
                <span className="inline-flex items-center gap-1.5 text-emerald-500 font-semibold text-[11px]">
                  <span className={`h-2 w-2 rounded-full ${autoRefresh ? 'bg-emerald-500 animate-pulse' : 'bg-amber-500'}`} />
                  {autoRefresh ? 'Streaming' : 'Paused'}
                </span>
              </div>
              <div className="text-sm font-bold text-slate-800 dark:text-slate-100 font-mono">
                {serverLogsQuery.data?.stats.in_memory_buffer_count ?? 0} active entries
              </div>
              <div className="text-[11px] text-slate-400 mt-1">
                Fast circular ring buffer with zero-disk overhead
              </div>
            </div>
          </div>

          {/* Emergency Server-Down Notice Banner */}
          <div className="rounded-xl border border-amber-500/20 bg-amber-500/5 p-4 flex flex-col sm:flex-row sm:items-center justify-between gap-3 text-xs">
            <div className="space-y-0.5">
              <div className="font-semibold text-amber-700 dark:text-amber-400 flex items-center gap-1.5">
                <IconAlertTriangle className="h-4 w-4" />
                Post-Mortem &amp; Server-Down Diagnostics
              </div>
              <p className="text-slate-600 dark:text-slate-400 text-[11px]">
                If the backend server crashes or fails to start, logs are preserved on disk. Run <code className="px-1.5 py-0.5 rounded bg-amber-500/10 font-mono text-amber-600 dark:text-amber-300">python crash_report.py --html</code> on the host or inspect <code className="px-1.5 py-0.5 rounded bg-amber-500/10 font-mono text-amber-600 dark:text-amber-300">/emergency-logs/</code> via Nginx.
              </p>
            </div>
            <button
              type="button"
              onClick={handleDownloadLog}
              className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-amber-500/30 bg-amber-500/10 hover:bg-amber-500/20 text-amber-700 dark:text-amber-300 font-semibold text-xs shrink-0 transition"
            >
              <IconDownload className="h-3.5 w-3.5" />
              Download Raw {logType.toUpperCase()} Log
            </button>
          </div>

          {/* Log Controls Filter Bar */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs space-y-3">
            <div className="flex flex-wrap items-center justify-between gap-3">
              {/* Log Type Toggle */}
              <div className="inline-flex rounded-lg border border-slate-200 dark:border-white/10 p-0.5 bg-slate-50 dark:bg-white/[0.03]">
                <button
                  type="button"
                  onClick={() => setLogType('app')}
                  className={`px-3 py-1 rounded-md text-xs font-semibold transition ${
                    logType === 'app'
                      ? 'bg-white dark:bg-[#1c2436] text-orange-600 dark:text-orange-400 shadow-xs'
                      : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
                  }`}
                >
                  All Logs (app.log)
                </button>
                <button
                  type="button"
                  onClick={() => setLogType('error')}
                  className={`px-3 py-1 rounded-md text-xs font-semibold transition ${
                    logType === 'error'
                      ? 'bg-white dark:bg-[#1c2436] text-rose-600 dark:text-rose-400 shadow-xs'
                      : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
                  }`}
                >
                  Errors &amp; Crashes (error.log)
                </button>
              </div>

              {/* Severity Level Filter */}
              <div className="flex items-center gap-1.5 text-xs">
                <span className="text-slate-400 font-medium mr-1 text-[11px]">Level:</span>
                {(['ALL', 'ERROR', 'WARNING', 'INFO'] as const).map((lvl) => (
                  <button
                    key={lvl}
                    type="button"
                    onClick={() => setLogLevel(lvl)}
                    className={`px-2.5 py-1 rounded-md text-[11px] font-semibold transition ${
                      logLevel === lvl
                        ? lvl === 'ERROR'
                          ? 'bg-rose-500 text-white'
                          : lvl === 'WARNING'
                          ? 'bg-amber-500 text-white'
                          : lvl === 'INFO'
                          ? 'bg-sky-500 text-white'
                          : 'bg-slate-800 dark:bg-white text-white dark:text-slate-900'
                        : 'border border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 text-slate-500'
                    }`}
                  >
                    {lvl}
                  </button>
                ))}
              </div>

              {/* Auto Refresh & Polling Controls */}
              <div className="flex items-center gap-2 ml-auto">
                <button
                  type="button"
                  onClick={() => setAutoRefresh(!autoRefresh)}
                  className={`px-2.5 py-1 rounded-md border text-[11px] font-semibold transition ${
                    autoRefresh
                      ? 'border-emerald-500/30 bg-emerald-500/10 text-emerald-600 dark:text-emerald-400'
                      : 'border-slate-200 dark:border-white/10 text-slate-400'
                  }`}
                >
                  {autoRefresh ? 'Live Polling ON' : 'Paused'}
                </button>
                <button
                  type="button"
                  onClick={() => serverLogsQuery.refetch()}
                  disabled={serverLogsQuery.isFetching}
                  className="inline-flex items-center gap-1 px-2.5 py-1 rounded-md border border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 text-xs transition"
                >
                  <IconRefresh className={`h-3 w-3 ${serverLogsQuery.isFetching ? 'animate-spin' : ''}`} />
                  Refresh
                </button>
              </div>
            </div>

            {/* Keyword Search Input */}
            <div className="relative">
              <IconSearchMinimal className="absolute left-3 top-2.5 h-3.5 w-3.5 text-slate-400" />
              <input
                type="text"
                aria-label="Search log messages, logger names, request IDs, or exception traces"
                value={logSearch}
                onChange={(e) => setLogSearch(e.target.value)}
                placeholder="Search log messages, logger names, request IDs, or exception traces..."
                className="w-full pl-9 pr-3 py-1.5 text-xs rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] outline-none focus:border-orange-500 font-mono"
              />
            </div>
          </div>

          {/* Terminal-Inspired Logs Stream Container */}
          <div className="rounded-xl border border-slate-800 bg-[#0d1117] overflow-hidden shadow-md font-mono text-xs">
            <div className="px-4 py-2.5 bg-[#161b22] border-b border-slate-800 flex items-center justify-between text-slate-400 text-[11px]">
              <div className="flex items-center gap-2">
                <span className="h-2.5 w-2.5 rounded-full bg-rose-500/80 inline-block" />
                <span className="h-2.5 w-2.5 rounded-full bg-amber-500/80 inline-block" />
                <span className="h-2.5 w-2.5 rounded-full bg-emerald-500/80 inline-block" />
                <span className="ml-2 text-slate-300 font-semibold">AniTrack Console Telemetry</span>
              </div>
              <span>
                Showing {serverLogsQuery.data?.total_returned ?? 0} events
              </span>
            </div>

            <div className="max-h-[600px] overflow-y-auto divide-y divide-slate-800/60 p-2 space-y-0.5">
              {serverLogsQuery.isLoading ? (
                <div className="p-8 text-center text-slate-500">
                  <IconRefresh className="h-5 w-5 animate-spin mx-auto mb-2 text-orange-500" />
                  Streaming server telemetry...
                </div>
              ) : (serverLogsQuery.data?.items ?? []).length === 0 ? (
                <div className="p-8 text-center text-slate-500">
                  No log records match current filters.
                </div>
              ) : (
                serverLogsQuery.data?.items.map((log) => {
                  const isError = log.level === 'ERROR' || log.level === 'CRITICAL';
                  const isWarn = log.level === 'WARNING';
                  const isExpanded = expandedTracebackId === log.id;

                  return (
                    <div
                      key={log.id}
                      className={`p-2 rounded hover:bg-slate-800/40 transition text-[11.5px] ${
                        isError ? 'bg-rose-950/20' : isWarn ? 'bg-amber-950/15' : ''
                      }`}
                    >
                      <div className="flex items-start gap-2.5 leading-relaxed">
                        <span className="text-slate-500 shrink-0 select-none">{log.timestamp}</span>
                        <span
                          className={`px-1.5 py-0.5 rounded font-bold text-[10px] shrink-0 uppercase ${
                            isError
                              ? 'bg-rose-500/20 text-rose-400 border border-rose-500/30'
                              : isWarn
                              ? 'bg-amber-500/20 text-amber-300 border border-amber-500/30'
                              : 'bg-sky-500/20 text-sky-300 border border-sky-500/30'
                          }`}
                        >
                          {log.level}
                        </span>
                        <span className="text-purple-400 shrink-0 font-semibold">[{log.logger}]</span>
                        <span className="text-slate-200 flex-1 break-words">{log.message}</span>
                        {log.traceback && (
                          <button
                            type="button"
                            onClick={() => setExpandedTracebackId(isExpanded ? null : log.id)}
                            className="px-2 py-0.5 rounded text-[10px] font-semibold bg-rose-600 hover:bg-rose-500 text-white shrink-0 transition"
                          >
                            {isExpanded ? 'Hide Traceback' : 'View Traceback'}
                          </button>
                        )}
                      </div>

                      {log.traceback && isExpanded && (
                        <div className="mt-2 p-3 rounded bg-black/60 border border-rose-500/40 text-rose-300 overflow-x-auto text-[11px] leading-snug whitespace-pre font-mono">
                          {log.traceback}
                        </div>
                      )}
                    </div>
                  );
                })
              )}
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
