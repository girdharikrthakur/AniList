import React, { useEffect, useId, useRef, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useDialogAccessibility } from '../hooks/useDialogAccessibility';
import {
  IconSliders,
  IconBell,
  IconLock,
  IconZap,
  IconAlertTriangle,
  IconCloud,
  IconDatabase,
  IconX,
  IconShield,
  IconEditMinimal,
} from '../components/MinimalistIcons';
import {
  adminApi,
} from '../lib/api';
import { LlmProviderConfigPanel } from '../components/LlmProviderConfigPanel';
import { GifProviderConfigPanel } from '../components/GifProviderConfigPanel';
import { extractErrorMessage } from '../lib/errorUtils';
import { AppTabs } from '../components/ui';
import { hasPermission } from '../lib/rbac';
import { lazyWithRetry } from '../lib/lazyWithRetry';
import { SettingSwitch } from '../components/settings/SettingSwitch';
import type {
  UserProfile,
} from '../types/admin';

const SettingsFeaturesTab = lazyWithRetry(() => import('../components/settings/SettingsFeaturesTab'), 'SettingsFeaturesTab');
const SettingsOperationsTab = lazyWithRetry(() => import('../components/settings/SettingsOperationsTab'), 'SettingsOperationsTab');
const SettingsStorageTab = lazyWithRetry(() => import('../components/settings/SettingsStorageTab'), 'SettingsStorageTab');
const SettingsRedisTab = lazyWithRetry(() => import('../components/settings/SettingsRedisTab'), 'SettingsRedisTab');
const SettingsAuthSecurityTab = lazyWithRetry(() => import('../components/settings/SettingsAuthSecurityTab'), 'SettingsAuthSecurityTab');
const SettingsBroadcastTab = lazyWithRetry(() => import('../components/settings/SettingsBroadcastTab'), 'SettingsBroadcastTab');

void SettingSwitch;

interface SettingsPageProps {
  currentUser?: UserProfile;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
  onNavigate?: (tab: string) => void;
  requestedSubTab?: { subTab: string; nonce: number } | null;
}

type SettingsTab =
  | 'features'
  | 'operations'
  | 'storage'
  | 'redis'
  | 'auth-security'
  | 'ai-llm'
  | 'broadcast';

const VALID_SETTINGS_TABS: readonly SettingsTab[] = [
  'features',
  'operations',
  'storage',
  'redis',
  'auth-security',
  'ai-llm',
  'broadcast',
];

