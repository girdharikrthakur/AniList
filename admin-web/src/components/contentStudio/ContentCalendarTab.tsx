import React, { useState, useMemo, useEffect } from 'react';
import { CustomSelect } from '../CustomDropdown';
import {
  IconCalendar,
  IconArrowRight,
  IconPlus,
  IconClock,
  IconLayers,
  IconCheckCircle,
  IconChevronLeft,
  IconChevronRight,
  IconTrash,
  IconRefresh,
  IconPlatformYoutube,
  IconPlatformTikTok,
  IconPlatformInstagram,
  IconPlatformX,
  IconPlatformCarousel,
} from '../MinimalistIcons';
import type {
  ContentScheduleItem,
  GeneratedContentItem,
  ContentPlatform,
} from '../../types/admin';

interface ContentCalendarTabProps {
  scheduleItems: ContentScheduleItem[];
  availableDrafts: GeneratedContentItem[];
  isLoading: boolean;
  onRefresh: () => void;
  onScheduleItem: (payload: {
    content_id: number;
    scheduled_for: string;
    platform: ContentPlatform;
    notes?: string;
  }) => void;
  onUpdateScheduleStatus?: (id: number, status: 'scheduled' | 'published' | 'cancelled') => void;
  onDeleteSchedule?: (id: number) => void;
  onToast: (msg: string, type?: 'success' | 'error') => void;
}

const toLocalDateStr = (d: Date): string => {
  const pad = (n: number) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
};

