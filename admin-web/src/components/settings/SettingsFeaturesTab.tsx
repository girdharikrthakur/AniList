import React, { useState } from 'react';
import { useMutation, useQuery, useQueryClient, type UseMutationResult } from '@tanstack/react-query';
import {
  IconSliders,
  IconSend,
  IconBell,
  IconCheckCircle,
  IconXCircle,
  IconLayers,
  IconZap,
  IconExternalLink,
  IconSearchMinimal,
  IconAlertTriangle,
  IconRefresh,
  IconX,
  IconShield,
  IconKey,
  IconEditMinimal,
  IconTarget,
} from '../MinimalistIcons';
import { SocialLinksConfigPanel } from '../SocialLinksConfigPanel';
import { CustomSelect } from '../CustomDropdown';
import { AppButton } from '../ui';
import { SettingSwitch } from './SettingSwitch';
import { adminApi } from '../../lib/api';
import { extractErrorMessage } from '../../lib/errorUtils';
import type {
  AdminNotificationStats,
  AuthSecurityConfig,
  NotificationCategoryType,
  SystemSettingItem,
} from '../../types/admin';

interface SettingsFeaturesTabProps {
  canReadSensitiveSettings: boolean;
  canWriteSettings: boolean;
  getSetting: (key: string) => SystemSettingItem | undefined;
  updateSettingMut: UseMutationResult<SystemSettingItem, unknown, { key: string; value: unknown }>;
  bulkUpdateSettingsMut: UseMutationResult<SystemSettingItem[], unknown, Record<string, unknown>>;
  openLaunchAdModal: (targetKey?: 'launch_ad_payload' | 'detail_sidebar_ad_payload' | 'detail_sidebar_ad_secondary_payload') => void;
  onSelectTab: (tab: 'features' | 'operations' | 'storage' | 'redis' | 'auth-security' | 'ai-llm' | 'broadcast') => void;
  onNavigate?: (tab: string) => void;
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
}

