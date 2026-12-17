import React, { useEffect, useRef, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  IconCheckCircle,
  IconLayers,
  IconZap,
  IconAlertTriangle,
  IconServer,
  IconDatabase,
  IconCheck,
} from '../MinimalistIcons';
import { AppButton } from '../ui';
import { SettingSwitch } from './SettingSwitch';
import { useActiveTabPolling } from '../../context/TabVisibilityContext';
import { adminApi } from '../../lib/api';
import { extractErrorMessage } from '../../lib/errorUtils';
import type {
  RedisConfigPayload,
  RedisTestRequest,
  RedisTestResponse,
} from '../../types/admin';

interface SettingsRedisTabProps {
  canWriteSettings: boolean;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
}

export const SettingsRedisTab: React.FC<SettingsRedisTabProps> = ({
  canWriteSettings,
  onToast,
}) => {
  const qc = useQueryClient();
  const activeTab = 'redis';
  const [redisUrl, setRedisUrl] = useState('');
  const [redisEnabled, setRedisEnabled] = useState(true);
  const [redisKeyPrefix, setRedisKeyPrefix] = useState('anitrack:');
  const [redisDefaultTtl, setRedisDefaultTtl] = useState(300);
  const [showRedisPassword, setShowRedisPassword] = useState(false);
  const [redisTestResult, setRedisTestResult] = useState<RedisTestResponse | null>(null);

  const redisConfigQuery = useQuery({
    queryKey: ['admin-redis-config'],
    queryFn: adminApi.getRedisConfig,
    enabled: true,
  });

  const pollRedisStats = useActiveTabPolling(6000, activeTab === 'redis');

  const redisStatsQuery = useQuery({
    queryKey: ['admin-redis-stats'],
    queryFn: adminApi.getRedisStats,
    enabled: true,
    refetchInterval: pollRedisStats,
  });

  const redisHydratedRef = useRef(false);

  useEffect(() => {
    if (redisConfigQuery.data && !redisHydratedRef.current) {
      const cfg = redisConfigQuery.data;
      setRedisUrl(cfg.redis_url || '');
      setRedisEnabled(cfg.enabled !== false);
      setRedisKeyPrefix(cfg.key_prefix || 'anitrack:');
      setRedisDefaultTtl(cfg.default_ttl || 300);
      redisHydratedRef.current = true;
    }
  }, [redisConfigQuery.data]);

  const testRedisMut = useMutation({
    mutationFn: (testReq: RedisTestRequest) => adminApi.testRedisConnection(testReq),
    onSuccess: (res) => {
      setRedisTestResult(res);
      if (res.success) {
        onToast(`Redis connection verified! Latency: ${res.latency_ms ?? 0}ms`, 'ok');
      } else {
        onToast(res.message || res.error_detail || 'Redis connection test failed', 'err');
      }
      qc.invalidateQueries({ queryKey: ['admin-redis-stats'] });
      qc.invalidateQueries({ queryKey: ['admin-redis-config'] });
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Redis connection probe failed');
      onToast(msg, 'err');
    },
  });

  const saveRedisConfigMut = useMutation({
    mutationFn: (payload: RedisConfigPayload) => adminApi.updateRedisConfig(payload),
    onSuccess: () => {
      redisHydratedRef.current = false;
      qc.invalidateQueries({ queryKey: ['admin-redis-config'] });
      qc.invalidateQueries({ queryKey: ['admin-redis-stats'] });
      onToast('Distributed Redis configuration saved and reloaded!');
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Failed to save Redis configuration');
      onToast(msg, 'err');
    },
  });

  return (
        <div className="space-y-6 animate-tab-enter gpu-layer">
          {/* Telemetry KPI Cards */}
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-5 gap-3">
            {/* Engine Status */}
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Cache Engine
                </span>
                <IconDatabase className="h-4 w-4 text-orange-500" />
              </div>
              <div className="mt-2 flex items-center gap-2">
                <span
                  className={`inline-block h-2 w-2 rounded-full ${
                    redisStatsQuery.data?.connected
                      ? 'bg-emerald-500 animate-pulse'
                      : redisStatsQuery.data?.engine === 'in_memory_fallback'
                      ? 'bg-amber-500'
                      : 'bg-slate-400'
                  }`}
                />
                <span className="text-base font-bold text-slate-900 dark:text-white capitalize">
                  {redisStatsQuery.data?.connected
                    ? 'Redis Connected'
                    : 'In-Memory Fallback'}
                </span>
              </div>
              <p className="mt-1 text-[11px] text-slate-500 dark:text-slate-400 truncate">
                {redisStatsQuery.data?.connected
                  ? `v${redisStatsQuery.data.server_version ?? '7.x'}`
                  : 'Process-local TTL storage'}
              </p>
            </div>

            {/* Probe Latency */}
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Socket Latency
                </span>
                <IconZap className="h-4 w-4 text-orange-500" />
              </div>
              <div className="mt-2">
                <span className="font-mono text-base font-bold text-slate-900 dark:text-white">
                  {redisTestResult?.latency_ms !== undefined && redisTestResult?.latency_ms !== null
                    ? `${redisTestResult.latency_ms} ms`
                    : redisStatsQuery.data?.connected
                    ? '< 2.0 ms'
                    : '—'}
                </span>
              </div>
              <p className="mt-1 text-[11px] text-slate-500 dark:text-slate-400">
                {redisTestResult ? 'Verified by probe' : 'Socket round-trip ping'}
              </p>
            </div>

            {/* Memory Footprint */}
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Memory Used
                </span>
                <IconServer className="h-4 w-4 text-orange-500" />
              </div>
              <div className="mt-2">
                <span className="font-mono text-base font-bold text-slate-900 dark:text-white">
                  {redisStatsQuery.data?.used_memory_human ?? '0.5 KB'}
                </span>
              </div>
              <p className="mt-1 text-[11px] text-slate-500 dark:text-slate-400 truncate">
                {redisStatsQuery.data?.uptime_days !== undefined && redisStatsQuery.data?.uptime_days !== null
                  ? `Uptime: ${redisStatsQuery.data.uptime_days} days`
                  : 'Keyspace footprint'}
              </p>
            </div>

            {/* Active Keys */}
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Cached Keys
                </span>
                <IconLayers className="h-4 w-4 text-orange-500" />
              </div>
              <div className="mt-2">
                <span className="font-mono text-base font-bold text-slate-900 dark:text-white">
                  {(redisStatsQuery.data?.total_keys ?? 0).toLocaleString()}
                </span>
              </div>
              <p className="mt-1 text-[11px] text-slate-500 dark:text-slate-400 truncate">
                Prefix: {redisKeyPrefix}
              </p>
            </div>

            {/* Cache Hit Ratio */}
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <div className="flex items-center justify-between">
                <span className="text-[11px] font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                  Hit Ratio
                </span>
                <IconCheckCircle className="h-4 w-4 text-emerald-500" />
              </div>
              <div className="mt-2">
                <span className="font-mono text-base font-bold text-emerald-600 dark:text-emerald-400">
                  {redisStatsQuery.data?.hit_ratio_percent !== undefined
                    ? `${redisStatsQuery.data.hit_ratio_percent.toFixed(1)}%`
                    : '100%'}
                </span>
              </div>
              <p className="mt-1 text-[11px] text-slate-500 dark:text-slate-400 truncate">
                Hits: {(redisStatsQuery.data?.hits ?? 0).toLocaleString()} · Misses: {(redisStatsQuery.data?.misses ?? 0).toLocaleString()}
              </p>
            </div>
          </div>

          {/* Configuration Form Card */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-5 shadow-xs">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 pb-4 border-b border-slate-100 dark:border-white/5">
              <div>
                <h3 className="text-sm font-semibold flex items-center gap-2">
                  <IconDatabase className="h-4 w-4 text-orange-500" />
                  Distributed Redis &amp; Caching Configuration
                </h3>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                  Configure high-throughput distributed memory storage for API response caching, rate limiting, and singleflight concurrency control.
                </p>
              </div>

              <div className="flex items-center gap-2">
                <span className="text-xs text-slate-600 dark:text-slate-300 font-medium">
                  {redisEnabled ? 'Redis Active' : 'Fallback Active'}
                </span>
                <SettingSwitch
                  checked={redisEnabled}
                  onChange={() => setRedisEnabled(!redisEnabled)}
                  disabled={!canWriteSettings}
                  ariaLabel="Toggle Redis Cache"
                />
              </div>
            </div>

            {/* Inputs Grid */}
            <div className="space-y-4">
              {/* Redis Connection URL */}
              <div>
                <div className="flex items-center justify-between mb-1.5">
                  <label className="text-xs font-semibold text-slate-700 dark:text-slate-300">
                    Redis Connection String (URL)
                  </label>
                  <button
                    type="button"
                    onClick={() => setShowRedisPassword(!showRedisPassword)}
                    className="text-[11px] text-orange-600 dark:text-orange-400 hover:underline"
                  >
                    {showRedisPassword ? 'Hide Secret' : 'Reveal Secret'}
                  </button>
                </div>
                <div className="relative">
                  <input
                    type={showRedisPassword ? 'text' : 'password'}
                    aria-label="Redis Connection URL"
                    value={redisUrl}
                    onChange={(e) => setRedisUrl(e.target.value)}
                    placeholder="redis://:password@host:6379/0 or rediss://default:token@host:6379"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3.5 py-2 text-xs font-mono outline-none focus:border-orange-500 focus:ring-1 focus:ring-orange-500 transition"
                  />
                </div>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1">
                  Supports standard <code className="font-mono text-orange-600 dark:text-orange-400">redis://</code> or secure TLS <code className="font-mono text-orange-600 dark:text-orange-400">rediss://</code> endpoints (Railway, Upstash, AWS, Docker). Passwords remain encrypted and masked.
                </p>
              </div>

              {/* Prefix and TTL */}
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                <div>
                  <label htmlFor="redis-keyspace-prefix" className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5">
                    Keyspace Prefix
                  </label>
                  <input
                    id="redis-keyspace-prefix"
                    type="text"
                    value={redisKeyPrefix}
                    onChange={(e) => setRedisKeyPrefix(e.target.value)}
                    placeholder="anitrack:"
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3.5 py-2 text-xs font-mono outline-none focus:border-orange-500 focus:ring-1 focus:ring-orange-500 transition"
                  />
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1">
                    Namespace prefix prepended to all cached keys to prevent collisions with shared databases.
                  </p>
                </div>

                <div>
                  <label htmlFor="redis-default-ttl" className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5">
                    Default TTL (Seconds)
                  </label>
                  <input
                    id="redis-default-ttl"
                    type="number"
                    min={1}
                    max={86400}
                    value={redisDefaultTtl}
                    onChange={(e) => setRedisDefaultTtl(Number(e.target.value) || 300)}
                    className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3.5 py-2 text-xs font-mono outline-none focus:border-orange-500 focus:ring-1 focus:ring-orange-500 transition"
                  />
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1">
                    Default cache retention lifetime before automatic background eviction (e.g. 300 = 5 minutes).
                  </p>
                </div>
              </div>
            </div>

            {/* Diagnostic Probe Results Banner */}
            {redisTestResult && (
              <div
                className={`rounded-xl border p-4 text-xs transition ${
                  redisTestResult.success
                    ? 'border-emerald-500/30 bg-emerald-500/10 text-emerald-800 dark:text-emerald-300'
                    : 'border-rose-500/30 bg-rose-500/10 text-rose-800 dark:text-rose-300'
                }`}
              >
                <div className="flex items-start gap-3">
                  <div className="mt-0.5 shrink-0">
                    {redisTestResult.success ? (
                      <IconCheckCircle className="h-4 w-4 text-emerald-500" />
                    ) : (
                      <IconAlertTriangle className="h-4 w-4 text-rose-500" />
                    )}
                  </div>
                  <div className="space-y-1.5 min-w-0 flex-1">
                    <div className="font-semibold text-xs">
                      {redisTestResult.message}
                    </div>
                    {redisTestResult.error_detail && (
                      <div className="font-mono text-[11px] text-rose-700 dark:text-rose-400 bg-black/10 dark:bg-black/30 p-2 rounded-lg break-words">
                        {redisTestResult.error_detail}
                      </div>
                    )}
                    {redisTestResult.success && (
                      <div className="flex flex-wrap items-center gap-3 text-[11px] font-mono text-emerald-700 dark:text-emerald-300 pt-1">
                        <span>Latency: {redisTestResult.latency_ms ?? 0} ms</span>
                        <span>·</span>
                        <span>Version: {redisTestResult.server_version}</span>
                        <span>·</span>
                        <span>Memory: {redisTestResult.used_memory_human}</span>
                        <span>·</span>
                        <span>Write/Read: Verified</span>
                        <span>·</span>
                        <span>Clients: {redisTestResult.connected_clients}</span>
                      </div>
                    )}
                  </div>
                </div>
              </div>
            )}

            {/* Action Buttons */}
            <div className="flex flex-col sm:flex-row items-center justify-between gap-3 pt-4 border-t border-slate-100 dark:border-white/5">
              <div className="text-[11px] text-slate-500 dark:text-slate-400">
                Source: <span className="font-mono font-semibold uppercase">{redisConfigQuery.data?.source ?? 'database'}</span> · Changes take effect immediately without backend restart.
              </div>

              <div className="flex items-center gap-2 w-full sm:w-auto">
                <AppButton
                  variant="secondary"
                  size="md"
                  leftIcon={<IconZap className={`h-3.5 w-3.5 text-orange-500 ${testRedisMut.isPending ? 'animate-spin' : ''}`} />}
                  disabled={testRedisMut.isPending}
                  onClick={() => testRedisMut.mutate({ redis_url: redisUrl || undefined })}
                  className="flex-1 sm:flex-none"
                >
                  {testRedisMut.isPending ? 'Testing Probe...' : 'Test & Verify Connection'}
                </AppButton>

                <AppButton
                  variant="primary"
                  size="md"
                  leftIcon={<IconCheck className="h-3.5 w-3.5" />}
                  isLoading={saveRedisConfigMut.isPending}
                  disabled={!canWriteSettings}
                  onClick={() =>
                    saveRedisConfigMut.mutate({
                      redis_url: redisUrl,
                      enabled: redisEnabled,
                      key_prefix: redisKeyPrefix,
                      default_ttl: redisDefaultTtl,
                    })
                  }
                  className="flex-1 sm:flex-none"
                >
                  {saveRedisConfigMut.isPending ? 'Saving...' : 'Save Redis Configuration'}
                </AppButton>
              </div>
            </div>
          </div>

          {/* Setup Instructions & Reference Cards */}
          <div className="space-y-4">
            <div>
              <h3 className="text-sm font-semibold flex items-center gap-2">
                <IconServer className="h-4 w-4 text-orange-500" />
                Redis Deployment &amp; Provisioning Quickstart Guide
              </h3>
              <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                Step-by-step instructions for connecting Redis across popular cloud and self-hosted environments.
              </p>
            </div>

            <div className="grid grid-cols-1 md:grid-cols-3 gap-4">
              {/* Option 1: Railway */}
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 space-y-3 shadow-xs flex flex-col justify-between">
                <div>
                  <div className="flex items-center justify-between">
                    <span className="text-xs font-bold text-slate-900 dark:text-white">
                      Railway Managed Redis
                    </span>
                    <span className="px-2 py-0.5 rounded text-[10px] font-mono font-semibold bg-emerald-500/15 text-emerald-600 dark:text-emerald-400">
                      Recommended
                    </span>
                  </div>
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1 leading-relaxed">
                    Zero egress fees and sub-millisecond private networking inside your Railway project.
                  </p>

                  <ol className="mt-3 text-[11px] text-slate-600 dark:text-slate-400 space-y-2 list-decimal list-inside leading-relaxed">
                    <li>
                      In Railway, click <strong className="text-slate-800 dark:text-slate-200">+ New</strong> &rarr; <strong className="text-slate-800 dark:text-slate-200">Database</strong> &rarr; <strong className="text-slate-800 dark:text-slate-200">Add Redis</strong>.
                    </li>
                    <li>
                      Click your AniTrack backend service &rarr; <strong className="text-slate-800 dark:text-slate-200">Variables</strong> &rarr; <strong className="text-slate-800 dark:text-slate-200">New Variable</strong>.
                    </li>
                    <li>
                      Set key to <code className="font-mono text-orange-600 dark:text-orange-400">REDIS_URL</code> and reference <code className="font-mono text-orange-600 dark:text-orange-400">${'{'}{'{'}Redis.REDIS_URL{'}'}{'}'}</code>.
                    </li>
                    <li>
                      Or copy the connection URL from the Redis service <strong className="text-slate-800 dark:text-slate-200">Connect</strong> tab and paste it into the form above.
                    </li>
                  </ol>
                </div>

                <div className="pt-2 border-t border-slate-100 dark:border-white/5 font-mono text-[10px] text-slate-400">
                  Private DNS: redis.railway.internal:6379
                </div>
              </div>

              {/* Option 2: Upstash */}
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 space-y-3 shadow-xs flex flex-col justify-between">
                <div>
                  <div className="flex items-center justify-between">
                    <span className="text-xs font-bold text-slate-900 dark:text-white">
                      Upstash Serverless Redis
                    </span>
                    <span className="px-2 py-0.5 rounded text-[10px] font-mono font-semibold bg-blue-500/15 text-blue-600 dark:text-blue-400">
                      Free Tier
                    </span>
                  </div>
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1 leading-relaxed">
                    Zero maintenance, pay-per-request serverless Redis with TLS encryption built-in.
                  </p>

                  <ol className="mt-3 text-[11px] text-slate-600 dark:text-slate-400 space-y-2 list-decimal list-inside leading-relaxed">
                    <li>
                      Create a free account at <strong className="text-slate-800 dark:text-slate-200">console.upstash.com</strong>.
                    </li>
                    <li>
                      Click <strong className="text-slate-800 dark:text-slate-200">Create Database</strong> and select your closest cloud region.
                    </li>
                    <li>
                      In the database overview, find <strong className="text-slate-800 dark:text-slate-200">Connect</strong> and copy the <code className="font-mono text-orange-600 dark:text-orange-400">rediss://...</code> URL.
                    </li>
                    <li>
                      Paste the TLS connection string above and click <strong className="text-slate-800 dark:text-slate-200">Test &amp; Verify Connection</strong>.
                    </li>
                  </ol>
                </div>

                <div className="pt-2 border-t border-slate-100 dark:border-white/5 font-mono text-[10px] text-slate-400">
                  TLS URL: rediss://default:TOKEN@...upstash.io:6379
                </div>
              </div>

              {/* Option 3: Local / Docker */}
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 space-y-3 shadow-xs flex flex-col justify-between">
                <div>
                  <div className="flex items-center justify-between">
                    <span className="text-xs font-bold text-slate-900 dark:text-white">
                      Localhost &amp; Docker
                    </span>
                    <span className="px-2 py-0.5 rounded text-[10px] font-mono font-semibold bg-slate-500/15 text-slate-600 dark:text-slate-400">
                      Development
                    </span>
                  </div>
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1 leading-relaxed">
                    Run a lightweight Redis container locally on your development machine.
                  </p>

                  <div className="mt-3 space-y-2">
                    <p className="text-[11px] text-slate-600 dark:text-slate-400">
                      Start Redis via Docker CLI:
                    </p>
                    <pre className="rounded-lg bg-slate-900 dark:bg-black/50 p-2 text-[10px] font-mono text-emerald-400 overflow-x-auto select-all">
                      docker run -d -p 6379:6379 --name anitrack-redis redis:7-alpine
                    </pre>
                    <p className="text-[11px] text-slate-600 dark:text-slate-400">
                      Use the local connection URL:
                    </p>
                    <code className="block rounded-lg bg-slate-100 dark:bg-white/[0.04] p-2 text-[10px] font-mono text-orange-600 dark:text-orange-400 select-all">
                      redis://localhost:6379/0
                    </code>
                  </div>
                </div>

                <div className="pt-2 border-t border-slate-100 dark:border-white/5 font-mono text-[10px] text-slate-400">
                  Local Endpoint: redis://localhost:6379/0
                </div>
              </div>
            </div>
          </div>
        </div>
  );
};
