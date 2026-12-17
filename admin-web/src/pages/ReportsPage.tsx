import React, { useId, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { useQuery, useMutation, useQueryClient } from '@tanstack/react-query';
import { useDialogAccessibility } from '../hooks/useDialogAccessibility';
import { adminApi } from '../lib/api';
import { extractErrorMessage } from '../lib/errorUtils';
import type { AdminUserReportItem } from '../types/admin';
import type { NavSection } from '../components/CommandPalette';
import { ErrorStateCard } from '../components/ErrorStateCard';
import { CustomSelect } from '../components/CustomDropdown';
import {
  IconFlag,
  IconCheckCircle,
  IconClock,
  IconRefresh,
  IconSearchMinimal,
  IconX,
  IconCheck,
  IconChevronLeft,
  IconChevronRight,
} from '../components/MinimalistIcons';

interface ReportsPageProps {
  onToast: (msg: string, tone: 'ok' | 'err') => void;
  onNavigate?: (tab: NavSection) => void;
  onInspectAnime?: (animeId: number) => void;
}

export const ReportsPage: React.FC<ReportsPageProps> = ({ onToast, onNavigate, onInspectAnime }) => {
  const queryClient = useQueryClient();
  const [categoryFilter, setCategoryFilter] = useState<string>('');
  const [statusFilter, setStatusFilter] = useState<string>('');
  const [severityFilter, setSeverityFilter] = useState<string>('');
  const [searchQuery, setSearchQuery] = useState<string>('');
  const [page, setPage] = useState<number>(1);
  const [selectedReport, setSelectedReport] = useState<AdminUserReportItem | null>(null);
  const drawerRef = useRef<HTMLDivElement>(null);
  const drawerTitleId = useId();
  const resSummaryId = useId();
  const adminNotesId = useId();
  useDialogAccessibility({
    isOpen: Boolean(selectedReport),
    onClose: () => setSelectedReport(null),
    containerRef: drawerRef,
  });

  // Resolution form state for drawer
  const [editStatus, setEditStatus] = useState<string>('');
  const [editSeverity, setEditSeverity] = useState<string>('');
  const [adminNotes, setAdminNotes] = useState<string>('');
  const [resolutionSummary, setResolutionSummary] = useState<string>('');

  const { data, isLoading, isError, refetch } = useQuery({
    queryKey: ['admin_reports', categoryFilter, statusFilter, severityFilter, searchQuery, page],
    queryFn: () =>
      adminApi.listReports({
        category: categoryFilter || undefined,
        status: statusFilter || undefined,
        severity: severityFilter || undefined,
        search: searchQuery || undefined,
        page,
        per_page: 20,
      }),
  });

  const updateMutation = useMutation({
    mutationFn: ({
      reportId,
      status,
      severity,
      notes,
      summary,
    }: {
      reportId: number;
      status: string;
      severity: string;
      notes: string;
      summary: string;
    }) =>
      adminApi.updateReport(reportId, {
        status: status || undefined,
        severity: severity || undefined,
        admin_notes: notes || undefined,
        resolution_summary: summary || undefined,
      }),
    onSuccess: (updated) => {
      onToast(`Ticket ${updated.ticket_id} updated to ${updated.status}`, 'ok');
      queryClient.invalidateQueries({ queryKey: ['admin_reports'] });
      setSelectedReport(updated);
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to update report ticket.'), 'err');
    },
  });

  const handleOpenDrawer = (report: AdminUserReportItem) => {
    setSelectedReport(report);
    setEditStatus(report.status);
    setEditSeverity(report.severity);
    setAdminNotes(report.admin_notes || '');
    setResolutionSummary(report.resolution_summary || '');
  };

  const handleSaveResolution = () => {
    if (!selectedReport) return;
    updateMutation.mutate({
      reportId: selectedReport.id,
      status: editStatus,
      severity: editSeverity,
      notes: adminNotes,
      summary: resolutionSummary,
    });
  };

  const getCategoryBadgeClass = (cat: string) => {
    switch (cat) {
      case 'ui_ux':
        return 'bg-purple-500/10 text-purple-600 dark:text-purple-400 border-purple-500/20';
      case 'data_error':
        return 'bg-blue-500/10 text-blue-600 dark:text-blue-400 border-blue-500/20';
      case 'bug':
        return 'bg-rose-500/10 text-rose-600 dark:text-rose-400 border-rose-500/20';
      case 'content_violation':
        return 'bg-amber-500/10 text-amber-600 dark:text-amber-400 border-amber-500/20';
      case 'feature_request':
        return 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border-emerald-500/20';
      default:
        return 'bg-zinc-500/10 text-zinc-600 dark:text-zinc-400 border-zinc-500/20';
    }
  };

  const getStatusBadgeClass = (st: string) => {
    switch (st) {
      case 'resolved':
        return 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border-emerald-500/20';
      case 'investigating':
      case 'in_review':
        return 'bg-amber-500/10 text-amber-600 dark:text-amber-400 border-amber-500/20';
      case 'rejected':
      case 'duplicate':
        return 'bg-zinc-500/10 text-zinc-500 dark:text-zinc-400 border-zinc-500/20';
      case 'open':
      default:
        return 'bg-blue-500/10 text-blue-600 dark:text-blue-400 border-blue-500/20';
    }
  };

  const getSeverityBadgeClass = (sev: string) => {
    switch (sev) {
      case 'critical':
        return 'bg-red-500/20 text-red-700 dark:text-red-300 font-bold border-red-500/30';
      case 'high':
        return 'bg-orange-500/15 text-orange-600 dark:text-orange-400 border-orange-500/30';
      case 'medium':
        return 'bg-amber-500/10 text-amber-600 dark:text-amber-400 border-amber-500/20';
      case 'low':
      default:
        return 'bg-zinc-500/10 text-zinc-500 dark:text-zinc-400 border-zinc-500/20';
    }
  };

  return (
    <div className="space-y-6">
      {/* Header & Stats Cards */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-4">
        <div>
          <h1 className="text-xl font-bold tracking-tight text-zinc-900 dark:text-zinc-100 flex items-center gap-2">
            <IconFlag className="w-5 h-5 text-indigo-600 dark:text-indigo-400" />
            Issue & Feedback Reports
          </h1>
          <p className="text-xs text-zinc-500 dark:text-zinc-400 mt-1">
            Track user bug reports, UI/UX glitches, data corrections, and moderation tickets
          </p>
        </div>
        <button
          onClick={() => refetch()}
          className="inline-flex items-center gap-1.5 px-3 py-1.5 text-xs font-medium rounded-lg border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-900 text-zinc-700 dark:text-zinc-300 hover:bg-zinc-50 dark:hover:bg-zinc-800/80 transition shadow-sm"
        >
          <IconRefresh className="w-3.5 h-3.5" />
          Refresh
        </button>
      </div>

      {/* Aggregate Metrics */}
      <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
        <div className="p-4 rounded-xl border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-900/60 shadow-sm">
          <div className="text-xs font-medium text-zinc-500 dark:text-zinc-400">Total Reports</div>
          <div className="text-2xl font-bold text-zinc-900 dark:text-zinc-100 mt-1">
            {data?.total ?? 0}
          </div>
        </div>
        <div className="p-4 rounded-xl border border-blue-200 dark:border-blue-900/40 bg-blue-50/30 dark:bg-blue-950/20 shadow-sm">
          <div className="text-xs font-medium text-blue-600 dark:text-blue-400 flex items-center gap-1">
            <IconClock className="w-3.5 h-3.5" />
            Open Tickets
          </div>
          <div className="text-2xl font-bold text-blue-700 dark:text-blue-300 mt-1">
            {data?.open_count ?? 0}
          </div>
        </div>
        <div className="p-4 rounded-xl border border-amber-200 dark:border-amber-900/40 bg-amber-50/30 dark:bg-amber-950/20 shadow-sm">
          <div className="text-xs font-medium text-amber-600 dark:text-amber-400">
            Investigating
          </div>
          <div className="text-2xl font-bold text-amber-700 dark:text-amber-300 mt-1">
            {data?.investigating_count ?? 0}
          </div>
        </div>
        <div className="p-4 rounded-xl border border-emerald-200 dark:border-emerald-900/40 bg-emerald-50/30 dark:bg-emerald-950/20 shadow-sm">
          <div className="text-xs font-medium text-emerald-600 dark:text-emerald-400 flex items-center gap-1">
            <IconCheckCircle className="w-3.5 h-3.5" />
            Resolved
          </div>
          <div className="text-2xl font-bold text-emerald-700 dark:text-emerald-300 mt-1">
            {data?.resolved_count ?? 0}
          </div>
        </div>
      </div>

      {/* Filter Bar */}
      <div className="p-3.5 rounded-xl border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-900/60 shadow-sm flex flex-wrap items-center gap-3">
        {/* Search Input */}
        <div className="relative flex-1 min-w-[200px]">
          <IconSearchMinimal className="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-zinc-400" />
          <input
            type="text"
            aria-label="Search reports by ticket ID, title, or keywords"
            placeholder="Search ticket ID, title, keywords..."
            value={searchQuery}
            onChange={(e) => {
              setSearchQuery(e.target.value);
              setPage(1);
            }}
            className="w-full pl-9 pr-3 py-1.5 text-xs rounded-lg border border-zinc-200 dark:border-zinc-800 bg-zinc-50 dark:bg-zinc-800 text-zinc-900 dark:text-zinc-100 focus:outline-none focus:ring-1 focus:ring-indigo-500"
          />
        </div>

        {/* Category Filter */}
        <CustomSelect
          value={categoryFilter}
          onChange={(val) => {
            setCategoryFilter(val);
            setPage(1);
          }}
          className="min-w-[160px]"
          ariaLabel="Category filter"
          options={[
            { value: '', label: 'All Categories' },
            { value: 'ui_ux', label: 'UI / UX Glitches' },
            { value: 'data_error', label: 'Data Correction' },
            { value: 'bug', label: 'App Bugs / Crashes' },
            { value: 'content_violation', label: 'Moderation' },
            { value: 'feature_request', label: 'Suggestions' },
          ]}
        />

        {/* Status Filter */}
        <CustomSelect
          value={statusFilter}
          onChange={(val) => {
            setStatusFilter(val);
            setPage(1);
          }}
          className="min-w-[165px]"
          ariaLabel="Status filter"
          options={[
            { value: '', label: 'All Statuses' },
            { value: 'open', label: 'Open' },
            { value: 'investigating', label: 'Investigating / In Review' },
            { value: 'resolved', label: 'Resolved' },
            { value: 'duplicate', label: 'Duplicate' },
            { value: 'rejected', label: 'Rejected' },
          ]}
        />

        {/* Severity Filter */}
        <CustomSelect
          value={severityFilter}
          onChange={(val) => {
            setSeverityFilter(val);
            setPage(1);
          }}
          className="min-w-[140px]"
          ariaLabel="Severity filter"
          options={[
            { value: '', label: 'All Severities' },
            { value: 'critical', label: 'Critical' },
            { value: 'high', label: 'High' },
            { value: 'medium', label: 'Medium' },
            { value: 'low', label: 'Low' },
          ]}
        />
      </div>

      {/* Reports Table */}
      <div className="rounded-xl border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-900 shadow-sm overflow-hidden">
        <div tabIndex={0} role="region" aria-label="Incident reports table" className="overflow-x-auto focus:outline-none focus:ring-1 focus:ring-orange-500/50">
          <table className="w-full text-left text-xs">
            <thead className="bg-zinc-50 dark:bg-zinc-800/60 border-b border-zinc-200 dark:border-zinc-800 text-zinc-500 dark:text-zinc-400 font-semibold">
              <tr>
                <th className="py-3 px-4">Ticket ID</th>
                <th className="py-3 px-4">Category</th>
                <th className="py-3 px-4">Severity</th>
                <th className="py-3 px-4">Title & Context</th>
                <th className="py-3 px-4">Platform</th>
                <th className="py-3 px-4">Status</th>
                <th className="py-3 px-4">Submitted</th>
                <th className="py-3 px-4 text-right">Action</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-zinc-200 dark:divide-zinc-800 text-zinc-800 dark:text-zinc-200">
              {isError ? (
                <tr>
                  <td colSpan={8} className="p-6">
                    <ErrorStateCard
                      title="Issue Reports Unavailable"
                      message="Failed to load user reports and diagnostic tickets from the server."
                      onRetry={() => refetch()}
                    />
                  </td>
                </tr>
              ) : isLoading ? (
                <tr>
                  <td colSpan={8} className="py-12 text-center text-zinc-400">
                    Loading reports...
                  </td>
                </tr>
              ) : data?.items.length === 0 ? (
                <tr>
                  <td colSpan={8} className="py-12 text-center text-zinc-400">
                    No issue reports match the selected filters.
                  </td>
                </tr>
              ) : (
                data?.items.map((report) => (
                  <tr
                    key={report.id}
                    className="hover:bg-zinc-50 dark:hover:bg-zinc-800/40 transition"
                  >
                    <td className="py-3 px-4 font-mono font-medium text-indigo-600 dark:text-indigo-400">
                      <button
                        type="button"
                        onClick={() => handleOpenDrawer(report)}
                        className="hover:underline focus:underline text-left font-mono cursor-pointer"
                      >
                        {report.ticket_id}
                      </button>
                    </td>
                    <td className="py-3 px-4">
                      <span
                        className={`inline-block px-2 py-0.5 rounded text-[11px] font-medium border ${getCategoryBadgeClass(
                          report.category
                        )}`}
                      >
                        {report.category.replace('_', ' ').toUpperCase()}
                      </span>
                    </td>
                    <td className="py-3 px-4">
                      <span
                        className={`inline-block px-2 py-0.5 rounded text-[11px] font-medium border ${getSeverityBadgeClass(
                          report.severity
                        )}`}
                      >
                        {report.severity.toUpperCase()}
                      </span>
                    </td>
                    <td className="py-3 px-4 max-w-xs truncate">
                      <div className="font-medium text-zinc-900 dark:text-zinc-100 truncate">
                        {report.title}
                      </div>
                      {report.reporter_email && (
                        <div className="text-[10px] text-zinc-400 truncate">
                          {report.reporter_email}
                        </div>
                      )}
                    </td>
                    <td className="py-3 px-4 text-zinc-500 dark:text-zinc-400">
                      {report.platform}
                    </td>
                    <td className="py-3 px-4">
                      <span
                        className={`inline-block px-2 py-0.5 rounded text-[11px] font-medium border ${getStatusBadgeClass(
                          report.status
                        )}`}
                      >
                        {report.status.replace('_', ' ').toUpperCase()}
                      </span>
                    </td>
                    <td className="py-3 px-4 text-zinc-400 whitespace-nowrap text-[11px]">
                      {new Date(report.created_at).toLocaleDateString()}
                    </td>
                    <td className="py-3 px-4 text-right">
                      <button
                        onClick={(e) => {
                          e.stopPropagation();
                          handleOpenDrawer(report);
                        }}
                        className="px-2.5 py-1 text-xs font-medium rounded border border-zinc-200 dark:border-zinc-700 hover:bg-zinc-100 dark:hover:bg-zinc-800 transition"
                      >
                        Inspect
                      </button>
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>

        {/* Pagination Controls */}
        {data && (() => {
          const totalPages = Math.max(1, Math.ceil(data.total / Math.max(1, data.per_page || 20)));
          if (totalPages <= 1 && page <= 1) return null;
          return (
            <div className="px-4 py-3 border-t border-zinc-200 dark:border-zinc-800 flex items-center justify-between text-xs text-zinc-500 dark:text-zinc-400">
              <div>
                Page <span className="font-semibold text-zinc-900 dark:text-zinc-100">{data.page}</span> of{' '}
                <span className="font-semibold text-zinc-900 dark:text-zinc-100">{totalPages}</span> ({data.total} tickets)
              </div>
              <div className="flex items-center gap-1.5">
                <button
                  type="button"
                  disabled={page <= 1}
                  onClick={() => setPage((p) => Math.max(1, p - 1))}
                  className="inline-flex items-center gap-1 px-2.5 py-1 rounded-lg border border-zinc-200 dark:border-zinc-700 hover:bg-zinc-100 dark:hover:bg-zinc-800 disabled:opacity-40 disabled:cursor-not-allowed transition"
                >
                  <IconChevronLeft className="w-3.5 h-3.5" />
                  Prev
                </button>
                <button
                  type="button"
                  disabled={page >= totalPages}
                  onClick={() => setPage((p) => p + 1)}
                  className="inline-flex items-center gap-1 px-2.5 py-1 rounded-lg border border-zinc-200 dark:border-zinc-700 hover:bg-zinc-100 dark:hover:bg-zinc-800 disabled:opacity-40 disabled:cursor-not-allowed transition"
                >
                  Next
                  <IconChevronRight className="w-3.5 h-3.5" />
                </button>
              </div>
            </div>
          );
        })()}
      </div>

      {/* Report Inspector Drawer */}
      {selectedReport && createPortal(
        <div
          ref={drawerRef}
          role="dialog"
          aria-modal="true"
          aria-labelledby={drawerTitleId}
          tabIndex={-1}
          className="fixed inset-0 z-50 flex justify-end bg-black/40 backdrop-blur-sm transition-opacity"
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setSelectedReport(null);
          }}
        >
          <div className="glass-surface-overlay w-full max-w-xl h-full border-l border-slate-200/80 dark:border-white/10 flex flex-col overflow-hidden animate-in slide-in-from-right duration-200">
            {/* Drawer Header */}
            <div className="p-4 border-b border-zinc-200 dark:border-zinc-800 flex items-center justify-between bg-zinc-50 dark:bg-zinc-800/40">
              <div>
                <div className="text-xs font-mono font-bold text-indigo-600 dark:text-indigo-400">
                  {selectedReport.ticket_id}
                </div>
                <h2 id={drawerTitleId} className="text-sm font-bold text-zinc-900 dark:text-zinc-100 mt-0.5">
                  {selectedReport.title}
                </h2>
              </div>
              <button
                type="button"
                aria-label="Close report inspector"
                onClick={() => setSelectedReport(null)}
                className="p-1 rounded-lg hover:bg-zinc-200 dark:hover:bg-zinc-800 transition text-zinc-500"
              >
                <IconX className="w-5 h-5" />
              </button>
            </div>

            {/* Drawer Body */}
            <div className="flex-1 overflow-y-auto p-5 space-y-5 text-xs">
              {/* Classification Pills */}
              <div className="flex flex-wrap items-center gap-2">
                <span
                  className={`px-2 py-0.5 rounded text-xs font-semibold border ${getCategoryBadgeClass(
                    selectedReport.category
                  )}`}
                >
                  {selectedReport.category.replace('_', ' ').toUpperCase()}
                </span>
                <span
                  className={`px-2 py-0.5 rounded text-xs font-semibold border ${getSeverityBadgeClass(
                    selectedReport.severity
                  )}`}
                >
                  {selectedReport.severity.toUpperCase()}
                </span>
                <span
                  className={`px-2 py-0.5 rounded text-xs font-semibold border ${getStatusBadgeClass(
                    selectedReport.status
                  )}`}
                >
                  {selectedReport.status.replace('_', ' ').toUpperCase()}
                </span>
              </div>

              {/* Description */}
              <div>
                <div className="font-semibold text-zinc-700 dark:text-zinc-300 mb-1">
                  Description
                </div>
                <div className="p-3 rounded-lg bg-zinc-50 dark:bg-zinc-800/60 border border-zinc-200 dark:border-zinc-800 text-zinc-800 dark:text-zinc-200 whitespace-pre-wrap leading-relaxed">
                  {selectedReport.description}
                </div>
              </div>

              {/* Steps to Reproduce */}
              {selectedReport.steps_to_reproduce && (
                <div>
                  <div className="font-semibold text-zinc-700 dark:text-zinc-300 mb-1">
                    Steps to Reproduce
                  </div>
                  <div className="p-3 rounded-lg bg-zinc-50 dark:bg-zinc-800/60 border border-zinc-200 dark:border-zinc-800 text-zinc-800 dark:text-zinc-200 whitespace-pre-wrap">
                    {selectedReport.steps_to_reproduce}
                  </div>
                </div>
              )}

              {/* Screenshot Attachment */}
              {selectedReport.screenshot_url && (
                <div>
                  <div className="font-semibold text-zinc-700 dark:text-zinc-300 mb-1">
                    Attached Screenshot
                  </div>
                  <div className="rounded-lg border border-zinc-200 dark:border-zinc-800 overflow-hidden bg-zinc-950">
                    <img
                      src={selectedReport.screenshot_url}
                      alt="Report screenshot"
                      className="w-full max-h-72 object-contain"
                    />
                  </div>
                </div>
              )}

              {/* Environment Diagnostics */}
              <div>
                <div className="font-semibold text-zinc-700 dark:text-zinc-300 mb-1">
                  Environment Diagnostics
                </div>
                <div className="p-3 rounded-lg bg-zinc-50 dark:bg-zinc-800/60 border border-zinc-200 dark:border-zinc-800 space-y-1 font-mono text-[11px] text-zinc-600 dark:text-zinc-300">
                  <div>Platform: {selectedReport.platform} ({selectedReport.os_version || 'N/A'})</div>
                  <div>App Version: v{selectedReport.app_version}</div>
                  <div>Resolution: {selectedReport.screen_resolution || 'N/A'}</div>
                  {selectedReport.active_route && (
                    <div>Active Route: {selectedReport.active_route}</div>
                  )}
                  {selectedReport.target_id && (
                    <div className="flex items-center justify-between">
                      <div>Target: {selectedReport.target_type}:{selectedReport.target_id}</div>
                      {selectedReport.target_type === 'anime' && (
                        <button
                          type="button"
                          onClick={() => {
                            const numericId = Number(selectedReport.target_id);
                            if (onInspectAnime && !Number.isNaN(numericId) && numericId > 0) {
                              setSelectedReport(null);
                              onInspectAnime(numericId);
                            } else if (onNavigate) {
                              setSelectedReport(null);
                              onNavigate('catalog');
                            }
                          }}
                          className="text-orange-500 hover:underline font-semibold cursor-pointer"
                        >
                          {onInspectAnime && !Number.isNaN(Number(selectedReport.target_id))
                            ? 'Inspect Target Anime →'
                            : 'View Catalog →'}
                        </button>
                      )}
                    </div>
                  )}
                  {selectedReport.reporter_id && onNavigate && (
                    <div className="flex items-center justify-between pt-1 border-t border-zinc-200/50 dark:border-zinc-800/50">
                      <div>Reporter: #{selectedReport.reporter_id} {selectedReport.reporter_email ? `(${selectedReport.reporter_email})` : ''}</div>
                      <button
                        type="button"
                        onClick={() => onNavigate('user-analytics')}
                        className="text-orange-500 hover:underline font-semibold cursor-pointer"
                      >
                        Inspect User Telemetry &rarr;
                      </button>
                    </div>
                  )}
                </div>
              </div>

              {/* Moderation & Resolution Form */}
              <div className="pt-3 border-t border-zinc-200 dark:border-zinc-800 space-y-3">
                <div className="font-bold text-zinc-900 dark:text-zinc-100">
                  Staff Resolution & Status
                </div>
                <div className="grid grid-cols-2 gap-3">
                  <div>
                    <label className="block text-[11px] font-medium text-zinc-600 dark:text-zinc-400 mb-1">
                      Update Status
                    </label>
                    <CustomSelect
                      value={editStatus}
                      onChange={setEditStatus}
                      className="w-full"
                      size="md"
                      options={[
                        { value: 'open', label: 'Open' },
                        { value: 'investigating', label: 'Investigating' },
                        { value: 'in_review', label: 'In Review' },
                        { value: 'resolved', label: 'Resolved' },
                        { value: 'duplicate', label: 'Duplicate' },
                        { value: 'rejected', label: 'Rejected' },
                      ]}
                    />
                  </div>
                  <div>
                    <label className="block text-[11px] font-medium text-zinc-600 dark:text-zinc-400 mb-1">
                      Severity Tier
                    </label>
                    <CustomSelect
                      value={editSeverity}
                      onChange={setEditSeverity}
                      className="w-full"
                      size="md"
                      options={[
                        { value: 'low', label: 'Low' },
                        { value: 'medium', label: 'Medium' },
                        { value: 'high', label: 'High' },
                        { value: 'critical', label: 'Critical' },
                      ]}
                    />
                  </div>
                </div>

                <div>
                  <label htmlFor={resSummaryId} className="block text-[11px] font-medium text-zinc-600 dark:text-zinc-400 mb-1">
                    Resolution Summary (Visible to user)
                  </label>
                  <input
                    id={resSummaryId}
                    type="text"
                    placeholder="e.g. Fixed in release v0.1.0 with updated metadata"
                    value={resolutionSummary}
                    onChange={(e) => setResolutionSummary(e.target.value)}
                    className="w-full px-2.5 py-1.5 text-xs rounded-lg border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-800 text-zinc-900 dark:text-zinc-100"
                  />
                </div>

                <div>
                  <label htmlFor={adminNotesId} className="block text-[11px] font-medium text-zinc-600 dark:text-zinc-400 mb-1">
                    Internal Staff Notes
                  </label>
                  <textarea
                    id={adminNotesId}
                    rows={2}
                    placeholder="Internal developer notes regarding root cause or fix"
                    value={adminNotes}
                    onChange={(e) => setAdminNotes(e.target.value)}
                    className="w-full px-2.5 py-1.5 text-xs rounded-lg border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-800 text-zinc-900 dark:text-zinc-100"
                  />
                </div>
              </div>
            </div>

            {/* Drawer Footer */}
            <div className="p-4 border-t border-zinc-200 dark:border-zinc-800 bg-zinc-50 dark:bg-zinc-800/40 flex items-center justify-end gap-3">
              <button
                onClick={() => setSelectedReport(null)}
                className="px-3 py-1.5 text-xs font-medium rounded-lg border border-zinc-200 dark:border-zinc-700 hover:bg-zinc-100 dark:hover:bg-zinc-800 transition"
              >
                Close
              </button>
              <button
                onClick={handleSaveResolution}
                disabled={updateMutation.isPending}
                className="inline-flex items-center gap-1.5 px-4 py-1.5 text-xs font-medium rounded-lg bg-indigo-600 hover:bg-indigo-500 text-white transition shadow-sm"
              >
                <IconCheck className="w-3.5 h-3.5" />
                {updateMutation.isPending ? 'Saving...' : 'Save Changes'}
              </button>
            </div>
          </div>
        </div>,
        document.body
      )}
    </div>
  );
};
