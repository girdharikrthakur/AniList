import React, { useMemo, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import {
  IconSearchMinimal,
  IconRefresh,
  IconUsers,
  IconBookmarkRibbon,
  IconTrash,
} from '../MinimalistIcons';
import { useConfirm } from '../ConfirmModal';
import { BulkActionBar } from '../BulkActionBar';
import { EmptyState } from '../EmptyState';
import { ErrorStateCard } from '../ErrorStateCard';
import { adminApi } from '../../lib/api';
import {
  formatSmartDateTime,
  formatRelativeTime,
  formatUtcAndLocalTooltip,
} from '../../lib/dateUtils';
import type { AdminUserItem } from '../../types/admin';

interface UserRatingsTabProps {
  selectedUserId: number | null;
  setSelectedUserId: (id: number | null) => void;
  selectedUser?: AdminUserItem;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
}

export const UserRatingsTab: React.FC<UserRatingsTabProps> = ({
  selectedUserId,
  setSelectedUserId,
  selectedUser,
  onToast,
}) => {
  const qc = useQueryClient();
  const confirm = useConfirm();
  const [ratingSearch, setRatingSearch] = useState('');
  const [ratingPage, setRatingPage] = useState(1);
  const [selectedRatingIds, setSelectedRatingIds] = useState<Set<number>>(new Set());

  const ratingsQuery = useQuery({
    queryKey: ['admin-ratings', ratingSearch, ratingPage, selectedUserId],
    queryFn: () =>
      adminApi.listRatings({
        q: ratingSearch.trim() || undefined,
        user_id: selectedUserId ?? undefined,
        page: ratingPage,
        per_page: 20,
      }),
  });

  const pageRatingIds = useMemo(
    () => (ratingsQuery.data?.items ?? []).map((r) => r.id),
    [ratingsQuery.data?.items]
  );
  const allRatingsSelected =
    pageRatingIds.length > 0 && pageRatingIds.every((id) => selectedRatingIds.has(id));

  const deleteRatingMut = useMutation({
    mutationFn: (id: number) => adminApi.deleteRating(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-ratings'] });
      onToast('Removed community rating.');
    },
    onError: () => onToast('Failed to delete rating.', 'err'),
  });

  const bulkDeleteRatingsMut = useMutation({
    mutationFn: (ids: number[]) => adminApi.bulkDeleteRatings(ids),
    onSuccess: (res) => {
      setSelectedRatingIds(new Set());
      qc.invalidateQueries({ queryKey: ['admin-ratings'] });
      onToast(res.message);
    },
    onError: () => onToast('Bulk delete failed.', 'err'),
  });

  const scoreStats = useMemo(() => {
    const items = ratingsQuery.data?.items ?? [];
    if (items.length === 0) return { avg: 0, count: 0, buckets: Array(10).fill(0) };
    let sum = 0;
    const buckets = Array(10).fill(0);
    items.forEach((r) => {
      const score = Math.round(r.rating || 0);
      sum += score;
      if (score >= 1 && score <= 10) buckets[score - 1]++;
    });
    return {
      avg: (sum / items.length).toFixed(1),
      count: ratingsQuery.data?.total ?? items.length,
      buckets,
    };
  }, [ratingsQuery.data]);

  return (
        <div className="space-y-4 animate-tab-enter">
          {/* Active User Scope Banner for Ratings & Reviews */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-3.5 shadow-xs flex flex-col sm:flex-row sm:items-center justify-between gap-3">
            <div className="flex items-center gap-3">
              <div className="h-10 w-10 rounded-xl bg-orange-500/10 border border-orange-500/30 text-orange-500 font-bold text-xs flex items-center justify-center shrink-0">
                {selectedUserId === null ? (
                  <IconUsers className="h-5 w-5" />
                ) : (
                  (selectedUser?.username || 'U').slice(0, 2).toUpperCase()
                )}
              </div>
              <div>
                <div className="flex items-center gap-2 flex-wrap">
                  <span className="text-xs font-bold text-slate-900 dark:text-slate-100">
                    {selectedUserId === null
                      ? 'Community Ratings: All Users (Global Audience)'
                      : `Community Ratings by ${selectedUser?.username || `User #${selectedUserId}`}`}
                  </span>
                  {selectedUserId !== null && (
                    <>
                      <span className="font-mono text-[10px] text-slate-400 bg-slate-100 dark:bg-white/5 px-1.5 py-0.2 rounded">
                        #{selectedUserId}
                      </span>
                      <span className="rounded-full border border-orange-500/30 bg-orange-500/10 px-2 py-0.5 text-[9px] font-bold uppercase tracking-wider text-orange-600 dark:text-orange-400">
                        Scoped to User
                      </span>
                    </>
                  )}
                  {selectedUserId === null && (
                    <span className="rounded-full border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.04] px-2 py-0.5 text-[9px] font-bold uppercase tracking-wider text-slate-500 dark:text-slate-400">
                      Global Feed
                    </span>
                  )}
                </div>
                <p className="text-[11px] text-slate-500 dark:text-slate-400">
                  {selectedUserId === null
                    ? 'Showing community reviews across all accounts. Select a user from the Audience Directory or scope dropdown to filter.'
                    : `Showing reviews and satisfaction scores submitted exclusively by ${selectedUser?.email || `user #${selectedUserId}`}.`}
                </p>
              </div>
            </div>

            {selectedUserId !== null && (
              <button
                type="button"
                onClick={() => {
                  setSelectedUserId(null);
                  onToast('Reset ratings filter to All Users.');
                }}
                className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 hover:border-orange-500/50 bg-slate-50 dark:bg-white/[0.03] text-xs font-semibold text-slate-700 dark:text-slate-200 transition shrink-0 cursor-pointer"
              >
                <IconUsers className="h-3.5 w-3.5 text-orange-500" />
                <span>View All Community Ratings</span>
              </button>
            )}
          </div>

          {/* Rating KPIs & Score Distribution Strip */}
          <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <span className="text-[10px] font-semibold uppercase tracking-wider text-slate-400">
                {selectedUserId === null ? 'Total User Ratings' : `Ratings by ${selectedUser?.username || `#${selectedUserId}`}`}
              </span>
              <div className="text-2xl font-bold text-slate-900 dark:text-white font-mono mt-0.5">
                {scoreStats.count.toLocaleString()}
              </div>
              <p className="text-[11px] text-slate-400 mt-0.5">
                {selectedUserId === null ? 'Community scores recorded' : 'Scores by this reviewer'}
              </p>
            </div>

            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs">
              <span className="text-[10px] font-semibold uppercase tracking-wider text-slate-400">
                {selectedUserId === null ? 'Average Community Score' : 'User Average Score'}
              </span>
              <div className="text-2xl font-bold text-orange-500 font-mono mt-0.5">
                {scoreStats.avg} <span className="text-xs text-slate-400 font-normal">/ 10.0</span>
              </div>
              <p className="text-[11px] text-slate-400 mt-0.5">
                {selectedUserId === null ? 'Calibrated mean satisfaction' : 'Mean rating across scored titles'}
              </p>
            </div>

            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 shadow-xs flex flex-col justify-between">
              <span className="text-[10px] font-semibold uppercase tracking-wider text-slate-400">Score Histogram (1-10)</span>
              <div className="flex items-end gap-1 h-8 pt-1">
                {scoreStats.buckets.map((cnt, idx) => {
                  const maxCnt = Math.max(1, ...scoreStats.buckets);
                  const heightPct = Math.max(10, Math.round((cnt / maxCnt) * 100));
                  return (
                    <div key={idx} className="flex-1 flex flex-col items-center gap-0.5" title={`Score ${idx + 1}: ${cnt} ratings`}>
                      <div
                        className="w-full rounded-xs bg-orange-500/80 hover:bg-orange-400 transition"
                        style={{ height: `${heightPct}%` }}
                      />
                    </div>
                  );
                })}
              </div>
              <div className="flex justify-between text-[9px] text-slate-400 font-mono mt-1">
                <span>1</span>
                <span>5</span>
                <span>10</span>
              </div>
            </div>
          </div>

          {/* Search & Actions Bar */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-3 flex flex-col sm:flex-row items-stretch sm:items-center justify-between gap-3 shadow-xs">
            <div className="relative flex-1 max-w-sm">
              <IconSearchMinimal className="absolute left-2.5 top-1/2 -translate-y-1/2 h-3.5 w-3.5 text-slate-400" />
              <input
                type="text"
                aria-label="Filter ratings by anime title or username"
                value={ratingSearch}
                onChange={(e) => {
                  setRatingSearch(e.target.value);
                  setRatingPage(1);
                }}
                placeholder="Filter by anime title or username..."
                className="w-full pl-8 pr-3 py-1.5 text-xs rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] outline-none focus:border-orange-500 transition font-mono"
              />
            </div>

            <div className="text-xs text-slate-400 flex items-center gap-2">
              <button
                type="button"
                onClick={() => ratingsQuery.refetch()}
                disabled={ratingsQuery.isFetching}
                className="inline-flex items-center gap-1 px-2.5 py-1.5 rounded-lg border border-slate-200 dark:border-white/10 hover:bg-slate-50 dark:hover:bg-white/5 transition"
              >
                <IconRefresh className={`h-3.5 w-3.5 ${ratingsQuery.isFetching ? 'animate-spin text-orange-500' : ''}`} />
                <span>Refresh Feed</span>
              </button>
            </div>
          </div>

          {/* Bulk Action Bar */}
          <BulkActionBar
            selectedCount={selectedRatingIds.size}
            entityLabel="community rating(s)"
            onClear={() => setSelectedRatingIds(new Set())}
            onBulkDelete={() => bulkDeleteRatingsMut.mutate(Array.from(selectedRatingIds))}
            isDeleting={bulkDeleteRatingsMut.isPending}
          />

          {/* Ratings Table */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] overflow-hidden shadow-xs">
            <div className="overflow-x-auto" tabIndex={0} role="region" aria-label="Community ratings table">
              <table className="w-full text-left border-collapse text-xs">
                <thead>
                  <tr className="border-b border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02] text-[11px] font-semibold uppercase tracking-wider text-slate-500">
                    <th className="px-4 py-3 w-8">
                      <input
                        type="checkbox"
                        checked={allRatingsSelected}
                        onChange={() => {
                          setSelectedRatingIds((prev) => {
                            const next = new Set(prev);
                            if (allRatingsSelected) pageRatingIds.forEach((id) => next.delete(id));
                            else pageRatingIds.forEach((id) => next.add(id));
                            return next;
                          });
                        }}
                        aria-label="Select all ratings"
                        className="h-3.5 w-3.5 rounded accent-orange-600 cursor-pointer"
                      />
                    </th>
                    <th className="px-4 py-3">User</th>
                    <th className="px-4 py-3">Anime Title</th>
                    <th className="px-4 py-3">Score</th>
                    <th className="px-4 py-3">Submitted</th>
                    <th className="px-4 py-3 text-right">Moderation</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100 dark:divide-white/5">
                  {ratingsQuery.isError ? (
                    <tr>
                      <td colSpan={6} className="p-6">
                        <ErrorStateCard
                          title="Failed to Load Ratings Feed"
                          message="Unable to retrieve user ratings and community reviews from the database."
                          onRetry={() => ratingsQuery.refetch()}
                        />
                      </td>
                    </tr>
                  ) : ratingsQuery.isLoading ? (
                    <tr>
                      <td colSpan={6} className="py-12 text-center text-xs text-slate-400">
                        <IconRefresh className="h-5 w-5 animate-spin mx-auto text-orange-500 mb-2" />
                        Loading ratings stream...
                      </td>
                    </tr>
                  ) : (ratingsQuery.data?.items?.length ?? 0) === 0 ? (
                    <tr>
                      <td colSpan={6} className="p-6">
                        <EmptyState
                          icon={IconBookmarkRibbon}
                          title="No Ratings Recorded"
                          description={
                            ratingSearch
                              ? `No community ratings match query "${ratingSearch}".`
                              : 'No user ratings recorded yet.'
                          }
                          action={{
                            label: 'Clear Search',
                            onClick: () => {
                              setRatingSearch('');
                              setRatingPage(1);
                            },
                          }}
                        />
                      </td>
                    </tr>
                  ) : (
                    ratingsQuery.data?.items.map((r) => {
                      const scoreVal = r.rating ?? 0;
                      return (
                        <tr key={r.id} className="hover:bg-slate-50 dark:hover:bg-white/[0.02] transition">
                          <td className="px-4 py-3">
                            <input
                              type="checkbox"
                              checked={selectedRatingIds.has(r.id)}
                              onChange={() =>
                                setSelectedRatingIds((prev) => {
                                  const next = new Set(prev);
                                  if (next.has(r.id)) next.delete(r.id);
                                  else next.add(r.id);
                                  return next;
                                })
                              }
                              aria-label={`Select rating ${r.id}`}
                              className="h-3.5 w-3.5 rounded accent-orange-600 cursor-pointer"
                            />
                          </td>
                          <td className="px-4 py-3">
                            <div className="font-semibold text-slate-900 dark:text-slate-100">{r.username}</div>
                            {r.user_email && (
                              <div className="text-[11px] text-slate-400 truncate max-w-xs">{r.user_email}</div>
                            )}
                          </td>
                          <td className="px-4 py-3 font-semibold text-slate-900 dark:text-slate-100">
                            {r.anime_title} <span className="text-slate-400 font-mono text-[11px] font-normal">(#{r.anime_id})</span>
                          </td>
                          <td className="px-4 py-3">
                            <span className="inline-flex items-center px-2 py-0.5 rounded font-mono text-xs font-bold bg-amber-500/15 text-amber-600 dark:text-amber-400 border border-amber-500/30">
                              {scoreVal}/10
                            </span>
                          </td>
                          <td className="px-4 py-3 whitespace-nowrap text-[11px]">
                            <div title={formatUtcAndLocalTooltip(r.created_at)} className="flex flex-col">
                              <span className="text-slate-700 dark:text-slate-300 font-sans font-medium">
                                {formatSmartDateTime(r.created_at)}
                              </span>
                              <span className="text-[10px] text-slate-400 font-mono">
                                {formatRelativeTime(r.created_at)}
                              </span>
                            </div>
                          </td>
                          <td className="px-4 py-3 text-right">
                            <button
                              type="button"
                              onClick={async () => {
                                const ok = await confirm({
                                  title: 'Delete Rating?',
                                  message: `Delete rating submitted by ${r.username}?`,
                                  confirmLabel: 'Delete Rating',
                                  variant: 'danger',
                                });
                                if (ok) {
                                  deleteRatingMut.mutate(r.id);
                                }
                              }}
                              className="inline-flex items-center gap-1 rounded-lg border border-rose-500/30 text-rose-500 hover:bg-rose-500/10 px-2.5 py-1 text-xs font-medium transition"
                            >
                              <IconTrash className="h-3 w-3" />
                              <span>Delete</span>
                            </button>
                          </td>
                        </tr>
                      );
                    })
                  )}
                </tbody>
              </table>
            </div>

            {ratingsQuery.data && (
              <div className="border-t border-slate-200 dark:border-white/10 px-4 py-2.5 flex items-center justify-between text-xs text-slate-400">
                <span>
                  Page {ratingsQuery.data.page} of {ratingsQuery.data.total_pages} ({ratingsQuery.data.total} ratings)
                </span>
                <div className="flex gap-1.5">
                  <button
                    type="button"
                    disabled={ratingPage <= 1}
                    onClick={() => setRatingPage((p) => p - 1)}
                    className="rounded border border-slate-200 dark:border-white/10 px-2.5 py-1 disabled:opacity-40 hover:bg-slate-50 dark:hover:bg-white/5 transition"
                  >
                    Prev
                  </button>
                  <button
                    type="button"
                    disabled={ratingPage >= ratingsQuery.data.total_pages}
                    onClick={() => setRatingPage((p) => p + 1)}
                    className="rounded border border-slate-200 dark:border-white/10 px-2.5 py-1 disabled:opacity-40 hover:bg-slate-50 dark:hover:bg-white/5 transition"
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
