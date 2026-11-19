import React, { useState } from 'react';
import {
  IconRoute,
  IconClock,
  IconDevice,
  IconBug,
  IconChevronLeft,
  IconChevronRight,
  IconUsers,
} from '../MinimalistIcons';
import type { SessionExplorerResponse, SessionExplorerItem } from '../../types/admin';

interface SessionExplorerPanelProps {
  sessionsData?: SessionExplorerResponse;
  isLoading: boolean;
  page: number;
  onPageChange: (newPage: number) => void;
}

export const SessionExplorerPanel: React.FC<SessionExplorerPanelProps> = ({
  sessionsData,
  isLoading,
  page,
  onPageChange,
}) => {
  const [selectedSession, setSelectedSession] = useState<SessionExplorerItem | null>(null);

  if (isLoading) {
    return (
      <div className="flex h-64 items-center justify-center text-xs text-slate-400">
        Reconstructing pseudonymous session flows...
      </div>
    );
  }

  if (!sessionsData || sessionsData.sessions.length === 0) {
    return (
      <div className="flex h-64 items-center justify-center text-xs text-slate-400">
        No active user sessions recorded in this window.
      </div>
    );
  }

  const totalPages = Math.max(1, Math.ceil(sessionsData.total_sessions / sessionsData.per_page));

  return (
    <div className="space-y-6">
      {/* Session Explorer Header */}
      <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white dark:bg-[#141b29] p-5 shadow-xs">
        <div>
          <div className="flex items-center gap-2">
            <IconRoute size={18} className="text-orange-500" />
            <h3 className="text-sm font-bold text-slate-900 dark:text-white">
              Pseudonymous User Session Explorer
            </h3>
          </div>
          <p className="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
            Privacy-preserving audit trail of reconstructed user journeys across desktop and mobile
          </p>
        </div>

        <div className="mt-3 sm:mt-0 font-mono text-xs text-slate-500 dark:text-slate-400">
          Showing {sessionsData.sessions.length} of {sessionsData.total_sessions.toLocaleString()} sessions
        </div>
      </div>

      {/* Session Cards Table */}
      <div className="space-y-3">
        {sessionsData.sessions.map((sess) => {
          const isErrorSession = sess.error_count > 0;
          return (
            <div
              key={sess.session_id}
              className="rounded-xl border border-slate-200/70 dark:border-white/[0.07] bg-white dark:bg-[#141b29] p-4 transition-all hover:border-orange-500/30 shadow-xs"
            >
              <div className="flex flex-col sm:flex-row sm:items-center sm:justify-between gap-2 mb-3">
                <div className="flex items-center gap-2.5">
                  <span className="flex h-7 w-7 items-center justify-center rounded-lg bg-orange-500/10 text-orange-600 dark:text-orange-400">
                    <IconUsers size={14} />
                  </span>
                  <div>
                    <span className="font-bold text-xs text-slate-900 dark:text-white block">
                      {sess.user_label}
                    </span>
                    <span className="font-mono text-[10px] text-slate-400">
                      ID: {sess.session_id}
                    </span>
                  </div>
                </div>

                <div className="flex flex-wrap items-center gap-2 text-xs font-mono">
                  <span className="rounded-md bg-slate-100 dark:bg-slate-800 px-2 py-0.5 text-[11px] text-slate-600 dark:text-slate-300">
                    {sess.device_class || 'desktop'} • {sess.os || 'unknown'}
                  </span>
                  <span className="rounded-md bg-slate-100 dark:bg-slate-800 px-2 py-0.5 text-[11px] text-slate-600 dark:text-slate-300">
                    {Math.round(sess.duration_seconds)}s dwell
                  </span>
                  <span className="rounded-md bg-slate-100 dark:bg-slate-800 px-2 py-0.5 text-[11px] text-slate-600 dark:text-slate-300">
                    {sess.event_count} events
                  </span>
                  {isErrorSession && (
                    <span className="rounded-md bg-rose-500/10 px-2 py-0.5 text-[11px] font-bold text-rose-500">
                      {sess.error_count} errors
                    </span>
                  )}
                </div>
              </div>

              {/* Navigation Trail Flow */}
              <div className="border-t border-slate-100 dark:border-white/[0.04] pt-3">
                <span className="text-[10px] uppercase font-mono text-slate-400 block mb-1.5">
                  Reconstructed Journey Trail:
                </span>
                <div className="flex flex-wrap items-center gap-1.5">
                  {sess.route_flow.length === 0 ? (
                    <span className="text-xs text-slate-400 italic">Direct route entry</span>
                  ) : (
                    sess.route_flow.map((route, idx) => (
                      <React.Fragment key={`${sess.session_id}-${route}-${idx}`}>
                        <span className="rounded-md bg-slate-100 dark:bg-slate-800/80 px-2 py-0.5 font-mono text-[11px] font-semibold text-slate-700 dark:text-slate-300">
                          {route}
                        </span>
                        {idx < sess.route_flow.length - 1 && (
                          <span className="text-slate-400 text-xs">→</span>
                        )}
                      </React.Fragment>
                    ))
                  )}
                </div>
              </div>

              <div className="mt-2.5 flex items-center justify-between text-[10px] text-slate-400 font-mono">
                <span>Started: {new Date(sess.started_at).toLocaleTimeString()}</span>
                <span>Last active: {new Date(sess.last_active_at).toLocaleTimeString()}</span>
              </div>
            </div>
          );
        })}
      </div>

      {/* Pagination Footer */}
      {totalPages > 1 && (
        <div className="flex items-center justify-between pt-2">
          <span className="text-xs text-slate-500 dark:text-slate-400 font-mono">
            Page {page} of {totalPages}
          </span>
          <div className="flex items-center gap-2">
            <button
              onClick={() => onPageChange(page - 1)}
              disabled={page <= 1}
              className="inline-flex items-center gap-1 rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3 py-1.5 text-xs font-semibold text-slate-700 dark:text-slate-300 disabled:opacity-40"
            >
              <IconChevronLeft size={14} />
              <span>Previous</span>
            </button>
            <button
              onClick={() => onPageChange(page + 1)}
              disabled={page >= totalPages}
              className="inline-flex items-center gap-1 rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-3 py-1.5 text-xs font-semibold text-slate-700 dark:text-slate-300 disabled:opacity-40"
            >
              <span>Next</span>
              <IconChevronRight size={14} />
            </button>
          </div>
        </div>
      )}
    </div>
  );
};