export const SettingsPage: React.FC<SettingsPageProps> = ({
  currentUser,
  onToast,
  onNavigate,
  requestedSubTab,
}) => {
  const qc = useQueryClient();
  const canReadSensitiveSettings =
    !currentUser || hasPermission(currentUser, 'settings:read') || hasPermission(currentUser, 'settings:write');
  const canWriteSettings = !currentUser || hasPermission(currentUser, 'settings:write');
  const canBackup = !currentUser || hasPermission(currentUser, 'backups:create');
  const [activeTab, setActiveTab] = useState<SettingsTab>('features');

  useEffect(() => {
    if (!requestedSubTab?.subTab) return;
    const candidate = requestedSubTab.subTab as SettingsTab;
    if (!VALID_SETTINGS_TABS.includes(candidate)) return;
    if (
      (candidate === 'storage' || candidate === 'redis' || candidate === 'auth-security') &&
      !canReadSensitiveSettings
    ) {
      return;
    }
    setActiveTab(candidate);
  }, [requestedSubTab, canReadSensitiveSettings]);
  // Broadcast Console Form State
  const [draftStrings, setDraftStrings] = useState<Record<string, string>>({});
  const [showLaunchAdModal, setShowLaunchAdModal] = useState(false);
  const [adTargetKey, setAdTargetKey] = useState<
    'launch_ad_payload' | 'detail_sidebar_ad_payload' | 'detail_sidebar_ad_secondary_payload'
  >('launch_ad_payload');
  const [adTitle, setAdTitle] = useState('');
  const [adSubtitle, setAdSubtitle] = useState('');
  const [adBadge, setAdBadge] = useState('Sponsored');
  const [adImageUrl, setAdImageUrl] = useState('');
  const [adActionLabel, setAdActionLabel] = useState('Learn More');
  const [adActionUrl, setAdActionUrl] = useState('');

  // Generic JSON Object Editor Modal State
  const [editingObjectKey, setEditingObjectKey] = useState<string | null>(null);
  const [editingObjectJson, setEditingObjectJson] = useState<string>('');
  const [jsonError, setJsonError] = useState<string | null>(null);

  const launchAdDialogRef = useRef<HTMLDivElement>(null);
  const launchAdTitleId = useId();
  const adTitleInputId = useId();
  const adSubtitleInputId = useId();
  const adBadgeInputId = useId();
  const adActionLabelInputId = useId();
  const adImageUrlInputId = useId();
  const adActionUrlInputId = useId();

  const jsonDialogRef = useRef<HTMLDivElement>(null);
  const jsonTitleId = useId();

  useDialogAccessibility({
    isOpen: showLaunchAdModal,
    onClose: () => setShowLaunchAdModal(false),
    containerRef: launchAdDialogRef,
  });
  useDialogAccessibility({
    isOpen: Boolean(editingObjectKey),
    onClose: () => setEditingObjectKey(null),
    containerRef: jsonDialogRef,
  });


  const settingsQuery = useQuery({
    queryKey: ['admin-settings'],
    queryFn: adminApi.listSettings,
  });

  const updateSettingMut = useMutation({
    mutationFn: ({ key, value }: { key: string; value: unknown }) =>
      adminApi.updateSetting(key, value),
    onSuccess: (item) => {
      qc.invalidateQueries({ queryKey: ['admin-settings'] });
      qc.invalidateQueries({ queryKey: ['admin-notification-stats'] });
      qc.invalidateQueries({ queryKey: ['admin-audit-logs'] });
      onToast(`Updated "${item.key}"`);
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Setting update failed (requires admin/super_admin)');
      onToast(msg, 'err');
    },
  });

  const bulkUpdateSettingsMut = useMutation({
    mutationFn: (settingsMap: Record<string, unknown>) =>
      adminApi.bulkUpdateSettings(settingsMap),
    onSuccess: (items) => {
      qc.invalidateQueries({ queryKey: ['admin-settings'] });
      qc.invalidateQueries({ queryKey: ['admin-notification-stats'] });
      qc.invalidateQueries({ queryKey: ['admin-audit-logs'] });
      onToast(`Updated ${items.length} detail section flags`);
    },
    onError: (err: unknown) => {
      const msg = extractErrorMessage(err, 'Bulk setting update failed (requires admin/super_admin)');
      onToast(msg, 'err');
    },
  });

  const settingsMap = new Map((settingsQuery.data ?? []).map((s) => [s.key, s]));
  const getSetting = (key: string) => settingsMap.get(key);

  const handleSaveStringSetting = (key: string) => {
    const val = draftStrings[key];
    if (val === undefined) return;
    updateSettingMut.mutate({ key, value: val });
  };

  const handleSaveNumberSetting = (key: string, num: number) => {
    if (isNaN(num) || num < 1) {
      onToast('Please enter a valid positive number (minimum 1).', 'err');
      return;
    }
    updateSettingMut.mutate({ key, value: num });
  };

  const KNOWN_FLAG_KEYS = new Set([
    'feature_notifications_enabled',
    'feature_notifications_os_enabled',
    'feature_notifications_card_bell_enabled',
    'feature_notifications_watchlist_enabled',
    'feature_notifications_interests_enabled',
    'feature_notifications_posts_enabled',
    'feature_notifications_schedule_enabled',
    'notifications_default_lead_minutes',
    'notifications_interest_daily_cap',
    'notifications_retention_days',
    'page_feed_enabled',
    'page_social_enabled',
    'community_posts_enabled',
    'social_post_review_required',
    'blocked_post_terms',
    'page_schedule_enabled',
    'page_tier_list_enabled',
    'page_compare_enabled',
    'page_tournaments_enabled',
    'page_watch_party_enabled',
    'community_hub_subnav_enabled',
    'community_polls_enabled',
    'community_comment_likes_enabled',
    'community_comment_editing_enabled',
    'community_comment_edit_window_minutes',
    'community_comment_pinning_enabled',
    'community_user_blocking_enabled',
    'community_reporting_enabled',
    'community_tier_list_social_enabled',
    'community_tier_list_creation_enabled',
    'community_watch_party_ws_enabled',
    'community_watch_party_embeds_enabled',
    'community_gif_chat_enabled',
    'community_video_posts_enabled',
    'community_link_previews_enabled',
    'community_public_profiles_enabled',
    'community_profile_banners_enabled',
    'page_goblin_list_enabled',
    'page_goblin_conspiracy_enabled',
    'goblin_list_hero_enabled',
    'goblin_list_weekly_picks_enabled',
    'goblin_list_hidden_gems_enabled',
    'goblin_list_archives_enabled',
    'goblin_conspiracy_game_enabled',
    'goblin_conspiracy_daily_challenge_enabled',
    'goblin_conspiracy_stories_enabled',
    'goblin_conspiracy_reactions_enabled',
    'section_hero_slideshow_enabled',
    'section_podium_enabled',
    'section_recommendations_rail_enabled',
    'section_new_episodes_rail_enabled',
    'section_schedule_bar_enabled',
    'section_genre_rails_enabled',
    'feature_launch_ad_enabled',
    'launch_ad_payload',
    'feature_detail_sidebar_ad_enabled',
    'detail_sidebar_ad_payload',
    'detail_sidebar_ad_secondary_payload',
    'detail_sidebar_ad_default_slot',
    'community_social_links',
    'mvp_mode',
    'vibe_search_enabled',
    'feature_manga_bridge_enabled',
    'feature_binge_planner_enabled',
    'feature_franchise_graph_enabled',
    'feature_seiyuu_graph_enabled',
    'feature_theme_vault_enabled',
    'feature_journey_receipt_enabled',
    'feature_calendar_sync_enabled',
    'feature_creator_studio_enabled',
    'detail_section_trailer_enabled',
    'detail_section_ratings_enabled',
    'detail_section_audio_tracks_enabled',
    'detail_section_specs_enabled',
    'detail_section_alt_titles_enabled',
    'detail_section_synopsis_enabled',
    'detail_section_tags_enabled',
    'detail_section_gallery_enabled',
    'detail_section_streaming_enabled',
    'detail_section_characters_enabled',
    'detail_section_episode_guide_enabled',
    'detail_section_staff_enabled',
    'detail_section_recommendations_enabled',
    'detail_section_social_links_enabled',
    'maintenance_mode',
    'allow_registration',
    'anitrack_ratings_enabled',
    'anilist_sync_enabled',
    'social_webhooks_enabled',
    'max_watchlist_guest_preview',
    'discord_webhook_url',
    'telegram_bot_token',
    'telegram_channel_id',
    'discover_rails_config',
    'storage_config',
    'auth_security_config',
    'auth_email_config',
    'auth_oauth_config',
    'redis_config',
    'admin_max_concurrent_sessions',
    'content_studio_settings',
    'rate_limit_enabled',
    'jikan_enabled',
    'sync_airing_hours',
    'sync_finished_days',
    'max_daily_llm_tokens',
    'max_daily_email_dispatches',
  ]);

  const openLaunchAdModal = (
    targetKey:
      | 'launch_ad_payload'
      | 'detail_sidebar_ad_payload'
      | 'detail_sidebar_ad_secondary_payload' = 'launch_ad_payload',
  ) => {
    const raw = getSetting(targetKey)?.value;
    const p = (typeof raw === 'object' && raw !== null ? raw : {}) as Record<string, string>;
    const isSecondary = targetKey === 'detail_sidebar_ad_secondary_payload';
    setAdTargetKey(targetKey);
    setAdTitle(
      p.title || (isSecondary ? 'AniTrack Desktop Companion' : 'AniTrack Supporter Pro'),
    );
    setAdSubtitle(
      p.subtitle ||
        (isSecondary
          ? 'Auto-scrobble local anime playback from mpv & VLC directly to your AniList & AniTrack watchlist.'
          : 'Support independent anime tracking & get exclusive badges, custom theme styles, and cloud backups.'),
    );
    setAdBadge(p.badge_label || (isSecondary ? 'Featured' : 'Sponsored'));
    setAdImageUrl(
      p.image_url ||
        (isSecondary
          ? 'https://images.unsplash.com/photo-1542751371-adc38448a05e?w=800&auto=format&fit=crop&q=80'
          : 'https://images.unsplash.com/photo-1578632767115-351597cf2477?w=800&auto=format&fit=crop&q=80'),
    );
    setAdActionLabel(p.action_label || (isSecondary ? 'Get Companion' : 'Learn More'));
    setAdActionUrl(p.action_url || 'https://github.com');
    setShowLaunchAdModal(true);
  };

  const handleSaveLaunchAd = async (e: React.FormEvent) => {
    e.preventDefault();
    const payload = {
      title: adTitle.trim(),
      subtitle: adSubtitle.trim(),
      badge_label: adBadge.trim() || 'Sponsored',
      image_url: adImageUrl.trim(),
      action_label: adActionLabel.trim() || 'Learn More',
      action_url: adActionUrl.trim(),
    };
    try {
      await updateSettingMut.mutateAsync({ key: adTargetKey, value: payload });
      setShowLaunchAdModal(false);
    } catch {
      // Error toast is handled by updateSettingMut.onError
    }
  };

  const openObjectEditor = (key: string, value: unknown) => {
    setEditingObjectKey(key);
    setEditingObjectJson(JSON.stringify(value, null, 2));
    setJsonError(null);
  };

  const handleSaveObjectJson = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!editingObjectKey) return;
    try {
      const parsed = JSON.parse(editingObjectJson);
      await updateSettingMut.mutateAsync({ key: editingObjectKey, value: parsed });
      setEditingObjectKey(null);
      setJsonError(null);
    } catch (err: unknown) {
      if (err instanceof SyntaxError) {
        setJsonError(err.message || 'Invalid JSON syntax');
      }
      // API error toast is handled by updateSettingMut.onError
    }
  };

  const unmappedSettings = (settingsQuery.data ?? []).filter((s) => !KNOWN_FLAG_KEYS.has(s.key));

  return (
    <div className="space-y-6">
      {/* Header & Tabs */}
      <div className="space-y-4">
        <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
          <div className="flex items-center gap-3 min-w-0">
            <div className="h-10 w-10 rounded-xl bg-gradient-to-br from-orange-500/20 to-amber-500/10 border border-orange-500/25 flex items-center justify-center text-orange-500 shrink-0">
              <IconSliders className="h-5 w-5" />
            </div>
            <div className="min-w-0">
              <h1 className="text-xl font-bold tracking-tight text-slate-900 dark:text-white">
                System Settings &amp; Governance
              </h1>
              <p className="text-xs text-slate-500 dark:text-slate-400">
                Control client remote feature switches, operational guardrails, object storage, caching, auth identity providers, and broadcasts.
              </p>
            </div>
          </div>
          {!canWriteSettings && (
            <span className="inline-flex items-center gap-1.5 rounded-lg border border-amber-500/30 bg-amber-500/10 px-2.5 py-1 text-[11px] font-semibold text-amber-600 dark:text-amber-300 shrink-0 self-start sm:self-auto">
              <IconLock className="h-3.5 w-3.5" />
              Read-Only Mode
            </span>
          )}
        </div>

        {/* Semantic Sub-Navigation */}
        <div className="flex items-center">
          <AppTabs
            size="md"
            value={activeTab}
            onChange={(tab) => setActiveTab(tab)}
            className="max-w-full"
            items={[
              { id: 'features', label: 'App Features', icon: <IconSliders className="h-3.5 w-3.5" /> },
              { id: 'operations', label: 'Operations & Security', icon: <IconLock className="h-3.5 w-3.5" /> },
              ...(canReadSensitiveSettings
                ? [
                    { id: 'storage' as const, label: 'Cloudflare R2 & Storage', icon: <IconCloud className="h-3.5 w-3.5" /> },
                    { id: 'redis' as const, label: 'Redis & Cache', icon: <IconDatabase className="h-3.5 w-3.5" /> },
                    { id: 'auth-security' as const, label: 'Auth & Identity', icon: <IconShield className="h-3.5 w-3.5" /> },
                  ]
                : []),
              { id: 'ai-llm', label: 'APIs & AI Keys', icon: <IconZap className="h-3.5 w-3.5" /> },
              { id: 'broadcast', label: 'Social Broadcast', icon: <IconBell className="h-3.5 w-3.5" /> },
            ]}
          />
        </div>
      </div>

      {!canWriteSettings && (
        <div className="rounded-xl border border-amber-500/30 bg-amber-500/10 px-4 py-3 flex items-center gap-2.5 text-xs text-amber-700 dark:text-amber-300">
          <IconAlertTriangle className="h-4 w-4 shrink-0" />
          <span>
            Read-only access: your role has <code className="font-mono">settings:read</code> without{' '}
            <code className="font-mono">settings:write</code>. Sign in as a Super Admin or request write permission to save changes.
          </span>
        </div>
      )}


      <React.Suspense
        fallback={
          <div className="rounded-xl border border-slate-200/80 dark:border-white/10 p-8 text-center text-xs text-slate-400">
            Loading settings panel...
          </div>
        }
      >
        {activeTab === 'features' && (
          <SettingsFeaturesTab
            canReadSensitiveSettings={canReadSensitiveSettings}
            canWriteSettings={canWriteSettings}
            getSetting={getSetting}
            updateSettingMut={updateSettingMut}
            bulkUpdateSettingsMut={bulkUpdateSettingsMut}
            openLaunchAdModal={openLaunchAdModal}
            onSelectTab={setActiveTab}
            onNavigate={onNavigate}
            onToast={onToast}
          />
        )}

        {activeTab === 'operations' && (
          <SettingsOperationsTab
            canBackup={canBackup}
            canWriteSettings={canWriteSettings}
            settingsQuery={settingsQuery}
            settingsMap={settingsMap}
            getSetting={getSetting}
            draftStrings={draftStrings}
            setDraftStrings={setDraftStrings}
            handleSaveStringSetting={handleSaveStringSetting}
            handleSaveNumberSetting={handleSaveNumberSetting}
            updateSettingMut={updateSettingMut}
            unmappedSettings={unmappedSettings}
            openObjectEditor={openObjectEditor}
            openLaunchAdModal={openLaunchAdModal}
            onSelectTab={setActiveTab}
            onToast={onToast}
          />
        )}

        {activeTab === 'storage' && canReadSensitiveSettings && (
          <SettingsStorageTab canWriteSettings={canWriteSettings} onToast={onToast} />
        )}

        {activeTab === 'redis' && canReadSensitiveSettings && (
          <SettingsRedisTab canWriteSettings={canWriteSettings} onToast={onToast} />
        )}

        {activeTab === 'auth-security' && canReadSensitiveSettings && (
          <SettingsAuthSecurityTab
            canReadSensitiveSettings={canReadSensitiveSettings}
            canWriteSettings={canWriteSettings}
            onToast={onToast}
          />
        )}

        {activeTab === 'broadcast' && (
          <SettingsBroadcastTab
            canWriteSettings={canWriteSettings}
            getSetting={getSetting}
            draftStrings={draftStrings}
            setDraftStrings={setDraftStrings}
            handleSaveStringSetting={handleSaveStringSetting}
            onToast={onToast}
          />
        )}

        {activeTab === 'ai-llm' && (
          <div className="space-y-6 animate-tab-enter gpu-layer">
            <LlmProviderConfigPanel onToast={onToast} />
            {canReadSensitiveSettings && (
              <GifProviderConfigPanel onToast={onToast} canWrite={canWriteSettings} />
            )}
          </div>
        )}
      </React.Suspense>

      {showLaunchAdModal && (
        <div
          ref={launchAdDialogRef}
          role="dialog"
          aria-modal="true"
          aria-labelledby={launchAdTitleId}
          tabIndex={-1}
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setShowLaunchAdModal(false);
          }}
          className="fixed inset-0 z-[200] flex items-center justify-center bg-slate-950/70 backdrop-blur-sm p-4 overflow-y-auto"
        >
          <div className="glass-surface-overlay relative w-full max-w-2xl rounded-2xl border border-slate-200/80 dark:border-white/10 overflow-hidden animate-scale-in my-8">
            <div className="flex items-center justify-between px-6 py-4 border-b border-slate-100 dark:border-white/5 bg-slate-50/50 dark:bg-white/[0.02]">
              <div>
                <h3 id={launchAdTitleId} className="text-base font-bold text-slate-900 dark:text-slate-100 flex items-center gap-2">
                  <IconSliders className="h-4 w-4 text-orange-500" />
                  {adTargetKey === 'detail_sidebar_ad_payload'
                    ? 'Anime Detail Sidebar Ad Card (#1)'
                    : adTargetKey === 'detail_sidebar_ad_secondary_payload'
                      ? 'Anime Detail Sidebar Ad Card (#2)'
                      : 'App Launch Announcement & Sponsor Card'}
                </h3>
                <p className="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
                  {adTargetKey === 'detail_sidebar_ad_payload'
                    ? 'Configure primary sponsor card #1 shown below social links in the Anime Detail sidebar.'
                    : adTargetKey === 'detail_sidebar_ad_secondary_payload'
                      ? 'Configure secondary sponsor card #2 for the Anime Detail sidebar.'
                      : 'Configure the banner, copy, and call-to-action button displayed when users launch the app.'}
                </p>
              </div>
              <button
                type="button"
                aria-label="Close announcement modal"
                onClick={() => setShowLaunchAdModal(false)}
                className="p-1.5 rounded-lg text-slate-400 hover:text-slate-600 dark:hover:text-slate-200 hover:bg-slate-100 dark:hover:bg-white/5 transition"
              >
                <IconX className="h-5 w-5" />
              </button>
            </div>

            <form onSubmit={handleSaveLaunchAd} className="p-6 space-y-5">
              <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                <div className="sm:col-span-2">
                  <label htmlFor={adTitleInputId} className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5">
                    Announcement Title
                  </label>
                  <input
                    id={adTitleInputId}
                    type="text"
                    required
                    value={adTitle}
                    onChange={(e) => setAdTitle(e.target.value)}
                    placeholder="e.g. AniTrack Supporter Pro"
                    className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3.5 py-2 text-xs outline-none focus:border-orange-500 text-slate-900 dark:text-slate-100"
                  />
                </div>

                <div className="sm:col-span-2">
                  <label htmlFor={adSubtitleInputId} className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5">
                    Announcement Subtitle / Description
                  </label>
                  <textarea
                    id={adSubtitleInputId}
                    rows={2}
                    required
                    value={adSubtitle}
                    onChange={(e) => setAdSubtitle(e.target.value)}
                    placeholder="e.g. Support independent anime tracking & get exclusive badges, custom theme styles, and cloud backups."
                    className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3.5 py-2 text-xs outline-none focus:border-orange-500 text-slate-900 dark:text-slate-100"
                  />
                </div>

                <div>
                  <label htmlFor={adBadgeInputId} className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5">
                    Badge Label
                  </label>
                  <input
                    id={adBadgeInputId}
                    type="text"
                    value={adBadge}
                    onChange={(e) => setAdBadge(e.target.value)}
                    placeholder="e.g. Sponsored or Announcement"
                    className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3.5 py-2 text-xs outline-none focus:border-orange-500 text-slate-900 dark:text-slate-100"
                  />
                </div>

                <div>
                  <label htmlFor={adActionLabelInputId} className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5">
                    Action Button Label
                  </label>
                  <input
                    id={adActionLabelInputId}
                    type="text"
                    value={adActionLabel}
                    onChange={(e) => setAdActionLabel(e.target.value)}
                    placeholder="e.g. Learn More or Upgrade"
                    className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3.5 py-2 text-xs outline-none focus:border-orange-500 text-slate-900 dark:text-slate-100"
                  />
                </div>

                <div className="sm:col-span-2">
                  <label htmlFor={adImageUrlInputId} className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5">
                    Banner Image URL
                  </label>
                  <input
                    id={adImageUrlInputId}
                    type="url"
                    value={adImageUrl}
                    onChange={(e) => setAdImageUrl(e.target.value)}
                    placeholder="https://images.unsplash.com/..."
                    className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3.5 py-2 text-xs font-mono outline-none focus:border-orange-500 text-slate-900 dark:text-slate-100"
                  />
                </div>

                <div className="sm:col-span-2">
                  <label htmlFor={adActionUrlInputId} className="block text-xs font-semibold text-slate-700 dark:text-slate-300 mb-1.5">
                    Destination Action URL
                  </label>
                  <input
                    id={adActionUrlInputId}
                    type="text"
                    value={adActionUrl}
                    onChange={(e) => setAdActionUrl(e.target.value)}
                    placeholder="https://github.com or app deep link"
                    className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.03] px-3.5 py-2 text-xs font-mono outline-none focus:border-orange-500 text-slate-900 dark:text-slate-100"
                  />
                </div>
              </div>

              {/* Live Preview Box */}
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-white/[0.02] p-4 space-y-2">
                <span className="text-[10px] font-bold uppercase tracking-wider text-slate-400">
                  Live Preview
                </span>
                <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-4 flex gap-3.5 items-center">
                  {adImageUrl ? (
                    <img
                      src={adImageUrl}
                      alt="Banner Preview"
                      className="w-16 h-16 rounded-lg object-cover border border-slate-200 dark:border-white/10 shrink-0"
                    />
                  ) : (
                    <div className="w-16 h-16 rounded-lg bg-orange-500/10 border border-orange-500/20 flex items-center justify-center shrink-0 text-orange-500 font-bold text-xs uppercase">
                      Banner
                    </div>
                  )}
                  <div className="min-w-0 flex-1">
                    <div className="flex items-center gap-2">
                      <span className="text-[10px] font-bold uppercase tracking-wider px-2 py-0.5 rounded bg-orange-500/15 text-orange-600 dark:text-orange-400">
                        {adBadge || 'Sponsored'}
                      </span>
                      <h4 className="text-xs font-bold text-slate-900 dark:text-slate-100 truncate">
                        {adTitle || 'Title Placeholder'}
                      </h4>
                    </div>
                    <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1 line-clamp-2">
                      {adSubtitle || 'Subtitle description placeholder text goes here...'}
                    </p>
                  </div>
                  <div className="shrink-0">
                    <span className="px-3 py-1.5 rounded-lg bg-orange-600 text-white text-xs font-semibold">
                      {adActionLabel || 'Action'}
                    </span>
                  </div>
                </div>
              </div>

              <div className="flex items-center justify-end gap-3 pt-3 border-t border-slate-100 dark:border-white/5">
                <button
                  type="button"
                  onClick={() => setShowLaunchAdModal(false)}
                  className="px-4 py-2 rounded-xl text-xs font-semibold text-slate-600 dark:text-slate-400 hover:bg-slate-100 dark:hover:bg-white/5 transition cursor-pointer"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={updateSettingMut.isPending}
                  className="px-5 py-2 rounded-xl bg-orange-600 hover:bg-orange-500 disabled:opacity-50 text-white text-xs font-semibold shadow-xs transition cursor-pointer"
                >
                  {updateSettingMut.isPending ? 'Saving...' : 'Save Announcement Payload'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}

      {/* ── Generic JSON Object Parameter Editor Modal ────────────────── */}
      {editingObjectKey && (
        <div
          ref={jsonDialogRef}
          role="dialog"
          aria-modal="true"
          aria-labelledby={jsonTitleId}
          tabIndex={-1}
          onMouseDown={(e) => {
            if (e.target === e.currentTarget) setEditingObjectKey(null);
          }}
          className="fixed inset-0 z-[200] flex items-center justify-center bg-slate-950/70 backdrop-blur-sm p-4 overflow-y-auto"
        >
          <div className="glass-surface-overlay relative w-full max-w-xl rounded-2xl border border-slate-200/80 dark:border-white/10 overflow-hidden animate-scale-in my-8">
            <div className="flex items-center justify-between px-6 py-4 border-b border-slate-100 dark:border-white/5 bg-slate-50/50 dark:bg-white/[0.02]">
              <div>
                <h3 id={jsonTitleId} className="text-base font-bold text-slate-900 dark:text-slate-100 flex items-center gap-2">
                  <IconEditMinimal className="h-4 w-4 text-orange-500" />
                  Edit Parameter: <span className="font-mono text-orange-500">{editingObjectKey}</span>
                </h3>
                <p className="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
                  Update structured JSON object value. Ensure correct JSON formatting before saving.
                </p>
              </div>
              <button
                type="button"
                aria-label="Close JSON parameter editor"
                onClick={() => setEditingObjectKey(null)}
                className="p-1.5 rounded-lg text-slate-400 hover:text-slate-600 dark:hover:text-slate-200 hover:bg-slate-100 dark:hover:bg-white/5 transition"
              >
                <IconX className="h-5 w-5" />
              </button>
            </div>

            <form onSubmit={handleSaveObjectJson} className="p-6 space-y-4">
              <div>
                <textarea
                  aria-label={`JSON value for ${editingObjectKey}`}
                  rows={12}
                  required
                  value={editingObjectJson}
                  onChange={(e) => {
                    setEditingObjectJson(e.target.value);
                    setJsonError(null);
                  }}
                  className="w-full rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50 dark:bg-black/30 p-3.5 text-xs font-mono outline-none focus:border-orange-500 text-slate-800 dark:text-slate-200 leading-relaxed"
                />
              </div>

              {jsonError && (
                <div className="rounded-xl border border-rose-500/30 bg-rose-500/10 p-3 text-xs text-rose-500 flex items-start gap-2">
                  <IconAlertTriangle className="h-4 w-4 shrink-0 mt-0.5" />
                  <div>
                    <span className="font-bold">JSON Syntax Error:</span> {jsonError}
                  </div>
                </div>
              )}

              <div className="flex items-center justify-end gap-3 pt-2 border-t border-slate-100 dark:border-white/5">
                <button
                  type="button"
                  onClick={() => setEditingObjectKey(null)}
                  className="px-4 py-2 rounded-xl text-xs font-semibold text-slate-600 dark:text-slate-400 hover:bg-slate-100 dark:hover:bg-white/5 transition cursor-pointer"
                >
                  Cancel
                </button>
                <button
                  type="submit"
                  disabled={updateSettingMut.isPending}
                  className="px-5 py-2 rounded-xl bg-orange-600 hover:bg-orange-500 disabled:opacity-50 text-white text-xs font-semibold shadow-xs transition cursor-pointer"
                >
                  {updateSettingMut.isPending ? 'Saving...' : 'Save JSON Payload'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
};
