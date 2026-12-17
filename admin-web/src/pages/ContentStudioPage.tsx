import React, { useState } from 'react';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import {
  IconContentStudio,
  IconFlame,
  IconCompass,
  IconPosts,
  IconCalendar,
  IconGauge,
  IconSettings,
  IconRefresh,
  IconLayers,
  IconTarget,
} from '../components/MinimalistIcons';
import { contentStudioApi } from '../lib/api';
import type { NavSection } from '../components/CommandPalette';
import type {
  ContentOpportunity,
  GeneratedContentItem,
  ContentPlatform,
  OpportunityStatus,
  UserProfile,
} from '../types/admin';
import { hasPermission } from '../lib/rbac';
import { useConfirm } from '../components/ConfirmModal';
import { ErrorStateCard } from '../components/ErrorStateCard';

// Sub-components
import { ContentOverviewTab } from '../components/contentStudio/ContentOverviewTab';
import { OpportunitiesTab } from '../components/contentStudio/OpportunitiesTab';
import { ExplainabilityDrawer } from '../components/contentStudio/ExplainabilityDrawer';
import { TrendResearchTab } from '../components/contentStudio/TrendResearchTab';
import { ContentGeneratorTab } from '../components/contentStudio/ContentGeneratorTab';
import { ContentLibraryTab } from '../components/contentStudio/ContentLibraryTab';
import { ContentCalendarTab } from '../components/contentStudio/ContentCalendarTab';
import { PerformanceInsightsTab } from '../components/contentStudio/PerformanceInsightsTab';
import { ContentSettingsTab } from '../components/contentStudio/ContentSettingsTab';

interface ContentStudioPageProps {
  currentUser?: UserProfile | null;
  onToast: (msg: string, type?: 'success' | 'error') => void;
  onNavigate?: (tab: NavSection) => void;
}

type StudioTab =
  | 'overview'
  | 'opportunities'
  | 'research'
  | 'generator'
  | 'library'
  | 'calendar'
  | 'insights'
  | 'settings';

