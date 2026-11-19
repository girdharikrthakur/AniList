import React from 'react';
import { IconGauge, IconActivity, IconZap, IconFilm } from '../MinimalistIcons';
import type { PerformanceAnalyticsResponse } from '../../types/admin';

interface PerformanceAnalyticsPanelProps {
  performance?: PerformanceAnalyticsResponse;
  isLoading: boolean;
}

export const PerformanceAnalyticsPanel: React.FC<PerformanceAnalyticsPanelProps> = ({
  performance,
  isLoading,
}) => {
  if (isLoading) {
    return (
      <div className="flex h-64 items-center justify-center text-xs text-slate-400">
        Aggregating system latency and performance telemetry...
      </div>
    );
  }

  if (!performance) {
    return (
      <div className="flex h-64 items-center justify-center text-xs text-slate-400">
        No performance metrics recorded for the selected window.
      </div>
    );
  }

  const failingDomainEntries = Object.entries(
    performance.image_performance?.top_failing_domains || {}
  );

  return (
    <div className="space-y-6">
      {/* Web Vitals Benchmarks Grid */}
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
        {/* LCP */}
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Largest Contentful Paint (LCP)</span>
            <IconGauge size={14} className="text-orange-500" />
          </div>
          <div className="mt-2 text-xl font-bold font-mono tracking-tight text-slate-900 dark:text-white">
            {performance.web_vitals.lcp_ms ? `${Math.round(performance.web_vitals.lcp_ms)}ms` : '—'}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">Target: &lt; 2500ms</p>
        </div>

        {/* FCP */}
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>First Contentful Paint (FCP)</span>
            <IconZap size={14} className="text-sky-500" />
          </div>
          <div className="mt-2 text-xl font-bold font-mono tracking-tight text-sky-600 dark:text-sky-400">
            {performance.web_vitals.fcp_ms ? `${Math.round(performance.web_vitals.fcp_ms)}ms` : '—'}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">Target: &lt; 1800ms</p>
        </div>

        {/* TTFB */}
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Time to First Byte (TTFB)</span>
            <IconActivity size={14} className="text-amber-500" />
          </div>
          <div className="mt-2 text-xl font-bold font-mono tracking-tight text-amber-600 dark:text-amber-400">
            {performance.web_vitals.ttfb_ms ? `${Math.round(performance.web_vitals.ttfb_ms)}ms` : '—'}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">Target: &lt; 800ms</p>
        </div>

        {/* CLS */}
        <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-4">
          <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400">
            <span>Cumulative Layout Shift (CLS)</span>
            <IconGauge size={14} className="text-emerald-500" />
          </div>
          <div className="mt-2 text-xl font-bold font-mono tracking-tight text-emerald-600 dark:text-emerald-400">
            {performance.web_vitals.cls_score !== null && performance.web_vitals.cls_score !== undefined
              ? performance.web_vitals.cls_score.toFixed(3)
              : '—'}
          </div>
          <p className="mt-1 text-[11px] text-slate-400">Target: &lt; 0.100</p>
        </div>
      </div>

      {/* Row 1: Global Route Transition Latencies */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
        <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-4">
          <div>
            <h3 className="text-sm font-bold text-slate-900 dark:text-white">
              Application Route Transition Latencies
            </h3>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              Composite navigation duration benchmarked across all screen transitions
            </p>
          </div>

          <div className="flex items-center gap-3 font-mono text-xs">
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-slate-900 px-3 py-1.5">
              <span className="text-slate-400 block text-[10px]">Average Latency</span>
              <span className="font-bold text-slate-800 dark:text-white">
                {Math.round(performance.avg_route_transition_ms)}ms
              </span>
            </div>
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-slate-900 px-3 py-1.5">
              <span className="text-slate-400 block text-[10px]">p95 Latency</span>
              <span className="font-bold text-emerald-500">
                {Math.round(performance.p95_route_transition_ms)}ms
              </span>
            </div>
          </div>
        </div>
      </div>

      {/* Row 2: API Endpoints & Image Performance */}
      <div className="grid grid-cols-1 gap-6 md:grid-cols-2">
        {/* Slowest API Endpoints */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <h3 className="text-sm font-bold text-slate-900 dark:text-white mb-1">
            Backend Endpoint Latency
          </h3>
          <p className="text-xs text-slate-500 dark:text-slate-400 mb-3">
            API endpoints monitored for response duration
          </p>

          <div className="divide-y divide-slate-100 dark:divide-white/[0.05]">
            {performance.api_endpoint_latency.length === 0 ? (
              <p className="py-4 text-center text-xs text-slate-400">Awaiting API latency telemetry.</p>
            ) : (
              performance.api_endpoint_latency.slice(0, 6).map((ep) => (
                <div key={ep.endpoint} className="flex items-center justify-between py-2.5 text-xs">
                  <div className="min-w-0 pr-3">
                    <span className="font-mono font-semibold text-slate-800 dark:text-slate-200 truncate block">
                      {ep.endpoint}
                    </span>
                    <span className="text-[10px] text-slate-400">{ep.request_count} calls</span>
                  </div>
                  <div className="text-right font-mono text-[11px] shrink-0">
                    <span className="text-slate-800 dark:text-slate-200 font-semibold block">
                      {Math.round(ep.avg_latency_ms)}ms avg
                    </span>
                    <span className="text-slate-400">p95: {Math.round(ep.p95_latency_ms)}ms</span>
                  </div>
                </div>
              ))
            )}
          </div>
        </div>

        {/* Anime Image Asset Performance */}
        <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
          <div className="flex items-center gap-2 mb-1">
            <IconFilm size={16} className="text-orange-500" />
            <h3 className="text-sm font-bold text-slate-900 dark:text-white">
              Anime Poster & Banner Asset Health
            </h3>
          </div>
          <p className="text-xs text-slate-500 dark:text-slate-400 mb-4">
            Image loading throughput, caching efficiency, and failure telemetry
          </p>

          <div className="grid grid-cols-3 gap-3 mb-4">
            <div className="rounded-xl border border-slate-200/60 dark:border-white/[0.06] bg-slate-50/50 dark:bg-slate-900/40 p-3">
              <span className="text-[10px] uppercase font-mono text-slate-400 block">Total Loads</span>
              <span className="text-lg font-bold font-mono text-slate-800 dark:text-slate-200">
                {performance.image_performance.total_image_loads.toLocaleString()}
              </span>
            </div>
            <div className="rounded-xl border border-slate-200/60 dark:border-white/[0.06] bg-slate-50/50 dark:bg-slate-900/40 p-3">
              <span className="text-[10px] uppercase font-mono text-slate-400 block">Failures</span>
              <span className="text-lg font-bold font-mono text-rose-500">
                {performance.image_performance.failed_image_loads}
              </span>
            </div>
            <div className="rounded-xl border border-slate-200/60 dark:border-white/[0.06] bg-slate-50/50 dark:bg-slate-900/40 p-3">
              <span className="text-[10px] uppercase font-mono text-slate-400 block">Failure Rate</span>
              <span className="text-lg font-bold font-mono text-emerald-500">
                {performance.image_performance.failure_rate_pct}%
              </span>
            </div>
          </div>

          {failingDomainEntries.length > 0 && (
            <div className="border-t border-slate-100 dark:border-white/[0.05] pt-3">
              <span className="text-[10px] uppercase font-mono text-slate-400 block mb-1">
                Top Failing CDN / Image Hosts:
              </span>
              <div className="space-y-1">
                {failingDomainEntries.map(([dom, count]) => (
                  <div key={dom} className="flex items-center justify-between text-xs font-mono">
                    <span className="text-slate-700 dark:text-slate-300">{dom}</span>
                    <span className="text-rose-500 font-semibold">{count} misses</span>
                  </div>
                ))}
              </div>
            </div>
          )}
        </div>
      </div>
    </div>
  );
};