export const SettingsFeaturesTab: React.FC<SettingsFeaturesTabProps> = ({
  canReadSensitiveSettings,
  canWriteSettings,
  getSetting,
  updateSettingMut,
  bulkUpdateSettingsMut,
  openLaunchAdModal,
  onSelectTab,
  onNavigate,
  onToast,
}) => {
  const qc = useQueryClient();
  const activeTab = 'features';
  const [notifCategory, setNotifCategory] = useState<NotificationCategoryType>('system');
  const [notifTitle, setNotifTitle] = useState('');
  const [notifBody, setNotifBody] = useState('');
  const [notifRoute, setNotifRoute] = useState('');
  const [notifAnimeId, setNotifAnimeId] = useState('');
  const [notifTargetUserId, setNotifTargetUserId] = useState('');
  const [notifDailyCapDraft, setNotifDailyCapDraft] = useState('');
  const [notifRetentionDraft, setNotifRetentionDraft] = useState('');


  const notifStatsQuery = useQuery<AdminNotificationStats>({
    queryKey: ['admin-notification-stats'],
    queryFn: adminApi.getNotificationStats,
    enabled: canReadSensitiveSettings,
  });

  const notifDispatchMut = useMutation({
    mutationFn: adminApi.dispatchNotificationsNow,
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-notification-stats'] });
      onToast(
        `Dispatch complete: ${res.watchlist_created} watchlist, ${res.interest_created} interest, ${res.cleaned_expired} cleaned`
      );
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Manual notification dispatch failed'), 'err');
    },
  });

  const notifBroadcastMut = useMutation({
    mutationFn: async () => {
      const title = notifTitle.trim();
      const body = notifBody.trim();
      if (title.length < 2 || body.length < 2) {
        throw new Error('Title and body must be at least 2 characters');
      }
      const parsedAnimeId = notifAnimeId.trim() ? Number(notifAnimeId.trim()) : null;
      const parsedUserId = notifTargetUserId.trim() ? Number(notifTargetUserId.trim()) : null;
      if (notifAnimeId.trim() && (!Number.isInteger(parsedAnimeId) || (parsedAnimeId ?? 0) <= 0)) {
        throw new Error('Anime ID must be a positive integer');
      }
      if (notifTargetUserId.trim() && (!Number.isInteger(parsedUserId) || (parsedUserId ?? 0) <= 0)) {
        throw new Error('Target User ID must be a positive integer');
      }
      return adminApi.broadcastNotification({
        category: notifCategory,
        title,
        body,
        route: notifRoute.trim() || null,
        anime_id: parsedAnimeId,
        target_user_id: parsedUserId,
      });
    },
    onSuccess: (res) => {
      qc.invalidateQueries({ queryKey: ['admin-notification-stats'] });
      setNotifTitle('');
      setNotifBody('');
      onToast(`Sent notification to ${res.sent_count} user(s)`);
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to broadcast notification'), 'err');
    },
  });

  const authSecurityConfigQuery = useQuery({
    queryKey: ['admin-auth-security-config'],
    queryFn: adminApi.getAuthSecurityConfig,
    enabled: canReadSensitiveSettings,
  });

  const authSecurityHydratedRef = { current: false };
  type QuickAuthChannel =
    | 'anilist'
    | 'google'
    | 'github'
    | 'discord'
    | 'email_otp'
    | 'sms_otp';

  const quickToggleAuthChannelMut = useMutation({
    mutationFn: async (channel: QuickAuthChannel) => {
      const latest = await adminApi.getAuthSecurityConfig();
      const nextPayload: AuthSecurityConfig = {
        email: { ...latest.email },
        sms: latest.sms ? { ...latest.sms } : undefined,
        oauth: { ...latest.oauth },
        admin_max_concurrent_sessions: latest.admin_max_concurrent_sessions,
      };
      let label = '';
      let nextState = false;
      switch (channel) {
        case 'anilist':
          nextState = !latest.oauth.anilist_enabled;
          nextPayload.oauth.anilist_enabled = nextState;
          label = 'AniList OAuth 2.0';
          break;
        case 'google':
          nextState = !latest.oauth.google_enabled;
          nextPayload.oauth.google_enabled = nextState;
          label = 'Google OAuth';
          break;
        case 'github':
          nextState = !latest.oauth.github_enabled;
          nextPayload.oauth.github_enabled = nextState;
          label = 'GitHub OAuth';
          break;
        case 'discord':
          nextState = !latest.oauth.discord_enabled;
          nextPayload.oauth.discord_enabled = nextState;
          label = 'Discord OAuth';
          break;
        case 'email_otp':
          nextState = !(latest.email.otp_enabled !== false);
          nextPayload.email.otp_enabled = nextState;
          label = 'Email OTP Verification';
          break;
        case 'sms_otp':
          nextState = !Boolean(latest.sms?.enabled);
          if (nextPayload.sms) {
            nextPayload.sms.enabled = nextState;
          }
          label = 'SMS OTP Gateway';
          break;
      }
      await adminApi.updateAuthSecurityConfig(nextPayload);
      return { channel, label, nextState };
    },
    onSuccess: ({ label, nextState }) => {
      authSecurityHydratedRef.current = false;
      qc.invalidateQueries({ queryKey: ['admin-auth-security-config'] });
      qc.invalidateQueries({ queryKey: ['admin-auth-security-stats'] });
      qc.invalidateQueries({ queryKey: ['admin-service-verification-overview'] });
      onToast(`${label} ${nextState ? 'enabled' : 'disabled'}.`);
    },
    onError: (err: unknown) => {
      onToast(extractErrorMessage(err, 'Failed to toggle identity channel'), 'err');
    },
  });

  const clientPageFlags: Array<{
    key: string;
    label: string;
    hint: string;
    defaultVal?: boolean;
  }> = [
    { key: 'page_feed_enabled', label: 'Community Feed & News Tab', hint: 'Main bottom-bar / sidebar route to user discussions & editorial articles' },
    { key: 'page_social_enabled', label: 'Social Lounge & Community Tab', hint: 'Main bottom-bar route to Social Lounge and user discussions' },
    { key: 'community_posts_enabled', label: 'Community Post & Review Authoring', hint: 'Allow community social posts and news discussion authoring' },
    { key: 'social_post_review_required', label: 'Require Social Post Review', hint: 'Hold regular users’ social posts in pending_review until approved by moderators', defaultVal: false },
    { key: 'page_schedule_enabled', label: 'Airing Calendar Route', hint: 'Calendar route displaying upcoming episode broadcasts' },
    { key: 'page_tier_list_enabled', label: 'Tier List Maker Studio', hint: 'Interactive S/A/B/C/D character & anime ranking canvas' },
    { key: 'page_compare_enabled', label: 'Anime Versus Matrix', hint: 'Side-by-side metric comparison between two franchise entries' },
    { key: 'page_tournaments_enabled', label: 'Seasonal Bracket Tournaments', hint: 'Community knockout predictions & matchup voting' },
    { key: 'page_watch_party_enabled', label: 'Live Watch Party Rooms', hint: 'Real-time synchronized playback chat & reaction hubs' },
    { key: 'page_goblin_list_enabled', label: 'Goblin List Tab', hint: 'Weekly curated anime drops & recommendations tab' },
    { key: 'page_goblin_conspiracy_enabled', label: 'Goblin Conspiracy Tab', hint: 'Red-Yarn deduction puzzle game & gag memo dossiers tab' },
  ];

  const goblinSectionFlags = [
    { key: 'goblin_list_hero_enabled', label: "Goblin List: Chief's Spotlight Hero", hint: 'Featured weekly bento hero recommendation card' },
    { key: 'goblin_list_weekly_picks_enabled', label: 'Goblin List: Weekly Picks Grid', hint: 'Weekly pick, binge trap & zero-filler recommendations' },
    { key: 'goblin_list_hidden_gems_enabled', label: 'Goblin List: Hidden Gems & Chaos', hint: 'Hidden gem and midnight chaos category picks' },
    { key: 'goblin_list_archives_enabled', label: 'Goblin List: Archive Weeks', hint: 'Allow browsing previous weekly drop editions' },
    { key: 'goblin_conspiracy_game_enabled', label: 'Conspiracy: Red-Yarn Puzzle Game', hint: 'Interactive corkboard deduction game module' },
    { key: 'goblin_conspiracy_daily_challenge_enabled', label: 'Conspiracy: Daily Case Spotlight', hint: 'Timed daily challenge badge and streak card' },
    { key: 'goblin_conspiracy_stories_enabled', label: 'Conspiracy: Intercepted Memos', hint: 'Admin-authored gag conspiracy lore stories' },
    { key: 'goblin_conspiracy_reactions_enabled', label: 'Conspiracy: Reaction Voting', hint: 'Credible / Tin-Foil reaction counters on memos' },
  ];

  const communityGranularFlags = [
    { key: 'community_hub_subnav_enabled', label: 'Community Hub Activity Strip', hint: 'Sub-navigation bar across Feed, Social, Tournaments, Tier Lists & Watch Party' },
    { key: 'community_polls_enabled', label: 'Interactive Polls', hint: 'Poll blocks inside Feed & Social posts' },
    { key: 'community_comment_likes_enabled', label: 'Comment Upvotes & Likes', hint: 'Allow users to like discussion comments' },
    { key: 'community_comment_editing_enabled', label: 'Comment Editing Window', hint: 'Allow authors to edit own comments before window expires' },
    { key: 'community_comment_pinning_enabled', label: 'Comment Pinning', hint: 'Allow post authors & moderators to pin a top comment' },
    { key: 'community_user_blocking_enabled', label: 'User Muting & Blocking', hint: 'Filter blocked creators across feeds, comments, tier lists, and watch rooms' },
    { key: 'community_reporting_enabled', label: 'In-App Abuse Reporting', hint: 'Enable moderation reports across posts, comments, tier lists, and watch rooms' },
    { key: 'community_tier_list_social_enabled', label: 'Tier List Social & Remix Loop', hint: 'Likes, bookmarks, comments, and Clone/Remix templates on Tier Lists' },
    { key: 'community_tier_list_creation_enabled', label: 'Tier List Creation', hint: 'Allow publishing or drafting new S/A/B/C/D tier lists' },
    { key: 'community_watch_party_ws_enabled', label: 'Watch Party Live WebSocket', hint: 'Real-time synchronized playback state and room chat via WebSockets' },
    { key: 'community_watch_party_embeds_enabled', label: 'Watch Party YouTube Companion', hint: 'Allow host-selected safe YouTube companion embeds inside watch rooms' },
    { key: 'community_gif_chat_enabled', label: 'GIFs & Anime Cards in Chat', hint: 'Allow animated GIFs and rich Anime cards inside Watch Party chat and comment replies' },
    { key: 'community_video_posts_enabled', label: 'Video Carousels in Posts', hint: 'Allow MP4/WebM video uploads inside Instagram-style multi-media post carousels' },
    { key: 'community_link_previews_enabled', label: 'Site Link Open Graph Previews', hint: 'Fetch and display Open Graph preview cards for external links shared in posts' },
    { key: 'community_public_profiles_enabled', label: 'X-Style Public User Profiles', hint: 'Enable visitable creator profile pages (/u/:handle), follow graphs, pinned posts, and media tabs' },
    { key: 'community_profile_banners_enabled', label: 'Custom 3:1 Profile Banners', hint: 'Allow members to upload custom 3:1 cover banner artwork on their public profiles' },
  ];

  const discoverSectionFlags = [
    { key: 'section_hero_slideshow_enabled', label: 'Hero Spotlight Slideshow', hint: 'Display curated hero banner slideshow at the top of Discover' },
    { key: 'section_podium_enabled', label: 'Hall of Fame Podium', hint: 'Display Top 3 Gold/Silver/Bronze podium ranking shelf' },
    { key: 'section_recommendations_rail_enabled', label: 'Personalized Recommendations Rail', hint: 'Display adaptive recommendations based on user affinity' },
    { key: 'section_new_episodes_rail_enabled', label: 'New Episodes Dropped Rail', hint: 'Display recently dropped new episodes rail on Discover and enable the /new-episodes page shortcut' },
    { key: 'section_schedule_bar_enabled', label: 'Airing Schedule Shortcut Bar', hint: 'Display horizontal quick-jump ticker for weekly airing episodes' },
    { key: 'section_genre_rails_enabled', label: 'Genre & Categorical Shelves', hint: 'Display horizontal anime carousels grouped by genre and criteria' },
  ];

  const animeExperienceFlags = [
    { key: 'feature_manga_bridge_enabled', label: 'Where Anime Left Off (Manga Bridge)', hint: 'Provides exact chapter continuations on anime detail pages' },
    { key: 'feature_binge_planner_enabled', label: 'Binge Pace & Schedule Calculator', hint: 'Calculates completion dates based on custom episodes-per-day pace' },
    { key: 'feature_franchise_graph_enabled', label: 'Franchise Timeline Watch Order', hint: 'Visual prequel/sequel/side-story chronological diagram' },
    { key: 'feature_seiyuu_graph_enabled', label: 'Voice Actor (Seiyuu) Constellation', hint: 'Shared voice actor network graph across anime roles' },
    { key: 'feature_theme_vault_enabled', label: 'Theme Song Vault', hint: 'OP & ED streaming audio tracks with external music links' },
    { key: 'feature_journey_receipt_enabled', label: 'Journey Memory Receipt', hint: 'Generates personal aesthetic shareable watch journey summaries' },
    { key: 'feature_calendar_sync_enabled', label: '1-Click Calendar Sync', hint: 'Google Calendar and iCal episode broadcast subscription links' },
    { key: 'feature_creator_studio_enabled', label: 'Creator Studio Social Cards', hint: 'Social image generator for Instagram, YouTube, and X' },
  ];

  const animeDetailSectionFlags = [
    { key: 'detail_section_trailer_enabled', label: 'Watch Trailer', hint: 'Show Watch Trailer button & video preview card' },
    { key: 'detail_section_ratings_enabled', label: 'Ratings & Score Matrix', hint: 'Show Community Score, External Rating, Taste Match, and 10-point rating bar' },
    { key: 'detail_section_audio_tracks_enabled', label: 'Audio Tracks & Dubs', hint: 'Show spoken audio and dub language badges strip' },
    { key: 'detail_section_specs_enabled', label: 'Key Specs & Genres', hint: 'Show format/status chips, specs matrix grid, and genre tags' },
    { key: 'detail_section_alt_titles_enabled', label: 'Alternative Titles', hint: 'Show synonyms and localized alternative titles section' },
    { key: 'detail_section_synopsis_enabled', label: 'Synopsis / Storyline', hint: 'Show expandable plot synopsis text block' },
    { key: 'detail_section_tags_enabled', label: 'Popular Tags Cloud', hint: 'Show #tag keyword chips section' },
    { key: 'detail_section_gallery_enabled', label: 'Screenshots & Gallery', hint: 'Show episode stills & gallery preview strip' },
    { key: 'detail_section_streaming_enabled', label: 'Where to Watch', hint: 'Show official streaming platforms links section' },
    { key: 'detail_section_characters_enabled', label: 'Characters & Voice Cast', hint: 'Show character portraits, language tabs, and voice actors' },
    { key: 'detail_section_episode_guide_enabled', label: 'Smart Episode Guide', hint: 'Show episode list, canon/filler badges, and episode stills' },
    { key: 'detail_section_staff_enabled', label: 'Staff & Creators', hint: 'Show production staff, directors, and creators strip' },
    { key: 'detail_section_recommendations_enabled', label: 'Recommended For You', hint: 'Show similar and taste-matched anime recommendations grid' },
    { key: 'detail_section_social_links_enabled', label: 'Our Social Links', hint: 'Show community social links grid in detail sidebar' },
  ];

  const notificationFlags = [
    {
      key: 'feature_notifications_os_enabled',
      label: 'OS Native & Browser Popups',
      hint: 'Allow Windows, macOS, Linux, Android, iOS, and Web system notifications',
    },
    {
      key: 'feature_notifications_card_bell_enabled',
      label: 'Anime Card & Detail Bell Icons',
      hint: 'Display per-anime reminder bell toggles on Discover, Search, and Anime Detail cards',
    },
    {
      key: 'feature_notifications_schedule_enabled',
      label: 'Schedule Airing Reminders',
      hint: 'Enable episode countdown bells and local airing alerts on the Airing Schedule page',
    },
    {
      key: 'feature_notifications_watchlist_enabled',
      label: 'Watchlist Episode Alerts',
      hint: 'Notify users automatically for WATCHING episodes and PLAN TO WATCH premieres',
    },
    {
      key: 'feature_notifications_interests_enabled',
      label: 'Taste & Interest Recommendations',
      hint: 'Notify users when top-scoring seasonal/trending shows match their learned affinity',
    },
    {
      key: 'feature_notifications_posts_enabled',
      label: 'Official News & Blog Alerts',
      hint: 'Notify subscribers whenever editorial articles or news announcements are published',
    },
  ];


  return (
        <div className="space-y-6 animate-tab-enter gpu-layer">
          {/* Client Navigation Routes */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
            <div>
              <h3 className="text-sm font-semibold flex items-center gap-2">
                <IconLayers className="h-4 w-4 text-orange-500" />
                Client Navigation Pages &amp; Bottom Bar Routes
              </h3>
              <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                Enable or hide specific screens in the client navigation tree on the fly without republishing app stores.
              </p>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
              {clientPageFlags.map((item) => {
                const setting = getSetting(item.key);
                const isEnabled = typeof setting?.value === 'boolean' ? setting.value : (item.defaultVal ?? true);
                return (
                  <div
                    key={item.key}
                    className="rounded-xl border border-slate-200 dark:border-white/10 p-3.5 flex items-center justify-between gap-3 bg-slate-50/50 dark:bg-white/[0.02]"
                  >
                    <div className="min-w-0">
                      <div className="text-xs font-semibold text-slate-800 dark:text-slate-200 truncate">
                        {item.label}
                      </div>
                      <div className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5 line-clamp-1">
                        {item.hint}
                      </div>
                    </div>
                    <SettingSwitch
                      checked={isEnabled}
                      onChange={() => updateSettingMut.mutate({ key: item.key, value: !isEnabled })}
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      ariaLabel={`Toggle ${item.label}`}
                    />
                  </div>
                );
              })}
            </div>
          </div>

          {/* Discover Screen Sections & Surfaces */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
              <div>
                <h3 className="text-sm font-semibold flex items-center gap-2">
                  <IconSliders className="h-4 w-4 text-emerald-500" />
                  Goblin List &amp; Goblin Conspiracy Sub-Modules
                </h3>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                  Toggle individual sections inside Goblin List and Goblin Conspiracy independently of the master tab switches above.
                </p>
              </div>
              <button
                type="button"
                onClick={() => {
                  if (onNavigate) {
                    onNavigate('goblin-studio');
                  } else {
                    window.location.hash = '#goblin-studio';
                  }
                }}
                className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-emerald-500/30 bg-emerald-500/10 hover:bg-emerald-500/20 text-emerald-600 dark:text-emerald-400 text-xs font-semibold transition shrink-0 self-start sm:self-auto"
              >
                <span>Open Goblin Studio</span>
                <IconExternalLink className="h-3 w-3 opacity-70" />
              </button>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
              {goblinSectionFlags.map((item) => {
                const setting = getSetting(item.key);
                const isEnabled = typeof setting?.value === 'boolean' ? setting.value : true;
                return (
                  <div
                    key={item.key}
                    className="rounded-xl border border-slate-200 dark:border-white/10 p-3.5 flex items-center justify-between gap-3 bg-slate-50/50 dark:bg-white/[0.02]"
                  >
                    <div className="min-w-0">
                      <div className="text-xs font-semibold text-slate-800 dark:text-slate-200 truncate">
                        {item.label}
                      </div>
                      <div className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5 line-clamp-1">
                        {item.hint}
                      </div>
                    </div>
                    <SettingSwitch
                      checked={isEnabled}
                      onChange={() => updateSettingMut.mutate({ key: item.key, value: !isEnabled })}
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      ariaLabel={`Toggle ${item.label}`}
                    />
                  </div>
                );
              })}
            </div>
          </div>

          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
              <div>
                <h3 className="text-sm font-semibold flex items-center gap-2">
                  <IconSliders className="h-4 w-4 text-sky-500" />
                  Community Discussions, Polls, Tier Lists &amp; Watch Party Controls
                </h3>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                  Granular toggles for interactive polls, comment likes/editing/pinning, safety reporting, tier list remixes, and Watch Party WebSockets.
                </p>
              </div>
              <button
                type="button"
                onClick={() => {
                  if (onNavigate) {
                    onNavigate('posts');
                  } else {
                    window.location.hash = '#posts';
                  }
                }}
                className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-sky-500/30 bg-sky-500/10 hover:bg-sky-500/20 text-sky-600 dark:text-sky-400 text-xs font-semibold transition shrink-0 self-start sm:self-auto"
              >
                <span>Open Community Ops</span>
                <IconExternalLink className="h-3 w-3 opacity-70" />
              </button>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
              {communityGranularFlags.map((item) => {
                const setting = getSetting(item.key);
                const isEnabled = typeof setting?.value === 'boolean' ? setting.value : true;
                return (
                  <div
                    key={item.key}
                    className="rounded-xl border border-slate-200 dark:border-white/10 p-3.5 flex items-center justify-between gap-3 bg-slate-50/50 dark:bg-white/[0.02]"
                  >
                    <div className="min-w-0">
                      <div className="text-xs font-semibold text-slate-800 dark:text-slate-200 truncate">
                        {item.label}
                      </div>
                      <div className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5 line-clamp-1">
                        {item.hint}
                      </div>
                    </div>
                    <SettingSwitch
                      checked={isEnabled}
                      onChange={() => updateSettingMut.mutate({ key: item.key, value: !isEnabled })}
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      ariaLabel={`Toggle ${item.label}`}
                    />
                  </div>
                );
              })}
            </div>
          </div>

          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
              <div>
                <h3 className="text-sm font-semibold flex items-center gap-2">
                  <IconSliders className="h-4 w-4 text-orange-500" />
                  Discover Screen Surfaces &amp; Rail Visibility
                </h3>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                  Turn entire sections on/off across the client home and explore tabs.
                </p>
              </div>
              <button
                type="button"
                onClick={() => {
                  if (onNavigate) {
                    onNavigate('discover');
                  } else {
                    window.location.hash = '#discover';
                  }
                }}
                className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-orange-500/30 bg-orange-500/10 hover:bg-orange-500/20 text-orange-600 dark:text-orange-400 text-xs font-semibold transition shrink-0 self-start sm:self-auto"
              >
                <IconSliders className="h-3.5 w-3.5" />
                <span>Customize Rail Orders &amp; Limits</span>
                <IconExternalLink className="h-3 w-3 opacity-70" />
              </button>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
              {discoverSectionFlags.map((item) => {
                const setting = getSetting(item.key);
                const isEnabled = typeof setting?.value === 'boolean' ? setting.value : true;
                return (
                  <div
                    key={item.key}
                    className="rounded-xl border border-slate-200 dark:border-white/10 p-3.5 flex items-center justify-between gap-3 bg-slate-50/50 dark:bg-white/[0.02]"
                  >
                    <div className="min-w-0">
                      <div className="text-xs font-semibold text-slate-800 dark:text-slate-200 truncate">
                        {item.label}
                      </div>
                      <div className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5 line-clamp-1">
                        {item.hint}
                      </div>
                    </div>
                    <SettingSwitch
                      checked={isEnabled}
                      onChange={() => updateSettingMut.mutate({ key: item.key, value: !isEnabled })}
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      ariaLabel={`Toggle ${item.label}`}
                    />
                  </div>
                );
              })}
            </div>
          </div>

          {/* MVP Scope Focus Mode */}
          {(() => {
            const s = getSetting('mvp_mode');
            const isMvp = typeof s?.value === 'boolean' ? s.value : false;
            return (
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-3 shadow-xs">
                <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                  <div>
                    <div className="flex items-center gap-2">
                      <IconTarget className="h-4 w-4 text-orange-500" />
                      <h3 className="text-sm font-semibold">
                        MVP Core Focus Mode
                      </h3>
                      <span className="font-mono text-[10px] text-orange-600 dark:text-orange-400 bg-orange-500/15 px-1.5 py-0.5 rounded">
                        mvp_mode
                      </span>
                    </div>
                    <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1 max-w-2xl leading-relaxed">
                      Hide experimental social/community modules (Feed, Social Lounge, Tournaments, Tier Lists, Watch Parties) while keeping core MVP workflows (AniList OAuth &amp; Watchlist Sync, Search, Airing Schedule, Regional Audio, and Continuation Bridge) active.
                    </p>
                  </div>
                  <div className="flex items-center gap-3 shrink-0">
                    <span
                      className={`rounded px-2.5 py-1 text-[11px] font-mono font-bold uppercase tracking-wider ${
                        isMvp ? 'bg-amber-500/15 text-amber-500' : 'bg-slate-500/15 text-slate-500 dark:text-slate-400'
                      }`}
                    >
                      {isMvp ? 'MVP Focused' : 'Full Suite'}
                    </span>
                    <SettingSwitch
                      checked={isMvp}
                      onChange={() => updateSettingMut.mutate({ key: 'mvp_mode', value: !isMvp })}
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      ariaLabel="Toggle MVP Core Focus Mode"
                    />
                  </div>
                </div>
              </div>
            );
          })()}

          {/* OAuth 2.0 & Sign-In Identity Quick Switches */}
          {canReadSensitiveSettings && (
            <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
              <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                <div>
                  <h3 className="text-sm font-semibold flex items-center gap-2">
                    <IconShield className="h-4 w-4 text-orange-500" />
                    OAuth 2.0 &amp; Authentication Sign-In Channels
                  </h3>
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                    Enable or disable AniList OAuth (two-way watchlist sync), social login providers, and Email/SMS OTP verification.
                  </p>
                </div>
                <button
                  type="button"
                  onClick={() => onSelectTab('auth-security')}
                  className="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg border border-orange-500/30 bg-orange-500/10 hover:bg-orange-500/20 text-orange-600 dark:text-orange-400 text-xs font-semibold transition shrink-0 self-start sm:self-auto cursor-pointer"
                >
                  <IconKey className="h-3.5 w-3.5" />
                  <span>Configure Client IDs &amp; Keys</span>
                </button>
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
                {(
                  [
                    {
                      channel: 'anilist' as const,
                      label: 'AniList OAuth 2.0',
                      hint: authSecurityConfigQuery.data?.oauth.anilist_client_id
                        ? `Client ID: ${authSecurityConfigQuery.data.oauth.anilist_client_id}`
                        : 'Required for AniList login & two-way watchlist sync',
                      enabled: Boolean(authSecurityConfigQuery.data?.oauth.anilist_enabled),
                    },
                    {
                      channel: 'google' as const,
                      label: 'Google OAuth Sign-In',
                      hint: authSecurityConfigQuery.data?.oauth.google_client_id ? 'Client ID configured' : 'Configure client ID in Auth & Identity',
                      enabled: Boolean(authSecurityConfigQuery.data?.oauth.google_enabled),
                    },
                    {
                      channel: 'github' as const,
                      label: 'GitHub OAuth Sign-In',
                      hint: authSecurityConfigQuery.data?.oauth.github_client_id ? 'Client ID configured' : 'Configure client ID & secret in Auth & Identity',
                      enabled: Boolean(authSecurityConfigQuery.data?.oauth.github_enabled),
                    },
                    {
                      channel: 'discord' as const,
                      label: 'Discord OAuth Sign-In',
                      hint: authSecurityConfigQuery.data?.oauth.discord_client_id ? 'Client ID configured' : 'Configure client ID & secret in Auth & Identity',
                      enabled: Boolean(authSecurityConfigQuery.data?.oauth.discord_enabled),
                    },
                    {
                      channel: 'email_otp' as const,
                      label: 'Email OTP Verification',
                      hint: authSecurityConfigQuery.data?.email.smtp_host ? `SMTP: ${authSecurityConfigQuery.data.email.smtp_host}` : '6-digit verification codes via SMTP / dev console',
                      enabled: authSecurityConfigQuery.data?.email.otp_enabled !== false,
                    },
                    {
                      channel: 'sms_otp' as const,
                      label: 'SMS OTP Gateway',
                      hint: `Provider: ${authSecurityConfigQuery.data?.sms?.provider || 'console'}`,
                      enabled: Boolean(authSecurityConfigQuery.data?.sms?.enabled),
                    },
                  ] as const
                ).map((item) => (
                  <div
                    key={item.channel}
                    className="rounded-xl border border-slate-200 dark:border-white/10 p-3.5 flex items-center justify-between gap-3 bg-slate-50/50 dark:bg-white/[0.02]"
                  >
                    <div className="min-w-0">
                      <div className="flex items-center gap-2">
                        <span className="text-xs font-semibold text-slate-800 dark:text-slate-200 truncate">
                          {item.label}
                        </span>
                        <span
                          className={`rounded px-1.5 py-0.5 text-[9px] font-mono font-bold uppercase ${
                            item.enabled
                              ? 'bg-emerald-500/15 text-emerald-600 dark:text-emerald-400'
                              : 'bg-slate-200 dark:bg-white/10 text-slate-500 dark:text-slate-400'
                          }`}
                        >
                          {item.enabled ? 'ON' : 'OFF'}
                        </span>
                      </div>
                      <div className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5 line-clamp-1">
                        {item.hint}
                      </div>
                    </div>
                    <SettingSwitch
                      checked={item.enabled}
                      disabled={!canWriteSettings || quickToggleAuthChannelMut.isPending}
                      onChange={() => quickToggleAuthChannelMut.mutate(item.channel)}
                      ariaLabel={`Toggle ${item.label}`}
                    />
                  </div>
                ))}
              </div>
            </div>
          )}

          {/* AI Vibe Search Engine & Discovery Flags */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
            <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
              <div>
                <h3 className="text-sm font-semibold flex items-center gap-2">
                  <IconSearchMinimal className="h-4 w-4 text-orange-500" />
                  AI Vibe Search &amp; Natural Language Discovery Engine
                </h3>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                  Controls the AI semantic vibe matcher, conversational mood prompts, and aesthetic discovery on the client search screens and API.
                </p>
              </div>
              {(() => {
                const s = getSetting('vibe_search_enabled');
                const isEnabled = typeof s?.value === 'boolean' ? s.value : true;
                return (
                  <span
                    className={`rounded px-2.5 py-1 text-[11px] font-mono font-bold uppercase tracking-wider ${
                      isEnabled ? 'bg-emerald-500/15 text-emerald-500' : 'bg-rose-500/15 text-rose-500'
                    }`}
                  >
                    {isEnabled ? 'Engine Active' : 'Engine Disabled'}
                  </span>
                );
              })()}
            </div>

            {(() => {
              const s = getSetting('vibe_search_enabled');
              const isEnabled = typeof s?.value === 'boolean' ? s.value : true;
              return (
                <div className="rounded-xl border border-orange-500/30 bg-orange-500/[0.03] p-4 flex flex-col sm:flex-row sm:items-center justify-between gap-4">
                  <div className="space-y-1">
                    <div className="flex items-center gap-2">
                      <span className="text-xs font-bold text-slate-900 dark:text-slate-100">
                        Conversational Mood &amp; Vibe Search Engine
                      </span>
                      <span className="font-mono text-[10px] text-orange-600 dark:text-orange-400 bg-orange-500/15 px-1.5 py-0.5 rounded">
                        vibe_search_enabled
                      </span>
                    </div>
                    <p className="text-[11px] text-slate-500 dark:text-slate-400 max-w-2xl leading-relaxed">
                      Enables natural-language conversational queries (e.g. &ldquo;cozy winter rainy afternoon&rdquo;, &ldquo;high adrenaline cyberpunk tournament&rdquo;) using mood vector scoring and semantic keyword parsing on the client search screen. When disabled, the search endpoint returns a 503 service notice.
                    </p>
                  </div>

                  <SettingSwitch
                    checked={isEnabled}
                    onChange={() => updateSettingMut.mutate({ key: 'vibe_search_enabled', value: !isEnabled })}
                    disabled={!canWriteSettings || updateSettingMut.isPending}
                    ariaLabel="Toggle AI Vibe Search and Natural Language Discovery Engine"
                  />
                </div>
              );
            })()}
          </div>

          {/* Anime Experience & Media Modules */}
          <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
            <div>
              <h3 className="text-sm font-semibold flex items-center gap-2">
                <IconZap className="h-4 w-4 text-orange-500" />
                Anime Experience &amp; Deep Engagement Modules
              </h3>
              <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                Toggle advanced discovery cards, franchise order graphs, and external integrations.
              </p>
            </div>

            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
              {animeExperienceFlags.map((item) => {
                const setting = getSetting(item.key);
                const isEnabled = typeof setting?.value === 'boolean' ? setting.value : true;
                return (
                  <div
                    key={item.key}
                    className="rounded-xl border border-slate-200 dark:border-white/10 p-3.5 flex items-center justify-between gap-3 bg-slate-50/50 dark:bg-white/[0.02]"
                  >
                    <div className="min-w-0">
                      <div className="text-xs font-semibold text-slate-800 dark:text-slate-200 truncate">
                        {item.label}
                      </div>
                      <div className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5 line-clamp-1">
                        {item.hint}
                      </div>
                    </div>
                    <SettingSwitch
                      checked={isEnabled}
                      onChange={() => updateSettingMut.mutate({ key: item.key, value: !isEnabled })}
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      ariaLabel={`Toggle ${item.label}`}
                    />
                  </div>
                );
              })}
            </div>
          </div>

          {/* Anime Detail Page Section Visibility */}
          {(() => {
            const enabledCount = animeDetailSectionFlags.filter((item) => {
              const s = getSetting(item.key);
              return typeof s?.value === 'boolean' ? s.value : true;
            }).length;
            const setAllSections = (targetValue: boolean) => {
              const payload: Record<string, boolean> = {};
              for (const item of animeDetailSectionFlags) {
                payload[item.key] = targetValue;
              }
              bulkUpdateSettingsMut.mutate(payload);
            };
            const isBusy = updateSettingMut.isPending || bulkUpdateSettingsMut.isPending;

            return (
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
                <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                  <div>
                    <div className="flex items-center gap-2">
                      <IconLayers className="h-4 w-4 text-orange-500" />
                      <h3 className="text-sm font-semibold">
                        Anime Detail Page Section Visibility
                      </h3>
                      <span className="px-2 py-0.5 rounded-full text-[10px] font-semibold bg-orange-500/10 text-orange-600 dark:text-orange-400 border border-orange-500/20 tabular-nums">
                        {enabledCount} / {animeDetailSectionFlags.length} visible
                      </span>
                    </div>
                    <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                      Show or hide individual sections on the client Anime Details screen across mobile and desktop.
                    </p>
                  </div>
                  <div className="flex items-center gap-2 shrink-0">
                    <button
                      type="button"
                      disabled={!canWriteSettings || isBusy}
                      onClick={() => setAllSections(true)}
                      className="inline-flex items-center gap-1.5 px-2.5 py-1.5 rounded-lg border border-emerald-500/30 bg-emerald-500/10 hover:bg-emerald-500/20 disabled:opacity-50 text-emerald-600 dark:text-emerald-400 text-[11px] font-semibold transition"
                    >
                      <IconCheckCircle className="h-3.5 w-3.5" />
                      <span>Enable All</span>
                    </button>
                    <button
                      type="button"
                      disabled={!canWriteSettings || isBusy}
                      onClick={() => setAllSections(false)}
                      className="inline-flex items-center gap-1.5 px-2.5 py-1.5 rounded-lg border border-rose-500/30 bg-rose-500/10 hover:bg-rose-500/20 disabled:opacity-50 text-rose-600 dark:text-rose-400 text-[11px] font-semibold transition"
                    >
                      <IconXCircle className="h-3.5 w-3.5" />
                      <span>Disable All</span>
                    </button>
                  </div>
                </div>

                <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
                  {animeDetailSectionFlags.map((item) => {
                    const setting = getSetting(item.key);
                    const isEnabled = typeof setting?.value === 'boolean' ? setting.value : true;
                    return (
                      <div
                        key={item.key}
                        className="rounded-xl border border-slate-200 dark:border-white/10 p-3.5 flex items-center justify-between gap-3 bg-slate-50/50 dark:bg-white/[0.02]"
                      >
                        <div className="min-w-0">
                          <div className="text-xs font-semibold text-slate-800 dark:text-slate-200 truncate">
                            {item.label}
                          </div>
                          <div className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5 line-clamp-1">
                            {item.hint}
                          </div>
                        </div>
                        <SettingSwitch
                          checked={isEnabled}
                          onChange={() => updateSettingMut.mutate({ key: item.key, value: !isEnabled })}
                          disabled={!canWriteSettings || isBusy}
                          ariaLabel={`Toggle ${item.label}`}
                        />
                      </div>
                    );
                  })}
                </div>
              </div>
            );
          })()}

          {/* App Launch Announcement & Sponsor Card */}
          {(() => {
            const flagSetting = getSetting('feature_launch_ad_enabled');
            const isEnabled = typeof flagSetting?.value === 'boolean' ? flagSetting.value : true;
            const payloadRaw = getSetting('launch_ad_payload')?.value;
            const payload = (typeof payloadRaw === 'object' && payloadRaw !== null ? payloadRaw : {}) as Record<string, string>;
            const title = payload.title || 'AniTrack Supporter Pro';
            const subtitle = payload.subtitle || 'Support independent anime tracking & get exclusive badges, custom theme styles, and cloud backups.';
            const badge = payload.badge_label || 'Sponsored';
            const imageUrl = payload.image_url || '';
            const actionLabel = payload.action_label || 'Learn More';
            const actionUrl = payload.action_url || '';

            return (
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
                <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                  <div>
                    <h3 className="text-sm font-semibold flex items-center gap-2">
                      <IconSliders className="h-4 w-4 text-orange-500" />
                      App Launch Announcement &amp; Sponsor Card
                    </h3>
                    <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                      Configure the initial promotional modal or sponsor banner presented when the client Flutter app boots.
                    </p>
                  </div>
                  <div className="flex items-center gap-3">
                    <span
                      className={`rounded px-2.5 py-1 text-[11px] font-mono font-bold uppercase tracking-wider ${
                        isEnabled ? 'bg-emerald-500/15 text-emerald-500' : 'bg-slate-500/15 text-slate-400'
                      }`}
                    >
                      {isEnabled ? 'Modal Active' : 'Modal Disabled'}
                    </span>
                    <SettingSwitch
                      checked={isEnabled}
                      onChange={() => updateSettingMut.mutate({ key: 'feature_launch_ad_enabled', value: !isEnabled })}
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      ariaLabel="Toggle App Launch Announcement and Sponsor Card"
                    />
                  </div>
                </div>

                {/* Card Preview & Action Bar */}
                <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02] p-4 flex flex-col md:flex-row items-start md:items-center justify-between gap-4">
                  <div className="flex items-start gap-3.5 min-w-0">
                    {imageUrl ? (
                      <img
                        src={imageUrl}
                        alt="Sponsor Banner Preview"
                        className="w-16 h-16 rounded-lg object-cover border border-slate-200 dark:border-white/10 shrink-0"
                      />
                    ) : (
                      <div className="w-16 h-16 rounded-lg bg-orange-500/10 border border-orange-500/20 flex items-center justify-center shrink-0 text-orange-500 font-bold text-xs uppercase">
                        Banner
                      </div>
                    )}
                    <div className="min-w-0">
                      <div className="flex items-center gap-2">
                        <span className="text-[10px] font-bold uppercase tracking-wider px-2 py-0.5 rounded bg-orange-500/15 text-orange-600 dark:text-orange-400">
                          {badge}
                        </span>
                        <h4 className="text-xs font-bold text-slate-800 dark:text-slate-200 truncate">
                          {title}
                        </h4>
                      </div>
                      <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1 line-clamp-2 max-w-xl">
                        {subtitle}
                      </p>
                      {actionUrl && (
                        <div className="text-[10px] font-mono text-slate-400 mt-1 flex items-center gap-1 truncate">
                          <span>Action: {actionLabel} &rarr;</span>
                          <span className="text-orange-500 underline truncate">{actionUrl}</span>
                        </div>
                      )}
                    </div>
                  </div>

                  <button
                    type="button"
                    onClick={() => openLaunchAdModal('launch_ad_payload')}
                    className="inline-flex items-center gap-2 px-3.5 py-2 rounded-xl border border-orange-500/30 bg-orange-500/10 hover:bg-orange-500/20 text-orange-600 dark:text-orange-400 text-xs font-semibold transition shrink-0 cursor-pointer"
                  >
                    <IconEditMinimal className="h-3.5 w-3.5" />
                    <span>Edit Announcement Payload</span>
                  </button>
                </div>
              </div>
            );
          })()}

          {/* Anime Detail Sidebar Sponsor / Ad Cards (Dual Configs + Default Selector) */}
          {(() => {
            const flagSetting = getSetting('feature_detail_sidebar_ad_enabled');
            const isEnabled = typeof flagSetting?.value === 'boolean' ? flagSetting.value : true;
            const defaultSlotRaw = String(getSetting('detail_sidebar_ad_default_slot')?.value || 'primary').toLowerCase();
            const activeDefaultSlot: 'builtin' | 'primary' | 'secondary' =
              defaultSlotRaw === 'secondary'
                ? 'secondary'
                : defaultSlotRaw === 'builtin'
                  ? 'builtin'
                  : 'primary';

            const primaryRaw = getSetting('detail_sidebar_ad_payload')?.value;
            const primaryPayload = (typeof primaryRaw === 'object' && primaryRaw !== null ? primaryRaw : {}) as Record<string, string>;
            const secondaryRaw = getSetting('detail_sidebar_ad_secondary_payload')?.value;
            const secondaryPayload = (typeof secondaryRaw === 'object' && secondaryRaw !== null ? secondaryRaw : {}) as Record<string, string>;

            const slots: Array<{
              slotId: 'primary' | 'secondary';
              settingKey: 'detail_sidebar_ad_payload' | 'detail_sidebar_ad_secondary_payload';
              label: string;
              title: string;
              subtitle: string;
              badge: string;
              imageUrl: string;
              actionLabel: string;
              actionUrl: string;
            }> = [
              {
                slotId: 'primary',
                settingKey: 'detail_sidebar_ad_payload',
                label: 'Ad Config #1',
                title: primaryPayload.title || 'AniTrack Supporter Pro',
                subtitle:
                  primaryPayload.subtitle ||
                  'Unlock custom workspace themes, priority sync alerts, and ad-free community perks.',
                badge: primaryPayload.badge_label || 'Sponsored',
                imageUrl: primaryPayload.image_url || '',
                actionLabel: primaryPayload.action_label || 'Explore Perks',
                actionUrl: primaryPayload.action_url || '',
              },
              {
                slotId: 'secondary',
                settingKey: 'detail_sidebar_ad_secondary_payload',
                label: 'Ad Config #2',
                title: secondaryPayload.title || 'AniTrack Desktop Companion',
                subtitle:
                  secondaryPayload.subtitle ||
                  'Auto-scrobble local anime playback from mpv & VLC directly to your AniList & AniTrack watchlist.',
                badge: secondaryPayload.badge_label || 'Featured',
                imageUrl: secondaryPayload.image_url || '',
                actionLabel: secondaryPayload.action_label || 'Get Companion',
                actionUrl: secondaryPayload.action_url || '',
              },
            ];

            return (
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-4 shadow-xs">
                <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-3">
                  <div>
                    <h3 className="text-sm font-semibold flex items-center gap-2">
                      <IconSliders className="h-4 w-4 text-orange-500" />
                      Anime Detail Sidebar Ad Configs
                    </h3>
                    <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                      Configure two Anime Detail sidebar ad slots and choose which ad renders by default.
                    </p>
                  </div>
                  <div className="flex items-center gap-3">
                    <span
                      className={`rounded px-2.5 py-1 text-[11px] font-mono font-bold uppercase tracking-wider ${
                        isEnabled ? 'bg-emerald-500/15 text-emerald-500' : 'bg-slate-500/15 text-slate-400'
                      }`}
                    >
                      {isEnabled ? 'Card Active' : 'Card Hidden'}
                    </span>
                    <SettingSwitch
                      checked={isEnabled}
                      onChange={() => updateSettingMut.mutate({ key: 'feature_detail_sidebar_ad_enabled', value: !isEnabled })}
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      ariaLabel="Toggle Anime Detail Sidebar Ad Card"
                    />
                  </div>
                </div>

                {/* Default Ad Selector */}
                <div className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02] px-4 py-3">
                  <div>
                    <div className="text-xs font-semibold text-slate-800 dark:text-slate-200">
                      Default Ad Displayed on Anime Details
                    </div>
                    <div className="text-[11px] text-slate-500 dark:text-slate-400">
                      Choose between Built-in Default, Ad Config #1, or Ad Config #2.
                    </div>
                  </div>
                  <div className="inline-flex items-center gap-1.5 rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0f1522] p-1">
                    {(
                      [
                        { id: 'builtin', label: 'Built-in Default' },
                        { id: 'primary', label: 'Ad Config #1' },
                        { id: 'secondary', label: 'Ad Config #2' },
                      ] as const
                    ).map((opt) => {
                      const selected = activeDefaultSlot === opt.id;
                      return (
                        <button
                          key={opt.id}
                          type="button"
                          disabled={!canWriteSettings || updateSettingMut.isPending}
                          onClick={() =>
                            updateSettingMut.mutate({
                              key: 'detail_sidebar_ad_default_slot',
                              value: opt.id,
                            })
                          }
                          className={`px-3 py-1.5 rounded-md text-xs font-semibold transition cursor-pointer ${
                            selected
                              ? 'bg-orange-600 text-white shadow-xs'
                              : 'text-slate-600 dark:text-slate-400 hover:bg-slate-100 dark:hover:bg-white/5'
                          }`}
                        >
                          {opt.label}
                        </button>
                      );
                    })}
                  </div>
                </div>

                {/* Two Configurable Ad Cards */}
                <div className="grid grid-cols-1 xl:grid-cols-2 gap-4">
                  {slots.map((slot) => {
                    const isDefault = activeDefaultSlot === slot.slotId;
                    return (
                      <div
                        key={slot.settingKey}
                        className={`rounded-xl border p-4 flex flex-col justify-between gap-3 transition ${
                          isDefault
                            ? 'border-orange-500/50 bg-orange-500/[0.04]'
                            : 'border-slate-200 dark:border-white/10 bg-slate-50/70 dark:bg-white/[0.02]'
                        }`}
                      >
                        <div className="flex items-start justify-between gap-2">
                          <div className="flex items-center gap-2">
                            <span className="text-[11px] font-bold text-slate-800 dark:text-slate-200">
                              {slot.label}
                            </span>
                            {isDefault && (
                              <span className="rounded px-2 py-0.5 text-[10px] font-mono font-bold uppercase tracking-wider bg-orange-500/15 text-orange-600 dark:text-orange-400">
                                Active Default
                              </span>
                            )}
                          </div>
                          {!isDefault && (
                            <button
                              type="button"
                              disabled={!canWriteSettings || updateSettingMut.isPending}
                              onClick={() =>
                                updateSettingMut.mutate({
                                  key: 'detail_sidebar_ad_default_slot',
                                  value: slot.slotId,
                                })
                              }
                              className="text-[11px] font-semibold text-orange-600 dark:text-orange-400 hover:underline cursor-pointer"
                            >
                              Set as Default
                            </button>
                          )}
                        </div>

                        <div className="flex items-start gap-3.5 min-w-0">
                          {slot.imageUrl ? (
                            <img
                              src={slot.imageUrl}
                              alt={`${slot.label} Banner Preview`}
                              className="w-16 h-16 rounded-lg object-cover border border-slate-200 dark:border-white/10 shrink-0"
                            />
                          ) : (
                            <div className="w-16 h-16 rounded-lg bg-orange-500/10 border border-orange-500/20 flex items-center justify-center shrink-0 text-orange-500 font-bold text-xs uppercase">
                              Ad
                            </div>
                          )}
                          <div className="min-w-0 flex-1">
                            <div className="flex items-center gap-2">
                              <span className="text-[10px] font-bold uppercase tracking-wider px-2 py-0.5 rounded bg-orange-500/15 text-orange-600 dark:text-orange-400">
                                {slot.badge}
                              </span>
                              <h4 className="text-xs font-bold text-slate-800 dark:text-slate-200 truncate">
                                {slot.title}
                              </h4>
                            </div>
                            <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-1 line-clamp-2">
                              {slot.subtitle}
                            </p>
                            {slot.actionUrl && (
                              <div className="text-[10px] font-mono text-slate-400 mt-1 flex items-center gap-1 truncate">
                                <span>Action: {slot.actionLabel} &rarr;</span>
                                <span className="text-orange-500 underline truncate">{slot.actionUrl}</span>
                              </div>
                            )}
                          </div>
                        </div>

                        <div className="flex justify-end">
                          <button
                            type="button"
                            onClick={() => openLaunchAdModal(slot.settingKey)}
                            className="inline-flex items-center gap-2 px-3.5 py-2 rounded-xl border border-orange-500/30 bg-orange-500/10 hover:bg-orange-500/20 text-orange-600 dark:text-orange-400 text-xs font-semibold transition cursor-pointer"
                          >
                            <IconEditMinimal className="h-3.5 w-3.5" />
                            <span>Edit {slot.label}</span>
                          </button>
                        </div>
                      </div>
                    );
                  })}
                </div>
              </div>
            );
          })()}

          {/* Our Social Links (6 Placeholders — 3x2 Grid) */}
          <SocialLinksConfigPanel
            rawValue={getSetting('community_social_links')?.value}
            canWrite={canWriteSettings}
            isSaving={updateSettingMut.isPending}
            onSave={async (slots) => {
              await updateSettingMut.mutateAsync({ key: 'community_social_links', value: slots });
            }}
          />

          {/* Notification Engine, Kill Switches & Cross-Platform Dispatch Controls */}
          {(() => {
            const masterSetting = getSetting('feature_notifications_enabled');
            const masterEnabled = typeof masterSetting?.value === 'boolean' ? masterSetting.value : true;
            const leadSetting = getSetting('notifications_default_lead_minutes');
            const leadMinutes = String(leadSetting?.value ?? 15);
            const capSetting = getSetting('notifications_interest_daily_cap');
            const currentDailyCap = String(capSetting?.value ?? 2);
            const retentionSetting = getSetting('notifications_retention_days');
            const currentRetentionDays = String(retentionSetting?.value ?? 30);
            const stats = notifStatsQuery.data;
            const platformEntries = Object.entries(stats?.registered_devices_by_platform ?? {});

            return (
              <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-white dark:bg-[#141b29] p-5 space-y-5 shadow-xs">
                <div className="flex flex-col lg:flex-row lg:items-center justify-between gap-4 border-b border-slate-200 dark:border-white/10 pb-4">
                  <div>
                    <h3 className="text-sm font-semibold flex items-center gap-2">
                      <IconBell className="h-4 w-4 text-orange-500" />
                      Notification Engine &amp; Granular Kill Switches
                    </h3>
                    <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5">
                      Control cross-platform notifications across Windows, Android, macOS, Linux, iOS, and Web. Master kill switch immediately disables all inbox, card bell, and OS alerts.
                    </p>
                  </div>
                  <div className="flex flex-wrap items-center gap-2.5">
                    <span
                      className={`rounded-lg px-2.5 py-1 text-[11px] font-mono font-bold uppercase tracking-wider ${
                        masterEnabled
                          ? 'bg-emerald-500/15 text-emerald-500 border border-emerald-500/20'
                          : 'bg-rose-500/15 text-rose-500 border border-rose-500/20'
                      }`}
                    >
                      {masterEnabled ? 'Engine Active' : 'Master Kill Switch On'}
                    </span>
                    <SettingSwitch
                      checked={masterEnabled}
                      onChange={() =>
                        updateSettingMut.mutate({
                          key: 'feature_notifications_enabled',
                          value: !masterEnabled,
                        })
                      }
                      disabled={!canWriteSettings || updateSettingMut.isPending}
                      ariaLabel="Master Notification Kill Switch"
                      inactiveClassName="bg-rose-600/80"
                    />
                  </div>
                </div>

                {!masterEnabled && (
                  <div className="rounded-xl border border-rose-500/30 bg-rose-500/10 px-4 py-3 flex items-center gap-3 text-xs text-rose-600 dark:text-rose-400">
                    <IconAlertTriangle className="h-4 w-4 shrink-0" />
                    <span>
                      Global Notification Kill Switch is active. Client notification bells, inbox endpoints, scheduled watchlist/interest jobs, and staff broadcasts are halted until re-enabled.
                    </span>
                  </div>
                )}

                {/* Granular Category & Surface Switches */}
                <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
                  {notificationFlags.map((item) => {
                    const setting = getSetting(item.key);
                    const isEnabled = typeof setting?.value === 'boolean' ? setting.value : true;
                    return (
                      <div
                        key={item.key}
                        className={`rounded-xl border border-slate-200 dark:border-white/10 p-3.5 flex items-center justify-between gap-3 bg-slate-50/50 dark:bg-white/[0.02] transition ${
                          !masterEnabled ? 'opacity-60' : ''
                        }`}
                      >
                        <div className="min-w-0">
                          <div className="text-xs font-semibold text-slate-800 dark:text-slate-200">
                            {item.label}
                          </div>
                          <div className="text-[11px] text-slate-500 dark:text-slate-400 line-clamp-2 mt-0.5">
                            {item.hint}
                          </div>
                        </div>
                        <SettingSwitch
                          checked={isEnabled}
                          onChange={() => updateSettingMut.mutate({ key: item.key, value: !isEnabled })}
                          disabled={!canWriteSettings || updateSettingMut.isPending}
                          ariaLabel={`Toggle ${item.label}`}
                        />
                      </div>
                    );
                  })}
                </div>

                {/* Delivery Parameters & Live Engine Stats */}
                <div className="grid grid-cols-1 lg:grid-cols-2 gap-4 pt-1">
                  <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/60 dark:bg-white/[0.02] p-4 space-y-3">
                    <div className="text-xs font-semibold text-slate-800 dark:text-slate-200 flex items-center gap-2">
                      <IconSliders className="h-3.5 w-3.5 text-orange-500" />
                      Timing, Caps &amp; Retention
                    </div>
                    <div className="grid grid-cols-1 sm:grid-cols-3 gap-3 items-end">
                      <div>
                        <label className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                          Default Lead Window
                        </label>
                        <CustomSelect
                          value={leadMinutes}
                          onChange={(val) =>
                            updateSettingMut.mutate({
                              key: 'notifications_default_lead_minutes',
                              value: Number(val),
                            })
                          }
                          options={[
                            { value: '0', label: 'At broadcast' },
                            { value: '5', label: '5 min before' },
                            { value: '15', label: '15 min before' },
                            { value: '30', label: '30 min before' },
                            { value: '60', label: '60 min before' },
                          ]}
                          size="sm"
                        />
                      </div>
                      <div>
                        <label htmlFor="features-notif-daily-cap" className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                          Interest Cap / Day
                        </label>
                        <div className="flex gap-1.5">
                          <input
                            id="features-notif-daily-cap"
                            type="number"
                            min={1}
                            max={20}
                            value={notifDailyCapDraft || currentDailyCap}
                            onChange={(e) => setNotifDailyCapDraft(e.target.value)}
                            className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-2.5 py-1.5 text-xs"
                          />
                          <button
                            type="button"
                            onClick={() => {
                              const parsed = Number(notifDailyCapDraft || currentDailyCap);
                              if (Number.isFinite(parsed) && parsed >= 1) {
                                updateSettingMut.mutate({
                                  key: 'notifications_interest_daily_cap',
                                  value: Math.round(parsed),
                                });
                              }
                            }}
                            className="rounded-lg border border-slate-200 dark:border-white/10 px-2.5 py-1.5 text-[11px] font-semibold hover:border-orange-500 transition cursor-pointer"
                          >
                            Set
                          </button>
                        </div>
                      </div>
                      <div>
                        <label htmlFor="features-notif-retention" className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                          Retention (Days)
                        </label>
                        <div className="flex gap-1.5">
                          <input
                            id="features-notif-retention"
                            type="number"
                            min={1}
                            max={365}
                            value={notifRetentionDraft || currentRetentionDays}
                            onChange={(e) => setNotifRetentionDraft(e.target.value)}
                            className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-2.5 py-1.5 text-xs"
                          />
                          <button
                            type="button"
                            onClick={() => {
                              const parsed = Number(notifRetentionDraft || currentRetentionDays);
                              if (Number.isFinite(parsed) && parsed >= 1) {
                                updateSettingMut.mutate({
                                  key: 'notifications_retention_days',
                                  value: Math.round(parsed),
                                });
                              }
                            }}
                            className="rounded-lg border border-slate-200 dark:border-white/10 px-2.5 py-1.5 text-[11px] font-semibold hover:border-orange-500 transition cursor-pointer"
                          >
                            Set
                          </button>
                        </div>
                      </div>
                    </div>
                  </div>

                  <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/60 dark:bg-white/[0.02] p-4 flex flex-col justify-between gap-3">
                    <div className="flex items-center justify-between gap-2">
                      <span className="text-xs font-semibold text-slate-800 dark:text-slate-200 flex items-center gap-2">
                        <IconZap className="h-3.5 w-3.5 text-orange-500" />
                        Live Notification Telemetry
                      </span>
                      <button
                        type="button"
                        onClick={() => notifDispatchMut.mutate()}
                        disabled={notifDispatchMut.isPending || !masterEnabled}
                        className="inline-flex items-center gap-1.5 rounded-lg bg-orange-600 hover:bg-orange-500 disabled:opacity-50 text-white px-3 py-1.5 text-[11px] font-semibold transition cursor-pointer"
                      >
                        <IconRefresh className="h-3 w-3" />
                        <span>{notifDispatchMut.isPending ? 'Dispatching...' : 'Run Watchlist & Interest Dispatch'}</span>
                      </button>
                    </div>
                    <div className="grid grid-cols-3 gap-2 text-center">
                      <div className="rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] py-2 px-2">
                        <div className="text-sm font-bold">{stats?.total_notifications ?? 0}</div>
                        <div className="text-[10px] text-slate-500">Total Stored</div>
                      </div>
                      <div className="rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] py-2 px-2">
                        <div className="text-sm font-bold text-orange-500">{stats?.unread_notifications ?? 0}</div>
                        <div className="text-[10px] text-slate-500">Unread</div>
                      </div>
                      <div className="rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] py-2 px-2">
                        <div className="text-sm font-bold text-emerald-500">{stats?.active_subscriptions ?? 0}</div>
                        <div className="text-[10px] text-slate-500">Bell Alerts</div>
                      </div>
                    </div>
                    <div className="flex flex-wrap items-center gap-1.5 text-[10px] text-slate-500 dark:text-slate-400">
                      <span className="font-semibold">Registered OS Endpoints:</span>
                      {platformEntries.length === 0 ? (
                        <span>None yet</span>
                      ) : (
                        platformEntries.map(([plat, count]) => (
                          <span
                            key={plat}
                            className="rounded px-2 py-0.5 bg-slate-200/70 dark:bg-white/10 text-slate-700 dark:text-slate-300 font-mono uppercase"
                          >
                            {plat}: {count}
                          </span>
                        ))
                      )}
                    </div>
                  </div>
                </div>

                {/* Staff Targeted / Global In-App + OS Broadcast Console */}
                <div className="rounded-xl border border-slate-200 dark:border-white/10 bg-slate-50/60 dark:bg-white/[0.02] p-4 space-y-3">
                  <div className="flex items-center justify-between gap-2">
                    <span className="text-xs font-semibold text-slate-800 dark:text-slate-200 flex items-center gap-2">
                      <IconSend className="h-3.5 w-3.5 text-orange-500" />
                      Broadcast App &amp; OS Notification
                    </span>
                    <span className="text-[11px] text-slate-500 dark:text-slate-400">
                      Leave Target User ID blank to reach all active accounts
                    </span>
                  </div>
                  <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3">
                    <div>
                      <label className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                        Category
                      </label>
                      <CustomSelect
                        value={notifCategory}
                        onChange={(val) => setNotifCategory(val as NotificationCategoryType)}
                        options={[
                          { value: 'system', label: 'System Announcement' },
                          { value: 'episode_drop', label: 'New Episode Drop' },
                          { value: 'blog_news', label: 'Blog / Editorial News' },
                          { value: 'watchlist_airing', label: 'Watchlist Airing' },
                          { value: 'interest_match', label: 'Interest Highlight' },
                          { value: 'episode_reminder', label: 'Episode Reminder' },
                        ]}
                        size="sm"
                      />
                    </div>
                    <div>
                      <label htmlFor="features-notif-target-user" className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                        Target User ID (Optional)
                      </label>
                      <input
                        id="features-notif-target-user"
                        type="text"
                        placeholder="All users if empty"
                        value={notifTargetUserId}
                        onChange={(e) => setNotifTargetUserId(e.target.value)}
                        className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-2.5 py-1.5 text-xs"
                      />
                    </div>
                    <div>
                      <label htmlFor="features-notif-anime-id" className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                        Anime ID / AniList ID (Optional)
                      </label>
                      <input
                        id="features-notif-anime-id"
                        type="text"
                        placeholder="e.g. 16498"
                        value={notifAnimeId}
                        onChange={(e) => setNotifAnimeId(e.target.value)}
                        className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-2.5 py-1.5 text-xs"
                      />
                    </div>
                    <div>
                      <label htmlFor="features-notif-deep-link" className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                        Deep Link Route (Optional)
                      </label>
                      <input
                        id="features-notif-deep-link"
                        type="text"
                        placeholder="e.g. /schedule or /feed"
                        value={notifRoute}
                        onChange={(e) => setNotifRoute(e.target.value)}
                        className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-2.5 py-1.5 text-xs"
                      />
                    </div>
                  </div>
                  <div className="grid grid-cols-1 lg:grid-cols-3 gap-3 items-end">
                    <div className="lg:col-span-1">
                      <label htmlFor="features-notif-title" className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                        Notification Title <span className="text-rose-500">*</span>
                      </label>
                      <input
                        id="features-notif-title"
                        type="text"
                        placeholder="Weekend Season Premiere Lineup Live"
                        value={notifTitle}
                        onChange={(e) => setNotifTitle(e.target.value)}
                        className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-3 py-1.5 text-xs"
                      />
                    </div>
                    <div className="lg:col-span-2 flex flex-col sm:flex-row gap-2">
                      <div className="flex-1">
                        <label htmlFor="features-notif-body" className="block text-[11px] font-medium text-slate-500 dark:text-slate-400 mb-1">
                          Message Body <span className="text-rose-500">*</span>
                        </label>
                        <input
                          id="features-notif-body"
                          type="text"
                          placeholder="Check the Airing Schedule to enable episode reminder bells for your seasonal picks."
                          value={notifBody}
                          onChange={(e) => setNotifBody(e.target.value)}
                          className="w-full rounded-lg border border-slate-200 dark:border-white/10 bg-white dark:bg-[#0d111a] px-3 py-1.5 text-xs"
                        />
                      </div>
                      <AppButton
                        variant="primary"
                        size="md"
                        leftIcon={<IconSend className="h-3.5 w-3.5" />}
                        isLoading={notifBroadcastMut.isPending}
                        disabled={!canWriteSettings || !masterEnabled}
                        onClick={() => notifBroadcastMut.mutate()}
                        className="shrink-0 sm:self-end"
                      >
                        {notifBroadcastMut.isPending ? 'Sending...' : 'Send Notification'}
                      </AppButton>
                    </div>
                  </div>
                </div>
              </div>
            );
          })()}
        </div>
  );
};
