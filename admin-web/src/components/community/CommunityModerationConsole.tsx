import React, { useMemo, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { adminApi } from '../../lib/api';
import { extractErrorMessage } from '../../lib/errorUtils';
import { useActiveTabPolling } from '../../context/TabVisibilityContext';
import type {
  AdminCommentModItem,
  AdminTierListItem,
  AdminWatchPartyRoomItem,
  SystemSettingItem,
} from '../../types/admin';
import { CustomSelect } from '../CustomDropdown';
import { useConfirm } from '../ConfirmModal';
import { AppButton } from '../ui/AppButton';
import {
  IconBan,
  IconBookmarkRibbon,
  IconCheckCircle,
  IconChevronDown,
  IconChevronUp,
  IconClock,
  IconDiamondTag,
  IconEye,
  IconEyeOff,
  IconHeart,
  IconLayers,
  IconPin,
  IconPosts,
  IconRefresh,
  IconSearchMinimal,
  IconShield,
  IconSliders,
  IconTrash,
  IconTv,
} from '../MinimalistIcons';

interface CommunityModerationConsoleProps {
  canWriteFlags: boolean;
  canDeleteTierLists: boolean;
  onToast: (msg: string, tone?: 'ok' | 'err' | 'success' | 'error') => void;
}

const COMMUNITY_FLAG_DEFS: Array<{
  key: string;
  label: string;
  hint: string;
  group: 'Surface & Hub' | 'Discussions & Polls' | 'Safety & Live Rooms';
}> = [
  {
    key: 'community_hub_subnav_enabled',
    label: 'Community Hub Activity Strip',
    hint: 'Top sub-navigation bar for Feed, Social, Tournaments, Tier Lists & Watch Party',
    group: 'Surface & Hub',
  },
  {
    key: 'page_feed_enabled',
    label: 'Community Feed & News Tab',
    hint: 'Enable official editorial news and release updates tab',
    group: 'Surface & Hub',
  },
  {
    key: 'page_social_enabled',
    label: 'Social Lounge Tab',
    hint: 'Enable user threads, hot takes, and discussion posts tab',
    group: 'Surface & Hub',
  },
  {
    key: 'community_polls_enabled',
    label: 'Interactive Polls',
    hint: 'Allow poll attachments in posts and user poll voting',
    group: 'Discussions & Polls',
  },
  {
    key: 'community_comment_likes_enabled',
    label: 'Comment Likes',
    hint: 'Allow community members to upvote/like comments',
    group: 'Discussions & Polls',
  },
  {
    key: 'community_comment_editing_enabled',
    label: 'Comment Editing Window',
    hint: 'Allow authors to edit comments within the configured timeout',
    group: 'Discussions & Polls',
  },
  {
    key: 'community_comment_pinning_enabled',
    label: 'Comment Pinning',
    hint: 'Allow post authors and moderators to pin a top discussion comment',
    group: 'Discussions & Polls',
  },
  {
    key: 'community_user_blocking_enabled',
    label: 'User Muting & Blocking',
    hint: 'Allow users to mute/block accounts across feeds, comments, and rooms',
    group: 'Safety & Live Rooms',
  },
  {
    key: 'community_reporting_enabled',
    label: 'In-App Abuse Reporting',
    hint: 'Enable reporting sheets on posts, comments, tier lists, and watch rooms',
    group: 'Safety & Live Rooms',
  },
  {
    key: 'community_tier_list_social_enabled',
    label: 'Tier List Likes, Bookmarks & Remix',
    hint: 'Enable public likes, saves, comments, and remix cloning on Tier Lists',
    group: 'Safety & Live Rooms',
  },
  {
    key: 'community_tier_list_creation_enabled',
    label: 'Tier List Creation',
    hint: 'Allow creating new S/A/B/C/D boards (existing showcase stays browsable)',
    group: 'Safety & Live Rooms',
  },
  {
    key: 'community_watch_party_ws_enabled',
    label: 'Watch Party Real-Time WebSocket',
    hint: 'Enable live WebSocket sync/chat (falls back cleanly when off)',
    group: 'Safety & Live Rooms',
  },
  {
    key: 'community_watch_party_embeds_enabled',
    label: 'Watch Party YouTube Embeds',
    hint: 'Allow host-selected safe YouTube companion embeds inside watch rooms',
    group: 'Safety & Live Rooms',
  },
  {
    key: 'community_gif_chat_enabled',
    label: 'GIFs & Anime Cards in Chat',
    hint: 'Allow attaching animated GIFs and rich Anime cards in Watch Party chat and post comments',
    group: 'Discussions & Polls',
  },
  {
    key: 'community_video_posts_enabled',
    label: 'Video Uploads in Posts',
    hint: 'Allow attaching MP4/WebM videos inside Community social posts and media carousels',
    group: 'Surface & Hub',
  },
  {
    key: 'community_link_previews_enabled',
    label: 'Site Link Open Graph Cards',
    hint: 'Automatically fetch and render Open Graph preview cards for shared external links',
    group: 'Surface & Hub',
  },
  {
    key: 'community_public_profiles_enabled',
    label: 'X-Style Public User Profiles',
    hint: 'Enable visitable creator profile pages, follow graphs, pinned posts, and activity tabs',
    group: 'Surface & Hub',
  },
  {
    key: 'community_profile_banners_enabled',
    label: 'Custom 3:1 Profile Banners',
    hint: 'Allow members to upload custom 3:1 header banner artwork on their public profiles',
    group: 'Surface & Hub',
  },
];

function formatSeconds(sec: number): string {
  const safe = Math.max(0, Math.floor(sec || 0));
  const m = Math.floor(safe / 60);
  const s = safe % 60;
  return `${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}`;
}

export const CommunityModerationConsole: React.FC<CommunityModerationConsoleProps> = ({
  canWriteFlags,
  canDeleteTierLists,
  onToast,
}) => {
  const qc = useQueryClient();
  const confirm = useConfirm();

  const [flagsOpen, setFlagsOpen] = useState(false);
  const [activeTab, setActiveTab] = useState<'rooms' | 'tier_lists' | 'comments'>('rooms');
  const [includeClosedRooms, setIncludeClosedRooms] = useState(false);
  const [tierQuery, setTierQuery] = useState('');
  const [includeHiddenTiers, setIncludeHiddenTiers] = useState(true);
  const [commentQuery, setCommentQuery] = useState('');
  const [kickInputs, setKickInputs] = useState<Record<string, string>>({});

  const settingsQuery = useQuery<SystemSettingItem[]>({
    queryKey: ['admin-settings'],
    queryFn: adminApi.listSettings,
  });

  const pollRooms = useActiveTabPolling(15000, activeTab === 'rooms');

  const roomsQuery = useQuery<AdminWatchPartyRoomItem[]>({
    queryKey: ['admin-community-watch-rooms', includeClosedRooms],
    queryFn: () => adminApi.listAdminWatchPartyRooms(includeClosedRooms),
    refetchInterval: pollRooms,
  });

  const tierListsQuery = useQuery<AdminTierListItem[]>({
    queryKey: ['admin-community-tier-lists', tierQuery, includeHiddenTiers],
    queryFn: () =>
      adminApi.listAdminTierLists({
        q: tierQuery.trim() || undefined,
        include_hidden: includeHiddenTiers,
      }),
  });

  const commentsQuery = useQuery<AdminCommentModItem[]>({
    queryKey: ['admin-community-comments', commentQuery],
    queryFn: () => adminApi.listAdminComments(commentQuery.trim() || undefined),
  });

  const settingMap = useMemo(() => {
    const map: Record<string, unknown> = {};
    for (const s of settingsQuery.data || []) {
      map[s.key] = s.value;
    }
    return map;
  }, [settingsQuery.data]);

  const updateFlagMut = useMutation({
    mutationFn: ({ key, value }: { key: string; value: unknown }) =>
      adminApi.updateSetting(key, value),
    onSuccess: (_res, vars) => {
      qc.invalidateQueries({ queryKey: ['admin-settings'] });
      qc.invalidateQueries({ queryKey: ['public-flags'] });
      onToast(`Updated '${vars.key}'`, 'ok');
    },
    onError: (err: unknown) => onToast(extractErrorMessage(err, 'Failed to update setting'), 'err'),
  });

  const kickUserMut = useMutation({
    mutationFn: ({ roomId, username }: { roomId: string; username: string }) =>
      adminApi.kickAdminWatchPartyUser(roomId, username, true),
    onSuccess: (_res, vars) => {
      qc.invalidateQueries({ queryKey: ['admin-community-watch-rooms'] });
      setKickInputs((prev) => ({ ...prev, [vars.roomId]: '' }));
      onToast(`Removed and banned '${vars.username}' from room`, 'ok');
    },
    onError: (err: unknown) => onToast(extractErrorMessage(err, 'Failed to kick user'), 'err'),
  });

  const closeRoomMut = useMutation({
    mutationFn: (roomId: string) => adminApi.closeAdminWatchPartyRoom(roomId),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-community-watch-rooms'] });
      onToast('Watch party room closed and participants disconnected', 'ok');
    },
    onError: (err: unknown) => onToast(extractErrorMessage(err, 'Failed to close room'), 'err'),
  });

  const modTierListMut = useMutation({
    mutationFn: ({
      id,
      patch,
    }: {
      id: string;
      patch: { is_featured?: boolean; is_hidden?: boolean };
    }) => adminApi.moderateAdminTierList(id, patch),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-community-tier-lists'] });
      onToast('Updated tier list moderation status', 'ok');
    },
    onError: (err: unknown) => onToast(extractErrorMessage(err, 'Failed to update tier list'), 'err'),
  });

  const deleteTierListMut = useMutation({
    mutationFn: (id: string) => adminApi.deleteAdminTierList(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-community-tier-lists'] });
      onToast('Permanently deleted tier list', 'ok');
    },
    onError: (err: unknown) => onToast(extractErrorMessage(err, 'Failed to delete tier list'), 'err'),
  });

  const deleteCommentMut = useMutation({
    mutationFn: (id: number) => adminApi.deleteAdminComment(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['admin-community-comments'] });
      onToast('Comment soft-deleted and audited', 'ok');
    },
    onError: (err: unknown) => onToast(extractErrorMessage(err, 'Failed to delete comment'), 'err'),
  });

  const handleCloseRoom = async (room: AdminWatchPartyRoomItem) => {
    const ok = await confirm({
      title: 'Force-Close Watch Party Room',
      message: `Close "${room.room_title}" (${room.anime_title} Ep ${room.episode_number}) and disconnect all active WebSocket viewers?`,
      confirmLabel: 'Close Room',
      variant: 'danger',
    });
    if (ok) closeRoomMut.mutate(room.id);
  };

  const handleKickUser = async (room: AdminWatchPartyRoomItem) => {
    const username = (kickInputs[room.id] || '').trim();
    if (!username) {
      onToast('Enter the participant handle to kick and ban', 'err');
      return;
    }
    const ok = await confirm({
      title: 'Kick & Ban Participant',
      message: `Immediately evict and ban @${username} from "${room.room_title}"?`,
      confirmLabel: 'Kick & Ban',
      variant: 'warning',
    });
    if (ok) kickUserMut.mutate({ roomId: room.id, username });
  };

  const handleDeleteTierList = async (tl: AdminTierListItem) => {
    const ok = await confirm({
      title: 'Delete Community Tier List',
      message: `Permanently delete "${tl.title}" by @${tl.user_handle}? This action is audited and cannot be undone.`,
      confirmLabel: 'Delete Permanently',
      variant: 'danger',
    });
    if (ok) deleteTierListMut.mutate(tl.id);
  };

  const handleDeleteComment = async (comment: AdminCommentModItem) => {
    const ok = await confirm({
      title: 'Remove Community Comment',
      message: `Soft-delete comment #${comment.id} by @${comment.author_username}?\n\n"${comment.body.slice(0, 140)}${comment.body.length > 140 ? '...' : ''}"`,
      confirmLabel: 'Soft Delete',
      variant: 'danger',
    });
    if (ok) deleteCommentMut.mutate(comment.id);
  };

  const refreshAll = () => {
    roomsQuery.refetch();
    tierListsQuery.refetch();
    commentsQuery.refetch();
    settingsQuery.refetch();
  };

  const editWindowValue = String(
    typeof settingMap.community_comment_edit_window_minutes === 'number'
      ? settingMap.community_comment_edit_window_minutes
      : 15
  );

  const activeFlagsCount = COMMUNITY_FLAG_DEFS.filter((d) =>
    typeof settingMap[d.key] === 'boolean' ? Boolean(settingMap[d.key]) : true
  ).length;

  return (
    <div className="space-y-4">
      {/* Overview Header & Controls */}
      <div className="glass-surface-primary rounded-2xl border border-slate-200 dark:border-white/10 p-5 space-y-4">
        <div className="flex flex-col lg:flex-row lg:items-center justify-between gap-4">
          <div className="flex items-start gap-3">
            <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-orange-500/12 text-orange-600 dark:text-orange-400 border border-orange-500/20">
              <IconShield className="w-5 h-5" />
            </div>
            <div>
              <h2 className="text-base sm:text-lg font-bold text-slate-900 dark:text-white">
                Community Operations &amp; Granular Governance
              </h2>
              <p className="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
                Live moderation across Watch Party WebSocket rooms, Community Tier Lists, Comments, Polls, and feature toggles.
              </p>
            </div>
          </div>

          <div className="flex flex-wrap items-center gap-2">
            <AppButton
              variant={flagsOpen ? 'primary' : 'secondary'}
              size="sm"
              leftIcon={<IconSliders className="w-3.5 h-3.5" />}
              rightIcon={flagsOpen ? <IconChevronUp className="w-3.5 h-3.5" /> : <IconChevronDown className="w-3.5 h-3.5" />}
              onClick={() => setFlagsOpen((prev) => !prev)}
            >
              Feature Flags ({activeFlagsCount}/{COMMUNITY_FLAG_DEFS.length})
            </AppButton>
            <AppButton
              variant="secondary"
              size="sm"
              leftIcon={<IconRefresh className="w-3.5 h-3.5" />}
              onClick={refreshAll}
            >
              Refresh All
            </AppButton>
          </div>
        </div>

        {/* Summary KPI Strip */}
        <div className="grid grid-cols-1 sm:grid-cols-3 gap-3">
          <div className="glass-nested-plain rounded-xl border border-slate-200/80 dark:border-white/10 px-4 py-3 flex items-center justify-between">
            <div>
              <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-500">
                Watch Party Rooms
              </div>
              <div className="text-xl font-bold text-slate-900 dark:text-white mt-0.5">
                {roomsQuery.data?.length ?? 0}
              </div>
            </div>
            <div className="h-9 w-9 rounded-lg bg-sky-500/10 text-sky-500 flex items-center justify-center">
              <IconTv className="w-4 h-4" />
            </div>
          </div>

          <div className="glass-nested-plain rounded-xl border border-slate-200/80 dark:border-white/10 px-4 py-3 flex items-center justify-between">
            <div>
              <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-500">
                Public Tier Lists
              </div>
              <div className="text-xl font-bold text-slate-900 dark:text-white mt-0.5">
                {tierListsQuery.data?.length ?? 0}
              </div>
            </div>
            <div className="h-9 w-9 rounded-lg bg-violet-500/10 text-violet-500 flex items-center justify-center">
              <IconLayers className="w-4 h-4" />
            </div>
          </div>

          <div className="glass-nested-plain rounded-xl border border-slate-200/80 dark:border-white/10 px-4 py-3 flex items-center justify-between">
            <div>
              <div className="text-[11px] font-semibold uppercase tracking-wider text-slate-500">
                Recent Comments Audited
              </div>
              <div className="text-xl font-bold text-slate-900 dark:text-white mt-0.5">
                {commentsQuery.data?.length ?? 0}
              </div>
            </div>
            <div className="h-9 w-9 rounded-lg bg-emerald-500/10 text-emerald-500 flex items-center justify-center">
              <IconPosts className="w-4 h-4" />
            </div>
          </div>
        </div>

        {/* Collapsible Granular Feature Flags Drawer */}
        {flagsOpen && (
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02] p-4 space-y-4">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3 border-b border-slate-200/80 dark:border-white/10 pb-3">
              <div>
                <h3 className="text-xs font-bold uppercase tracking-wider text-slate-800 dark:text-slate-100">
                  Granular Community Controls &amp; Feature Flags
                </h3>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                  {canWriteFlags
                    ? 'Changes sync to connected apps immediately through public feature flags.'
                    : 'View-only mode: Super Admin (settings:write) permission required to modify flags.'}
                </p>
              </div>
              <div className="flex items-center gap-2 shrink-0">
                <span className="text-xs font-medium text-slate-600 dark:text-slate-300 flex items-center gap-1">
                  <IconClock className="w-3.5 h-3.5 text-orange-500" />
                  Comment Edit Window:
                </span>
                <div className="w-40">
                  <CustomSelect
                    size="sm"
                    value={editWindowValue}
                    disabled={!canWriteFlags || updateFlagMut.isPending}
                    ariaLabel="Comment edit time window"
                    onChange={(v) =>
                      updateFlagMut.mutate({
                        key: 'community_comment_edit_window_minutes',
                        value: Number(v),
                      })
                    }
                    options={[
                      { value: '5', label: '5 minutes' },
                      { value: '15', label: '15 minutes' },
                      { value: '60', label: '60 minutes' },
                      { value: '0', label: 'Unlimited' },
                    ]}
                  />
                </div>
              </div>
            </div>

            <div className="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-3">
              {COMMUNITY_FLAG_DEFS.map((flag) => {
                const enabled =
                  typeof settingMap[flag.key] === 'boolean' ? Boolean(settingMap[flag.key]) : true;
                return (
                  <div
                    key={flag.key}
                    className="rounded-xl border border-slate-200/90 dark:border-white/10 bg-white dark:bg-[#111622] px-3.5 py-3 flex items-center justify-between gap-3"
                  >
                    <div className="min-w-0">
                      <div className="text-xs font-semibold text-slate-900 dark:text-white truncate">
                        {flag.label}
                      </div>
                      <div className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5 line-clamp-2">
                        {flag.hint}
                      </div>
                    </div>
                    <button
                      type="button"
                      role="switch"
                      aria-checked={enabled}
                      aria-label={`Toggle ${flag.label}`}
                      disabled={!canWriteFlags || updateFlagMut.isPending}
                      onClick={() => updateFlagMut.mutate({ key: flag.key, value: !enabled })}
                      className={`relative inline-flex h-5 w-9 shrink-0 cursor-pointer rounded-full border-2 border-transparent transition-colors disabled:opacity-50 disabled:cursor-not-allowed ${
                        enabled ? 'bg-orange-500' : 'bg-slate-300 dark:bg-slate-700'
                      }`}
                    >
                      <span
                        className={`pointer-events-none inline-block h-4 w-4 transform rounded-full bg-white shadow transition ${
                          enabled ? 'translate-x-4' : 'translate-x-0'
                        }`}
                      />
                    </button>
                  </div>
                );
              })}
            </div>
          </div>
        )}
      </div>

      {/* Sub-Console Tab Switcher */}
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="inline-flex flex-wrap rounded-xl border border-slate-200 dark:border-white/10 bg-slate-100 dark:bg-slate-900/80 p-1 text-xs font-semibold">
          {(
            [
              { id: 'rooms', label: 'Watch Party Rooms', count: roomsQuery.data?.length ?? 0 },
              { id: 'tier_lists', label: 'Public Tier Lists', count: tierListsQuery.data?.length ?? 0 },
              { id: 'comments', label: 'Comments Auditor', count: commentsQuery.data?.length ?? 0 },
            ] as const
          ).map((tab) => (
            <button
              key={tab.id}
              type="button"
              onClick={() => setActiveTab(tab.id)}
              className={`inline-flex items-center gap-2 px-3.5 py-1.5 rounded-lg transition cursor-pointer ${
                activeTab === tab.id
                  ? 'bg-white dark:bg-slate-800 text-orange-600 dark:text-orange-400 shadow-xs'
                  : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
              }`}
            >
              <span>{tab.label}</span>
              <span className="px-1.5 py-0.5 rounded-full text-[10px] bg-slate-200/80 dark:bg-slate-700 text-slate-700 dark:text-slate-200 font-bold">
                {tab.count}
              </span>
            </button>
          ))}
        </div>

        {activeTab === 'rooms' && (
          <label className="inline-flex items-center gap-2 text-xs font-medium text-slate-600 dark:text-slate-300 cursor-pointer select-none">
            <input
              type="checkbox"
              checked={includeClosedRooms}
              onChange={(e) => setIncludeClosedRooms(e.target.checked)}
              className="rounded accent-orange-500 cursor-pointer"
            />
            Include Closed Rooms
          </label>
        )}
      </div>

      {/* 1. WATCH PARTY ROOMS */}
      {activeTab === 'rooms' && (
        <div className="glass-surface-primary rounded-2xl border border-slate-200 dark:border-white/10 p-5 space-y-3">
          {roomsQuery.isLoading ? (
            <div className="py-10 text-center text-xs text-slate-500">Loading active watch party rooms...</div>
          ) : (roomsQuery.data?.length ?? 0) === 0 ? (
            <div className="py-10 text-center text-xs text-slate-500">
              No {includeClosedRooms ? '' : 'active '}watch party rooms right now.
            </div>
          ) : (
            <div className="grid grid-cols-1 xl:grid-cols-2 gap-3.5">
              {(roomsQuery.data || []).map((room) => (
                <div
                  key={room.id}
                  className="rounded-xl border border-slate-200/90 dark:border-white/10 bg-white/80 dark:bg-[#111622] p-4 space-y-3"
                >
                  <div className="flex items-start justify-between gap-3">
                    <div className="min-w-0">
                      <div className="flex flex-wrap items-center gap-2">
                        <span className="text-sm font-bold text-slate-900 dark:text-white truncate">
                          {room.room_title}
                        </span>
                        <span
                          className={`rounded-full px-2 py-0.5 text-[10px] font-bold uppercase border ${
                            room.is_closed
                              ? 'bg-slate-500/10 text-slate-500 border-slate-500/25'
                              : room.is_playing
                              ? 'bg-emerald-500/10 text-emerald-600 dark:text-emerald-400 border-emerald-500/25'
                              : 'bg-amber-500/10 text-amber-600 dark:text-amber-400 border-amber-500/25'
                          }`}
                        >
                          {room.is_closed ? 'Closed' : room.is_playing ? 'Playing Live' : 'Paused'}
                        </span>
                        {room.companion_youtube_id && (
                          <span className="rounded-full px-2 py-0.5 text-[10px] font-semibold bg-sky-500/10 text-sky-600 dark:text-sky-400 border border-sky-500/25">
                            YT Sync
                          </span>
                        )}
                      </div>
                      <div className="text-xs text-slate-500 dark:text-slate-400 mt-1">
                        {room.anime_title} · Ep {room.episode_number} · Host @{room.host_handle} ·{' '}
                        {room.member_count} online · {formatSeconds(room.current_timestamp_seconds)} /{' '}
                        {formatSeconds(room.duration_seconds)}
                      </div>
                      {room.co_host_handles.length > 0 && (
                        <div className="text-[11px] text-slate-500 mt-1">
                          Co-hosts: {room.co_host_handles.map((h) => `@${h}`).join(', ')}
                        </div>
                      )}
                    </div>

                    {!room.is_closed && (
                      <AppButton
                        variant="destructive"
                        size="sm"
                        leftIcon={<IconTrash className="w-3.5 h-3.5" />}
                        onClick={() => handleCloseRoom(room)}
                        disabled={closeRoomMut.isPending}
                      >
                        Close Room
                      </AppButton>
                    )}
                  </div>

                  {!room.is_closed && (
                    <div className="flex flex-col sm:flex-row sm:items-center gap-2 pt-2 border-t border-slate-200/70 dark:border-white/5">
                      <input
                        type="text"
                        aria-label={`Handle to kick and ban from room ${room.id}`}
                        value={kickInputs[room.id] || ''}
                        onChange={(e) =>
                          setKickInputs((prev) => ({ ...prev, [room.id]: e.target.value }))
                        }
                        placeholder="Handle to kick & ban (e.g. spammer_99)"
                        className="flex-1 rounded-lg border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-slate-900 px-3 py-1.5 text-xs text-slate-900 dark:text-white outline-none focus:border-orange-500"
                      />
                      <AppButton
                        variant="destructive"
                        size="sm"
                        leftIcon={<IconBan className="w-3.5 h-3.5" />}
                        onClick={() => handleKickUser(room)}
                        disabled={kickUserMut.isPending}
                      >
                        Kick &amp; Ban
                      </AppButton>
                    </div>
                  )}
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      {/* 2. PUBLIC TIER LISTS */}
      {activeTab === 'tier_lists' && (
        <div className="glass-surface-primary rounded-2xl border border-slate-200 dark:border-white/10 p-5 space-y-4">
          <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
            <div className="relative flex-1 max-w-md">
              <IconSearchMinimal className="w-4 h-4 text-slate-400 absolute left-3 top-1/2 -translate-y-1/2 pointer-events-none" />
              <input
                type="text"
                aria-label="Search tier lists by title or creator"
                value={tierQuery}
                onChange={(e) => setTierQuery(e.target.value)}
                placeholder="Search tier list title or creator handle..."
                className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 pl-9 pr-3 py-2 text-xs text-slate-900 dark:text-white outline-none focus:border-orange-500"
              />
            </div>
            <label className="inline-flex items-center gap-2 text-xs font-medium text-slate-600 dark:text-slate-300 cursor-pointer select-none">
              <input
                type="checkbox"
                checked={includeHiddenTiers}
                onChange={(e) => setIncludeHiddenTiers(e.target.checked)}
                className="rounded accent-orange-500 cursor-pointer"
              />
              Show Hidden Boards
            </label>
          </div>

          {tierListsQuery.isLoading ? (
            <div className="py-10 text-center text-xs text-slate-500">Loading tier lists...</div>
          ) : (tierListsQuery.data?.length ?? 0) === 0 ? (
            <div className="py-10 text-center text-xs text-slate-500">No tier lists match the current filter.</div>
          ) : (
            <div className="space-y-2.5">
              {(tierListsQuery.data || []).map((tl) => (
                <div
                  key={tl.id}
                  className="rounded-xl border border-slate-200/90 dark:border-white/10 bg-white/80 dark:bg-[#111622] px-4 py-3 flex flex-col md:flex-row md:items-center justify-between gap-3"
                >
                  <div className="min-w-0">
                    <div className="flex flex-wrap items-center gap-2">
                      <span className="text-sm font-semibold text-slate-900 dark:text-white truncate">
                        {tl.title}
                      </span>
                      {tl.is_featured && (
                        <span className="inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[10px] font-bold bg-orange-500/12 text-orange-600 dark:text-orange-400 border border-orange-500/25">
                          <IconDiamondTag className="w-3 h-3" />
                          Featured
                        </span>
                      )}
                      {tl.is_hidden && (
                        <span className="rounded-full px-2 py-0.5 text-[10px] font-bold bg-rose-500/12 text-rose-600 dark:text-rose-400 border border-rose-500/25">
                          Hidden
                        </span>
                      )}
                      <span className="rounded-full px-2 py-0.5 text-[10px] uppercase font-mono bg-slate-100 dark:bg-white/5 text-slate-500">
                        {tl.visibility}
                      </span>
                    </div>
                    <div className="flex flex-wrap items-center gap-3 text-[11px] text-slate-500 dark:text-slate-400 mt-1">
                      <span>by @{tl.user_handle}</span>
                      <span className="inline-flex items-center gap-1">
                        <IconHeart className="w-3 h-3 text-rose-400" />
                        {tl.likes_count} likes
                      </span>
                      <span className="inline-flex items-center gap-1">
                        <IconBookmarkRibbon className="w-3 h-3 text-amber-400" />
                        {tl.bookmarks_count} saves
                      </span>
                      <span>{tl.comments_count} comments</span>
                      <span>{tl.remixes_count} remixes</span>
                    </div>
                  </div>

                  <div className="flex flex-wrap items-center gap-2 shrink-0">
                    <AppButton
                      variant={tl.is_featured ? 'primary' : 'secondary'}
                      size="sm"
                      leftIcon={<IconCheckCircle className="w-3.5 h-3.5" />}
                      onClick={() =>
                        modTierListMut.mutate({ id: tl.id, patch: { is_featured: !tl.is_featured } })
                      }
                      disabled={modTierListMut.isPending}
                    >
                      {tl.is_featured ? 'Featured' : 'Feature'}
                    </AppButton>

                    <AppButton
                      variant="secondary"
                      size="sm"
                      leftIcon={tl.is_hidden ? <IconEye className="w-3.5 h-3.5" /> : <IconEyeOff className="w-3.5 h-3.5" />}
                      onClick={() =>
                        modTierListMut.mutate({ id: tl.id, patch: { is_hidden: !tl.is_hidden } })
                      }
                      disabled={modTierListMut.isPending}
                    >
                      {tl.is_hidden ? 'Restore' : 'Hide'}
                    </AppButton>

                    {canDeleteTierLists && (
                      <AppButton
                        variant="destructive"
                        size="sm"
                        leftIcon={<IconTrash className="w-3.5 h-3.5" />}
                        onClick={() => handleDeleteTierList(tl)}
                        disabled={deleteTierListMut.isPending}
                      >
                        Delete
                      </AppButton>
                    )}
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      {/* 3. COMMENTS AUDITOR */}
      {activeTab === 'comments' && (
        <div className="glass-surface-primary rounded-2xl border border-slate-200 dark:border-white/10 p-5 space-y-4">
          <div className="relative max-w-md">
            <IconSearchMinimal className="w-4 h-4 text-slate-400 absolute left-3 top-1/2 -translate-y-1/2 pointer-events-none" />
            <input
              type="text"
              aria-label="Search comments by text, username, or post title"
              value={commentQuery}
              onChange={(e) => setCommentQuery(e.target.value)}
              placeholder="Search comments by text, username, or post title..."
              className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-slate-900 pl-9 pr-3 py-2 text-xs text-slate-900 dark:text-white outline-none focus:border-orange-500"
            />
          </div>

          {commentsQuery.isLoading ? (
            <div className="py-10 text-center text-xs text-slate-500">Loading comment audit trail...</div>
          ) : (commentsQuery.data?.length ?? 0) === 0 ? (
            <div className="py-10 text-center text-xs text-slate-500">No active comments match your search.</div>
          ) : (
            <div className="space-y-2.5">
              {(commentsQuery.data || []).map((c) => (
                <div
                  key={c.id}
                  className="rounded-xl border border-slate-200/90 dark:border-white/10 bg-white/80 dark:bg-[#111622] px-4 py-3 flex flex-col sm:flex-row sm:items-center justify-between gap-3"
                >
                  <div className="min-w-0 space-y-1">
                    <div className="flex flex-wrap items-center gap-2 text-xs">
                      <span className="font-bold text-slate-900 dark:text-white">
                        @{c.author_username}
                      </span>
                      <span className="text-slate-400">· Post #{c.post_id}</span>
                      {c.post_title && (
                        <span className="text-slate-500 dark:text-slate-400 truncate max-w-xs">
                          ({c.post_title})
                        </span>
                      )}
                      {c.is_pinned && (
                        <span className="inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-[10px] font-semibold bg-amber-500/12 text-amber-600 dark:text-amber-400">
                          <IconPin className="w-3 h-3" />
                          Pinned
                        </span>
                      )}
                      <span className="text-[11px] text-slate-400">{c.likes_count} likes</span>
                    </div>
                    <p className="text-xs text-slate-700 dark:text-slate-200 break-words">
                      {c.body}
                    </p>
                  </div>

                  <AppButton
                    variant="destructive"
                    size="sm"
                    leftIcon={<IconTrash className="w-3.5 h-3.5" />}
                    onClick={() => handleDeleteComment(c)}
                    disabled={deleteCommentMut.isPending}
                    className="shrink-0 self-start sm:self-center"
                  >
                    Soft Delete
                  </AppButton>
                </div>
              ))}
            </div>
          )}
        </div>
      )}
    </div>
  );
};