export const ContentStudioPage: React.FC<ContentStudioPageProps> = ({
  currentUser,
  onToast,
}) => {
  const queryClient = useQueryClient();
  const confirm = useConfirm();
  const [activeTab, setActiveTab] = useState<StudioTab>('overview');
  const [generatorVisited, setGeneratorVisited] = useState<boolean>(false);
  const [generatorSessionNonce, setGeneratorSessionNonce] = useState<number>(0);

  const canWriteSettings = currentUser ? hasPermission(currentUser, 'settings:write') : true;

  // Explainability Drawer state
  const [explainableOpportunity, setExplainableOpportunity] = useState<ContentOpportunity | null>(null);
  const [drawerOpen, setDrawerOpen] = useState<boolean>(false);

  // Generator workflow handoff state
  const [generatorTopic, setGeneratorTopic] = useState<string>('');
  const [generatorOpportunity, setGeneratorOpportunity] = useState<ContentOpportunity | null>(null);
  const [editingDraft, setEditingDraft] = useState<GeneratedContentItem | null>(null);
  const [generatorResearchContext, setGeneratorResearchContext] = useState<string>('');
  const [researchInitialQuery, setResearchInitialQuery] = useState<string>('');
  const [researchOpportunityId, setResearchOpportunityId] = useState<number | null>(null);
  const [performanceDays, setPerformanceDays] = useState<number>(30);

  React.useEffect(() => {
    if (activeTab === 'generator') {
      setGeneratorVisited(true);
    }
  }, [activeTab]);

  // 1. Overview Query
  const {
    data: overviewStats,
    isError: errorOverview,
    refetch: refetchOverview,
  } = useQuery({
    queryKey: ['content-studio-overview'],
    queryFn: contentStudioApi.getOverview,
    staleTime: 30_000,
  });

  // 2. Opportunities Query
  const {
    data: opportunities = [],
    isLoading: loadingOpportunities,
    isError: errorOpportunities,
    refetch: refetchOpportunities,
  } = useQuery({
    queryKey: ['content-studio-opportunities'],
    queryFn: () => contentStudioApi.listOpportunities(),
    staleTime: 20_000,
  });

  // 3. Drafts Query
  const {
    data: drafts = [],
    isLoading: loadingDrafts,
    isError: errorDrafts,
    refetch: refetchDrafts,
  } = useQuery({
    queryKey: ['content-studio-drafts'],
    queryFn: () => contentStudioApi.listDrafts(),
    staleTime: 15_000,
  });

  // 4. Research Query
  const {
    data: researchRecords = [],
    isLoading: loadingResearch,
    refetch: refetchResearch,
  } = useQuery({
    queryKey: ['content-studio-research'],
    queryFn: () => contentStudioApi.listResearchRecords(),
    staleTime: 30_000,
  });

  // 5. Schedule Query
  const {
    data: scheduleItems = [],
    isLoading: loadingSchedule,
    refetch: refetchSchedule,
  } = useQuery({
    queryKey: ['content-studio-schedule'],
    queryFn: () => contentStudioApi.listSchedule(),
    staleTime: 30_000,
  });

  // 6. Performance Query
  const {
    data: performanceData,
    isLoading: loadingPerformance,
    refetch: refetchPerformance,
  } = useQuery({
    queryKey: ['content-studio-performance', performanceDays],
    queryFn: () => contentStudioApi.getPerformanceMetrics({ days: performanceDays }),
    staleTime: 30_000,
  });

  // 7. Settings Query
  const {
    data: settingsData,
    isLoading: loadingSettings,
    refetch: refetchSettings,
  } = useQuery({
    queryKey: ['content-studio-settings'],
    queryFn: contentStudioApi.getSettings,
    staleTime: 60_000,
  });

  // Mutation: Scan Opportunities
  const scanMutation = useMutation({
    mutationFn: contentStudioApi.triggerOpportunityScan,
    onSuccess: (data) => {
      queryClient.invalidateQueries({ queryKey: ['content-studio-opportunities'] });
      queryClient.invalidateQueries({ queryKey: ['content-studio-overview'] });
      onToast(`Telemetry scan complete: found ${data.new_opportunities} new opportunities`, 'success');
    },
    onError: () => {
      onToast('Telemetry scan failed. Please check backend connection.', 'error');
    },
  });

  // Mutation: Update Opportunity Status
  const statusMutation = useMutation({
    mutationFn: ({ id, status }: { id: number; status: OpportunityStatus }) =>
      contentStudioApi.updateOpportunityStatus(id, status),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['content-studio-opportunities'] });
      onToast('Opportunity status updated', 'success');
    },
    onError: () => {
      onToast('Failed to update opportunity status.', 'error');
    },
  });

  // Mutation: Save Draft (Update existing or Create new)
  const saveDraftMutation = useMutation({
    mutationFn: (payload: Partial<GeneratedContentItem>) => {
      if (payload.id && drafts.some((d) => d.id === payload.id)) {
        return contentStudioApi.updateDraft(payload.id, payload);
      }
      return contentStudioApi.createDraft(payload);
    },
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['content-studio-drafts'] });
      queryClient.invalidateQueries({ queryKey: ['content-studio-overview'] });
      queryClient.invalidateQueries({ queryKey: ['content-studio-schedule'] });
      onToast('Draft saved to library', 'success');
    },
    onError: () => {
      onToast('Failed to save draft. Please verify backend connection.', 'error');
    },
  });

  // Mutation: Branch New Draft Version
  const branchVersionMutation = useMutation({
    mutationFn: ({ id, payload }: { id: number; payload: Partial<GeneratedContentItem> }) =>
      contentStudioApi.branchDraftVersion(id, payload),
    onSuccess: (branched) => {
      queryClient.invalidateQueries({ queryKey: ['content-studio-drafts'] });
      queryClient.invalidateQueries({ queryKey: ['content-studio-overview'] });
      onToast(`Saved Version v${branched.version}`, 'success');
    },
    onError: () => {
      onToast('Failed to create new draft version.', 'error');
    },
  });

  // Mutation: Schedule Item
  const scheduleMutation = useMutation({
    mutationFn: contentStudioApi.createScheduleItem,
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['content-studio-schedule'] });
      queryClient.invalidateQueries({ queryKey: ['content-studio-overview'] });
      onToast('Scheduled on Editorial Calendar', 'success');
    },
    onError: () => {
      onToast('Failed to schedule content item.', 'error');
    },
  });

  // Mutation: Record Performance Metric
  const recordMetricMutation = useMutation({
    mutationFn: contentStudioApi.recordPerformanceMetric,
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['content-studio-performance'] });
      onToast('Performance metric recorded', 'success');
    },
    onError: () => {
      onToast('Failed to record performance metric.', 'error');
    },
  });

  // Mutation: Execute Deep Research
  const researchMutation = useMutation({
    mutationFn: ({ query, sources, opportunityId }: { query: string; sources: string[]; opportunityId?: number | null }) =>
      contentStudioApi.researchTopic({
        query,
        source_names: sources,
        ...(opportunityId ? { opportunity_id: opportunityId } : {}),
      }),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['content-studio-research'] });
      onToast('Topic research completed', 'success');
    },
    onError: () => {
      onToast('Topic research failed. Please try again.', 'error');
    },
  });

  // Mutation: Update Schedule Item Status
  const updateScheduleMutation = useMutation({
    mutationFn: ({ id, status }: { id: number; status: 'scheduled' | 'published' | 'cancelled' }) =>
      contentStudioApi.updateScheduleItem(id, { status }),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['content-studio-schedule'] });
      queryClient.invalidateQueries({ queryKey: ['content-studio-overview'] });
      onToast('Schedule slot updated', 'success');
    },
    onError: () => {
      onToast('Failed to update schedule slot.', 'error');
    },
  });

  // Mutation: Delete Schedule Item
  const deleteScheduleMutation = useMutation({
    mutationFn: (id: number) => contentStudioApi.deleteScheduleItem(id),
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['content-studio-schedule'] });
      queryClient.invalidateQueries({ queryKey: ['content-studio-overview'] });
      onToast('Schedule slot removed', 'success');
    },
    onError: () => {
      onToast('Failed to delete schedule slot.', 'error');
    },
  });

  // Mutation: Save Settings
  const saveSettingsMutation = useMutation({
    mutationFn: contentStudioApi.updateSettings,
    onSuccess: () => {
      queryClient.invalidateQueries({ queryKey: ['content-studio-settings'] });
      onToast('Content Studio settings and scoring weights updated', 'success');
    },
    onError: () => {
      onToast('Failed to save Content Studio settings.', 'error');
    },
  });

  // Handlers for cross-panel workflows
  const handleOpenExplainability = (opportunity: ContentOpportunity) => {
    setExplainableOpportunity(opportunity);
    setDrawerOpen(true);
  };

  const handleStartNewDraft = () => {
    setEditingDraft(null);
    setGeneratorOpportunity(null);
    setGeneratorTopic('');
    setGeneratorResearchContext('');
    setGeneratorSessionNonce((n) => n + 1);
    setActiveTab('generator');
  };

  const handleSendToGenerator = (opportunity: ContentOpportunity, angleOverride?: string) => {
    setEditingDraft(null);
    setGeneratorResearchContext('');
    setGeneratorOpportunity(opportunity);
    setGeneratorTopic(angleOverride || opportunity.topic);
    setGeneratorSessionNonce((n) => n + 1);
    setActiveTab('generator');
    onToast(`Loaded "${angleOverride || opportunity.topic}" into Production Studio`, 'success');
  };

  const handleSendToResearch = (opportunity: ContentOpportunity) => {
    setResearchInitialQuery(opportunity.topic);
    setResearchOpportunityId(opportunity.id);
    setActiveTab('research');
    onToast(`Loaded "${opportunity.topic}" into Trend Research`, 'success');
  };

  const handleSendFindingsToGenerator = (findingsSummary: string, topic: string) => {
    setEditingDraft(null);
    setGeneratorOpportunity(null);
    setGeneratorTopic(topic);
    setGeneratorResearchContext(findingsSummary);
    setGeneratorSessionNonce((n) => n + 1);
    setActiveTab('generator');
    onToast('Findings loaded into Studio context', 'success');
  };

  const handleRepurposeTopic = async (
    contentId: number,
    targetPlatforms: ContentPlatform[],
    options?: { tone?: string; include_spoilers?: boolean }
  ) => {
    try {
      await contentStudioApi.repurposeContent(contentId, targetPlatforms, options);
      queryClient.invalidateQueries({ queryKey: ['content-studio-drafts'] });
      queryClient.invalidateQueries({ queryKey: ['content-studio-overview'] });
      onToast(`Repurposed into ${targetPlatforms.length} platform drafts!`, 'success');
      setActiveTab('library');
    } catch {
      onToast('Repurposing failed. Please try again.', 'error');
      throw new Error('Repurpose failed');
    }
  };

  const handleManualRefresh = async () => {
    await Promise.all([
      refetchOverview(),
      refetchOpportunities(),
      refetchDrafts(),
      refetchResearch(),
      refetchSchedule(),
      refetchPerformance(),
    ]);
    onToast('Content Studio data refreshed', 'success');
  };

  const navTabs: { id: StudioTab; label: string; icon: React.ComponentType<{ size?: number; className?: string }> }[] = [
    { id: 'overview', label: 'Executive Overview', icon: IconContentStudio },
    { id: 'opportunities', label: 'Ranked Opportunities', icon: IconFlame },
    { id: 'research', label: 'Trend Discovery & Research', icon: IconCompass },
    { id: 'generator', label: 'Content Generator', icon: IconPosts },
    { id: 'library', label: 'Content Library & Versions', icon: IconLayers },
    { id: 'calendar', label: 'Editorial Calendar', icon: IconCalendar },
    { id: 'insights', label: 'Performance Insights', icon: IconGauge },
    { id: 'settings', label: 'Settings & Weights', icon: IconSettings },
  ];

  return (
    <div className="space-y-6">
      {((errorOverview && !overviewStats) ||
        (errorOpportunities && opportunities.length === 0) ||
        (errorDrafts && drafts.length === 0)) && (
        <ErrorStateCard
          title="Content Studio Unavailable"
          message="Could not retrieve Content Studio overview, opportunities, or draft library from the backend."
          onRetry={() => {
            void handleManualRefresh();
          }}
        />
      )}
      {/* Top Banner Header */}
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs">
        <div className="flex items-center gap-3">
          <div className="flex h-10 w-10 items-center justify-center rounded-2xl bg-orange-500/10 text-orange-600 dark:text-orange-400">
            <IconContentStudio size={22} />
          </div>
          <div>
            <h1 className="text-lg font-bold tracking-tight text-slate-900 dark:text-white flex items-center gap-2">
              <span>Content Studio</span>
              <span className="px-2 py-0.5 rounded-full text-[10px] font-semibold uppercase tracking-wider bg-orange-500/10 text-orange-600 dark:text-orange-400 border border-orange-500/20">
                AI Growth &amp; Production Hub
              </span>
            </h1>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              Deterministic opportunity discovery, fact verification, multi-platform script synthesis, and schedule automation
            </p>
          </div>
        </div>

        <div className="flex items-center gap-2">
          <button
            onClick={handleManualRefresh}
            className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3.5 py-2 text-xs font-semibold text-slate-700 dark:text-slate-300 hover:bg-slate-50 dark:hover:bg-slate-800 transition"
          >
            <IconRefresh size={13} />
            <span>Refresh Studio</span>
          </button>
        </div>
      </div>

      {/* Top Tab Navigation Bar */}
      <div className="flex flex-wrap items-center gap-1.5 rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/60 dark:bg-[#141b29]/60 p-1.5">
        {navTabs.map((tab) => {
          const Icon = tab.icon;
          const isActive = activeTab === tab.id;
          return (
            <button
              key={tab.id}
              onClick={() => setActiveTab(tab.id)}
              className={`flex items-center gap-2 rounded-xl px-3.5 py-2 text-xs font-semibold transition-all ${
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

      {/* Sub-Panel Views */}
      {activeTab === 'overview' && (
        <ContentOverviewTab
          stats={overviewStats}
          opportunities={opportunities}
          drafts={drafts}
          isLoading={loadingOpportunities || loadingDrafts}
          onRefresh={handleManualRefresh}
          onScanOpportunities={() => scanMutation.mutate()}
          isScanning={scanMutation.isPending}
          onSelectTab={(t) => setActiveTab(t as StudioTab)}
          onCreateNewDraft={handleStartNewDraft}
          onSelectOpportunity={handleOpenExplainability}
          onSelectDraft={(d) => {
            setEditingDraft(d);
            setGeneratorOpportunity(null);
            setGeneratorTopic(d.topic);
            setGeneratorResearchContext('');
            setGeneratorSessionNonce((n) => n + 1);
            setActiveTab('generator');
          }}
          onToast={onToast}
        />
      )}

      {activeTab === 'opportunities' && (
        <OpportunitiesTab
          opportunities={opportunities}
          isLoading={loadingOpportunities}
          onRefresh={refetchOpportunities}
          onScanOpportunities={() => scanMutation.mutate()}
          isScanning={scanMutation.isPending}
          onOpenExplainability={handleOpenExplainability}
          onSendToGenerator={handleSendToGenerator}
          onSendToResearch={handleSendToResearch}
          onUpdateStatus={(id, status) => statusMutation.mutate({ id, status })}
        />
      )}

      {activeTab === 'research' && (
        <TrendResearchTab
          records={researchRecords}
          initialQuery={researchInitialQuery}
          isLoading={loadingResearch}
          onExecuteResearch={(query, sources) => {
            const matchedOppId =
              researchOpportunityId && researchInitialQuery === query ? researchOpportunityId : null;
            researchMutation.mutate({ query, sources, opportunityId: matchedOppId });
          }}
          isSearching={researchMutation.isPending}
          onExtractFindings={async (id) => {
            const res = await contentStudioApi.extractFindings(id);
            await refetchResearch();
            return res;
          }}
          onDeleteRecord={async (id) => {
            await contentStudioApi.deleteResearchRecord(id);
            await refetchResearch();
            onToast('Research record deleted', 'success');
          }}
          onSendFindingsToGenerator={handleSendFindingsToGenerator}
          onToast={onToast}
        />
      )}

      {(activeTab === 'generator' || generatorVisited) && (
        <div className={activeTab === 'generator' ? 'block' : 'hidden'}>
          <ContentGeneratorTab
            sessionNonce={generatorSessionNonce}
            initialTopic={generatorTopic}
            initialOpportunity={generatorOpportunity}
            initialDraft={editingDraft}
            initialResearchContext={generatorResearchContext}
            initialTone={settingsData?.default_tone}
            initialAudience={settingsData?.default_audience}
            onSaveDraft={(payload) => saveDraftMutation.mutateAsync(payload)}
            onBranchVersion={(id, payload) => branchVersionMutation.mutateAsync({ id, payload })}
            onScheduleDraft={(draft) => {
              scheduleMutation.mutate({
                content_id: draft.id,
                scheduled_for: new Date(Date.now() + 86400000 * 2).toISOString(),
                platform: draft.platform,
              });
            }}
            onRepurposeTopic={handleRepurposeTopic}
            onRankTitles={(t, p, a) => contentStudioApi.rankTitles({ topic: t, platform: p, audience: a })}
            onGenerateContent={(payload) => contentStudioApi.generateContent(payload)}
            onToast={onToast}
          />
        </div>
      )}

      {activeTab === 'library' && (
        <ContentLibraryTab
          drafts={drafts}
          isLoading={loadingDrafts}
          onRefresh={refetchDrafts}
          onEditDraft={(draft) => {
            setEditingDraft(draft);
            setGeneratorOpportunity(null);
            setGeneratorTopic(draft.topic);
            setGeneratorResearchContext('');
            setGeneratorSessionNonce((n) => n + 1);
            setActiveTab('generator');
          }}
          onDeleteDraft={async (id) => {
            const ok = await confirm({
              title: 'Delete Content Draft?',
              message: 'Permanently delete this generated draft and its unsaved schedule links?',
              confirmLabel: 'Delete Draft',
              variant: 'danger',
            });
            if (!ok) return;
            contentStudioApi
              .deleteDraft(id)
              .then(() => {
                queryClient.invalidateQueries({ queryKey: ['content-studio-drafts'] });
                queryClient.invalidateQueries({ queryKey: ['content-studio-overview'] });
                queryClient.invalidateQueries({ queryKey: ['content-studio-schedule'] });
                onToast('Draft deleted', 'success');
              })
              .catch(() => {
                onToast('Failed to delete draft.', 'error');
              });
          }}
          onUpdateStatus={(id, status) => {
            contentStudioApi
              .updateDraft(id, { status })
              .then(() => {
                queryClient.invalidateQueries({ queryKey: ['content-studio-drafts'] });
                queryClient.invalidateQueries({ queryKey: ['content-studio-overview'] });
                queryClient.invalidateQueries({ queryKey: ['content-studio-schedule'] });
                onToast(`Status moved to ${status}`, 'success');
              })
              .catch(() => {
                onToast('Failed to update draft status.', 'error');
              });
          }}
          onFetchVersions={(id) => contentStudioApi.getDraftVersions(id)}
          onToast={onToast}
        />
      )}

      {activeTab === 'calendar' && (
        <ContentCalendarTab
          scheduleItems={scheduleItems}
          availableDrafts={drafts}
          isLoading={loadingSchedule}
          onRefresh={refetchSchedule}
          onScheduleItem={(payload) => scheduleMutation.mutate(payload)}
          onUpdateScheduleStatus={(id, status) => updateScheduleMutation.mutate({ id, status })}
          onDeleteSchedule={async (id) => {
            const ok = await confirm({
              title: 'Remove Scheduled Slot?',
              message: 'Remove this scheduled release slot from the Editorial Calendar?',
              confirmLabel: 'Remove Slot',
              variant: 'danger',
            });
            if (ok) {
              deleteScheduleMutation.mutate(id);
            }
          }}
          onToast={onToast}
        />
      )}

      {activeTab === 'insights' && (
        <PerformanceInsightsTab
          data={performanceData}
          availableDrafts={drafts}
          days={performanceDays}
          onDaysChange={setPerformanceDays}
          isLoading={loadingPerformance}
          onRefresh={refetchPerformance}
          onRecordMetric={(metric) => recordMetricMutation.mutate(metric)}
          onDeleteMetric={async (id) => {
            await contentStudioApi.deletePerformanceMetric(id);
            queryClient.invalidateQueries({ queryKey: ['content-studio-performance'] });
            queryClient.invalidateQueries({ queryKey: ['content-studio-overview'] });
            onToast('Performance metric deleted', 'success');
          }}
          onToast={onToast}
        />
      )}

      {activeTab === 'settings' && (
        <ContentSettingsTab
          settings={settingsData}
          isLoading={loadingSettings}
          isSaving={saveSettingsMutation.isPending}
          canEdit={canWriteSettings}
          onSaveSettings={(s) => saveSettingsMutation.mutate(s)}
          onToast={onToast}
        />
      )}

      {/* Algorithmic Explainability Drawer */}
      <ExplainabilityDrawer
        opportunity={explainableOpportunity}
        weights={settingsData?.weights}
        open={drawerOpen}
        onClose={() => setDrawerOpen(false)}
        onSendToGenerator={handleSendToGenerator}
        onSendToResearch={handleSendToResearch}
      />
    </div>
  );
};
