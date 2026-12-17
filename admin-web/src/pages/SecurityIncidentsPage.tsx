import React, { useState, useMemo } from 'react';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import {
  IconShield,
  IconLock,
  IconSearchMinimal,
  IconRefresh,
  IconCheckCircle,
  IconAlertTriangle,
  IconXCircle,
  IconGlobe,
  IconChevronLeft,
  IconChevronRight,
  IconArrowRight,
  IconTarget,
} from '../components/MinimalistIcons';
import { CountryBadge } from '../components/CountryBadge';
import { CustomSelect } from '../components/CustomDropdown';
import { ErrorStateCard } from '../components/ErrorStateCard';
import { useActiveTabPolling } from '../context/TabVisibilityContext';
import { adminApi } from '../lib/api';
import {
  formatSmartDateTime,
  formatRelativeTime,
  formatUtcAndLocalTooltip,
} from '../lib/dateUtils';
import type {
  SecurityIncidentItem,
  ThreatActorItem,
} from '../types/admin';

interface SecurityIncidentsPageProps {
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
  onNavigateToTelemetry?: (filterQuery?: string) => void;
}

export const SecurityIncidentsPage: React.FC<SecurityIncidentsPageProps> = ({ onToast, onNavigateToTelemetry }) => {
  const qc = useQueryClient();

  // Navigation tab state: 'incidents' | 'threat-intel' | 'quarantine-jail'
  const [activeTab, setActiveTab] = useState<'incidents' | 'threat-intel' | 'quarantine-jail'>('incidents');

  // Selected Security Incident
  const [selectedIncidentId, setSelectedIncidentId] = useState<string | null>(null);

  // Threat Intelligence Filters
  const [actorRiskFilter, setActorRiskFilter] = useState<string>('all');
  const [actorInfraFilter, setActorInfraFilter] = useState<string>('all');
  const [actorSearch, setActorSearch] = useState<string>('');
  const [actorPage, setActorPage] = useState<number>(1);
  const [autoQuarantineThresholdInput, setAutoQuarantineThresholdInput] = useState<number>(80);

  // Manual Quarantine Input
  const [manualQuarantineIp, setManualQuarantineIp] = useState<string>('');
  const [manualQuarantineReason, setManualQuarantineReason] = useState<string>('');

  const poll8s = useActiveTabPolling(8_000);

  // 1. Security Incidents Query (Poll every 8s while active & visible)
  const {
    data: incidentsData,
    isLoading: isIncidentsLoading,
    isError: isIncidentsError,
    refetch: refetchIncidents,
    isFetching: isIncidentsFetching,
  } = useQuery({
    queryKey: ['admin-security-incidents'],
    queryFn: () => adminApi.getSecurityIncidents(),
    refetchInterval: poll8s,
  });

  // Auto-select first incident once loaded
  React.useEffect(() => {
    if (incidentsData?.incidents && incidentsData.incidents.length > 0 && !selectedIncidentId) {
      setSelectedIncidentId(incidentsData.incidents[0].id);
    }
  }, [incidentsData, selectedIncidentId]);

  // 2. Threat Intelligence Overview Query (Poll every 8s)
  const {
    data: threatIntelOverview,
    refetch: refetchThreatIntelOverview,
    isFetching: isThreatOverviewFetching,
  } = useQuery({
    queryKey: ['admin-threat-intel-overview'],
    queryFn: () => adminApi.getThreatIntelOverview(),
    refetchInterval: poll8s,
  });

  // Sync auto-quarantine threshold input when overview loads
  React.useEffect(() => {
    if (threatIntelOverview?.auto_quarantine_threshold !== undefined) {
      setAutoQuarantineThresholdInput(threatIntelOverview.auto_quarantine_threshold);
    }
  }, [threatIntelOverview?.auto_quarantine_threshold]);

  // 3. Threat Actors Query (Poll every 8s)
  const {
    data: threatActorsData,
    isLoading: isActorsLoading,
    refetch: refetchActors,
    isFetching: isActorsFetching,
  } = useQuery({
    queryKey: ['admin-threat-actors', actorRiskFilter, actorInfraFilter, actorSearch, actorPage],
    queryFn: () =>
      adminApi.getThreatActors({
        risk_level: actorRiskFilter === 'all' ? undefined : actorRiskFilter,
        infra_type: actorInfraFilter === 'all' ? undefined : actorInfraFilter,
        search: actorSearch.trim() || undefined,
        page: actorPage,
        page_size: 24,
      }),
    refetchInterval: poll8s,
  });

  // 4. Dedicated Quarantined Hosts Query (ensures Quarantine Jail never drops page 2+ or manually blocked IPs)
  const {
    data: quarantinedActorsData,
    isLoading: isQuarantinedLoading,
  } = useQuery({
    queryKey: ['admin-quarantined-actors'],
    queryFn: () =>
      adminApi.getThreatActors({
        quarantined_only: true,
        page: 1,
        page_size: 100,
      }),
    refetchInterval: poll8s,
  });

  // Mutations
  const quarantineMut = useMutation({
    mutationFn: (incidentId: string) => adminApi.quarantineIncident(incidentId),
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-security-incidents'] });
      qc.invalidateQueries({ queryKey: ['admin-threat-intel-overview'] });
      qc.invalidateQueries({ queryKey: ['admin-threat-actors'] });
      qc.invalidateQueries({ queryKey: ['admin-quarantined-actors'] });
      onToast(`Host ${res.ip} quarantined. Inbound traffic blocked.`);
    },
    onError: () => onToast('Failed to quarantine host', 'err'),
  });

  const quarantineIpMut = useMutation({
    mutationFn: ({ ip, reason }: { ip: string; reason?: string }) => adminApi.quarantineIp(ip, reason),
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-threat-intel-overview'] });
      qc.invalidateQueries({ queryKey: ['admin-threat-actors'] });
      qc.invalidateQueries({ queryKey: ['admin-quarantined-actors'] });
      qc.invalidateQueries({ queryKey: ['admin-security-incidents'] });
      setManualQuarantineIp('');
      setManualQuarantineReason('');
      onToast(`Host ${res.ip} quarantined. Ingress traffic blacklisted.`);
    },
    onError: () => onToast('Failed to quarantine host', 'err'),
  });

  const unquarantineMut = useMutation({
    mutationFn: (ip: string) => adminApi.unquarantineIp(ip),
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-security-incidents'] });
      qc.invalidateQueries({ queryKey: ['admin-threat-intel-overview'] });
      qc.invalidateQueries({ queryKey: ['admin-threat-actors'] });
      qc.invalidateQueries({ queryKey: ['admin-quarantined-actors'] });
      onToast(`Host ${res.ip} released from quarantine.`);
    },
    onError: () => onToast('Failed to unquarantine host', 'err'),
  });

  const updateAutoQuarantineMut = useMutation({
    mutationFn: (payload: { enabled: boolean; threshold: number }) =>
      adminApi.updateAutoQuarantineRules(payload),
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-threat-intel-overview'] });
      qc.invalidateQueries({ queryKey: ['admin-threat-actors'] });
      onToast(
        `Automated defensive quarantine ${
          res.auto_quarantine_enabled ? 'ENABLED' : 'DISABLED'
        } (Threshold: ${res.auto_quarantine_threshold})`
      );
    },
    onError: () => onToast('Failed to update automated quarantine rules', 'err'),
  });

  // Active selected incident item
  const activeIncident = useMemo(() => {
    if (!incidentsData?.incidents) return null;
    return incidentsData.incidents.find((i) => i.id === selectedIncidentId) || incidentsData.incidents[0] || null;
  }, [incidentsData, selectedIncidentId]);

  return (
    <div className="space-y-6">
      {isIncidentsError && !incidentsData && (
        <ErrorStateCard
          title="Security Incident Stream Unavailable"
          message="Could not retrieve live security incidents or threat intelligence telemetry."
          onRetry={() => refetchIncidents()}
        />
      )}
      {/* Top Header & Navigation Banner */}
      <div className="rounded-2xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 shadow-xs">
        <div className="flex flex-col md:flex-row md:items-center justify-between gap-4">
          <div>
            <div className="flex items-center gap-2 text-xs font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
              <span className="inline-block h-2 w-2 rounded-full bg-rose-500 animate-pulse" />
              <span>Control Plane / Threat Defense</span>
            </div>
            <h1 className="text-xl font-bold text-slate-900 dark:text-slate-100 mt-1 flex items-center gap-2">
              <IconShield className="h-5 w-5 text-rose-500" />
              Security Incident Flow &amp; Threat Intelligence
            </h1>
            <p className="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
              Automated multi-stage attack kill-chain forensics, ASN adversary profiling, and real-time defensive ingress quarantine jail.
            </p>
          </div>

          <div className="flex items-center gap-2">
            {/* View Mode Switcher */}
            <div className="flex flex-wrap items-center rounded-xl bg-slate-100 dark:bg-white/[0.04] p-1 border border-slate-200/60 dark:border-white/10 text-xs font-medium">
              <button
                onClick={() => setActiveTab('incidents')}
                className={`px-3 py-1.5 rounded-lg transition flex items-center gap-1.5 ${
                  activeTab === 'incidents'
                    ? 'bg-white dark:bg-slate-800 text-slate-900 dark:text-slate-100 shadow-xs font-semibold'
                    : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-slate-200'
                }`}
              >
                <IconShield className="h-3.5 w-3.5 text-rose-500" />
                Security Incidents ({incidentsData?.total ?? 0})
              </button>
              <button
                onClick={() => setActiveTab('threat-intel')}
                className={`px-3 py-1.5 rounded-lg transition flex items-center gap-1.5 ${
                  activeTab === 'threat-intel'
                    ? 'bg-white dark:bg-slate-800 text-slate-900 dark:text-slate-100 shadow-xs font-semibold'
                    : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-slate-200'
                }`}
              >
                <IconGlobe className="h-3.5 w-3.5 text-indigo-500" />
                Threat Intelligence ({threatIntelOverview?.total_threat_actors ?? 0})
              </button>
              <button
                onClick={() => setActiveTab('quarantine-jail')}
                className={`px-3 py-1.5 rounded-lg transition flex items-center gap-1.5 ${
                  activeTab === 'quarantine-jail'
                    ? 'bg-white dark:bg-slate-800 text-slate-900 dark:text-slate-100 shadow-xs font-semibold'
                    : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-slate-200'
                }`}
              >
                <IconLock className="h-3.5 w-3.5 text-rose-500" />
                Quarantine Jail ({threatIntelOverview?.quarantined_ips_count ?? 0})
              </button>
            </div>

            <button
              onClick={() => {
                refetchIncidents();
                refetchThreatIntelOverview();
                refetchActors();
                onToast('Security intelligence dossiers refreshed');
              }}
              className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-white/5 px-3 py-1.5 text-xs font-semibold text-slate-700 dark:text-slate-200 hover:bg-slate-50 dark:hover:bg-white/10 transition shadow-xs"
            >
              <IconRefresh className={`h-3.5 w-3.5 ${isIncidentsFetching || isActorsFetching || isThreatOverviewFetching ? 'animate-spin' : ''}`} />
              Refresh
            </button>
          </div>
        </div>

        {/* Global Threat Shield KPI Summary */}
        <div className="mt-5 grid grid-cols-2 sm:grid-cols-4 gap-3 pt-4 border-t border-slate-100 dark:border-white/5 text-xs">
          <div className="rounded-xl border border-slate-100 dark:border-white/5 bg-slate-50/50 dark:bg-white/[0.02] p-3">
            <div className="text-[11px] text-slate-400 font-medium">Attack Incidents Intercepted</div>
            <div className="text-base font-bold text-slate-800 dark:text-slate-200 mt-0.5 flex items-center gap-1.5 font-mono">
              <IconShield className={`h-4 w-4 ${((incidentsData?.total ?? 0) > 0) ? 'text-rose-600 dark:text-rose-400' : 'text-emerald-500'}`} />
              {incidentsData?.total ?? 0} Dossiers
              <span className="text-[10px] font-normal text-emerald-500 font-sans">
                {((incidentsData?.total ?? 0) > 0) ? '(100% Contained)' : '(Zero Active)'}
              </span>
            </div>
          </div>

          <div className="rounded-xl border border-slate-100 dark:border-white/5 bg-slate-50/50 dark:bg-white/[0.02] p-3">
            <div className="text-[11px] text-slate-400 font-medium">Quarantined Hosts (Firewall)</div>
            <div className="text-base font-bold text-slate-800 dark:text-slate-200 mt-0.5 font-mono flex items-center gap-1.5">
              <IconLock className={`h-4 w-4 ${((threatIntelOverview?.quarantined_ips_count ?? 0) > 0) ? 'text-rose-600 dark:text-rose-400' : 'text-slate-400'}`} />
              {threatIntelOverview?.quarantined_ips_count ?? 0} Ingress IPs
            </div>
          </div>

          <div className="rounded-xl border border-slate-100 dark:border-white/5 bg-slate-50/50 dark:bg-white/[0.02] p-3">
            <div className="text-[11px] text-slate-400 font-medium">Tracked Adversary Profiles</div>
            <div className="text-base font-bold text-indigo-600 dark:text-indigo-400 mt-0.5 font-mono">
              {threatIntelOverview?.total_threat_actors ?? 0} ASN Profiles
            </div>
          </div>

          <div className="rounded-xl border border-slate-100 dark:border-white/5 bg-slate-50/50 dark:bg-white/[0.02] p-3">
            <div className="text-[11px] text-slate-400 font-medium">Automated Defense Shield</div>
            <div className="text-base font-bold text-emerald-600 dark:text-emerald-400 mt-0.5 flex items-center gap-1.5">
              <IconCheckCircle className="h-4 w-4" />
              {threatIntelOverview?.auto_quarantine_enabled ? 'Autonomous' : 'Manual Triage'}
              <span className="text-[10px] font-normal text-slate-400 font-mono">
                (&ge;{threatIntelOverview?.auto_quarantine_threshold ?? 80})
              </span>
            </div>
          </div>
        </div>
      </div>

      {/* =========================================================================
          SECTION 1: VISUAL ATTACK KILL-CHAIN INCIDENTS
         ========================================================================= */}
      {activeTab === 'incidents' && (
        isIncidentsLoading ? (
          <div className="py-20 text-center text-xs text-slate-400 space-y-3 bg-white dark:bg-[#141b29] rounded-2xl border border-slate-200 dark:border-white/10 p-8 shadow-xs">
            <IconRefresh className="h-6 w-6 animate-spin mx-auto text-indigo-500" />
            <span className="font-medium text-slate-600 dark:text-slate-300">Synchronizing live security telemetry & incident ledger...</span>
          </div>
        ) : !incidentsData?.incidents || incidentsData.incidents.length === 0 ? (
          <div className="rounded-2xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-10 sm:p-14 text-center shadow-xs space-y-6">
            <div className="mx-auto w-16 h-16 rounded-2xl bg-emerald-500/10 dark:bg-emerald-500/20 text-emerald-600 dark:text-emerald-400 flex items-center justify-center border border-emerald-500/20 shadow-xs">
              <IconShield className="h-8 w-8" />
            </div>

            <div className="max-w-xl mx-auto space-y-2">
              <h3 className="text-lg font-bold text-slate-900 dark:text-slate-100">
                Zero Security Incidents Detected
              </h3>
              <p className="text-xs text-slate-500 dark:text-slate-400 leading-relaxed">
                All ingress API gateway traffic is currently operating within nominal security parameters. AniTrack’s deep heuristic shield continuously analyzes live requests for SQL injection, path traversal, hostile vulnerability scanners, and credential brute-force attacks. When a threat signature is intercepted, the reconstructed 5-stage attack kill chain and forensic evidence dossier will immediately appear here.
              </p>
            </div>

            <div className="flex flex-wrap items-center justify-center gap-2 pt-2">
              <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full text-[11px] font-semibold bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border border-emerald-500/30">
                <IconCheckCircle className="h-3.5 w-3.5" />
                Heuristic Shield: Active
              </span>
              <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full text-[11px] font-semibold bg-indigo-500/10 text-indigo-600 dark:text-indigo-400 border border-indigo-500/30">
                <IconTarget className="h-3.5 w-3.5" />
                Threat Profiling: Armed
              </span>
              <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full text-[11px] font-semibold bg-slate-100 dark:bg-white/5 text-slate-600 dark:text-slate-400 border border-slate-200 dark:border-white/10">
                <IconLock className="h-3.5 w-3.5" />
                Autonomous Quarantine: Ready
              </span>
            </div>

            {onNavigateToTelemetry && (
              <div className="pt-2">
                <button
                  onClick={() => onNavigateToTelemetry()}
                  className="inline-flex items-center gap-2 px-4 py-2 rounded-xl bg-slate-100 hover:bg-slate-200 dark:bg-white/5 dark:hover:bg-white/10 text-slate-700 dark:text-slate-200 text-xs font-semibold transition cursor-pointer border border-slate-200 dark:border-white/10"
                >
                  <span>View Real-Time API Gateway Telemetry</span>
                  <IconArrowRight className="h-3.5 w-3.5" />
                </button>
              </div>
            )}
          </div>
        ) : (
          <div className="grid grid-cols-1 lg:grid-cols-12 gap-5 items-start">
            {/* Incident Selector Sidebar */}
            <div className="lg:col-span-4 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs space-y-3">
              <div className="flex items-center justify-between">
                <span className="text-xs font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400 flex items-center gap-1.5">
                  <IconShield className="h-3.5 w-3.5 text-rose-500" />
                  Detected Incident Dossiers
                </span>
                <span className="text-[11px] font-mono text-slate-400">
                  {incidentsData?.total ?? 0} Total
                </span>
              </div>

              <div className="space-y-1.5 max-h-[640px] overflow-y-auto pr-1">
                {incidentsData.incidents.map((inc) => {
                  const isSelected = inc.id === (activeIncident?.id || selectedIncidentId);
                  const isCritical = inc.severity === 'CRITICAL';

                  return (
                    <button
                      key={inc.id}
                      onClick={() => setSelectedIncidentId(inc.id)}
                      className={`w-full text-left p-3 rounded-xl border transition flex flex-col gap-1.5 ${
                        isSelected
                          ? 'border-rose-500/60 bg-rose-500/[0.06] shadow-xs'
                          : 'border-slate-200/80 dark:border-white/[0.06] bg-slate-50/50 dark:bg-white/[0.01] hover:border-slate-300 dark:hover:border-white/20'
                      }`}
                    >
                      <div className="flex items-center justify-between gap-1.5">
                        <span className="font-mono text-[10px] font-bold text-slate-500">
                          {inc.id}
                        </span>
                        <div className="flex items-center gap-1">
                          {inc.is_quarantined && (
                            <span className="px-1.5 py-0.2 rounded text-[9px] font-bold bg-rose-600 text-white">
                              QUARANTINED
                            </span>
                          )}
                          <span
                            className={`px-1.5 py-0.2 rounded text-[9px] font-bold ${
                              isCritical
                                ? 'bg-rose-500/10 text-rose-600 dark:text-rose-400 border border-rose-500/30'
                                : 'bg-amber-500/10 text-amber-600 dark:text-amber-400 border border-amber-500/30'
                            }`}
                          >
                            {inc.severity}
                          </span>
                        </div>
                      </div>

                      <div className="font-semibold text-xs text-slate-900 dark:text-slate-100 line-clamp-2">
                        {inc.title}
                      </div>

                      <div className="flex items-center justify-between text-[10px] text-slate-400 font-mono pt-1 border-t border-slate-100 dark:border-white/5">
                        <span>{inc.source_ip}</span>
                        <span>{formatRelativeTime(inc.detected_at)}</span>
                      </div>
                    </button>
                  );
                })}
              </div>
            </div>

            {/* Incident Kill-Chain Reconstructor Panel */}
            <div className="lg:col-span-8 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 shadow-xs space-y-5">
              {!activeIncident ? (
                <div className="py-16 text-center text-xs text-slate-400">
                  Select a security incident dossier to inspect the 5-stage attack kill chain.
                </div>
              ) : (
                <>
                {/* Incident Header & Triage Bar */}
                <div className="flex flex-col sm:flex-row sm:items-start justify-between gap-3 pb-4 border-b border-slate-100 dark:border-white/5">
                  <div className="space-y-1">
                    <div className="flex items-center gap-2 flex-wrap">
                      <span className="font-mono text-xs font-bold text-slate-400">
                        {activeIncident.id}
                      </span>
                      <span
                        className={`px-2 py-0.5 rounded text-[10px] font-bold ${
                          activeIncident.severity === 'CRITICAL'
                            ? 'bg-rose-500/10 text-rose-600 dark:text-rose-400 border border-rose-500/30'
                            : 'bg-amber-500/10 text-amber-600 dark:text-amber-400 border border-amber-500/30'
                        }`}
                      >
                        {activeIncident.severity}
                      </span>
                      <span className="px-2 py-0.5 rounded text-[10px] font-bold bg-indigo-500/10 text-indigo-600 dark:text-indigo-400 border border-indigo-500/30">
                        {activeIncident.threat_type}
                      </span>
                      {activeIncident.country_code && (
                        <CountryBadge countryCode={activeIncident.country_code} showName />
                      )}
                    </div>

                    <h2 className="text-base font-bold text-slate-900 dark:text-slate-100 mt-1">
                      {activeIncident.title}
                    </h2>

                    <p className="text-xs text-slate-500 dark:text-slate-400 mt-0.5 leading-relaxed">
                      {activeIncident.summary}
                    </p>

                    <div className="flex flex-wrap items-center gap-3 text-[11px] text-slate-500 font-mono mt-2 pt-2 border-t border-slate-100 dark:border-white/5">
                      <span>Origin: <strong>{activeIncident.source_ip}</strong></span>
                      {activeIncident.asn && <span>ASN: <strong>{activeIncident.asn}</strong></span>}
                      {activeIncident.organization && <span>Org: <strong>{activeIncident.organization}</strong></span>}
                      {activeIncident.infrastructure_type && (
                        <span className="uppercase text-[10px] px-1.5 py-0.5 rounded bg-slate-100 dark:bg-white/5 text-slate-600 dark:text-slate-400">
                          {activeIncident.infrastructure_type}
                        </span>
                      )}
                    </div>
                  </div>

                  {/* Quarantine Action Button */}
                  <div className="flex items-center gap-2 shrink-0">
                    {activeIncident.source_ip === '127.0.0.1' ||
                    activeIncident.source_ip === '::1' ||
                    activeIncident.infrastructure_type === 'LOCAL_NETWORK' ? (
                      <span className="inline-flex items-center gap-1.5 rounded-xl border border-emerald-500/30 bg-emerald-500/10 px-3.5 py-1.5 text-xs font-semibold text-emerald-600 dark:text-emerald-400">
                        <IconCheckCircle className="h-3.5 w-3.5" />
                        Protected Localhost
                      </span>
                    ) : activeIncident.is_quarantined ? (
                      <button
                        disabled={unquarantineMut.isPending}
                        onClick={() => unquarantineMut.mutate(activeIncident.source_ip)}
                        className="inline-flex items-center gap-1.5 rounded-xl border border-amber-500/40 bg-amber-500/10 px-3 py-1.5 text-xs font-semibold text-amber-600 dark:text-amber-400 hover:bg-amber-500/20 transition cursor-pointer"
                      >
                        <IconLock className="h-3.5 w-3.5" />
                        Release Host from Jail
                      </button>
                    ) : (
                      <button
                        disabled={quarantineMut.isPending}
                        onClick={() => quarantineMut.mutate(activeIncident.id)}
                        className="inline-flex items-center gap-1.5 rounded-xl bg-rose-600 hover:bg-rose-500 text-white px-3.5 py-1.5 text-xs font-semibold transition shadow-xs disabled:opacity-50 cursor-pointer"
                      >
                        <IconShield className="h-3.5 w-3.5" />
                        Quarantine Host IP ({activeIncident.source_ip})
                      </button>
                    )}
                  </div>
                </div>

                {/* Visual Attack Kill-Chain Pipeline */}
                <div className="space-y-4">
                  <div className="flex items-center justify-between text-xs font-semibold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                    <span>Reconstructed Multi-Stage Attack Kill-Chain</span>
                    <span className="text-[11px] normal-case text-emerald-500 font-bold flex items-center gap-1">
                      <IconCheckCircle className="h-3 w-3" />
                      Zero Data Leaked
                    </span>
                  </div>

                  <div className="relative pl-6 space-y-6 before:absolute before:left-2.5 before:top-3 before:bottom-3 before:w-0.5 before:bg-slate-200 dark:before:bg-white/10">
                    {activeIncident.attack_flow.map((stage) => {
                      const isBlocked = stage.status === 'BLOCKED';
                      const isContained = stage.status === 'CONTAINED';

                      const dotCls = isBlocked
                        ? 'bg-rose-500 ring-rose-500/30'
                        : isContained
                        ? 'bg-emerald-500 ring-emerald-500/30'
                        : 'bg-indigo-500 ring-indigo-500/30';

                      return (
                        <div key={stage.stage_number} className="relative">
                          {/* Timeline Node Dot */}
                          <div
                            className={`absolute -left-6 top-1.5 h-3.5 w-3.5 rounded-full ring-4 ${dotCls}`}
                          />

                          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/60 dark:bg-white/[0.02] p-4 space-y-2">
                            <div className="flex items-center justify-between gap-2">
                              <span className="text-xs font-bold text-slate-900 dark:text-slate-100">
                                {stage.title}
                              </span>

                              <span
                                className={`px-2 py-0.5 rounded text-[10px] font-bold ${
                                  isBlocked
                                    ? 'bg-rose-500/10 text-rose-600 dark:text-rose-400 border border-rose-500/20'
                                    : isContained
                                    ? 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border border-emerald-500/20'
                                    : 'bg-indigo-500/10 text-indigo-600 dark:text-indigo-400 border border-indigo-500/20'
                                }`}
                              >
                                {stage.status}
                              </span>
                            </div>

                            <p className="text-xs text-slate-600 dark:text-slate-300 leading-relaxed">
                              {stage.detail}
                            </p>

                            {/* Captured Evidence Box */}
                            {stage.evidence && (
                              <div className="mt-2 rounded-lg bg-slate-900 text-slate-200 p-2.5 font-mono text-[11px] overflow-x-auto space-y-1">
                                <div className="text-[10px] uppercase font-bold text-slate-400">
                                  Captured Technical Evidence:
                                </div>
                                <pre className="whitespace-pre-wrap break-all text-[10px] text-emerald-400">
                                  {JSON.stringify(stage.evidence, null, 2)}
                                </pre>
                              </div>
                            )}

                            <div className="text-[10px] text-slate-400 pt-1 font-mono">
                              Captured: {formatSmartDateTime(stage.timestamp, { showSeconds: true })}
                            </div>
                          </div>
                        </div>
                      );
                    })}
                  </div>
                </div>
              </>
            )}
          </div>
        </div>
      )
    )}

      {/* =========================================================================
          SECTION 2: THREAT INTELLIGENCE & ADVERSARY DOSSIERS
         ========================================================================= */}
      {activeTab === 'threat-intel' && (
        <div className="space-y-4">
          {/* Autonomous Rule Engine Configuration Card */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs flex flex-col md:flex-row md:items-center justify-between gap-4">
            <div>
              <div className="flex items-center gap-2">
                <IconShield className="h-4 w-4 text-rose-500" />
                <h3 className="text-xs font-bold uppercase tracking-wider text-slate-900 dark:text-slate-100">
                  Autonomous Ingress Quarantine Rules
                </h3>
                <span
                  className={`px-2 py-0.5 rounded text-[10px] font-bold ${
                    threatIntelOverview?.auto_quarantine_enabled
                      ? 'bg-emerald-500/10 text-emerald-600 border border-emerald-500/30'
                      : 'bg-slate-100 text-slate-500 border border-slate-200 dark:border-white/10'
                  }`}
                >
                  {threatIntelOverview?.auto_quarantine_enabled ? 'ACTIVE' : 'DISABLED'}
                </span>
              </div>
              <p className="text-xs text-slate-500 dark:text-slate-400 mt-1">
                Automatically blacklists ingress connections when behavioral heuristic threat score meets or exceeds threshold.
              </p>
            </div>

            <div className="flex flex-wrap items-center gap-2.5">
              <div className="flex items-center gap-2">
                <span className="text-xs text-slate-500">Threshold:</span>
                <input
                  type="number"
                  aria-label="Auto-quarantine heuristic threat threshold"
                  min="30"
                  max="100"
                  value={autoQuarantineThresholdInput}
                  onChange={(e) => setAutoQuarantineThresholdInput(Number(e.target.value))}
                  className="w-16 px-2 py-1 text-xs rounded border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] text-center font-mono font-bold"
                />
              </div>

              <button
                type="button"
                disabled={updateAutoQuarantineMut.isPending}
                onClick={() =>
                  updateAutoQuarantineMut.mutate({
                    enabled: Boolean(threatIntelOverview?.auto_quarantine_enabled),
                    threshold: Math.max(30, Math.min(100, Number(autoQuarantineThresholdInput) || 80)),
                  })
                }
                className="px-3 py-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 text-white text-xs font-semibold transition cursor-pointer disabled:opacity-50"
              >
                Save Threshold
              </button>

              <button
                type="button"
                disabled={updateAutoQuarantineMut.isPending}
                onClick={() =>
                  updateAutoQuarantineMut.mutate({
                    enabled: !threatIntelOverview?.auto_quarantine_enabled,
                    threshold: Math.max(30, Math.min(100, Number(autoQuarantineThresholdInput) || 80)),
                  })
                }
                className="px-3 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 text-xs font-semibold transition cursor-pointer"
              >
                {threatIntelOverview?.auto_quarantine_enabled ? 'Disable Shield' : 'Enable Shield'}
              </button>
            </div>
          </div>

          {/* Threat Intelligence Filters Bar */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-3.5 shadow-xs flex flex-wrap items-center gap-2.5">
            <div className="relative flex-1 min-w-[200px]">
              <IconSearchMinimal className="w-3.5 h-3.5 absolute left-3 top-1/2 -translate-y-1/2 text-slate-400" />
              <input
                type="text"
                aria-label="Search threat intel by IP, ASN, organization, or vector"
                value={actorSearch}
                onChange={(e) => {
                  setActorSearch(e.target.value);
                  setActorPage(1);
                }}
                placeholder="Search IP, ASN, organization, or vector..."
                className="w-full pl-8 pr-3 py-1.5 text-xs rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] text-slate-900 dark:text-slate-100 outline-none focus:border-indigo-500"
              />
            </div>
            <CustomSelect
              value={actorRiskFilter}
              onChange={(val) => {
                setActorRiskFilter(val);
                setActorPage(1);
              }}
              className="min-w-[140px]"
              options={[
                { value: 'all', label: 'All Risk Tiers' },
                { value: 'CRITICAL', label: 'Critical' },
                { value: 'HIGH', label: 'High' },
                { value: 'MEDIUM', label: 'Medium' },
                { value: 'LOW', label: 'Low' },
              ]}
            />
            <CustomSelect
              value={actorInfraFilter}
              onChange={(val) => {
                setActorInfraFilter(val);
                setActorPage(1);
              }}
              className="min-w-[165px]"
              options={[
                { value: 'all', label: 'All Infrastructure' },
                { value: 'DATACENTER_VPS', label: 'Datacenter / VPS' },
                { value: 'TOR_VPN_PROXY', label: 'Tor / VPN / Proxy' },
                { value: 'RESIDENTIAL_ISP', label: 'Residential ISP' },
              ]}
            />
            {(actorSearch || actorRiskFilter !== 'all' || actorInfraFilter !== 'all') && (
              <button
                type="button"
                onClick={() => {
                  setActorSearch('');
                  setActorRiskFilter('all');
                  setActorInfraFilter('all');
                  setActorPage(1);
                }}
                className="px-2.5 py-1.5 text-xs font-semibold rounded-lg border border-slate-200 dark:border-white/10 hover:bg-slate-100 dark:hover:bg-white/5 text-slate-600 dark:text-slate-300 transition"
              >
                Reset
              </button>
            )}
          </div>

          {/* Threat Actors Directory */}
          <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-3.5">
            {isActorsLoading ? (
              <div className="col-span-full py-16 text-center text-xs text-slate-400">
                <IconRefresh className="h-5 w-5 animate-spin mx-auto text-indigo-500 mb-2" />
                Querying adversary intelligence profiles...
              </div>
            ) : !threatActorsData?.actors || threatActorsData.actors.length === 0 ? (
              <div className="col-span-full rounded-2xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-10 text-center shadow-xs space-y-3">
                <div className="mx-auto w-12 h-12 rounded-xl bg-indigo-500/10 text-indigo-500 flex items-center justify-center border border-indigo-500/20">
                  <IconGlobe className="h-6 w-6" />
                </div>
                <h4 className="text-sm font-bold text-slate-900 dark:text-slate-100">
                  Adversary Directory Clear
                </h4>
                <p className="text-xs text-slate-500 dark:text-slate-400 max-w-md mx-auto leading-relaxed">
                  No hostile external scanning IPs, automated scraper engines, or high-risk autonomous systems (ASNs) have been detected. The gateway continuously monitors incoming traffic.
                </p>
                <div className="pt-1">
                  <span className="inline-flex items-center gap-1.5 px-3 py-1 rounded-full text-[11px] font-semibold bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border border-emerald-500/30">
                    <IconCheckCircle className="h-3 w-3" />
                    Threat Heuristic Engine Armed
                  </span>
                </div>
              </div>
            ) : (
              threatActorsData.actors.map((actor: ThreatActorItem) => (
                <div
                  key={actor.ip}
                  className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 flex flex-col justify-between gap-3 shadow-xs"
                >
                  <div className="space-y-2">
                    <div className="flex items-center justify-between">
                      <div className="flex items-center gap-1.5 font-mono font-bold text-xs text-slate-900 dark:text-slate-100">
                        <span>{actor.ip}</span>
                        {actor.country_code && <CountryBadge countryCode={actor.country_code} />}
                      </div>

                      <span
                        className={`px-2 py-0.5 rounded text-[10px] font-bold font-mono ${
                          actor.threat_score >= 80
                            ? 'bg-rose-500/10 text-rose-600 border border-rose-500/30'
                            : 'bg-amber-500/10 text-amber-600 border border-amber-500/30'
                        }`}
                      >
                        Risk {actor.threat_score}/100
                      </span>
                    </div>

                    <div className="text-[11px] text-slate-500 font-mono">
                      {actor.asn || 'AS_UNKNOWN'} &bull; {actor.organization || 'Datacenter Pool'}
                    </div>

                    <div className="flex flex-wrap gap-1">
                      <span className="px-1.5 py-0.5 rounded text-[10px] uppercase font-bold bg-slate-100 dark:bg-white/5 text-slate-600 dark:text-slate-400">
                        {actor.infrastructure_type}
                      </span>
                      {actor.is_spoofed_browser && (
                        <span className="px-1.5 py-0.5 rounded text-[10px] font-bold bg-amber-500/10 text-amber-600 border border-amber-500/20">
                          Spoofed UA
                        </span>
                      )}
                      {actor.is_quarantined && (
                        <span className="px-1.5 py-0.5 rounded text-[10px] font-bold bg-rose-600 text-white">
                          Quarantined
                        </span>
                      )}
                    </div>

                    {actor.attack_vectors && (
                      <div className="flex flex-wrap gap-1 pt-1">
                        {actor.attack_vectors.map((vec: string) => (
                          <span
                            key={vec}
                            className="px-1.5 py-0.5 rounded text-[9px] font-mono bg-rose-500/10 text-rose-600 border border-rose-500/20 font-bold"
                          >
                            {vec}
                          </span>
                        ))}
                      </div>
                    )}
                  </div>

                  <div className="pt-2 border-t border-slate-100 dark:border-white/5 flex items-center justify-between">
                    <span className="text-[10px] text-slate-400 font-mono">
                      {actor.total_queries} queries &bull; {actor.total_incidents} incidents
                    </span>

                    {actor.ip === '127.0.0.1' ||
                    actor.ip === '::1' ||
                    actor.infrastructure_type === 'LOCAL_NETWORK' ? (
                      <span className="text-[10px] font-bold text-emerald-600 dark:text-emerald-400 bg-emerald-500/10 border border-emerald-500/20 px-2 py-0.5 rounded">
                        Protected Host
                      </span>
                    ) : actor.is_quarantined ? (
                      <button
                        onClick={() => unquarantineMut.mutate(actor.ip)}
                        className="text-[11px] text-amber-600 dark:text-amber-400 font-semibold hover:underline cursor-pointer"
                      >
                        Release IP
                      </button>
                    ) : (
                      <button
                        onClick={() =>
                          quarantineIpMut.mutate({
                            ip: actor.ip,
                            reason: 'Manual quarantine from Threat Intel Directory',
                          })
                        }
                        className="text-[11px] text-rose-600 font-semibold hover:underline cursor-pointer"
                      >
                        Quarantine Host
                      </button>
                    )}
                  </div>
                </div>
              ))
            )}
          </div>

          {/* Threat Actors Pagination */}
          {threatActorsData && threatActorsData.total > 24 && (
            <div className="flex items-center justify-between rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] px-4 py-2.5 text-xs text-slate-500">
              <span>
                Page <span className="font-semibold text-slate-900 dark:text-slate-100">{actorPage}</span> of{' '}
                <span className="font-semibold text-slate-900 dark:text-slate-100">
                  {Math.max(1, Math.ceil(threatActorsData.total / 24))}
                </span>{' '}
                ({threatActorsData.total} actors)
              </span>
              <div className="flex items-center gap-1.5">
                <button
                  type="button"
                  disabled={actorPage <= 1}
                  onClick={() => setActorPage((p) => Math.max(1, p - 1))}
                  className="inline-flex items-center gap-1 px-2.5 py-1 rounded-lg border border-slate-200 dark:border-white/10 hover:bg-slate-100 dark:hover:bg-white/5 disabled:opacity-40 disabled:cursor-not-allowed transition"
                >
                  <IconChevronLeft className="h-3.5 w-3.5" />
                  Prev
                </button>
                <button
                  type="button"
                  disabled={actorPage >= Math.ceil(threatActorsData.total / 24)}
                  onClick={() => setActorPage((p) => p + 1)}
                  className="inline-flex items-center gap-1 px-2.5 py-1 rounded-lg border border-slate-200 dark:border-white/10 hover:bg-slate-100 dark:hover:bg-white/5 disabled:opacity-40 disabled:cursor-not-allowed transition"
                >
                  Next
                  <IconChevronRight className="h-3.5 w-3.5" />
                </button>
              </div>
            </div>
          )}
        </div>
      )}

      {/* =========================================================================
          SECTION 3: QUARANTINE JAIL (ACTIVE FIREWALL BLACKLIST)
         ========================================================================= */}
      {activeTab === 'quarantine-jail' && (
        <div className="space-y-4">
          {/* Manual Quarantine Ingress Host Card */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs space-y-3">
            <h3 className="text-xs font-bold uppercase tracking-wider text-slate-900 dark:text-slate-100 flex items-center gap-1.5">
              <IconLock className="h-4 w-4 text-rose-500" />
              Manual Quarantine Ingress Injection
            </h3>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              Instantly blacklist an IP address or hostile scanner origin. All incoming requests from this address are rejected with HTTP 403 Forbidden.
            </p>

            <div className="flex flex-col sm:flex-row gap-2 pt-1">
              <input
                type="text"
                aria-label="Manual quarantine IP address"
                placeholder="IP address (e.g. 198.51.100.42)..."
                value={manualQuarantineIp}
                onChange={(e) => setManualQuarantineIp(e.target.value)}
                className="flex-1 px-3 py-1.5 text-xs rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] font-mono outline-none focus:border-rose-500"
              />
              <input
                type="text"
                aria-label="Manual quarantine reason"
                placeholder="Quarantine reason..."
                value={manualQuarantineReason}
                onChange={(e) => setManualQuarantineReason(e.target.value)}
                className="flex-1 px-3 py-1.5 text-xs rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] outline-none focus:border-rose-500"
              />
              <button
                disabled={!manualQuarantineIp.trim() || quarantineIpMut.isPending}
                onClick={() => {
                  const targetIp = manualQuarantineIp.trim();
                  if (
                    ['127.0.0.1', '::1', 'localhost'].includes(targetIp) ||
                    targetIp.startsWith('127.') ||
                    targetIp.startsWith('192.168.') ||
                    targetIp.startsWith('10.')
                  ) {
                    onToast('Cannot quarantine local loopback or private network IP addresses.', 'err');
                    return;
                  }
                  quarantineIpMut.mutate({
                    ip: targetIp,
                    reason: manualQuarantineReason.trim() || 'Manual administrator blacklist',
                  });
                }}
                className="px-4 py-1.5 rounded-lg bg-rose-600 hover:bg-rose-500 text-white text-xs font-semibold transition disabled:opacity-50 cursor-pointer shrink-0"
              >
                Blacklist Ingress Host
              </button>
            </div>
          </div>

          {/* Active Quarantined Hosts List */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs space-y-3">
            <div className="flex items-center justify-between">
              <span className="text-xs font-bold uppercase tracking-wider text-slate-700 dark:text-slate-300">
                Active Defensive Jail ({threatIntelOverview?.quarantined_ips_count ?? 0} Hosts)
              </span>
              <span className="text-[11px] font-mono text-emerald-500 font-semibold">
                Firewall Circuit Enforced
              </span>
            </div>

            <div className="space-y-2">
              {isQuarantinedLoading ? (
                <div className="py-10 text-center text-xs text-slate-400">
                  <IconRefresh className="h-5 w-5 animate-spin mx-auto text-rose-500 mb-2" />
                  Loading active quarantine jail...
                </div>
              ) : (!quarantinedActorsData?.actors || quarantinedActorsData.actors.length === 0) ? (
                <div className="rounded-xl border border-slate-200/80 dark:border-white/[0.06] bg-slate-50/50 dark:bg-white/[0.01] p-10 text-center space-y-3">
                  <div className="mx-auto w-12 h-12 rounded-xl bg-slate-100 dark:bg-white/5 text-slate-400 flex items-center justify-center border border-slate-200 dark:border-white/10">
                    <IconLock className="h-6 w-6" />
                  </div>
                  <h4 className="text-sm font-bold text-slate-900 dark:text-slate-100">
                    Ingress Quarantine Jail is Clear
                  </h4>
                  <p className="text-xs text-slate-500 dark:text-slate-400 max-w-md mx-auto leading-relaxed">
                    No client IP addresses or autonomous network ranges are currently blacklisted at the gateway level. Use the manual form above to preemptively ban hostile origins, or enable Autonomous Shield to isolate high-risk attackers automatically.
                  </p>
                </div>
              ) : (
                quarantinedActorsData.actors.map((act: ThreatActorItem) => (
                    <div
                      key={act.ip}
                      className="p-3 rounded-lg border border-rose-500/20 bg-rose-500/[0.03] flex items-center justify-between gap-3 text-xs"
                    >
                      <div className="flex items-center gap-2">
                        <IconLock className="h-4 w-4 text-rose-500 shrink-0" />
                        <div>
                          <div className="font-mono font-bold text-slate-900 dark:text-slate-100 flex items-center gap-1.5">
                            <span>{act.ip}</span>
                            {act.country_code && <CountryBadge countryCode={act.country_code} />}
                          </div>
                          <p className="text-[11px] text-slate-400 font-mono">
                            {act.asn} &bull; {act.organization} &bull; Score: {act.threat_score}/100
                          </p>
                        </div>
                      </div>

                      <button
                        onClick={() => unquarantineMut.mutate(act.ip)}
                        disabled={unquarantineMut.isPending}
                        className="px-3 py-1 rounded border border-slate-200 dark:border-white/10 hover:bg-slate-100 dark:hover:bg-white/10 text-xs font-semibold text-slate-700 dark:text-slate-200 transition cursor-pointer"
                      >
                        Release
                      </button>
                    </div>
                  ))
              )}
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