export const ContentCalendarTab: React.FC<ContentCalendarTabProps> = ({
  scheduleItems,
  availableDrafts,
  isLoading,
  onRefresh,
  onScheduleItem,
  onUpdateScheduleStatus,
  onDeleteSchedule,
  onToast,
}) => {
  const [viewMode, setViewMode] = useState<'month' | 'week'>('month');
  const [anchorDate, setAnchorDate] = useState<Date>(() => new Date());
  const [modalOpen, setModalOpen] = useState<boolean>(false);
  const [selectedDraftId, setSelectedDraftId] = useState<number>(availableDrafts[0]?.id || 0);

  useEffect(() => {
    if ((!selectedDraftId || selectedDraftId === 0) && availableDrafts.length > 0) {
      setSelectedDraftId(availableDrafts[0].id);
    }
  }, [availableDrafts, selectedDraftId]);
  const [scheduledDateTime, setScheduledDateTime] = useState<string>(
    new Date(Date.now() + 86400000 * 2).toISOString().slice(0, 16)
  );
  const [schedulePlatform, setSchedulePlatform] = useState<ContentPlatform>('youtube');
  const [scheduleNotes, setScheduleNotes] = useState<string>('');

  const getPlatformIcon = (platform: ContentPlatform) => {
    switch (platform) {
      case 'youtube':
        return <IconPlatformYoutube className="h-3.5 w-3.5 text-red-500" />;
      case 'shorts':
      case 'tiktok':
        return <IconPlatformTikTok className="h-3.5 w-3.5 text-cyan-400" />;
      case 'reels':
        return <IconPlatformInstagram className="h-3.5 w-3.5 text-pink-500" />;
      case 'x_thread':
      case 'facebook':
        return <IconPlatformX className="h-3.5 w-3.5 text-slate-400" />;
      case 'carousel':
        return <IconPlatformCarousel className="h-3.5 w-3.5 text-amber-500" />;
      default:
        return <IconLayers className="h-3.5 w-3.5 text-slate-400" />;
    }
  };

  const handleCreateSchedule = (e: React.FormEvent) => {
    e.preventDefault();
    if (!selectedDraftId) {
      onToast('Please select a draft to schedule', 'error');
      return;
    }
    onScheduleItem({
      content_id: selectedDraftId,
      scheduled_for: new Date(scheduledDateTime).toISOString(),
      platform: schedulePlatform,
      notes: scheduleNotes.trim() || undefined,
    });
    setModalOpen(false);
  };

  const handleShiftPeriod = (delta: number) => {
    setAnchorDate((prev) => {
      const next = new Date(prev);
      if (viewMode === 'week') {
        next.setDate(next.getDate() + delta * 7);
      } else {
        next.setMonth(next.getMonth() + delta, 1);
      }
      return next;
    });
  };

  // Calendar dates generation (Active Month or Week)
  const daysInCalendar = useMemo(() => {
    if (viewMode === 'week') {
      const start = new Date(anchorDate);
      start.setHours(0, 0, 0, 0);
      start.setDate(start.getDate() - start.getDay());
      return Array.from({ length: 7 }, (_, i) => {
        const cur = new Date(start);
        cur.setDate(start.getDate() + i);
        return {
          day: cur.getDate(),
          dateStr: toLocalDateStr(cur),
          isCurrentMonth: cur.getMonth() === anchorDate.getMonth(),
        };
      });
    }

    const year = anchorDate.getFullYear();
    const month = anchorDate.getMonth();
    const firstDay = new Date(year, month, 1).getDay();
    const totalDays = new Date(year, month + 1, 0).getDate();

    const days = [];
    for (let i = 0; i < firstDay; i++) {
      days.push({ day: null, dateStr: null, isCurrentMonth: false });
    }
    for (let d = 1; d <= totalDays; d++) {
      const dateStr = `${year}-${String(month + 1).padStart(2, '0')}-${String(d).padStart(2, '0')}`;
      days.push({ day: d, dateStr, isCurrentMonth: true });
    }
    return days;
  }, [anchorDate, viewMode]);

  const periodLabel = useMemo(() => {
    if (viewMode === 'week') {
      const start = new Date(anchorDate);
      start.setDate(start.getDate() - start.getDay());
      const end = new Date(start);
      end.setDate(start.getDate() + 6);
      return `${start.toLocaleDateString(undefined, { month: 'short', day: 'numeric' })} – ${end.toLocaleDateString(undefined, { month: 'short', day: 'numeric', year: 'numeric' })}`;
    }
    return anchorDate.toLocaleDateString(undefined, { month: 'long', year: 'numeric' });
  }, [anchorDate, viewMode]);

  return (
    <div className="space-y-6">
      {/* Header bar */}
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs">
        <div>
          <div className="flex items-center gap-2">
            <div className="flex h-8 w-8 items-center justify-center rounded-xl bg-sky-500/10 text-sky-600 dark:text-sky-400">
              <IconCalendar size={18} />
            </div>
            <h2 className="text-base font-bold text-slate-900 dark:text-white">
              Content Editorial &amp; Broadcast Calendar
            </h2>
          </div>
          <p className="mt-1 text-xs text-slate-500 dark:text-slate-400">
            Orchestrate publication schedules, cross-platform release windows, and automated distribution
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          <div className="inline-flex items-center rounded-xl border border-slate-200 dark:border-white/10 bg-slate-100/80 dark:bg-slate-900/80 p-1">
            {(['month', 'week'] as const).map((m) => (
              <button
                key={m}
                type="button"
                onClick={() => setViewMode(m)}
                className={`rounded-lg px-2.5 py-1 text-xs font-semibold capitalize transition ${
                  viewMode === m
                    ? 'bg-sky-600 text-white shadow-xs'
                    : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
                }`}
              >
                {m}
              </button>
            ))}
          </div>
          <div className="inline-flex items-center gap-1 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-2 py-1 text-xs">
            <button
              type="button"
              onClick={() => handleShiftPeriod(-1)}
              className="p-1 rounded hover:bg-slate-100 dark:hover:bg-white/10"
              aria-label="Previous period"
            >
              <IconChevronLeft size={14} />
            </button>
            <button
              type="button"
              onClick={() => setAnchorDate(new Date())}
              className="px-2 font-semibold text-slate-700 dark:text-slate-200 hover:text-sky-600 transition"
            >
              {periodLabel}
            </button>
            <button
              type="button"
              onClick={() => handleShiftPeriod(1)}
              className="p-1 rounded hover:bg-slate-100 dark:hover:bg-white/10"
              aria-label="Next period"
            >
              <IconChevronRight size={14} />
            </button>
          </div>
          <button
            type="button"
            onClick={onRefresh}
            disabled={isLoading}
            className="inline-flex items-center gap-1 rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 px-2.5 py-2 text-xs font-semibold text-slate-700 dark:text-slate-300 hover:bg-slate-50 dark:hover:bg-slate-800 transition disabled:opacity-50"
            aria-label="Refresh schedule"
          >
            <IconRefresh size={13} className={isLoading ? 'animate-spin' : ''} />
          </button>
          <button
            onClick={() => setModalOpen(true)}
            className="inline-flex items-center gap-1.5 rounded-xl bg-sky-600 px-3.5 py-2 text-xs font-semibold text-white shadow-xs hover:bg-sky-500 transition"
          >
            <IconPlus size={14} />
            <span>Schedule New Slot</span>
          </button>
        </div>
      </div>

      {/* Calendar Grid Container */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs space-y-4">
        {/* Days of week header */}
        <div className="grid grid-cols-7 gap-2 text-center text-xs font-bold uppercase tracking-wider text-slate-400 pb-2 border-b border-slate-200/80 dark:border-white/[0.08]">
          <span>Sun</span>
          <span>Mon</span>
          <span>Tue</span>
          <span>Wed</span>
          <span>Thu</span>
          <span>Fri</span>
          <span>Sat</span>
        </div>

        {/* Days grid */}
        <div className="grid grid-cols-7 gap-2">
          {daysInCalendar.map((d, index) => {
            if (!d.day || !d.dateStr) {
              return (
                <div
                  key={`empty-${index}`}
                  className="min-h-[100px] rounded-xl bg-slate-50/30 dark:bg-white/[0.01] border border-transparent p-2 opacity-30"
                />
              );
            }

            const dayItems = scheduleItems.filter((item) => {
              const itemDate = new Date(item.scheduled_for);
              return toLocalDateStr(itemDate) === d.dateStr;
            });

            const isToday = toLocalDateStr(new Date()) === d.dateStr;

            return (
              <div
                key={d.dateStr}
                className={`min-h-[100px] rounded-xl border p-2 flex flex-col justify-between transition ${
                  isToday
                    ? 'border-sky-500 bg-sky-500/[0.03]'
                    : 'border-slate-200/80 dark:border-white/[0.08] bg-white/50 dark:bg-white/[0.02]'
                }`}
              >
                <div className="flex items-center justify-between text-xs">
                  <span
                    className={`font-mono font-bold ${
                      isToday ? 'text-sky-500' : 'text-slate-700 dark:text-slate-300'
                    }`}
                  >
                    {d.day}
                  </span>
                  {dayItems.length > 0 && (
                    <span className="h-1.5 w-1.5 rounded-full bg-sky-500" />
                  )}
                </div>

                <div className="space-y-1 mt-1 overflow-y-auto max-h-[80px]">
                  {dayItems.map((item) => (
                    <div
                      key={item.id}
                      className="rounded-lg p-1.5 bg-slate-100 dark:bg-slate-800/80 border border-slate-200/60 dark:border-white/[0.06] text-[10px] space-y-0.5"
                    >
                      <div className="flex items-center justify-between gap-1">
                        <div className="flex items-center gap-1">
                          {getPlatformIcon(item.platform)}
                          <span className="font-semibold text-slate-800 dark:text-slate-200 truncate max-w-[60px]">
                            {item.title || 'Broadcast'}
                          </span>
                        </div>
                        <span className="font-mono text-slate-400">
                          {new Date(item.scheduled_for).toLocaleTimeString([], {
                            hour: '2-digit',
                            minute: '2-digit',
                          })}
                        </span>
                      </div>
                    </div>
                  ))}
                </div>
              </div>
            );
          })}
        </div>
      </div>

      {/* Upcoming Schedule Items List Table */}
      <div className="rounded-2xl border border-slate-200/80 dark:border-white/[0.08] bg-white/70 dark:bg-[#141b29]/80 p-5 backdrop-blur-md shadow-xs space-y-4">
        <h3 className="text-sm font-bold text-slate-900 dark:text-white">
          All Queued Broadcast Slots ({scheduleItems.length})
        </h3>

        <div className="divide-y divide-slate-200/80 dark:divide-white/[0.08]">
          {scheduleItems.length === 0 ? (
            <div className="py-8 text-center text-xs text-slate-500 dark:text-slate-400">
              No publication slots scheduled for this period. Click &quot;Schedule Post&quot; above to schedule a release.
            </div>
          ) : (
            scheduleItems.map((item) => (
              <div
                key={item.id}
                className="py-3 flex flex-col sm:flex-row sm:items-center sm:justify-between gap-3 text-xs"
              >
                <div className="flex items-start gap-3">
                  <div className="p-2 rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-slate-800">
                    {getPlatformIcon(item.platform)}
                  </div>
                  <div className="space-y-0.5">
                    <div className="font-bold text-slate-900 dark:text-white">
                      {item.title || `Content Item #${item.content_id}`}
                    </div>
                    {item.notes && (
                      <p className="text-[11px] text-slate-500 dark:text-slate-400">
                        Notes: {item.notes}
                      </p>
                    )}
                  </div>
                </div>

                <div className="flex items-center gap-2 shrink-0 flex-wrap">
                  <div className="flex items-center gap-1.5 font-mono text-slate-500 dark:text-slate-400">
                    <IconClock size={13} />
                    <span>{new Date(item.scheduled_for).toLocaleString()}</span>
                  </div>
                  <span className="px-2.5 py-0.5 rounded-full text-[10px] font-semibold uppercase tracking-wider bg-sky-500/10 text-sky-500 border border-sky-500/20">
                    {item.status}
                  </span>
                  {onUpdateScheduleStatus && item.status !== 'published' && (
                    <button
                      type="button"
                      onClick={() => onUpdateScheduleStatus(item.id, 'published')}
                      className="rounded-lg border border-emerald-500/30 bg-emerald-500/10 px-2 py-1 text-[10px] font-semibold text-emerald-600 dark:text-emerald-400 hover:bg-emerald-500/20 transition"
                    >
                      Mark Published
                    </button>
                  )}
                  {onDeleteSchedule && (
                    <button
                      type="button"
                      onClick={() => onDeleteSchedule(item.id)}
                      className="rounded-lg border border-rose-500/30 bg-rose-500/10 p-1 text-rose-500 hover:bg-rose-500/20 transition"
                      title="Delete schedule slot"
                      aria-label="Delete schedule slot"
                    >
                      <IconTrash size={12} />
                    </button>
                  )}
                </div>
              </div>
            ))
          )}
        </div>
      </div>

      {/* Schedule Item Modal */}
      {modalOpen && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 backdrop-blur-xs p-4 animate-modal-backdrop">
          <div className="glass-surface-overlay w-full max-w-md rounded-2xl border border-slate-200/80 dark:border-white/[0.08] p-6 space-y-4 animate-modal-dialog">
            <div className="flex items-center justify-between pb-3 border-b border-slate-200/80 dark:border-white/[0.08]">
              <h3 className="text-base font-bold text-slate-900 dark:text-white">
                Schedule Publication Slot
              </h3>
              <button
                type="button"
                onClick={() => setModalOpen(false)}
                className="text-slate-400 hover:text-slate-700 dark:hover:text-white"
              >
                Close
              </button>
            </div>

            <form onSubmit={handleCreateSchedule} className="space-y-4">
              <div className="space-y-1">
                <label className="text-[11px] font-bold uppercase tracking-wider text-slate-500">
                  Select Draft to Schedule
                </label>
                <CustomSelect
                  value={String(selectedDraftId)}
                  onChange={(val) => setSelectedDraftId(Number(val))}
                  size="md"
                  searchable={availableDrafts.length > 6}
                  className="w-full"
                  options={availableDrafts.map((d) => ({
                    value: String(d.id),
                    label: d.title,
                    hint: d.platform,
                  }))}
                />
              </div>

              <div className="space-y-1">
                <label className="text-[11px] font-bold uppercase tracking-wider text-slate-500">
                  Target Platform
                </label>
                <CustomSelect
                  value={schedulePlatform}
                  onChange={(val) => setSchedulePlatform(val as ContentPlatform)}
                  size="md"
                  className="w-full"
                  options={[
                    { value: 'youtube', label: 'YouTube' },
                    { value: 'shorts', label: 'YouTube Shorts' },
                    { value: 'reels', label: 'Instagram Reels' },
                    { value: 'tiktok', label: 'TikTok' },
                    { value: 'carousel', label: 'Instagram Carousel' },
                    { value: 'x_thread', label: 'X Thread' },
                  ]}
                />
              </div>

              <div className="space-y-1">
                <label className="text-[11px] font-bold uppercase tracking-wider text-slate-500">
                  Broadcast Date &amp; Time
                </label>
                <input
                  type="datetime-local"
                  value={scheduledDateTime}
                  onChange={(e) => setScheduledDateTime(e.target.value)}
                  className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 p-2.5 text-xs text-slate-900 dark:text-white"
                />
              </div>

              <div className="space-y-1">
                <label className="text-[11px] font-bold uppercase tracking-wider text-slate-500">
                  Distribution Notes
                </label>
                <textarea
                  rows={2}
                  value={scheduleNotes}
                  onChange={(e) => setScheduleNotes(e.target.value)}
                  placeholder="e.g. Saturday 2 PM release window aligned with episode drop"
                  className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 p-2.5 text-xs text-slate-900 dark:text-white resize-none"
                />
              </div>

              <div className="pt-3 border-t border-slate-200/80 dark:border-white/[0.08] flex items-center justify-end gap-2">
                <button
                  type="button"
                  onClick={() => setModalOpen(false)}
                  className="rounded-xl border border-slate-200 dark:border-white/10 px-4 py-2 text-xs font-semibold text-slate-700 dark:text-slate-300"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  className="rounded-xl bg-sky-600 px-4 py-2 text-xs font-semibold text-white shadow-xs hover:bg-sky-500 transition"
                >
                  Confirm Slot
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
};
