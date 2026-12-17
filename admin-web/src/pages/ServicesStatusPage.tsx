import React, { useMemo, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { adminApi } from '../lib/api';
import { formatRelativeTime, formatSmartDateTime } from '../lib/dateUtils';
import { extractErrorMessage } from '../lib/errorUtils';
import { useActiveTabPolling } from '../context/TabVisibilityContext';
import type { NavSection } from '../components/CommandPalette';
import type { ServiceHealthSummaryItem } from '../types/admin';
import {
  IconActivity,
  IconAlertTriangle,
  IconCheckCircle,
  IconRefresh,
  IconSearchMinimal,
  IconServer,
  IconSettings,
  IconShield,
  IconXCircle,
} from '../components/MinimalistIcons';

interface ServicesStatusPageProps {
  onToast: (msg: string, type?: 'ok' | 'err') => void;
  onNavigate?: (tab: NavSection, settingsSubTab?: string) => void;
  canRunProbes?: boolean;
}

type CategoryFilter = 'all' | 'infrastructure' | 'auth' | 'webhooks' | 'external_api';

const CATEGORY_LABELS: Record<CategoryFilter, string> = {
  all: 'All Services',
  infrastructure: 'Core Infrastructure',
  auth: 'Auth & OAuth',
  webhooks: 'Webhooks',
  external_api: 'External APIs & AI',
};

const STATE_BADGE_MAP: Record<string, string> = {
  healthy: 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border-emerald-500/20',
  degraded: 'bg-amber-500/10 text-amber-600 dark:text-amber-400 border-amber-500/20',
  failing: 'bg-rose-500/10 text-rose-600 dark:text-rose-400 border-rose-500/20',
  unconfigured: 'bg-amber-500/10 text-amber-600 dark:text-amber-400 border-amber-500/20',
  disabled: 'bg-slate-500/10 text-slate-500 dark:text-slate-400 border-slate-500/20',
  sent: 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border-emerald-500/20',
  verified: 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border-emerald-500/20',
  simulated: 'bg-amber-500/10 text-amber-600 dark:text-amber-400 border-amber-500/20',
  failed: 'bg-rose-500/10 text-rose-600 dark:text-rose-400 border-rose-500/20',
  blocked: 'bg-rose-500/10 text-rose-600 dark:text-rose-400 border-rose-500/20',
};

function targetTabForService(svc: ServiceHealthSummaryItem): {
  tab: NavSection;
  subTab?: string;
} {
  if (
    svc.service_type.startsWith('oauth_') ||
    svc.service_type === 'email_smtp' ||
    svc.service_type === 'sms_gateway'
  ) {
    return { tab: 'settings', subTab: 'auth-security' };
  }
  if (svc.service_type === 'storage_r2') {
    return { tab: 'settings', subTab: 'storage' };
  }
  if (svc.service_type === 'redis') {
    return { tab: 'settings', subTab: 'redis' };
  }
  if (svc.service_type.startsWith('webhook_')) {
    return { tab: 'settings', subTab: 'broadcast' };
  }
  if (svc.service_type === 'llm_content_studio') {
    return { tab: 'settings', subTab: 'ai-llm' };
  }
  if (svc.service_type.startsWith('upstream_') || svc.service_type === 'background_scheduler') {
    return { tab: 'sync' };
  }
  return { tab: 'settings' };
}

const TOGGLEABLE_AUTH_SERVICES = new Set([
  'oauth_anilist',
  'oauth_google',
  'oauth_github',
  'oauth_discord',
  'email_smtp',
  'sms_gateway',
]);

function stateLabel(svc: ServiceHealthSummaryItem): string {
  switch (svc.health_state) {
    case 'healthy':
      return 'Healthy';
    case 'degraded':
      return 'Degraded';
    case 'failing':
      return 'Error / Down';
    case 'unconfigured':
      return 'Not Configured';
    case 'disabled':
      return 'Disabled';
    default:
      return svc.health_state.toUpperCase();
  }
}

export const ServicesStatusPage: React.FC<ServicesStatusPageProps> = ({
  onToast,
  onNavigate,
  canRunProbes = true,
}) => {
  const qc = useQueryClient();
  const [categoryFilter, setCategoryFilter] = useState<CategoryFilter>('all');
  const [issuesOnly, setIssuesOnly] = useState(false);
  const [serviceSearch, setServiceSearch] = useState('');

  // Delivery / Probe log filters
  const [logServiceFilter, setLogServiceFilter] = useState('all');
  const [logStatusFilter, setLogStatusFilter] = useState('all');
  const [logSearch, setLogSearch] = useState('');
  const [logPage, setLogPage] = useState(1);

  const pollOverview = useActiveTabPolling(10000);
  const pollLogs = useActiveTabPolling(12000);

  const overviewQuery = useQuery({
    queryKey: ['admin-service-verification-overview'],
    queryFn: () => adminApi.getServiceVerificationOverview(24),
    refetchInterval: pollOverview,
  });

  const logsQuery = useQuery({
    queryKey: ['admin-service-delivery-logs', logServiceFilter, logStatusFilter, logSearch, logPage],
    queryFn: () =>
      adminApi.getServiceDeliveryLogs({
        service_type: logServiceFilter === 'all' ? undefined : logServiceFilter,
        status: logStatusFilter === 'all' ? undefined : logStatusFilter,
        search: logSearch.trim() || undefined,
        page: logPage,
        per_page: 20,
      }),
    refetchInterval: pollLogs,
  });

  const [togglingService, setTogglingService] = useState<string | null>(null);

  const toggleAuthServiceMut = useMutation({
    mutationFn: async (svc: ServiceHealthSummaryItem) => {
      setTogglingService(svc.service_type);
      const current = await adminApi.getAuthSecurityConfig();
      const nextEnable = !svc.enabled;
      const updated = {
        ...current,
        email: { ...current.email },
        sms: current.sms ? { ...current.sms } : undefined,
        oauth: { ...current.oauth },
      };
      if (svc.service_type === 'email_smtp') {
        updated.email.otp_enabled = nextEnable;
      } else if (svc.service_type === 'sms_gateway' && updated.sms) {
        updated.sms.enabled = nextEnable;
      } else if (svc.service_type === 'oauth_anilist') {
        updated.oauth.anilist_enabled = nextEnable;
      } else if (svc.service_type === 'oauth_google') {
        updated.oauth.google_enabled = nextEnable;
      } else if (svc.service_type === 'oauth_github') {
        updated.oauth.github_enabled = nextEnable;
      } else if (svc.service_type === 'oauth_discord') {
        updated.oauth.discord_enabled = nextEnable;
      }
      await adminApi.updateAuthSecurityConfig(updated);
      return { svc, nextEnable };
    },
    onSuccess: ({ svc, nextEnable }) => {
      qc.invalidateQueries({ queryKey: ['admin-service-verification-overview'] });
      qc.invalidateQueries({ queryKey: ['admin-auth-security-config'] });
      qc.invalidateQueries({ queryKey: ['admin-auth-security-stats'] });
      if (nextEnable && svc.missing_config.length > 0) {
        onToast(
          `${svc.label} enabled — enter missing credentials (${svc.missing_config.join(', ')}) via Configure.`,
          'ok'
        );
      } else {
        onToast(`${svc.label} ${nextEnable ? 'enabled' : 'disabled'}.`, 'ok');
      }
    },
    onError: (err) => {
      onToast(extractErrorMessage(err, 'Failed to toggle service state'), 'err');
    },
    onSettled: () => {
      setTogglingService(null);
    },
  });

  const checkAllMut = useMutation({
    mutationFn: () => adminApi.runServiceLiveChecks(),
    onSuccess: (res) => {
      qc.setQueryData(['admin-service-verification-overview'], res.overview);
      qc.invalidateQueries({ queryKey: ['admin-service-delivery-logs'] });
      if (res.failed_probes > 0) {
        onToast(
          `Ran ${res.probed_count} live check(s): ${res.failed_probes} failed. Review diagnostics below.`,
          'err',
        );
      } else {
        onToast(`Completed ${res.probed_count} live service check(s) with no probe errors.`, 'ok');
      }
    },
    onError: (err) => {
      onToast(extractErrorMessage(err, 'Failed running live service checks'), 'err');
    },
  });

  const overview = overviewQuery.data;
  const services = useMemo(() => overview?.services ?? [], [overview]);

  const filteredServices = useMemo(() => {
    const q = serviceSearch.trim().toLowerCase();
    return services.filter((svc) => {
      if (categoryFilter !== 'all' && svc.category !== categoryFilter) {
        return false;
      }
      if (issuesOnly && svc.running && svc.health_state === 'healthy') {
        return false;
      }
      if (!q) return true;
      return (
        svc.label.toLowerCase().includes(q) ||
        svc.service_type.toLowerCase().includes(q) ||
        svc.provider.toLowerCase().includes(q) ||
        svc.status_reason.toLowerCase().includes(q) ||
        (svc.last_error || '').toLowerCase().includes(q) ||
        svc.missing_config.some((k) => k.toLowerCase().includes(q))
      );
    });
  }, [services, categoryFilter, issuesOnly, serviceSearch]);

  const runningCount = overview?.running_services ?? services.filter((s) => s.running).length;
  const failingCount =
    overview?.failing_services ??
    services.filter((s) => s.health_state === 'failing' || s.health_state === 'degraded').length;
  const notConfiguredOrDisabled =
    (overview?.unconfigured_services ?? 0) + (overview?.disabled_services ?? 0);
  const totalCount = overview?.total_services ?? services.length;

  return (
    <div className="space-y-6">
      {/* Page Header */}
      <div className="flex flex-col lg:flex-row lg:items-center justify-between gap-4">
        <div className="flex items-start gap-3">
          <div className="w-10 h-10 rounded-xl bg-gradient-to-br from-orange-500/20 to-amber-500/10 border border-orange-500/20 flex items-center justify-center text-orange-500 shrink-0">
            <IconServer size={20} />
          </div>
          <div>
            <h1 className="text-xl font-bold text-slate-900 dark:text-white tracking-tight">
              Services &amp; Runtime Status
            </h1>
            <p className="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
              Live operational view of every backend subsystem, auth gateway, webhook, and external API with explicit root-cause diagnostics.
            </p>
          </div>
        </div>

        <div className="flex flex-wrap items-center gap-2.5">
          <button
            type="button"
            onClick={() => {
              overviewQuery.refetch();
              logsQuery.refetch();
            }}
            disabled={overviewQuery.isFetching}
            className="inline-flex items-center gap-2 px-3.5 py-2 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] text-xs font-semibold text-slate-700 dark:text-slate-200 hover:bg-slate-50 dark:hover:bg-white/[0.04] disabled:opacity-50 transition"
          >
            <IconRefresh
              size={14}
              className={overviewQuery.isFetching ? 'animate-spin' : ''}
            />
            <span>Refresh</span>
          </button>

          {canRunProbes && (
            <button
              type="button"
              onClick={() => checkAllMut.mutate()}
              disabled={checkAllMut.isPending}
              className="inline-flex items-center gap-2 px-4 py-2 rounded-xl bg-orange-500 hover:bg-orange-600 text-xs font-semibold text-white shadow-sm disabled:opacity-50 transition"
            >
              <IconActivity
                size={14}
                className={checkAllMut.isPending ? 'animate-pulse' : ''}
              />
              <span>{checkAllMut.isPending ? 'Probing Services...' : 'Run Live Check All'}</span>
            </button>
          )}
        </div>
      </div>

      {/* KPI Summary Strip */}
      <div className="grid grid-cols-2 lg:grid-cols-4 gap-3.5">
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
            <span>Total Services</span>
            <IconServer size={14} className="text-slate-400" />
          </div>
          <div className="text-2xl font-bold text-slate-900 dark:text-white mt-1.5 tabular-nums">
            {totalCount}
          </div>
          <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1">
            {overview?.total_events_24h ?? 0} logged check/delivery event(s) in 24h
          </p>
        </div>

        <div className="rounded-2xl border border-emerald-500/20 bg-emerald-500/[0.04] dark:bg-emerald-500/[0.06] p-4">
          <div className="flex items-center justify-between text-[11px] font-semibold uppercase tracking-wider text-emerald-600 dark:text-emerald-400">
            <span>Running</span>
            <IconCheckCircle size={14} />
          </div>
          <div className="text-2xl font-bold text-emerald-600 dark:text-emerald-400 mt-1.5 tabular-nums">
            {runningCount}
          </div>
          <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1">
            Operational &amp; ready for live traffic
          </p>
        </div>

        <div className="rounded-2xl border border-rose-500/20 bg-rose-500/[0.04] dark:bg-rose-500/[0.06] p-4">
          <div className="flex items-center justify-between text-[11px] font-semibold uppercase tracking-wider text-rose-600 dark:text-rose-400">
            <span>Errors / Failing</span>
            <IconXCircle size={14} />
          </div>
          <div className="text-2xl font-bold text-rose-600 dark:text-rose-400 mt-1.5 tabular-nums">
            {failingCount}
          </div>
          <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1">
            {overview?.total_failures_24h ?? 0} failed event(s) in 24h
          </p>
        </div>

        <div className="rounded-2xl border border-amber-500/20 bg-amber-500/[0.04] dark:bg-amber-500/[0.06] p-4">
          <div className="flex items-center justify-between text-[11px] font-semibold uppercase tracking-wider text-amber-600 dark:text-amber-400">
            <span>Not Configured / Off</span>
            <IconAlertTriangle size={14} />
          </div>
          <div className="text-2xl font-bold text-amber-600 dark:text-amber-400 mt-1.5 tabular-nums">
            {notConfiguredOrDisabled}
          </div>
          <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1">
            {overview?.unconfigured_services ?? 0} missing config, {overview?.disabled_services ?? 0} disabled
          </p>
        </div>
      </div>

      {/* Filters Toolbar */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4 flex flex-col xl:flex-row xl:items-center justify-between gap-3">
        <div className="flex flex-wrap items-center gap-1.5">
          {(Object.keys(CATEGORY_LABELS) as CategoryFilter[]).map((cat) => {
            const active = categoryFilter === cat;
            return (
              <button
                key={cat}
                type="button"
                onClick={() => setCategoryFilter(cat)}
                className={`px-3 py-1.5 rounded-lg text-xs font-semibold transition border ${
                  active
                    ? 'bg-orange-500 text-white border-orange-500 shadow-sm'
                    : 'bg-slate-50 dark:bg-white/[0.03] text-slate-600 dark:text-slate-300 border-slate-200/80 dark:border-white/10 hover:bg-slate-100 dark:hover:bg-white/[0.06]'
                }`}
              >
                {CATEGORY_LABELS[cat]}
              </button>
            );
          })}
        </div>

        <div className="flex flex-wrap items-center gap-2.5">
          <button
            type="button"
            onClick={() => setIssuesOnly((v) => !v)}
            className={`inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-xs font-semibold border transition ${
              issuesOnly
                ? 'bg-rose-500/15 text-rose-600 dark:text-rose-400 border-rose-500/30'
                : 'bg-slate-50 dark:bg-white/[0.03] text-slate-600 dark:text-slate-300 border-slate-200/80 dark:border-white/10 hover:bg-slate-100 dark:hover:bg-white/[0.06]'
            }`}
          >
            <IconAlertTriangle size={13} />
            <span>Not Running / Issues Only</span>
          </button>

          <div className="relative min-w-[240px] flex-1 sm:flex-initial">
            <IconSearchMinimal
              size={14}
              className="absolute left-3 top-1/2 -translate-y-1/2 text-slate-400 pointer-events-none"
            />
            <input
              type="text"
              aria-label="Search service, provider, or error reason"
              value={serviceSearch}
              onChange={(e) => setServiceSearch(e.target.value)}
              placeholder="Search service, provider, or error reason..."
              className="w-full pl-8 pr-3 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-black/20 text-xs text-slate-900 dark:text-slate-100 placeholder:text-slate-400 focus:outline-none focus:border-orange-500"
            />
          </div>
        </div>
      </div>

      {/* Services Diagnostic List */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] overflow-hidden">
        {overviewQuery.isLoading ? (
          <div className="p-6 space-y-3 animate-pulse">
            {[1, 2, 3, 4, 5].map((i) => (
              <div key={i} className="h-14 rounded-xl bg-slate-100 dark:bg-white/[0.04]" />
            ))}
          </div>
        ) : overviewQuery.isError ? (
          <div className="p-8 text-center">
            <IconXCircle size={28} className="mx-auto text-rose-500 mb-2" />
            <p className="text-sm font-semibold text-slate-900 dark:text-white">
              Unable to load service status overview
            </p>
            <p className="text-xs text-slate-500 mt-1">
              {extractErrorMessage(overviewQuery.error, 'Request failed')}
            </p>
          </div>
        ) : filteredServices.length === 0 ? (
          <div className="p-10 text-center text-xs text-slate-500 dark:text-slate-400">
            No services match your current filters.
          </div>
        ) : (
          <div className="divide-y divide-slate-200/70 dark:divide-white/[0.06]">
            {filteredServices.map((svc) => {
              const badgeCls =
                STATE_BADGE_MAP[svc.health_state] || STATE_BADGE_MAP.unconfigured;
              return (
                <div
                  key={svc.service_type}
                  className="p-4 sm:px-5 flex flex-col lg:flex-row lg:items-center justify-between gap-4 hover:bg-slate-50/70 dark:hover:bg-white/[0.02] transition"
                >
                  {/* Left: Service identity & running indicator */}
                  <div className="flex items-start gap-3.5 min-w-0 flex-1">
                    <div
                      className={`mt-1 w-2.5 h-2.5 rounded-full shrink-0 ${
                        svc.running
                          ? svc.health_state === 'degraded'
                            ? 'bg-amber-500 shadow-[0_0_8px_rgba(245,158,11,0.5)]'
                            : 'bg-emerald-500 shadow-[0_0_8px_rgba(16,185,129,0.5)]'
                          : svc.health_state === 'failing'
                            ? 'bg-rose-500 shadow-[0_0_8px_rgba(244,63,94,0.5)]'
                            : 'bg-slate-400 dark:bg-slate-600'
                      }`}
                    />
                    <div className="min-w-0 flex-1 space-y-1.5">
                      <div className="flex flex-wrap items-center gap-2">
                        <span className="text-sm font-bold text-slate-900 dark:text-white">
                          {svc.label}
                        </span>
                        <span className="px-2 py-0.5 rounded-md text-[10px] font-mono bg-slate-100 dark:bg-white/[0.06] text-slate-600 dark:text-slate-300">
                          {svc.provider}
                        </span>
                        <span
                          className={`inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[11px] font-semibold border ${
                            svc.running
                              ? 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border-emerald-500/20'
                              : 'bg-rose-500/10 text-rose-600 dark:text-rose-400 border-rose-500/20'
                          }`}
                        >
                          {svc.running ? 'Running' : 'Not Running'}
                        </span>
                        <span
                          className={`inline-flex items-center px-2 py-0.5 rounded-full text-[11px] font-semibold border ${badgeCls}`}
                        >
                          {stateLabel(svc)}
                        </span>
                      </div>

                      {/* Why / Root-cause diagnosis */}
                      <p className="text-xs text-slate-700 dark:text-slate-300 leading-relaxed">
                        <span className="font-semibold text-slate-500 dark:text-slate-400 mr-1.5">
                          Why:
                        </span>
                        {svc.status_reason || 'No diagnostic details available.'}
                      </p>

                      {/* Missing config keys */}
                      {svc.missing_config && svc.missing_config.length > 0 && (
                        <div className="flex flex-wrap items-center gap-1.5 pt-0.5">
                          <span className="text-[11px] font-semibold text-amber-600 dark:text-amber-400">
                            Missing config:
                          </span>
                          {svc.missing_config.map((key) => (
                            <code
                              key={key}
                              className="px-1.5 py-0.5 rounded bg-amber-500/10 border border-amber-500/20 text-[10px] font-mono text-amber-700 dark:text-amber-300"
                            >
                              {key}
                            </code>
                          ))}
                        </div>
                      )}

                      {/* Specific last error if different from status_reason */}
                      {svc.last_error &&
                        !svc.status_reason.includes(svc.last_error) && (
                          <p className="text-[11px] text-rose-600 dark:text-rose-400 font-mono break-all">
                            Last error: {svc.last_error}
                          </p>
                        )}

                      {/* Remediation hint */}
                      {svc.action_hint && (!svc.running || svc.health_state !== 'healthy') && (
                        <p className="text-[11px] text-slate-500 dark:text-slate-400">
                          Fix: {svc.action_hint}
                        </p>
                      )}
                    </div>
                  </div>

                  {/* Right: 24h metrics + Quick action buttons */}
                  <div className="flex flex-wrap sm:flex-nowrap items-center gap-3 shrink-0 lg:justify-end">
                    <div className="flex items-center gap-4 text-xs border border-slate-200/70 dark:border-white/[0.06] rounded-xl px-3 py-2 bg-slate-50/60 dark:bg-black/20">
                      <div>
                        <div className="text-[10px] uppercase tracking-wider text-slate-400">
                          24h Rate
                        </div>
                        <div className="font-bold text-slate-800 dark:text-slate-200 tabular-nums">
                          {svc.total_24h > 0 ? `${svc.success_rate}%` : svc.configured && svc.enabled ? 'Ready' : '—'}
                        </div>
                      </div>
                      <div>
                        <div className="text-[10px] uppercase tracking-wider text-slate-400">
                          Latency
                        </div>
                        <div className="font-bold text-slate-800 dark:text-slate-200 tabular-nums">
                          {svc.avg_latency_ms != null ? `${svc.avg_latency_ms} ms` : '—'}
                        </div>
                      </div>
                      <div>
                        <div className="text-[10px] uppercase tracking-wider text-slate-400">
                          Last Event
                        </div>
                        <div
                          className="font-medium text-slate-600 dark:text-slate-300"
                          title={svc.last_checked_at ? formatSmartDateTime(svc.last_checked_at) : undefined}
                        >
                          {svc.last_checked_at ? formatRelativeTime(svc.last_checked_at) : 'Never'}
                        </div>
                      </div>
                    </div>

                    <div className="flex items-center gap-1.5">
                      {canRunProbes && TOGGLEABLE_AUTH_SERVICES.has(svc.service_type) && (
                        <button
                          type="button"
                          disabled={toggleAuthServiceMut.isPending && togglingService === svc.service_type}
                          onClick={() => toggleAuthServiceMut.mutate(svc)}
                          className={`px-2.5 py-1.5 rounded-lg border text-[11px] font-semibold transition disabled:opacity-50 ${
                            svc.enabled
                              ? 'border-rose-500/25 bg-rose-500/10 text-rose-600 dark:text-rose-400 hover:bg-rose-500/20'
                              : 'border-emerald-500/25 bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 hover:bg-emerald-500/20'
                          }`}
                        >
                          {togglingService === svc.service_type
                            ? 'Updating...'
                            : svc.enabled
                              ? 'Disable'
                              : 'Enable'}
                        </button>
                      )}

                      <button
                        type="button"
                        onClick={() => {
                          setLogServiceFilter(svc.service_type);
                          setLogPage(1);
                        }}
                        className="px-2.5 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 text-[11px] font-semibold text-slate-600 dark:text-slate-300 hover:bg-slate-100 dark:hover:bg-white/[0.06] transition"
                      >
                        Filter Logs
                      </button>

                      {onNavigate && (() => {
                        const target = targetTabForService(svc);
                        return (
                          <button
                            type="button"
                            onClick={() => onNavigate(target.tab, target.subTab)}
                            className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-lg border border-orange-500/25 bg-orange-500/10 text-[11px] font-semibold text-orange-600 dark:text-orange-400 hover:bg-orange-500/20 transition"
                          >
                            <IconSettings size={12} />
                            <span>Configure</span>
                          </button>
                        );
                      })()}
                    </div>
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </div>

      {/* Live Service Delivery & Probe Event Logs */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] overflow-hidden">
        <div className="p-4 sm:px-5 border-b border-slate-200/70 dark:border-white/[0.06] flex flex-col lg:flex-row lg:items-center justify-between gap-3">
          <div className="flex items-center gap-2">
            <IconShield size={16} className="text-orange-500" />
            <div>
              <h2 className="text-sm font-bold text-slate-900 dark:text-white">
                Service Probe &amp; Delivery Event Logs
              </h2>
              <p className="text-[11px] text-slate-500 dark:text-slate-400">
                Historical trace of OTP dispatches, OAuth checks, storage tests, and runtime live probes.
              </p>
            </div>
          </div>

          <div className="flex flex-wrap items-center gap-2">
            <select
              aria-label="Filter service probe logs by service"
              value={logServiceFilter}
              onChange={(e) => {
                setLogServiceFilter(e.target.value);
                setLogPage(1);
              }}
              className="px-2.5 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-black/20 text-xs text-slate-800 dark:text-slate-200 focus:outline-none"
            >
              <option value="all">All Services</option>
              {services.map((s) => (
                <option key={s.service_type} value={s.service_type}>
                  {s.label}
                </option>
              ))}
            </select>

            <select
              aria-label="Filter service probe logs by status"
              value={logStatusFilter}
              onChange={(e) => {
                setLogStatusFilter(e.target.value);
                setLogPage(1);
              }}
              className="px-2.5 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-black/20 text-xs text-slate-800 dark:text-slate-200 focus:outline-none"
            >
              <option value="all">All Statuses</option>
              <option value="sent">Sent</option>
              <option value="verified">Verified</option>
              <option value="simulated">Simulated</option>
              <option value="failed">Failed</option>
              <option value="blocked">Blocked</option>
            </select>

            <input
              type="text"
              aria-label="Search service probe target or error"
              value={logSearch}
              onChange={(e) => {
                setLogSearch(e.target.value);
                setLogPage(1);
              }}
              placeholder="Search target or error..."
              className="px-2.5 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-black/20 text-xs text-slate-800 dark:text-slate-200 placeholder:text-slate-400 focus:outline-none"
            />
          </div>
        </div>

        <div className="overflow-x-auto">
          <table className="w-full text-left text-xs">
            <thead className="bg-slate-50 dark:bg-white/[0.02] text-[11px] uppercase tracking-wider text-slate-500 dark:text-slate-400">
              <tr>
                <th className="px-4 py-2.5 font-semibold">Service</th>
                <th className="px-4 py-2.5 font-semibold">Operation</th>
                <th className="px-4 py-2.5 font-semibold">Provider</th>
                <th className="px-4 py-2.5 font-semibold">Status</th>
                <th className="px-4 py-2.5 font-semibold">Target</th>
                <th className="px-4 py-2.5 font-semibold">Latency</th>
                <th className="px-4 py-2.5 font-semibold">Error / Detail</th>
                <th className="px-4 py-2.5 font-semibold">Timestamp</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-200/70 dark:divide-white/[0.05]">
              {logsQuery.isLoading ? (
                <tr>
                  <td colSpan={8} className="px-4 py-6 text-center text-slate-400">
                    Loading logs...
                  </td>
                </tr>
              ) : (logsQuery.data?.items?.length ?? 0) === 0 ? (
                <tr>
                  <td colSpan={8} className="px-4 py-8 text-center text-slate-400">
                    No verification or delivery log entries match these filters.
                  </td>
                </tr>
              ) : (
                logsQuery.data!.items.map((item) => (
                  <tr
                    key={item.id}
                    className="hover:bg-slate-50/60 dark:hover:bg-white/[0.02]"
                  >
                    <td className="px-4 py-2.5 font-semibold text-slate-800 dark:text-slate-200">
                      {item.service_type}
                    </td>
                    <td className="px-4 py-2.5 font-mono text-slate-600 dark:text-slate-300">
                      {item.operation}
                    </td>
                    <td className="px-4 py-2.5 text-slate-600 dark:text-slate-300">
                      {item.provider}
                    </td>
                    <td className="px-4 py-2.5">
                      <span
                        className={`inline-flex px-2 py-0.5 rounded-full text-[10px] font-semibold border ${
                          STATE_BADGE_MAP[item.status] || STATE_BADGE_MAP.disabled
                        }`}
                      >
                        {item.status}
                      </span>
                    </td>
                    <td className="px-4 py-2.5 font-mono text-slate-500 dark:text-slate-400">
                      {item.target_masked || '—'}
                    </td>
                    <td className="px-4 py-2.5 tabular-nums text-slate-600 dark:text-slate-300">
                      {item.latency_ms != null ? `${item.latency_ms} ms` : '—'}
                    </td>
                    <td className="px-4 py-2.5 text-rose-600 dark:text-rose-400 max-w-xs truncate" title={item.error_detail || undefined}>
                      {item.error_detail || item.error_code || '—'}
                    </td>
                    <td className="px-4 py-2.5 text-slate-500 dark:text-slate-400 whitespace-nowrap">
                      {formatSmartDateTime(item.created_at)}
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>

        {(logsQuery.data?.total_pages ?? 1) > 1 && (
          <div className="px-4 py-3 border-t border-slate-200/70 dark:border-white/[0.06] flex items-center justify-between text-xs text-slate-500">
            <span>
              Page {logsQuery.data!.page} of {logsQuery.data!.total_pages} ({logsQuery.data!.total} total)
            </span>
            <div className="flex items-center gap-2">
              <button
                type="button"
                disabled={logPage <= 1}
                onClick={() => setLogPage((p) => Math.max(1, p - 1))}
                className="px-2.5 py-1 rounded-lg border border-slate-200 dark:border-white/10 disabled:opacity-40"
              >
                Prev
              </button>
              <button
                type="button"
                disabled={logPage >= (logsQuery.data?.total_pages ?? 1)}
                onClick={() => setLogPage((p) => p + 1)}
                className="px-2.5 py-1 rounded-lg border border-slate-200 dark:border-white/10 disabled:opacity-40"
              >
                Next
              </button>
            </div>
          </div>
        )}
      </div>
    </div>
  );
};
