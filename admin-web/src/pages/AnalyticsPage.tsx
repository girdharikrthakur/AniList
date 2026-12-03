import React, { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import {
  IconAnalytics,
  IconCompass,
  IconSearchMinimal,
  IconLayers,
  IconHeartDiamond,
  IconDevice,
  IconGauge,
  IconBug,
  IconCatalog,
  IconRoute,
  IconRefresh,
  IconDownload,
} from '../components/MinimalistIcons';
import { adminApi } from '../lib/api';
import type { NavSection } from '../components/CommandPalette';
import { ErrorStateCard } from '../components/ErrorStateCard';

// Analytics Sub-Panels
import { AnalyticsOverviewPanel } from '../components/analytics/AnalyticsOverviewPanel';
import { DiscoveryAnalyticsPanel } from '../components/analytics/DiscoveryAnalyticsPanel';
import { SearchAnalyticsPanel } from '../components/analytics/SearchAnalyticsPanel';
import { FunnelAnalyticsPanel } from '../components/analytics/FunnelAnalyticsPanel';
import { InterestIntelligencePanel } from '../components/analytics/InterestIntelligencePanel';
import { DeviceTelemetryPanel } from '../components/analytics/DeviceTelemetryPanel';
import { PerformanceAnalyticsPanel } from '../components/analytics/PerformanceAnalyticsPanel';
import { ErrorMonitoringPanel } from '../components/analytics/ErrorMonitoringPanel';
import { ContentHealthPanel } from '../components/analytics/ContentHealthPanel';
import { SessionExplorerPanel } from '../components/analytics/SessionExplorerPanel';

interface AnalyticsPageProps {
  onToast: (msg: string, type?: 'success' | 'error') => void;
  onNavigate?: (tab: NavSection) => void;
}

type AnalyticsSubTab =
  | 'overview'
  | 'discovery'
  | 'search'
  | 'funnels'
  | 'interests'
  | 'telemetry'
  | 'performance'
  | 'errors'
  | 'content'
  | 'sessions';

export const AnalyticsPage: React.FC<AnalyticsPageProps> = ({ onToast, onNavigate }) => {
  const [activeTab, setActiveTab] = useState<AnalyticsSubTab>('overview');
  const [windowDays, setWindowDays] = useState<number>(30);
  const [sessionPage, setSessionPage] = useState<number>(1);
  const [exporting, setExporting] = useState<string | null>(null);

  // 1. Overview & Behavioral Telemetry Queries
  const {
    data: overview,
    isLoading: loadingOverview,
    isError: errorOverview,
    refetch: refetchOverview,
  } = useQuery({
    queryKey: ['admin-analytics-users', windowDays],
    queryFn: () => adminApi.getUserAnalytics(windowDays),
    staleTime: 30_000,
  });

  const {
    data: behavior,
    isLoading: loadingBehavior,
    isError: errorBehavior,
    refetch: refetchBehavior,
    isFetching: fetchingBehavior,
  } = useQuery({
    queryKey: ['admin-analytics-behavior', windowDays],
    queryFn: () => adminApi.getBehaviorAnalytics(windowDays),
    staleTime: 15_000,
  });

  const {
    data: cohortsData,
    isLoading: loadingCohorts,
    refetch: refetchCohorts,
  } = useQuery({
    queryKey: ['admin-cohort-retention'],
    queryFn: () => adminApi.getCohortRetention(8),
    staleTime: 60_000,
  });

  const { data: creatorOpp } = useQuery({
    queryKey: ['admin-creator-opportunities'],
    queryFn: () => adminApi.getCreatorOpportunities(6),
    staleTime: 60_000,
  });

  const {
    data: automatedInsights,
    refetch: refetchInsights,
  } = useQuery({
    queryKey: ['admin-automated-insights', windowDays],
    queryFn: () => adminApi.getAutomatedInsights(windowDays),
    staleTime: 30_000,
  });

  // 2. Discovery Query
  const {
    data: discovery,
    isLoading: loadingDiscovery,
    isError: errorDiscovery,
    refetch: refetchDiscovery,
  } = useQuery({
    queryKey: ['admin-analytics-discovery', windowDays],
    queryFn: () => adminApi.getAnimeDiscoveryAnalytics(windowDays),
    enabled: activeTab === 'discovery',
    staleTime: 30_000,
  });

  // 3. Search Query
  const {
    data: search,
    isLoading: loadingSearch,
    isError: errorSearch,
    refetch: refetchSearch,
  } = useQuery({
    queryKey: ['admin-analytics-search', windowDays],
    queryFn: () => adminApi.getSearchAnalytics(windowDays),
    enabled: activeTab === 'search',
    staleTime: 30_000,
  });

  // 4. Funnel Query
  const {
    data: funnel,
    isLoading: loadingFunnel,
    isError: errorFunnel,
    refetch: refetchFunnel,
  } = useQuery({
    queryKey: ['admin-analytics-funnel', windowDays],
    queryFn: () => adminApi.getDynamicFunnel(windowDays),
    enabled: activeTab === 'funnels',
    staleTime: 30_000,
  });

  // 5. Interest Intelligence Query
  const {
    data: interests,
    isLoading: loadingInterests,
    isError: errorInterests,
    refetch: refetchInterests,
  } = useQuery({
    queryKey: ['admin-analytics-interests', windowDays],
    queryFn: () => adminApi.getUserInterestIntelligence(windowDays),
    enabled: activeTab === 'interests',
    staleTime: 30_000,
  });

  // 6. Device Telemetry Query
  const {
    data: telemetry,
    isLoading: loadingTelemetry,
    isError: errorTelemetry,
    refetch: refetchTelemetry,
  } = useQuery({
    queryKey: ['admin-analytics-telemetry', windowDays],
    queryFn: () => adminApi.getDeviceTelemetryAnalytics(windowDays),
    enabled: activeTab === 'telemetry',
    staleTime: 30_000,
  });

  // 7. Performance Query
  const {
    data: performance,
    isLoading: loadingPerformance,
    isError: errorPerformance,
    refetch: refetchPerformance,
  } = useQuery({
    queryKey: ['admin-analytics-performance', windowDays],
    queryFn: () => adminApi.getPerformanceAnalytics(windowDays),
    enabled: activeTab === 'performance',
    staleTime: 30_000,
  });

  // 8. Error Monitoring Query
  const {
    data: errors,
    isLoading: loadingErrors,
    isError: errorErrors,
    refetch: refetchErrors,
  } = useQuery({
    queryKey: ['admin-analytics-errors', windowDays],
    queryFn: () => adminApi.getErrorMonitoring(windowDays),
    enabled: activeTab === 'errors',
    staleTime: 15_000,
  });

  // 9. Content Health Query
  const {
    data: content,
    isLoading: loadingContent,
    isError: errorContent,
    refetch: refetchContent,
  } = useQuery({
    queryKey: ['admin-analytics-content'],
    queryFn: adminApi.getContentIntelligence,
    enabled: activeTab === 'content',
    staleTime: 60_000,
  });

  // 10. Session Explorer Query
  const {
    data: sessionsData,
    isLoading: loadingSessions,
    isError: errorSessions,
    refetch: refetchSessions,
  } = useQuery({
    queryKey: ['admin-analytics-sessions', sessionPage],
    queryFn: () => adminApi.getSessionExplorer(sessionPage, 25),
    enabled: activeTab === 'sessions',
    staleTime: 15_000,
  });

  const handleManualRefresh = async () => {
    switch (activeTab) {
      case 'overview':
        await Promise.all([refetchOverview(), refetchBehavior(), refetchCohorts(), refetchInsights()]);
        break;
      case 'discovery':
        await refetchDiscovery();
        break;
      case 'search':
        await refetchSearch();
        break;
      case 'funnels':
        await refetchFunnel();
        break;
      case 'interests':
        await refetchInterests();
        break;
      case 'telemetry':
        await refetchTelemetry();
        break;
      case 'performance':
        await refetchPerformance();
        break;
      case 'errors':
        await refetchErrors();
        break;
      case 'content':
        await refetchContent();
        break;
      case 'sessions':
        await refetchSessions();
        break;
    }
    onToast('Analytics telemetry refreshed.', 'success');
  };

  const handleExport = async (format: 'csv' | 'json') => {
    try {
      setExporting(format);
      await adminApi.exportAnalytics(format);
      onToast(`Analytics exported as ${format.toUpperCase()} successfully.`, 'success');
    } catch {
      onToast(`Failed to export analytics ${format.toUpperCase()}.`, 'error');
    } finally {
      setExporting(null);
    }
  };

  const navTabs: { id: AnalyticsSubTab; label: string; icon: React.FC<{ size?: number; className?: string }> }[] = [
    { id: 'overview', label: 'Overview', icon: IconAnalytics },
    { id: 'discovery', label: 'Discovery', icon: IconCompass },
    { id: 'search', label: 'Search', icon: IconSearchMinimal },
    { id: 'funnels', label: 'Funnels', icon: IconLayers },
    { id: 'interests', label: 'Interests', icon: IconHeartDiamond },
    { id: 'telemetry', label: 'Telemetry', icon: IconDevice },
    { id: 'performance', label: 'Performance', icon: IconGauge },
    { id: 'errors', label: 'Errors', icon: IconBug },
    { id: 'content', label: 'Catalog Health', icon: IconCatalog },
    { id: 'sessions', label: 'Sessions', icon: IconRoute },
  ];

  return (
    <div className="space-y-6">
      {/* Top Header & Range Filter Bar */}
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs">
        <div>
          <div className="flex items-center gap-2.5">
            <div className="flex h-9 w-9 items-center justify-center rounded-xl bg-orange-500/10 text-orange-600 dark:text-orange-400">
              <IconAnalytics size={20} />
            </div>
            <div>
              <h1 className="text-lg font-bold tracking-tight text-slate-900 dark:text-white">
                Platform Analytics &amp; Behavioral Telemetry Hub
              </h1>
              <p className="text-xs text-slate-500 dark:text-slate-400">
                Audience engagement, discovery intelligence, device telemetry, and system observability
              </p>
            </div>
          </div>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          {/* Time Window Selector */}
          <div className="flex items-center rounded-xl border border-slate-200 dark:border-white/10 bg-slate-100/80 dark:bg-slate-900/80 p-1">
            {[7, 14, 30, 90].map((d) => (
              <button
                key={d}
                onClick={() => setWindowDays(d)}
                className={`rounded-lg px-2.5 py-1 text-xs font-semibold transition-all ${
                  windowDays === d
                    ? 'bg-orange-600 text-white shadow-xs'
                    : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
                }`}
              >
                {d}D
              </button>
            ))}
          </div>

          <button
            onClick={handleManualRefresh}
            disabled={fetchingBehavior}
            className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3 py-1.5 text-xs font-semibold text-slate-700 dark:text-slate-300 hover:bg-slate-50 dark:hover:bg-slate-800 transition-colors disabled:opacity-50"
          >
            <IconRefresh className={`h-3.5 w-3.5 ${fetchingBehavior ? 'animate-spin' : ''}`} />
            <span>Refresh</span>
          </button>

          {/* Export Telemetry */}
          <div className="flex items-center gap-1.5">
            <button
              onClick={() => handleExport('csv')}
              disabled={!!exporting}
              className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3 py-1.5 text-xs font-semibold text-slate-700 dark:text-slate-300 hover:bg-slate-50 dark:hover:bg-slate-800 transition-colors disabled:opacity-50"
            >
              <IconDownload className="h-3.5 w-3.5 text-slate-400" />
              <span>{exporting === 'csv' ? 'Exporting...' : 'CSV'}</span>
            </button>
            <button
              onClick={() => handleExport('json')}
              disabled={!!exporting}
              className="inline-flex items-center gap-1 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-2.5 py-1.5 text-xs font-semibold text-slate-700 dark:text-slate-300 hover:bg-slate-50 dark:hover:bg-slate-800 transition-colors disabled:opacity-50"
            >
              <span>{exporting === 'json' ? '...' : 'JSON'}</span>
            </button>
          </div>
        </div>
      </div>

      {/* Analytics Sub-Tab Navigation Bar */}
      <div className="flex flex-wrap items-center gap-1.5 rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-white/60 dark:bg-[#141b29]/60 p-1.5">
        {navTabs.map((tab) => {
          const Icon = tab.icon;
          const isActive = activeTab === tab.id;
          return (
            <button
              key={tab.id}
              onClick={() => setActiveTab(tab.id)}
              className={`flex items-center gap-2 rounded-lg px-3 py-1.5 text-xs font-semibold transition-all ${
                isActive
                  ? 'bg-orange-600 text-white shadow-xs'
                  : 'text-slate-600 dark:text-slate-400 hover:bg-slate-100/80 dark:hover:bg-white/[0.05] hover:text-slate-900 dark:hover:text-white'
              }`}
            >
              <Icon size={14} />
              <span>{tab.label}</span>
            </button>
          );
        })}
      </div>

      {/* Render Current Sub-Panel */}
      {activeTab === 'overview' && (
        errorOverview && errorBehavior ? (
          <ErrorStateCard
            title="Overview Telemetry Unavailable"
            message="Could not retrieve analytics overview data."
            onRetry={() => {
              refetchOverview();
              refetchBehavior();
            }}
          />
        ) : (
          <AnalyticsOverviewPanel
            overview={overview}
            behavior={behavior}
            cohortsData={cohortsData}
            creatorOpp={creatorOpp}
            automatedInsights={automatedInsights}
            isLoading={loadingOverview || loadingBehavior}
            windowDays={windowDays}
            onToast={onToast}
            onRefresh={handleManualRefresh}
          />
        )
      )}

      {activeTab === 'discovery' && (
        errorDiscovery ? (
          <ErrorStateCard title="Discovery Telemetry Failed" message="Failed to load discovery metrics." onRetry={() => refetchDiscovery()} />
        ) : (
          <DiscoveryAnalyticsPanel
            discovery={discovery}
            isLoading={loadingDiscovery}
            onNavigateToCatalog={onNavigate ? () => onNavigate('catalog') : undefined}
          />
        )
      )}

      {activeTab === 'search' && (
        errorSearch ? (
          <ErrorStateCard title="Search Telemetry Failed" message="Failed to load search analytics." onRetry={() => refetchSearch()} />
        ) : (
          <SearchAnalyticsPanel
            search={search}
            isLoading={loadingSearch}
            onNavigateToCatalog={onNavigate ? () => onNavigate('catalog') : undefined}
          />
        )
      )}

      {activeTab === 'funnels' && (
        errorFunnel ? (
          <ErrorStateCard title="Funnel Telemetry Failed" message="Failed to load conversion funnel metrics." onRetry={() => refetchFunnel()} />
        ) : (
          <FunnelAnalyticsPanel
            funnel={funnel}
            isLoading={loadingFunnel}
          />
        )
      )}

      {activeTab === 'interests' && (
        errorInterests ? (
          <ErrorStateCard title="Interest Intelligence Failed" message="Failed to load genre and interest telemetry." onRetry={() => refetchInterests()} />
        ) : (
          <InterestIntelligencePanel
            interests={interests}
            isLoading={loadingInterests}
          />
        )
      )}

      {activeTab === 'telemetry' && (
        errorTelemetry ? (
          <ErrorStateCard title="Device Telemetry Failed" message="Failed to load client platform telemetry." onRetry={() => refetchTelemetry()} />
        ) : (
          <DeviceTelemetryPanel
            telemetry={telemetry}
            isLoading={loadingTelemetry}
          />
        )
      )}

      {activeTab === 'performance' && (
        errorPerformance ? (
          <ErrorStateCard title="Performance Telemetry Failed" message="Failed to load API latency and uptime metrics." onRetry={() => refetchPerformance()} />
        ) : (
          <PerformanceAnalyticsPanel
            performance={performance}
            isLoading={loadingPerformance}
          />
        )
      )}

      {activeTab === 'errors' && (
        errorErrors ? (
          <ErrorStateCard title="Error Telemetry Failed" message="Failed to aggregate application error logs." onRetry={() => refetchErrors()} />
        ) : (
          <ErrorMonitoringPanel
            errors={errors}
            isLoading={loadingErrors}
            onToast={onToast}
          />
        )
      )}

      {activeTab === 'content' && (
        errorContent ? (
          <ErrorStateCard title="Catalog Health Failed" message="Failed to inspect catalog completeness telemetry." onRetry={() => refetchContent()} />
        ) : (
          <ContentHealthPanel
            content={content}
            isLoading={loadingContent}
            onNavigateToCatalog={onNavigate ? () => onNavigate('catalog') : undefined}
            onNavigateToSync={onNavigate ? () => onNavigate('sync') : undefined}
          />
        )
      )}

      {activeTab === 'sessions' && (
        errorSessions ? (
          <ErrorStateCard title="Session Explorer Failed" message="Failed to load user session timelines." onRetry={() => refetchSessions()} />
        ) : (
          <SessionExplorerPanel
            sessionsData={sessionsData}
            isLoading={loadingSessions}
            page={sessionPage}
            onPageChange={setSessionPage}
          />
        )
      )}
    </div>
  );
};
