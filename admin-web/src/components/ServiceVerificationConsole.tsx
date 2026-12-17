import React, { useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { adminApi } from '../lib/api';
import { extractErrorMessage } from '../lib/errorUtils';
import { useActiveTabPolling } from '../context/TabVisibilityContext';
import type {
  OAuthConfig,
  ServiceVerificationProbeResponse,
  SmsAuthConfig,
} from '../types/admin';
import { resolveOAuthProviderKey } from '../lib/catalogParity';
import {
  IconAlertTriangle,
  IconCheck,
  IconCheckCircle,
  IconRefresh,
  IconSearchMinimal,
  IconShield,
  IconSmartphone,
  IconXCircle,
} from './MinimalistIcons';

interface ServiceVerificationConsoleProps {
  smsConfig: SmsAuthConfig;
  onChangeSmsConfig: React.Dispatch<React.SetStateAction<SmsAuthConfig>>;
  oauthConfig: OAuthConfig;
  onSaveConfig: () => void;
  isSavingConfig: boolean;
  onToast: (msg: string, type?: 'ok' | 'err') => void;
}

const STATUS_BADGE_MAP: Record<string, string> = {
  healthy: 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border-emerald-500/20',
  sent: 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border-emerald-500/20',
  verified: 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border-emerald-500/20',
  simulated: 'bg-amber-500/10 text-amber-600 dark:text-amber-400 border-amber-500/20',
  degraded: 'bg-amber-500/10 text-amber-600 dark:text-amber-400 border-amber-500/20',
  failing: 'bg-rose-500/10 text-rose-600 dark:text-rose-400 border-rose-500/20',
  failed: 'bg-rose-500/10 text-rose-600 dark:text-rose-400 border-rose-500/20',
  blocked: 'bg-rose-500/10 text-rose-600 dark:text-rose-400 border-rose-500/20',
  disabled: 'bg-slate-500/10 text-slate-500 dark:text-slate-400 border-slate-500/20',
  unconfigured: 'bg-slate-500/10 text-slate-500 dark:text-slate-400 border-slate-500/20',
};

export const ServiceVerificationConsole: React.FC<ServiceVerificationConsoleProps> = ({
  smsConfig,
  onChangeSmsConfig,
  oauthConfig,
  onSaveConfig,
  isSavingConfig,
  onToast,
}) => {
  const qc = useQueryClient();
  const [testPhone, setTestPhone] = useState('');
  const [showTwilioToken, setShowTwilioToken] = useState(false);
  const [showWebhookSecret, setShowWebhookSecret] = useState(false);
  const [smsProbeResult, setSmsProbeResult] = useState<ServiceVerificationProbeResponse | null>(null);
  const [probingOAuth, setProbingOAuth] = useState<string | null>(null);

  const [serviceFilter, setServiceFilter] = useState('all');
  const [statusFilter, setStatusFilter] = useState('all');
  const [searchFilter, setSearchFilter] = useState('');
  const [logPage, setLogPage] = useState(1);

  const pollOverview = useActiveTabPolling(10000);
  const pollLogs = useActiveTabPolling(12000);

  const overviewQuery = useQuery({
    queryKey: ['admin-service-verification-overview'],
    queryFn: () => adminApi.getServiceVerificationOverview(24),
    refetchInterval: pollOverview,
  });

  const logsQuery = useQuery({
    queryKey: ['admin-service-delivery-logs', serviceFilter, statusFilter, searchFilter, logPage],
    queryFn: () =>
      adminApi.getServiceDeliveryLogs({
        service_type: serviceFilter === 'all' ? undefined : serviceFilter,
        status: statusFilter === 'all' ? undefined : statusFilter,
        search: searchFilter.trim() || undefined,
        page: logPage,
        per_page: 20,
      }),
    refetchInterval: pollLogs,
  });

  const testSmsMut = useMutation({
    mutationFn: () =>
      adminApi.testSmsDelivery({
        to_phone: testPhone.trim() || undefined,
        sms_config: smsConfig,
      }),
    onSuccess: (res) => {
      setSmsProbeResult(res);
      qc.invalidateQueries({ queryKey: ['admin-service-verification-overview'] });
      qc.invalidateQueries({ queryKey: ['admin-service-delivery-logs'] });
      if (res.success) {
        onToast(res.message, 'ok');
      } else {
        onToast(res.error_detail || res.message, 'err');
      }
    },
    onError: (err) => {
      onToast(extractErrorMessage(err, 'SMS connectivity probe failed'), 'err');
    },
  });

  const handleOAuthProbe = async (provider: 'google' | 'github' | 'discord' | 'anilist') => {
    setProbingOAuth(provider);
    try {
      const res = await adminApi.testOAuthConnectivity({
        provider,
        oauth_config: oauthConfig,
      });
      qc.invalidateQueries({ queryKey: ['admin-service-verification-overview'] });
      qc.invalidateQueries({ queryKey: ['admin-service-delivery-logs'] });
      if (res.success) {
        onToast(res.message, 'ok');
      } else {
        onToast(res.error_detail ? `${res.message} — ${res.error_detail}` : res.message, 'err');
      }
    } catch (err) {
      onToast(extractErrorMessage(err, `${provider} OAuth probe failed`), 'err');
    } finally {
      setProbingOAuth(null);
    }
  };

  return (
    <div className="space-y-6">
      {/* SMS Gateway Configuration + 4-Phase Live Probe */}
      <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 shadow-xs space-y-4">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pb-3 border-b border-slate-100 dark:border-white/5">
          <div className="space-y-1">
            <div className="flex items-center gap-2">
              <IconSmartphone className="h-4 w-4 text-orange-500" />
              <h3 className="text-sm font-semibold text-slate-900 dark:text-white">
                SMS Gateway &amp; Phone OTP Verification
              </h3>
              <span
                className={`px-2 py-0.5 rounded text-[10px] font-mono font-bold uppercase border ${
                  smsConfig.enabled
                    ? 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border-emerald-500/20'
                    : 'bg-slate-500/10 text-slate-500 border-slate-500/20'
                }`}
              >
                {smsConfig.enabled ? smsConfig.provider.toUpperCase() : 'DISABLED'}
              </span>
            </div>
            <p className="text-[11px] text-slate-500 dark:text-slate-400">
              Configure real-time SMS OTP dispatch (Twilio or signed custom Webhook) for phone verification &amp; 2FA challenges.
            </p>
          </div>

          <div className="flex items-center gap-2">
            <label className="inline-flex items-center gap-2 text-xs font-medium text-slate-700 dark:text-slate-300 cursor-pointer">
              <input
                type="checkbox"
                checked={smsConfig.enabled}
                onChange={(e) =>
                  onChangeSmsConfig((prev) => ({ ...prev, enabled: e.target.checked }))
                }
                className="rounded border-slate-300 text-orange-600 focus:ring-orange-500"
              />
              <span>Enable SMS OTP</span>
            </label>
            <button
              type="button"
              disabled={isSavingConfig}
              onClick={onSaveConfig}
              className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 text-white text-xs font-semibold shadow-xs transition disabled:opacity-50 cursor-pointer"
            >
              <IconCheck className="h-3.5 w-3.5" />
              <span>Save SMS Config</span>
            </button>
          </div>
        </div>

        <div className="grid grid-cols-1 md:grid-cols-3 gap-4 text-xs">
          <div>
            <label htmlFor="svc-sms-provider" className="text-[11px] font-medium text-slate-600 dark:text-slate-400 block mb-1">
              Gateway Provider Strategy
            </label>
            <select
              id="svc-sms-provider"
              value={smsConfig.provider}
              onChange={(e) =>
                onChangeSmsConfig((prev) => ({
                  ...prev,
                  provider: e.target.value as SmsAuthConfig['provider'],
                }))
              }
              className="w-full rounded border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2.5 py-2 text-xs outline-none focus:border-orange-500"
            >
              <option value="twilio">Twilio REST API</option>
              <option value="webhook">Custom HTTPS Webhook Relay</option>
              <option value="console">Dev Console Simulation</option>
            </select>
          </div>

          <div>
            <label htmlFor="svc-sms-otp-expiry" className="text-[11px] font-medium text-slate-600 dark:text-slate-400 block mb-1">
              OTP Expiry (Minutes)
            </label>
            <input
              id="svc-sms-otp-expiry"
              type="number"
              min={1}
              max={60}
              value={smsConfig.otp_expire_minutes}
              onChange={(e) =>
                onChangeSmsConfig((prev) => ({
                  ...prev,
                  otp_expire_minutes: Number(e.target.value) || 5,
                }))
              }
              className="w-full rounded border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2.5 py-1.5 text-xs outline-none focus:border-orange-500"
            />
          </div>

          <div className="flex items-end">
            <label className="inline-flex items-center gap-2 text-xs text-slate-600 dark:text-slate-300 cursor-pointer py-2">
              <input
                type="checkbox"
                checked={smsConfig.allow_dev_simulation}
                onChange={(e) =>
                  onChangeSmsConfig((prev) => ({
                    ...prev,
                    allow_dev_simulation: e.target.checked,
                  }))
                }
                className="rounded border-slate-300 text-orange-600 focus:ring-orange-500"
              />
              <span>Allow dev simulation fallback when unconfigured</span>
            </label>
          </div>
        </div>

        {smsConfig.provider === 'twilio' && (
          <div className="grid grid-cols-1 md:grid-cols-3 gap-4 text-xs pt-1">
            <div>
              <label htmlFor="svc-twilio-sid" className="text-[11px] font-medium text-slate-600 dark:text-slate-400 block mb-1">
                Twilio Account SID
              </label>
              <input
                id="svc-twilio-sid"
                type="text"
                value={smsConfig.twilio_account_sid || ''}
                onChange={(e) =>
                  onChangeSmsConfig((prev) => ({
                    ...prev,
                    twilio_account_sid: e.target.value.trim(),
                  }))
                }
                placeholder="ACxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"
                className="w-full rounded border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2.5 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
              />
            </div>

            <div>
              <div className="flex items-center justify-between mb-1">
                <label htmlFor="svc-twilio-token" className="text-[11px] font-medium text-slate-600 dark:text-slate-400">
                  Twilio Auth Token
                </label>
                <button
                  type="button"
                  onClick={() => setShowTwilioToken((p) => !p)}
                  className="text-[10px] text-orange-600 dark:text-orange-400 hover:underline"
                >
                  {showTwilioToken ? 'Hide' : 'Show'}
                </button>
              </div>
              <input
                id="svc-twilio-token"
                type={showTwilioToken ? 'text' : 'password'}
                value={smsConfig.twilio_auth_token || ''}
                onChange={(e) =>
                  onChangeSmsConfig((prev) => ({
                    ...prev,
                    twilio_auth_token: e.target.value.trim(),
                  }))
                }
                placeholder="••••••••••••••••"
                className="w-full rounded border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2.5 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
              />
            </div>

            <div>
              <label htmlFor="svc-twilio-from" className="text-[11px] font-medium text-slate-600 dark:text-slate-400 block mb-1">
                Twilio From Number
              </label>
              <input
                id="svc-twilio-from"
                type="text"
                value={smsConfig.twilio_from_number || ''}
                onChange={(e) =>
                  onChangeSmsConfig((prev) => ({
                    ...prev,
                    twilio_from_number: e.target.value.trim(),
                  }))
                }
                placeholder="+15551234567"
                className="w-full rounded border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2.5 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
              />
            </div>
          </div>
        )}

        {smsConfig.provider === 'webhook' && (
          <div className="grid grid-cols-1 md:grid-cols-2 gap-4 text-xs pt-1">
            <div>
              <label htmlFor="svc-sms-webhook-url" className="text-[11px] font-medium text-slate-600 dark:text-slate-400 block mb-1">
                SMS Webhook Endpoint URL
              </label>
              <input
                id="svc-sms-webhook-url"
                type="text"
                value={smsConfig.webhook_url || ''}
                onChange={(e) =>
                  onChangeSmsConfig((prev) => ({
                    ...prev,
                    webhook_url: e.target.value.trim(),
                  }))
                }
                placeholder="https://sms-relay.example.com/send"
                className="w-full rounded border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2.5 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
              />
            </div>

            <div>
              <div className="flex items-center justify-between mb-1">
                <label htmlFor="svc-sms-hmac-secret" className="text-[11px] font-medium text-slate-600 dark:text-slate-400">
                  HMAC Signing Secret (X-AniTrack-Signature)
                </label>
                <button
                  type="button"
                  onClick={() => setShowWebhookSecret((p) => !p)}
                  className="text-[10px] text-orange-600 dark:text-orange-400 hover:underline"
                >
                  {showWebhookSecret ? 'Hide' : 'Show'}
                </button>
              </div>
              <input
                id="svc-sms-hmac-secret"
                type={showWebhookSecret ? 'text' : 'password'}
                value={smsConfig.webhook_secret || ''}
                onChange={(e) =>
                  onChangeSmsConfig((prev) => ({
                    ...prev,
                    webhook_secret: e.target.value.trim(),
                  }))
                }
                placeholder="••••••••••••••••"
                className="w-full rounded border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2.5 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
              />
            </div>
          </div>
        )}

        {/* SMS 4-Phase Live Connectivity Probe */}
        <div className="pt-2 border-t border-slate-100 dark:border-white/5 flex flex-col md:flex-row md:items-center gap-3">
          <input
            type="text"
            aria-label="Destination phone number for test SMS"
            value={testPhone}
            onChange={(e) => setTestPhone(e.target.value)}
            placeholder="Optional destination phone for test SMS (+15551234567)"
            className="flex-1 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3 py-1.5 text-xs font-mono outline-none focus:border-orange-500"
          />
          <button
            type="button"
            disabled={testSmsMut.isPending}
            onClick={() => testSmsMut.mutate()}
            className="inline-flex items-center justify-center gap-1.5 px-3.5 py-1.5 rounded-lg bg-slate-900 dark:bg-white/10 hover:bg-slate-800 dark:hover:bg-white/15 text-white text-xs font-semibold transition cursor-pointer disabled:opacity-50"
          >
            <IconRefresh className={`h-3.5 w-3.5 ${testSmsMut.isPending ? 'animate-spin' : ''}`} />
            <span>{testSmsMut.isPending ? 'Verifying SMS Gateway...' : 'Verify SMS Service'}</span>
          </button>
        </div>

        {smsProbeResult && (
          <div
            className={`rounded-lg border p-3 text-xs space-y-2 ${
              smsProbeResult.success
                ? 'border-emerald-500/30 bg-emerald-500/5 text-emerald-700 dark:text-emerald-300'
                : 'border-rose-500/30 bg-rose-500/5 text-rose-700 dark:text-rose-300'
            }`}
          >
            <div className="flex items-center justify-between gap-2 font-semibold">
              <span>{smsProbeResult.message}</span>
              {smsProbeResult.latency_ms != null && (
                <span className="font-mono text-[11px]">{smsProbeResult.latency_ms}ms</span>
              )}
            </div>
            {smsProbeResult.error_detail && (
              <p className="text-[11px] opacity-90">{smsProbeResult.error_detail}</p>
            )}
            <div className="flex flex-wrap gap-2 pt-1">
              {Object.entries(smsProbeResult.checks).map(([k, ok]) => (
                <span
                  key={k}
                  className="inline-flex items-center gap-1 px-2 py-0.5 rounded bg-black/5 dark:bg-white/5 font-mono text-[10px]"
                >
                  {ok ? (
                    <IconCheckCircle className="h-3 w-3 text-emerald-500" />
                  ) : (
                    <IconXCircle className="h-3 w-3 text-rose-500" />
                  )}
                  <span>{k}</span>
                </span>
              ))}
            </div>
          </div>
        )}
      </div>

      {/* Unified Service Verification & Delivery Telemetry Dashboard */}
      <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 shadow-xs space-y-4">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pb-3 border-b border-slate-100 dark:border-white/5">
          <div>
            <div className="flex items-center gap-2">
              <IconShield className="h-4 w-4 text-orange-500" />
              <h3 className="text-sm font-semibold text-slate-900 dark:text-white">
                Service Verification Health &amp; Delivery Audit Ledger
              </h3>
            </div>
            <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
              Live 24-hour verification telemetry across Email OTP, SMS OTP, Google/GitHub/Discord/AniList OAuth, and Social Webhooks.
            </p>
          </div>
          <button
            type="button"
            onClick={() => {
              overviewQuery.refetch();
              logsQuery.refetch();
            }}
            className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 text-xs font-medium hover:bg-slate-50 dark:hover:bg-white/5 cursor-pointer self-start"
          >
            <IconRefresh className="h-3.5 w-3.5" />
            <span>Refresh Telemetry</span>
          </button>
        </div>

        {/* Service Matrix */}
        {overviewQuery.data && (
          <div className="grid grid-cols-1 sm:grid-cols-2 xl:grid-cols-4 gap-3">
            {overviewQuery.data.services.map((svc) => {
              const badgeCls = STATUS_BADGE_MAP[svc.health_state] || STATUS_BADGE_MAP.unconfigured;
              const oauthProv = resolveOAuthProviderKey(svc.service_type);
              const isOAuth = oauthProv !== null;
              return (
                <div
                  key={svc.service_type}
                  className="rounded-lg border border-slate-200/80 dark:border-white/[0.08] bg-slate-50/70 dark:bg-white/[0.02] p-3.5 space-y-2"
                >
                  <div className="flex items-center justify-between gap-2">
                    <span className="text-xs font-semibold text-slate-900 dark:text-white truncate">
                      {svc.label}
                    </span>
                    <span
                      className={`px-2 py-0.5 rounded text-[10px] font-mono font-bold uppercase border ${badgeCls}`}
                    >
                      {svc.health_state}
                    </span>
                  </div>
                  <div className="text-[11px] text-slate-500 dark:text-slate-400 flex items-center justify-between">
                    <span>Provider: {svc.provider}</span>
                    <span className="font-mono">{svc.success_rate}%</span>
                  </div>
                  <div className="text-[10px] font-mono text-slate-500 dark:text-slate-400">
                    Sent/OK: {svc.succeeded_24h} · Sim: {svc.simulated_24h} · Fail: {svc.failed_24h}
                    {svc.avg_latency_ms != null ? ` · ${svc.avg_latency_ms}ms` : ''}
                  </div>
                  {svc.last_error && (
                    <div className="flex items-start gap-1 text-[10px] text-rose-600 dark:text-rose-400">
                      <IconAlertTriangle className="h-3 w-3 shrink-0 mt-0.5" />
                      <span className="line-clamp-2">{svc.last_error}</span>
                    </div>
                  )}
                  {isOAuth && oauthProv && (
                    <button
                      type="button"
                      disabled={probingOAuth === oauthProv}
                      onClick={() => handleOAuthProbe(oauthProv)}
                      className="w-full mt-1 py-1 rounded border border-slate-200 dark:border-white/10 text-[11px] font-medium hover:bg-white dark:hover:bg-white/5 cursor-pointer disabled:opacity-50"
                    >
                      {probingOAuth === oauthProv ? 'Verifying...' : `Verify ${oauthProv.toUpperCase()} Now`}
                    </button>
                  )}
                </div>
              );
            })}
          </div>
        )}

        {/* Filter Bar */}
        <div className="flex flex-wrap items-center gap-2 pt-2">
          <div className="relative flex-1 min-w-[200px]">
            <IconSearchMinimal className="h-3.5 w-3.5 text-slate-400 absolute left-2.5 top-2.5" />
            <input
              type="text"
              aria-label="Search verification logs by operation, provider, target, or error"
              value={searchFilter}
              onChange={(e) => {
                setSearchFilter(e.target.value);
                setLogPage(1);
              }}
              placeholder="Search operation, provider, masked target, error..."
              className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] pl-8 pr-3 py-1.5 text-xs outline-none focus:border-orange-500"
            />
          </div>

          <select
            aria-label="Filter verification logs by service"
            value={serviceFilter}
            onChange={(e) => {
              setServiceFilter(e.target.value);
              setLogPage(1);
            }}
            className="rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2.5 py-1.5 text-xs outline-none"
          >
            <option value="all">All Services</option>
            <option value="email_smtp">Email SMTP</option>
            <option value="sms_gateway">SMS Gateway</option>
            <option value="oauth_google">Google OAuth</option>
            <option value="oauth_github">GitHub OAuth</option>
            <option value="oauth_discord">Discord OAuth</option>
            <option value="oauth_anilist">AniList OAuth</option>
            <option value="webhook_discord">Discord Webhook</option>
            <option value="webhook_telegram">Telegram Webhook</option>
          </select>

          <select
            aria-label="Filter verification logs by status"
            value={statusFilter}
            onChange={(e) => {
              setStatusFilter(e.target.value);
              setLogPage(1);
            }}
            className="rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-2.5 py-1.5 text-xs outline-none"
          >
            <option value="all">All Statuses</option>
            <option value="sent">Sent</option>
            <option value="verified">Verified</option>
            <option value="simulated">Simulated</option>
            <option value="failed">Failed</option>
          </select>
        </div>

        {/* Logs Table */}
        <div className="overflow-x-auto rounded-lg border border-slate-200/80 dark:border-white/10">
          <table className="w-full text-left border-collapse text-xs">
            <thead>
              <tr className="border-b border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] text-[10px] uppercase tracking-wider text-slate-500 dark:text-slate-400">
                <th className="py-2 px-3">Time</th>
                <th className="py-2 px-3">Service</th>
                <th className="py-2 px-3">Operation</th>
                <th className="py-2 px-3">Provider</th>
                <th className="py-2 px-3">Target</th>
                <th className="py-2 px-3">Status</th>
                <th className="py-2 px-3">Latency</th>
                <th className="py-2 px-3">Detail</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100 dark:divide-white/5">
              {(logsQuery.data?.items || []).length === 0 ? (
                <tr>
                  <td colSpan={8} className="py-6 text-center text-slate-400">
                    No verification or delivery events recorded yet.
                  </td>
                </tr>
              ) : (
                logsQuery.data!.items.map((row) => (
                  <tr key={row.id} className="hover:bg-slate-50/70 dark:hover:bg-white/[0.02]">
                    <td className="py-2 px-3 font-mono text-[11px] text-slate-500 whitespace-nowrap">
                      {row.created_at.replace('T', ' ').slice(0, 19)}
                    </td>
                    <td className="py-2 px-3 font-mono text-[11px]">{row.service_type}</td>
                    <td className="py-2 px-3 font-medium">{row.operation}</td>
                    <td className="py-2 px-3">{row.provider}</td>
                    <td className="py-2 px-3 font-mono text-[11px] text-slate-500">
                      {row.target_masked || '—'}
                    </td>
                    <td className="py-2 px-3">
                      <span
                        className={`px-2 py-0.5 rounded text-[10px] font-mono font-bold uppercase border ${
                          STATUS_BADGE_MAP[row.status] || STATUS_BADGE_MAP.unconfigured
                        }`}
                      >
                        {row.status}
                      </span>
                    </td>
                    <td className="py-2 px-3 font-mono text-[11px]">
                      {row.latency_ms != null ? `${row.latency_ms}ms` : '—'}
                    </td>
                    <td className="py-2 px-3 text-[11px] text-rose-600 dark:text-rose-400 max-w-xs truncate">
                      {row.error_detail || 'OK'}
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>

        {logsQuery.data && logsQuery.data.total_pages > 1 && (
          <div className="flex items-center justify-between text-xs text-slate-500 pt-1">
            <span>
              Page {logsQuery.data.page} of {logsQuery.data.total_pages} ({logsQuery.data.total} events)
            </span>
            <div className="flex gap-2">
              <button
                type="button"
                disabled={logPage <= 1}
                onClick={() => setLogPage((p) => Math.max(1, p - 1))}
                className="px-2.5 py-1 rounded border border-slate-200 dark:border-white/10 disabled:opacity-40 cursor-pointer"
              >
                Prev
              </button>
              <button
                type="button"
                disabled={logPage >= logsQuery.data.total_pages}
                onClick={() => setLogPage((p) => p + 1)}
                className="px-2.5 py-1 rounded border border-slate-200 dark:border-white/10 disabled:opacity-40 cursor-pointer"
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
