import React, { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import {
  IconTarget,
  IconUsers,
  IconZap,
  IconBookmarkRibbon,
} from '../components/MinimalistIcons';
import { CustomSelect } from '../components/CustomDropdown';
import { UserBehaviorTab } from '../components/analytics/UserBehaviorTab';
import { UserRatingsTab } from '../components/analytics/UserRatingsTab';
import { UserTelemetryTab } from '../components/analytics/UserTelemetryTab';
import { adminApi } from '../lib/api';
import { copyTextToClipboard } from '../lib/clipboard';
import type { AdminUserItem } from '../types/admin';

interface UserAnalyticsPageProps {
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
  onNavigate?: (tab: string) => void;
}

type MainAnalyticsTab = 'behavior' | 'ratings' | 'telemetry';

export const UserAnalyticsPage: React.FC<UserAnalyticsPageProps> = ({ onToast, onNavigate }) => {
  const [mainTab, setMainTab] = useState<MainAnalyticsTab>('behavior');
  const [selectedUserId, setSelectedUserId] = useState<number | null>(null);
  const [copiedFp, setCopiedFp] = useState<string | null>(null);

  const usersScopeQuery = useQuery({
    queryKey: ['admin-analytics-users-scope'],
    queryFn: () => adminApi.listUsers({ page: 1, per_page: 50 }),
    staleTime: 60_000,
  });

  const ratingsCountQuery = useQuery({
    queryKey: ['admin-ratings-count', selectedUserId],
    queryFn: () => adminApi.listRatings({ user_id: selectedUserId ?? undefined, page: 1, per_page: 1 }),
    enabled: mainTab === 'behavior',
    staleTime: 30_000,
  });

  const deviceStatsQuery = useQuery({
    queryKey: ['admin-device-stats', selectedUserId],
    queryFn: () => adminApi.getDeviceEnvironmentStats(30, selectedUserId),
    enabled: mainTab === 'telemetry' || mainTab === 'behavior',
    staleTime: 30_000,
  });

  const deviceTelemetryQuery = useQuery({
    queryKey: ['admin-analytics-telemetry', 30, selectedUserId],
    queryFn: () => adminApi.getDeviceTelemetryAnalytics(30, selectedUserId),
    enabled: mainTab === 'telemetry' || mainTab === 'behavior',
    staleTime: 30_000,
  });

  const usersList: AdminUserItem[] = usersScopeQuery.data?.items ?? [];
  const selectedUser = usersList.find((u) => u.id === selectedUserId);

  const handleCopyFingerprint = (fp: string) => {
    void copyTextToClipboard(fp, {
      onSuccess: () => {
        setCopiedFp(fp);
        onToast(`Copied fingerprint: ${fp}`);
        setTimeout(() => {
          setCopiedFp((prev) => (prev === fp ? null : prev));
        }, 2000);
      },
      onError: () => onToast('Clipboard copy failed', 'err'),
    });
  };

  return (
    <div className="space-y-6">
      {/* Top Header & Sub-Navigation */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-bold tracking-tight">User &amp; Telemetry Analytics</h2>
          <p className="text-xs text-slate-500 dark:text-slate-400">
            Analyze user engagement tiers, content affinity vectors, community ratings moderation, and live device telemetry.
          </p>
        </div>

        {/* High-Level Section Switcher */}
        <div className="inline-flex items-center rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] p-1 shrink-0 overflow-x-auto self-start sm:self-auto">
          <button
            type="button"
            onClick={() => setMainTab('behavior')}
            className={`inline-flex items-center gap-1.5 px-3 py-1.5 rounded-md text-xs font-semibold transition ${
              mainTab === 'behavior'
                ? 'bg-white dark:bg-[#1c2436] text-orange-600 dark:text-orange-400 shadow-xs'
                : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
            }`}
          >
            <IconTarget className="h-3.5 w-3.5" />
            <span>Behavioral Profiles</span>
          </button>

          <button
            type="button"
            onClick={() => setMainTab('ratings')}
            className={`inline-flex items-center gap-1.5 px-3 py-1.5 rounded-md text-xs font-semibold transition ${
              mainTab === 'ratings'
                ? 'bg-white dark:bg-[#1c2436] text-orange-600 dark:text-orange-400 shadow-xs'
                : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
            }`}
          >
            <IconBookmarkRibbon className="h-3.5 w-3.5" />
            <span>Ratings &amp; Reviews</span>
          </button>

          <button
            type="button"
            onClick={() => setMainTab('telemetry')}
            className={`inline-flex items-center gap-1.5 px-3 py-1.5 rounded-md text-xs font-semibold transition ${
              mainTab === 'telemetry'
                ? 'bg-white dark:bg-[#1c2436] text-orange-600 dark:text-orange-400 shadow-xs'
                : 'text-slate-500 hover:text-slate-800 dark:hover:text-slate-200'
            }`}
          >
            <IconZap className="h-3.5 w-3.5" />
            <span>Device &amp; Raw Telemetry</span>
          </button>
        </div>
      </div>

      {/* Persistent Active Scope Ribbon (Visible on all tabs: Behavioral Profiles, Ratings & Reviews, Device Telemetry) */}
      <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-3 shadow-xs flex flex-col md:flex-row md:items-center justify-between gap-3">
        <div className="flex flex-wrap items-center gap-2.5">
          <span className="text-[10px] font-bold uppercase tracking-wider text-slate-400 flex items-center gap-1.5 shrink-0">
            <IconTarget className="h-3.5 w-3.5 text-orange-500" />
            Active Audience Scope:
          </span>

          {selectedUserId === null ? (
            <div className="inline-flex items-center gap-2 px-2.5 py-1 rounded-lg bg-orange-500/10 border border-orange-500/30 text-orange-600 dark:text-orange-400 text-xs font-bold">
              <IconUsers className="h-3.5 w-3.5" />
              <span>All Users (Global Audience)</span>
              <span className="font-mono text-[10px] px-1.5 py-0.2 rounded bg-orange-500/20 font-bold uppercase tracking-wider">
                Unfiltered
              </span>
            </div>
          ) : (
            <div className="inline-flex items-center gap-2 px-2.5 py-1 rounded-lg bg-orange-500/10 border border-orange-500/30 text-orange-600 dark:text-orange-400 text-xs font-bold">
              <div className="h-5 w-5 rounded bg-orange-500 text-white text-[10px] flex items-center justify-center font-bold shrink-0">
                {(selectedUser?.username || 'U').slice(0, 2).toUpperCase()}
              </div>
              <span className="truncate max-w-[140px] sm:max-w-none">{selectedUser?.username || `User #${selectedUserId}`}</span>
              <span className="font-mono text-[10px] opacity-75">#{selectedUserId}</span>
              {selectedUser?.email && (
                <span className="text-[11px] font-normal text-slate-500 dark:text-slate-400 truncate max-w-[160px] sm:max-w-none">
                  ({selectedUser.email})
                </span>
              )}
            </div>
          )}

          <span className="text-[11px] text-slate-400 hidden xl:inline">
            {selectedUserId === null
              ? 'Displaying global aggregated data across all members & guests.'
              : `Scoped strictly to user #${selectedUserId} across all 3 analytics tabs.`}
          </span>
        </div>

        {/* Scope Actions: Quick switcher & Clear button */}
        <div className="flex items-center gap-2 self-start md:self-auto">
          {selectedUserId !== null && (
            <button
              type="button"
              onClick={() => {
                setSelectedUserId(null);
                onToast('Reset scope to All Users (Global Audience).');
              }}
              className="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg border border-slate-200 dark:border-white/10 hover:border-orange-500/50 bg-slate-50 dark:bg-white/[0.03] text-xs font-semibold text-slate-700 dark:text-slate-200 transition cursor-pointer"
            >
              <IconUsers className="h-3.5 w-3.5 text-orange-500" />
              <span>View All Users</span>
            </button>
          )}

          <CustomSelect
            value={selectedUserId != null ? String(selectedUserId) : ''}
            onChange={(val) => {
              if (!val) {
                setSelectedUserId(null);
                onToast('Viewing all user data.');
              } else {
                const uid = Number(val);
                setSelectedUserId(uid);
                const u = usersList.find((item) => item.id === uid);
                onToast(`Scoped to ${u?.username || `User #${uid}`}.`);
              }
            }}
            searchable={true}
            align="right"
            className="min-w-[230px]"
            options={[
              { value: '', label: 'Switch Scope: All Users (Global)' },
              ...usersList.map((u) => ({
                value: String(u.id),
                label: `${u.username} (#${u.id})`,
                hint: u.role ? `Role: ${u.role}` : undefined,
              })),
            ]}
          />
        </div>
      </div>


      {mainTab === 'behavior' && (
        <UserBehaviorTab
          selectedUserId={selectedUserId}
          setSelectedUserId={setSelectedUserId}
          selectedUser={selectedUser}
          ratingsTotalCount={ratingsCountQuery.data?.total ?? 0}
          deviceStatsQuery={deviceStatsQuery}
          deviceTelemetryQuery={deviceTelemetryQuery}
          copiedFp={copiedFp}
          onCopyFingerprint={handleCopyFingerprint}
          setMainTab={setMainTab}
          onToast={onToast}
        />
      )}

      {mainTab === 'ratings' && (
        <UserRatingsTab
          selectedUserId={selectedUserId}
          setSelectedUserId={setSelectedUserId}
          selectedUser={selectedUser}
          onToast={onToast}
        />
      )}

      {mainTab === 'telemetry' && (
        <UserTelemetryTab
          selectedUserId={selectedUserId}
          setSelectedUserId={setSelectedUserId}
          selectedUser={selectedUser}
          deviceStatsQuery={deviceStatsQuery}
          deviceTelemetryQuery={deviceTelemetryQuery}
          copiedFp={copiedFp}
          onCopyFingerprint={handleCopyFingerprint}
          onToast={onToast}
          onNavigate={onNavigate}
        />
      )}
    </div>
  );
};
