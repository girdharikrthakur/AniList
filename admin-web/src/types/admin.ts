export interface UserProfile {
  id: number;
  email: string;
  username: string;
  role: string;
  is_active: boolean;
  is_verified: boolean;
  is_two_factor_enabled?: boolean;
  permissions?: string[];
}

export interface AdminDashboardStats {
  total_anime: number;
  custom_anime: number;
  total_users: number;
  last_sync_at: string | null;
  last_sync_status: string;
  api_health: Record<string, string>;
  active_users: number;
  total_watchlist_items: number;
  total_ratings: number;
  missing_cover_count: number;
  missing_banner_count: number;
  total_episodes_count: number;
  curations_count: number;
  catalog_completeness_pct?: number;
  cache_hit_ratio_pct?: number;
  in_flight_requests?: number;
}

export interface TimeSeriesPoint {
  label: string;
  value: number;
}

export interface BreakdownItem {
  name: string;
  count: number;
}

export interface ZeroResultQueryItem {
  query: string;
  hits: number;
  last_searched_at: string;
}

export interface AdminAnalyticsOverview {
  stats: AdminDashboardStats;
  daily_signups: TimeSeriesPoint[];
  daily_ratings: TimeSeriesPoint[];
  format_breakdown: BreakdownItem[];
  top_genres: BreakdownItem[];
  zero_result_searches: ZeroResultQueryItem[];
}

export interface BehaviorFunnelStep {
  step: string;
  count: number;
  conversion_percent: number;
}

export interface DeviceBreakdownItem {
  device_class: string;
  events: number;
  errors: number;
  avg_dwell_seconds: number;
}

export interface FeatureAdoptionItem {
  feature: string;
  hits: number;
  unique_sessions: number;
}

export interface SearchCtrItem {
  query: string;
  searches: number;
  clicks: number;
  ctr_percent: number;
  avg_clicked_rank?: number | null;
}

export interface ActionableInsightItem {
  severity: 'high' | 'medium' | 'info';
  category: string;
  title: string;
  detail: string;
  metric_badge: string;
}

export interface BehaviorAnalyticsSummary {
  window_days: number;
  total_events: number;
  dau: number;
  wau: number;
  active_sessions: number;
  avg_session_minutes: number;
  recommendation_ctr_percent: number;
  error_events_count: number;
  watchlist_funnel: BehaviorFunnelStep[];
  post_editor_funnel: BehaviorFunnelStep[];
  device_breakdown: DeviceBreakdownItem[];
  feature_adoption: FeatureAdoptionItem[];
  search_intelligence: SearchCtrItem[];
  actionable_insights: ActionableInsightItem[];
}

export interface CreatorOpportunityItem {
  opportunity_id: string;
  opportunity_type: 'breakout_rising' | 'search_gap' | 'polarizing_debate' | 'hidden_gem';
  badge_label: string;
  title: string;
  hook_angle: string;
  opportunity_score: number;
  anime_id?: number | null;
  anime_title?: string | null;
  cover_image?: string | null;
  banner_image?: string | null;
  genres: string[];
  avg_score?: number | null;
  view_velocity_7d: number;
  avg_dwell_seconds: number;
  watchlist_adds_7d: number;
  completion_rate_percent: number;
  search_hits: number;
  recommended_formats: string[];
}

export interface CreatorOpportunitiesResponse {
  generated_at: string;
  peak_posting_window: string;
  peak_hour_utc?: number | null;
  audience_summary: string;
  opportunities: CreatorOpportunityItem[];
}

export interface LearnedAffinityItem {
  name: string;
  score: number;
  share_percent: number;
}

export interface UserBehaviorInsights {
  user_id?: number | null;
  username?: string | null;
  email?: string | null;
  lifecycle_tier: string;
  analytics_enabled: boolean;
  total_events: number;
  total_dwell_minutes: number;
  peak_hour_utc?: number | null;
  peak_window_label: string;
  preferred_device: string;
  top_genres: LearnedAffinityItem[];
  top_formats: LearnedAffinityItem[];
  top_eras: LearnedAffinityItem[];
  axis_scores: Record<string, number>;
  top_features: LearnedAffinityItem[];
  last_event_at?: string | null;
}

export interface UserTimelineEventItem {
  id: number;
  event_name: string;
  category: string;
  screen?: string | null;
  anime_id?: number | null;
  anime_title?: string | null;
  post_id?: number | null;
  duration_ms?: number | null;
  device_class?: string | null;
  platform?: string | null;
  properties_json?: string | null;
  created_at: string;
}

export interface UserTimelineResponse {
  user_id: number;
  total_events_returned: number;
  events: UserTimelineEventItem[];
}

export interface RawBehaviorEventItem {
  id: number;
  user_id?: number | null;
  username?: string | null;
  session_id: string;
  device_id?: string | null;
  event_name: string;
  category: string;
  screen?: string | null;
  anime_id?: number | null;
  anime_title?: string | null;
  post_id?: number | null;
  duration_ms?: number | null;
  value?: number | null;
  device_class?: string | null;
  platform?: string | null;
  properties_json?: string | null;
  client_timestamp?: string | null;
  created_at: string;
}

export interface RawBehaviorEventsResponse {
  total: number;
  page: number;
  per_page: number;
  total_pages: number;
  items: RawBehaviorEventItem[];
}

export interface DeviceEnvironmentStats {
  total_events_sample: number;
  device_breakdown: Record<string, number>;
  platform_breakdown: Record<string, number>;
  hourly_distribution: Record<string, number>;
  top_screens: { screen: string; count: number }[];
}

export interface CohortRetentionItem {
  cohort_week: string;
  start_date: string;
  new_users: number;
  day_1_pct: number | null;
  day_7_pct: number | null;
  day_14_pct: number | null;
  day_30_pct: number | null;
  day_1_count: number | null;
  day_7_count: number | null;
  day_14_count: number | null;
  day_30_count: number | null;
}

export interface CohortRetentionResponse {
  generated_at: string;
  weeks_analyzed: number;
  cohorts: CohortRetentionItem[];
  avg_day_1_pct: number;
  avg_day_7_pct: number;
  avg_day_14_pct: number;
  avg_day_30_pct: number;
}

export interface AdminAnimeRow {
  id: number;
  anilist_id: number | null;
  mal_id: number | null;
  title_romaji: string;
  title_english: string | null;
  cover_image_large: string | null;
  banner_image: string | null;
  status: string | null;
  format: string | null;
  episodes: number | null;
  season_year: number | null;
  avg_score: number | null;
  popularity: number | null;
  source: string;
  is_custom: boolean;
  is_deleted?: boolean;
  deleted_at?: string | null;
  genres: string[];
  updated_at: string | null;
}

export interface AdminAnimePagination {
  items: AdminAnimeRow[];
  total: number;
  page: number;
  per_page: number;
  total_pages: number;
}

export interface EpisodeItem {
  id: number;
  number: number;
  title: string | null;
  air_date: string | null;
  is_filler: boolean;
  is_recap: boolean;
  canon_type?: string | null;
  synopsis: string | null;
  thumbnail_url: string | null;
}

export interface StreamingLinkItem {
  id: number;
  site: string;
  url: string;
  icon_url: string | null;
  color: string | null;
  type: string;
  region_codes?: string | null;
  is_free_with_ads?: boolean;
  audio_languages?: string[];
}

export interface StreamingLinkUpsertItem {
  site: string;
  url: string;
  icon_url?: string | null;
  color?: string | null;
  type?: string;
  region_codes?: string | null;
  is_free_with_ads?: boolean | null;
  audio_languages?: string[];
}

export interface AnimeAudioTrackItem {
  id: number;
  language: string;
  dub_status: string;
  platform: string;
  verified_source: string;
}

export interface AnimeAudioTrackUpsertItem {
  language: string;
  dub_status: 'CONFIRMED' | 'SIMULDUB' | 'SUB' | 'ORIGINAL' | 'PARTIAL';
  platform: string;
}

export interface CanonBreakdownSummary {
  total_episodes: number;
  canon_count: number;
  mixed_canon_count: number;
  anime_canon_count: number;
  filler_count: number;
  recap_count: number;
  filler_percentage: number;
}

export interface MangaContinuationPayload {
  manga_source_type?: string | null;
  manga_start_chapter?: string | null;
  manga_start_volume?: string | null;
  manga_adapted_range?: string | null;
  manga_adaptation_notes?: string | null;
  manga_skipped_notes?: string | null;
  manga_read_url?: string | null;
  manga_source_anilist_id?: number | null;
  manga_verification_source?: string;
}

export interface VoiceActorItem {
  id: number;
  name: string;
  image_url?: string | null;
  language?: string | null;
}

export interface CharacterItem {
  id: number;
  name: string;
  role?: string | null;
  image_url?: string | null;
  voice_actors: VoiceActorItem[];
}

export interface AnimeRelationItem {
  relation: string;
  title: string;
  anilist_id?: number | null;
  mal_id?: number | null;
  type?: string | null;
  status?: string | null;
  season_year?: number | null;
  episodes?: number | null;
  avg_score?: number | null;
  cover_image?: string | null;
  url?: string | null;
  story_order_weight?: number | null;
  is_canon?: boolean | null;
}

export interface AnimeDetail {
  id: number;
  anilist_id: number | null;
  mal_id: number | null;
  title_romaji: string;
  title_english: string | null;
  title_native: string | null;
  description: string | null;
  cover_image_large: string | null;
  cover_image_medium: string | null;
  banner_image: string | null;
  status: string | null;
  format: string | null;
  episodes: number | null;
  duration: number | null;
  season: string | null;
  season_year: number | null;
  start_date?: string | null;
  end_date?: string | null;
  avg_score: number | null;
  popularity: number | null;
  trending?: number | null;
  source: string;
  is_custom: boolean;
  is_deleted?: boolean;
  deleted_at?: string | null;
  genres: string[];
  tags: string[];
  studios: { studio: { id: number; name: string }; is_main: boolean }[];
  episodes_list: EpisodeItem[];
  streaming_links: StreamingLinkItem[];
  audio_tracks?: AnimeAudioTrackItem[];
  screenshots?: string[];
  gallery_images?: AnimeImageItem[];
  characters?: CharacterItem[];
  relations?: AnimeRelationItem[];
  manga_source_type?: string | null;
  manga_start_chapter?: string | null;
  manga_start_volume?: string | null;
  manga_adapted_range?: string | null;
  manga_adaptation_notes?: string | null;
  manga_skipped_notes?: string | null;
  manga_read_url?: string | null;
  manga_source_anilist_id?: number | null;
  manga_verification_source?: string | null;
  continuation_status?: string | null;
  canon_breakdown?: CanonBreakdownSummary | null;
  imdb_id?: string | null;
  imdb_rating?: number | null;
  imdb_votes?: string | null;
  trailer_url?: string | null;
  age_rating?: string | null;
  age_rating_guide?: string | null;
  country_of_origin?: string | null;
  original_source?: string | null;
  synonyms?: string[];
  staff?: { id?: number; role: string; name: string; name_native?: string; image?: string }[];
  broadcast_day?: string | null;
  broadcast_time?: string | null;
  fetched_at?: string | null;
  data_source?: string;
  is_cache_hit?: boolean;
}

export interface AnimeImageItem {
  id: number;
  anime_id: number;
  image_url: string;
  image_type: string;
  source: string;
  caption: string | null;
  is_custom: boolean;
  created_at: string;
}

export interface AdminUserItem {
  id: number;
  email: string;
  username: string;
  role: string;
  is_active: boolean;
  is_verified: boolean;
  is_two_factor_enabled?: boolean;
  permissions: string[];
  has_custom_permissions: boolean;
  watchlist_count: number;
  ratings_count: number;
  country_code?: string | null;
  created_at: string;
}

export interface TwoFactorStatus {
  is_two_factor_enabled: boolean;
  two_factor_method: string;
  has_recovery_codes: boolean;
  recovery_codes_remaining: number;
  phone_number?: string | null;
  masked_phone?: string | null;
  masked_email?: string | null;
}

export interface TwoFactorSetupData {
  secret: string;
  qr_code_data_uri: string;
  issuer: string;
  account: string;
}

export interface TwoFactorChallengeState {
  requires_2fa: true;
  mfa_token: string;
  allowed_methods: string[];
  primary_method: string;
  masked_email?: string | null;
  masked_phone?: string | null;
}

export interface TrustedDeviceItem {
  id: number;
  device_name: string;
  ip_address?: string | null;
  created_at: string;
  last_used_at: string;
  expires_at: string;
  is_current?: boolean;
}

export interface TrustedDeviceListResponse {
  devices: TrustedDeviceItem[];
}

export interface AdminPermissionMeta {
  key: string;
  label: string;
  description: string;
}

export interface AdminPermissionsCatalog {
  permissions: AdminPermissionMeta[];
  role_defaults: Record<string, string[]>;
}

export interface AdminUserCreatePayload {
  email: string;
  username: string;
  password: string;
  role: string;
  is_active: boolean;
  is_verified: boolean;
  permissions: string[] | null;
}

export interface BulkDeleteResponse {
  deleted_count: number;
  skipped_count: number;
  message: string;
}

export interface AdminBulkActionResponse {
  affected_count: number;
  skipped_count: number;
  message: string;
}

export interface AdminUserPagination {
  items: AdminUserItem[];
  total: number;
  page: number;
  per_page: number;
  total_pages: number;
  staff_count?: number;
  regular_count?: number;
}

export interface AdminRatingItem {
  id: number;
  user_id: number;
  username: string;
  user_email: string;
  anime_id: number;
  anime_title: string;
  rating: number;
  created_at: string;
}

export interface AdminRatingPagination {
  items: AdminRatingItem[];
  total: number;
  page: number;
  per_page: number;
  total_pages: number;
}

export interface EditorialCurationItem {
  id: number;
  surface: 'hero' | 'podium' | 'collection';
  slot_key: string;
  anime_id: number;
  anime_title: string;
  anime_cover: string | null;
  priority: number;
  custom_title: string | null;
  custom_subtitle: string | null;
  custom_banner: string | null;
  is_active: boolean;
  is_deleted?: boolean;
  updated_at: string;
}

export interface EditorialCurationUpdatePayload {
  slot_key?: string;
  priority?: number;
  custom_title?: string | null;
  custom_subtitle?: string | null;
  custom_banner?: string | null;
  is_active?: boolean;
}

export interface AdminAuditLogItem {
  id: number;
  actor_id: number | null;
  actor_username: string;
  action: string;
  target_type: string;
  target_id: string | null;
  summary: string;
  changes_json: string | null;
  ip_address: string | null;
  created_at: string;
}

export interface AdminAuditLogPagination {
  items: AdminAuditLogItem[];
  total: number;
  page: number;
  per_page: number;
  total_pages: number;
}

export interface SyncLogItem {
  id: number;
  job_name: string;
  status: string;
  items_synced: number;
  error_msg: string | null;
  started_at: string;
  completed_at: string | null;
}

export interface SystemSettingItem {
  key: string;
  value: unknown;
  description: string | null;
  updated_by: string | null;
  updated_at: string;
}

export interface BulkImportResponse {
  total_requested: number;
  imported_count: number;
  failed_count: number;
  results: {
    anilist_id: number;
    status: 'imported' | 'failed';
    anime_id: number | null;
    title: string | null;
    error: string | null;
  }[];
}

export interface CommunityContentBlock {
  id: string;
  type: string;
  text?: string;
  content?: string;
  level?: number;
  url?: string;
  caption?: string;
  video_id?: string;
  title?: string;
  accent?: string;
  scores?: Record<string, number>;
  parent_id?: string | null;
  children?: string[];
  attributes?: Record<string, any>;
  responsive?: Record<string, any>;
}

export interface CommunityPostCard {
  id: number;
  post_type: 'news' | 'social';
  status: 'published' | 'draft' | 'pending_review' | 'rejected';
  title: string | null;
  excerpt: string;
  content_blocks: CommunityContentBlock[];
  style: {
    accent: string;
    font_style: string;
    layout: string;
  };
  cover_image_url: string | null;
  category_tag: string;
  source_name: string | null;
  is_pinned: boolean;
  edited_at: string | null;
  created_at: string;
  author: {
    id: number;
    username: string;
    role: string;
  };
  reviewer_id?: number | null;
  reviewed_at?: string | null;
  review_notes?: string | null;
  reviewer_username?: string | null;
  likes_count: number;
  bookmarks_count: number;
  reposts_count: number;
  comments_count: number;
}

export interface CommunityPostPagination {
  items: CommunityPostCard[];
  total: number;
  page: number;
  per_page: number;
  total_pages: number;
}

export interface ServerLogItem {
  id: string;
  timestamp: string;
  level: string;
  logger: string;
  message: string;
  traceback: string | null;
}

export interface ServerLogStats {
  app_log: {
    exists: boolean;
    size_bytes: number;
    size_human: string;
    last_modified: string | null;
  };
  error_log: {
    exists: boolean;
    size_bytes: number;
    size_human: string;
    last_modified: string | null;
  };
  in_memory_buffer_count: number;
  log_dir: string;
}

export interface ServerLogsResponse {
  items: ServerLogItem[];
  total_returned: number;
  log_type: string;
  stats: ServerLogStats;
}

export interface AdminHallOfFameAnime {
  id: number;
  title_romaji: string;
  title_english: string | null;
  cover_image_large: string | null;
  banner_image: string | null;
  format: string | null;
  season_year: number | null;
  avg_score: number | null;
  popularity: number | null;
  genres: string[];
}

export interface AdminHallOfFameSlotItem {
  rank: number;
  anime: AdminHallOfFameAnime | null;
  is_pinned: boolean;
  curation_id: number | null;
  custom_title: string | null;
  default_anime?: AdminHallOfFameAnime | null;
}

export interface AdminHallOfFameResponse {
  era: string;
  slots: AdminHallOfFameSlotItem[];
  available_eras: string[];
}

export interface AdminHallOfFameSlotUpdate {
  anime_id: number;
  era: string;
  rank: number;
  custom_title?: string | null;
}

export interface StorageConfig {
  provider: 'r2' | 's3' | 'local';
  enabled: boolean;
  account_id?: string;
  endpoint_url?: string;
  access_key_id?: string;
  secret_access_key?: string;
  bucket_name?: string;
  public_base_url?: string;
  region?: string;
  auto_cache_on_sync?: boolean;
  last_tested_at?: string | null;
  last_test_status?: 'success' | 'error' | 'untested' | null;
  last_test_message?: string | null;
  last_test_latency_ms?: number | null;
}

export interface StorageTestRequest {
  provider: 'r2' | 's3' | 'local';
  account_id?: string;
  endpoint_url?: string;
  access_key_id?: string;
  secret_access_key?: string;
  bucket_name?: string;
  public_base_url?: string;
  region?: string;
}

export interface StorageTestResponse {
  success: boolean;
  latency_ms?: number | null;
  checks: {
    endpoint_reachable?: boolean;
    bucket_accessible?: boolean;
    write_permission?: boolean;
    read_permission?: boolean;
    delete_permission?: boolean;
  };
  message: string;
  error_detail?: string | null;
}

export interface StorageStats {
  total_anime: number;
  cached_covers: number;
  cached_banners: number;
  uncached_anime: number;
  active_provider: string;
  caching_enabled: boolean;
  public_base_url: string | null;
}

export interface StorageBatchCacheResponse {
  scanned: number;
  cached: number;
  skipped: number;
  failed: number;
  message: string;
}

export interface StorageBackfillStartRequest {
  rpm_limit?: number;
  chunk_size?: number;
}

export interface StorageBackfillStatusResponse {
  is_running: boolean;
  status: 'IDLE' | 'RUNNING' | 'STOPPED' | 'COMPLETED' | 'ERROR' | string;
  total_initial: number;
  uncached_remaining: number;
  cached_count: number;
  failed_count: number;
  current_title?: string | null;
  percent_complete: number;
  rpm_limit: number;
  started_at?: string | null;
  last_error?: string | null;
  message: string;
}

export interface EmailAuthConfig {
  otp_enabled: boolean;
  require_verification_to_login: boolean;
  allow_dev_simulation?: boolean;
  smtp_host?: string | null;
  smtp_port: number;
  smtp_username?: string | null;
  smtp_password?: string | null;
  smtp_from_email?: string | null;
  smtp_from_name: string;
  smtp_use_tls: boolean;
  smtp_use_ssl: boolean;
  otp_expire_minutes: number;
  otp_resend_cooldown_seconds: number;
}

export interface SmsAuthConfig {
  enabled: boolean;
  provider: 'twilio' | 'webhook' | 'console';
  twilio_account_sid?: string | null;
  twilio_auth_token?: string | null;
  twilio_from_number?: string | null;
  webhook_url?: string | null;
  webhook_secret?: string | null;
  allow_dev_simulation: boolean;
  otp_expire_minutes: number;
  otp_resend_cooldown_seconds: number;
}

export interface OAuthConfig {
  google_enabled: boolean;
  google_client_id?: string | null;
  google_client_secret?: string | null;
  github_enabled: boolean;
  github_client_id?: string | null;
  github_client_secret?: string | null;
  discord_enabled: boolean;
  discord_client_id?: string | null;
  discord_client_secret?: string | null;
  anilist_enabled: boolean;
  anilist_client_id?: string | null;
  anilist_client_secret?: string | null;
  anilist_redirect_uri?: string | null;
}

export interface AuthSecurityConfig {
  email: EmailAuthConfig;
  sms?: SmsAuthConfig;
  oauth: OAuthConfig;
  admin_max_concurrent_sessions?: number;
}

export interface AuthSecurityTestEmailRequest {
  to_email: string;
  smtp_config?: Partial<EmailAuthConfig>;
}

export interface AuthSecurityTestSmsRequest {
  to_phone?: string;
  sms_config?: Partial<SmsAuthConfig>;
}

export interface AuthSecurityTestOAuthRequest {
  provider: 'google' | 'github' | 'discord' | 'anilist';
  oauth_config?: Partial<OAuthConfig>;
}

export interface ServiceVerificationProbeResponse {
  success: boolean;
  provider: string;
  latency_ms?: number | null;
  message: string;
  error_detail?: string | null;
  checks: Record<string, boolean>;
}

export interface ServiceHealthSummaryItem {
  service_type: string;
  label: string;
  category: 'infrastructure' | 'auth' | 'webhooks' | 'external_api' | string;
  channel: string;
  provider: string;
  enabled: boolean;
  configured: boolean;
  running: boolean;
  health_state: string;
  status_reason: string;
  missing_config: string[];
  action_hint?: string | null;
  total_24h: number;
  succeeded_24h: number;
  simulated_24h: number;
  failed_24h: number;
  success_rate: number;
  avg_latency_ms?: number | null;
  last_status?: string | null;
  last_checked_at?: string | null;
  last_error?: string | null;
}

export interface ServiceVerificationOverviewResponse {
  window_hours: number;
  total_events_24h: number;
  total_failures_24h: number;
  healthy_services: number;
  running_services: number;
  unconfigured_services: number;
  failing_services: number;
  disabled_services: number;
  total_services: number;
  services: ServiceHealthSummaryItem[];
}

export interface ServiceHealthCheckAllResponse {
  checked_at: string;
  probed_count: number;
  failed_probes: number;
  overview: ServiceVerificationOverviewResponse;
}

export interface ServiceDeliveryLogItem {
  id: number;
  service_type: string;
  operation: string;
  provider: string;
  status: string;
  user_id?: number | null;
  target_masked?: string | null;
  latency_ms?: number | null;
  error_code?: string | null;
  error_detail?: string | null;
  created_at: string;
}

export interface ServiceDeliveryLogPagination {
  items: ServiceDeliveryLogItem[];
  total: number;
  page: number;
  per_page: number;
  total_pages: number;
}

export interface AuthSecurityTestEmailResponse {
  success: boolean;
  latency_ms?: number | null;
  message: string;
  error_detail?: string | null;
  checks: {
    endpoint_reachable?: boolean;
    tls_negotiated?: boolean;
    auth_successful?: boolean;
    message_sent?: boolean;
  };
}

export interface AuthSecurityStats {
  total_users: number;
  verified_users: number;
  unverified_users: number;
  verified_percentage: number;
  oauth_users: number;
  password_users: number;
  pending_otps: number;
}

export interface AdminUserReportItem {
  id: number;
  ticket_id: string;
  category: string;
  severity: string;
  status: string;
  title: string;
  description: string;
  steps_to_reproduce?: string | null;
  expected_behavior?: string | null;
  actual_behavior?: string | null;
  target_type?: string | null;
  target_id?: string | null;
  target_metadata_json?: string | null;
  platform: string;
  app_version: string;
  os_version?: string | null;
  device_model?: string | null;
  screen_resolution?: string | null;
  active_route?: string | null;
  screenshot_url?: string | null;
  diagnostics_json?: string | null;
  reporter_id?: number | null;
  reporter_email?: string | null;
  assigned_admin_id?: number | null;
  admin_notes?: string | null;
  resolution_summary?: string | null;
  created_at: string;
  resolved_at?: string | null;
}

export interface AdminUserReportPagination {
  total: number;
  items: AdminUserReportItem[];
  page: number;
  per_page: number;
  open_count: number;
  investigating_count: number;
  resolved_count: number;
}





export interface AnimeArtworkCacheStatus {
  cover_large_cached: boolean;
  cover_medium_cached: boolean;
  banner_cached: boolean;
  cover_large_url?: string | null;
  cover_medium_url?: string | null;
  banner_url?: string | null;
}

export interface AnimeCategoryCacheCount {
  total_cached: number;
  expected?: number | null;
  is_cached: boolean;
}

export interface AnimeDynamicMetrics {
  avg_score?: number | null;
  imdb_rating?: number | null;
  imdb_votes?: string | null;
  popularity?: number | null;
  trending?: number | null;
  status?: string | null;
  episodes?: number | null;
  next_airing_episode?: number | null;
}

export interface AnimeCacheAuditStatus {
  anime_id: number;
  title: string;
  artwork: AnimeArtworkCacheStatus;
  screenshots: AnimeCategoryCacheCount;
  episodes: AnimeCategoryCacheCount;
  characters: AnimeCategoryCacheCount;
  relations: AnimeCategoryCacheCount;
  streaming: AnimeCategoryCacheCount;
  dynamic_metrics: AnimeDynamicMetrics;
  is_fully_cached: boolean;
}

export interface RedisConfigPayload {
  redis_url?: string;
  enabled: boolean;
  key_prefix: string;
  default_ttl: number;
}

export interface RedisConfigResponse {
  redis_url?: string;
  enabled: boolean;
  key_prefix: string;
  default_ttl: number;
  source: string;
  is_connected: boolean;
}

export interface RedisTestRequest {
  redis_url?: string;
}

export interface RedisTestResponse {
  success: boolean;
  latency_ms?: number | null;
  server_version?: string | null;
  used_memory_human?: string | null;
  connected_clients?: number | null;
  read_write_verified: boolean;
  message: string;
  error_detail?: string | null;
}

export interface RedisStatsResponse {
  connected: boolean;
  engine: string;
  server_version?: string | null;
  uptime_days?: number | null;
  used_memory_human?: string | null;
  total_keys: number;
  hits: number;
  misses: number;
  hit_ratio_percent: number;
}

// ==========================================
// COMPREHENSIVE ANALYTICS UPGRADE INTERFACES
// ==========================================

export interface UserAnalyticsOverview {
  window_days: number;
  total_users: number;
  dau: number;
  wau: number;
  mau: number;
  new_users_period: number;
  returning_users_period: number;
  dau_growth_pct: number;
  wau_growth_pct: number;
  avg_session_duration_sec: number;
  median_session_duration_sec: number;
  session_duration_buckets: Record<string, number>;
  daily_active_trend: Array<{ label: string; value: number }>;
  daily_signup_trend: Array<{ label: string; value: number }>;
  country_distribution?: Array<{
    rank: number;
    country_code: string;
    country_name: string;
    user_count: number;
    percentage: number;
  }>;
}

export interface AnimeDiscoveryAnalytics {
  window_days: number;
  total_anime_views: number;
  unique_anime_viewers: number;
  most_viewed_anime: Array<{
    anime_id: number;
    title: string;
    cover_image: string | null;
    format: string;
    season_year: number | null;
    total_views: number;
    unique_viewers: number;
    avg_dwell_sec: number;
  }>;
  views_by_status: Record<string, number>;
  views_by_season: Record<string, number>;
  top_genres: Array<{ genre: string; views: number }>;
  top_studios: Array<{ id: number; name: string; views: number }>;
  top_characters: Array<{ id: string; name: string; views: number }>;
  top_staff: Array<{ id: string; name: string; views: number }>;
  recommendation_stats: {
    impressions?: number;
    clicks?: number;
    ctr_percent?: number;
  };
}

export interface SearchAnalyticsResponse {
  window_days: number;
  total_searches: number;
  unique_query_count: number;
  zero_result_rate_pct: number;
  abandonment_rate_pct: number;
  overall_ctr_pct: number;
  top_searches: SearchCtrItem[];
  zero_result_queries: Array<{ query: string; hits: number; last_searched_at: string }>;
  filter_usage: Record<string, number>;
}

export interface UserBehaviourAnalyticsResponse {
  window_days: number;
  top_entry_routes: Array<{ route: string; count: number }>;
  top_exit_routes: Array<{ route: string; count: number }>;
  top_journey_flows: Array<{ flow: string; count: number }>;
  interaction_breakdown: Record<string, number>;
}

export interface DynamicFunnelStage {
  stage_name: string;
  count: number;
  conversion_percent: number;
  dropoff_percent: number;
  avg_time_to_next_sec: number | null;
}

export interface DynamicFunnelResponse {
  funnel_name: string;
  window_days: number;
  total_starters: number;
  total_converters: number;
  overall_conversion_pct: number;
  stages: DynamicFunnelStage[];
}

export interface UserInterestIntelligenceResponse {
  window_days: number;
  min_cohort_size: number;
  top_affinity_genres: Array<{ name: string; score: number; share_percent: number }>;
  top_affinity_formats: Array<{ name: string; score: number; share_percent: number }>;
  top_affinity_eras: Array<{ name: string; score: number; share_percent: number }>;
  taste_archetype_clusters: Array<{ archetype: string; user_count: number; share_percent: number }>;
  active_hours_distribution: Record<string, number>;
}

export interface DeviceFleetItem {
  fingerprint: string;
  device_model: string;
  platform_os: string;
  device_class: string;
  cpu_cores?: number | null;
  cpu_arch?: string | null;
  total_ram?: string | null;
  viewport_resolution?: string | null;
  device_pixel_ratio?: number | null;
  refresh_rate_hz?: number | null;
  is_guest: boolean;
  user_count: number;
  event_count: number;
  last_seen_at: string;
  first_seen_at: string;
}

export interface DeviceTelemetryAnalytics {
  window_days: number;
  total_device_records: number;
  total_unique_devices?: number;
  total_guest_devices?: number;
  total_authenticated_devices?: number;
  device_categories: Record<string, number>;
  os_breakdown: Record<string, number>;
  browser_or_client_breakdown: Record<string, number>;
  screen_resolutions: Record<string, number>;
  dpr_distribution: Record<string, number>;
  device_error_rates: Array<{
    device_class: string;
    total_events: number;
    error_count: number;
    error_rate_pct: number;
  }>;
  device_fleet?: DeviceFleetItem[];
}

export interface PerformanceAnalyticsResponse {
  window_days: number;
  avg_route_transition_ms: number;
  p95_route_transition_ms: number;
  web_vitals: {
    lcp_ms: number;
    fcp_ms: number;
    ttfb_ms: number;
    cls_score: number;
  };
  api_endpoint_latency: Array<{
    endpoint: string;
    avg_latency_ms: number;
    p95_latency_ms: number;
    request_count: number;
  }>;
  image_performance: {
    total_image_loads: number;
    failed_image_loads: number;
    failure_rate_pct: number;
    top_failing_domains: Record<string, number>;
  };
}

export interface ErrorGroupItem {
  fingerprint: string;
  source: string;
  message_sample: string;
  severity: 'critical' | 'high' | 'medium' | 'low';
  frequency: number;
  first_seen: string;
  last_seen: string;
  affected_sessions: number;
  affected_versions: string[];
  affected_os: string[];
  status: 'open' | 'investigating' | 'resolved';
}

export interface ErrorMonitoringResponse {
  window_days: number;
  total_errors: number;
  unique_error_groups: number;
  error_groups: ErrorGroupItem[];
}

export interface ContentIntelligenceResponse {
  total_anime: number;
  catalog_completeness_pct: number;
  missing_posters_count: number;
  missing_banners_count: number;
  missing_descriptions_count: number;
  missing_episodes_count: number;
  missing_characters_count: number;
  missing_relations_count: number;
  sync_health: {
    last_sync_status: string;
    last_sync_at: string | null;
    anilist_api: string;
    jikan_api: string;
  };
}

export interface SessionExplorerItem {
  session_id: string;
  user_label: string;
  anonymous_id: string | null;
  device_class: string | null;
  os: string | null;
  platform: string | null;
  duration_seconds: number;
  event_count: number;
  error_count: number;
  started_at: string;
  last_active_at: string;
  route_flow: string[];
}

export interface SessionExplorerResponse {
  total_sessions: number;
  page: number;
  per_page: number;
  sessions: SessionExplorerItem[];
}

export interface AutomatedInsightItem {
  id: string;
  severity: 'high' | 'medium' | 'info';
  category: string;
  evidence_level: 'HIGH' | 'MEDIUM' | 'LOW';
  title: string;
  summary: string;
  evidence_metric: string;
  recommendation: string;
}

export interface AutomatedInsightsEngineResponse {
  generated_at: string;
  comparison_window_days: number;
  insights: AutomatedInsightItem[];
}

export interface RetentionPurgeResponse {
  retention_days: number;
  cutoff_timestamp: string;
  events_purged: number;
  search_queries_purged: number;
  executed_at: string;
}

export interface SourceLogItem {
  id: number;
  source: 'anilist' | 'imdb' | 'jikan' | 'kitsu' | 'background_sync' | string;
  action: string;
  item_identifier: string | null;
  status: 'SUCCESS' | 'FAILED' | 'RATE_LIMITED' | 'TIMEOUT' | 'CIRCUIT_OPEN' | string;
  is_cached?: boolean;
  http_status: number | null;
  error_message: string | null;
  latency_ms: number | null;
  request_meta: string | null;
  created_at: string;
}

export interface SourceLogPagination {
  items: SourceLogItem[];
  total: number;
  page: number;
  page_size: number;
  pages: number;
}

export interface SourceHealthItem {
  name: string;
  label: string;
  status: 'HEALTHY' | 'CIRCUIT_OPEN' | 'DEGRADED' | string;
  is_open: boolean;
  failures: number;
  failure_threshold: number;
  reset_timeout_seconds: number;
  recent_success_rate: number;
  recent_total_calls: number;
  recent_error_count: number;
  recent_rate_limit_count: number;
  avg_latency_ms: number | null;
  last_request_at: string | null;
  last_error_message: string | null;
}

export interface CacheShieldingStats {
  total_cached_titles: number;
  cache_hit_rate: number;
  total_upstream_calls_24h: number;
  shielding_status: string;
}

export interface SourceHealthResponse {
  sources: SourceHealthItem[];
  timestamp: string;
  cache_shielding?: CacheShieldingStats;
}

// ==========================================
// CONTENT STUDIO (AI Creative & Growth Hub)
// ==========================================

export type ContentPlatform =
  | 'youtube'
  | 'shorts'
  | 'reels'
  | 'tiktok'
  | 'carousel'
  | 'x_thread'
  | 'facebook';

export type ContentStatus =
  | 'idea'
  | 'draft'
  | 'in_review'
  | 'approved'
  | 'scheduled'
  | 'published'
  | 'archived';

export type OpportunityStatus = 'active' | 'in_progress' | 'archived' | 'dismissed';

export type VerificationStatus = 'verified_fact' | 'theory' | 'speculation';

export interface OpportunityRationale {
  why_selected: string;
  key_drivers: string[];
  audience_fit: string;
  recent_spikes?: string;
  data_evidence?: Array<{ label: string; value: string | number; detail?: string }>;
  recommended_angle?: string;
}

export interface ContentOpportunity {
  id: number;
  topic: string;
  anime_id?: number | null;
  anime_title?: string | null;
  character_id?: number | null;
  character_name?: string | null;
  score: number; // 0-100
  internal_interest: number; // 0-100 (25% weight)
  momentum: number; // 0-100 (20% weight)
  external_signals: number; // 0-100 (20% weight)
  content_gap: number; // 0-100 (15% weight)
  search_interest: number; // 0-100 (10% weight)
  freshness: number; // 0-100 (10% weight)
  rationale_json?: string | OpportunityRationale;
  target_platforms_json?: string | ContentPlatform[];
  recommended_formats_json?: string | string[];
  status: OpportunityStatus;
  created_at: string;
  updated_at?: string;
}

export interface ResearchFindingItem {
  id?: string;
  claim: string;
  context?: string;
  verification_status: VerificationStatus;
  source_name?: string;
  source_quote?: string;
  confidence?: number;
}

export interface ContentResearchRecord {
  id: number;
  opportunity_id?: number | null;
  query: string;
  source_name: string;
  url: string;
  findings_json?: string | ResearchFindingItem[] | Record<string, unknown>;
  reliability_score: number; // 0-100
  verification_status: VerificationStatus;
  publication_date?: string | null;
  created_at: string;
}

export interface ContentSlideItem {
  slide_number: number;
  header: string;
  body: string;
  visual_instructions?: string;
  swipe_cue?: string;
}

export interface GeneratedContentItem {
  id: number;
  opportunity_id?: number | null;
  title: string;
  platform: ContentPlatform;
  format: string; // e.g. 'youtube_video', 'short_video', 'carousel_slides', 'x_thread'
  topic: string;
  anime_id?: number | null;
  anime_title?: string | null;
  character_id?: number | null;
  character_name?: string | null;
  script_body: string;
  description?: string | null;
  hook?: string | null;
  hashtags_json?: string | string[];
  visual_concept?: string | null;
  research_context_json?: string | Record<string, unknown>;
  claims_requiring_verification_json?: string | Array<{ claim: string; verified: boolean }>;
  slides_breakdown?: ContentSlideItem[];
  status: ContentStatus;
  version: number;
  parent_id?: number | null;
  generation_mode?: 'llm' | 'fallback';
  llm_provider?: string | null;
  created_at: string;
  updated_at?: string;
}

export interface ContentScheduleItem {
  id: number;
  content_id: number;
  content?: GeneratedContentItem;
  title?: string;
  scheduled_for: string; // ISO datetime
  platform: ContentPlatform;
  status: 'scheduled' | 'publishing' | 'published' | 'failed' | 'cancelled';
  notes?: string | null;
  created_at: string;
}

export interface ContentPerformanceMetric {
  id: number;
  content_id: number;
  content_title?: string;
  platform: ContentPlatform;
  views: number;
  watch_time_sec: number;
  avg_view_duration_sec: number;
  retention_rate: number; // percentage (e.g. 68.4)
  likes: number;
  comments: number;
  shares: number;
  saves: number;
  subscribers_gained: number;
  impressions: number;
  ctr: number; // percentage (e.g. 7.5)
  engagement_rate: number; // percentage (e.g. 12.3)
  recorded_at: string;
}

export type TitleStyleType =
  | 'curiosity'
  | 'educational'
  | 'search_intent'
  | 'comparison'
  | 'ranking'
  | 'question'
  | 'storytelling'
  | 'news'
  | 'emotional';

export interface RankedTitleItem {
  id?: string;
  title: string;
  style: TitleStyleType;
  score: number; // 0-100 overall title score
  readability_score: number; // 0-100
  clarity_score: number; // 0-100
  search_intent_score: number; // 0-100
  curiosity_score: number; // 0-100
  clickbait_penalty: number; // 0-100 (lower penalty is better)
  critique: string;
}

export interface ContentStudioOverviewStats {
  active_opportunities_count: number;
  emerging_topics_count: number;
  drafts_count: number;
  scheduled_count: number;
  published_this_month: number;
  avg_engagement_rate: number;
  top_format?: string;
  top_platform?: ContentPlatform;
}

export type LlmProviderType =
  | 'ollama'
  | 'openai_compatible'
  | 'gemini'
  | 'openai'
  | 'anthropic';

export interface ContentStudioSettings {
  weights: {
    internal_interest: number;
    momentum: number;
    external_signals: number;
    content_gap: number;
    search_interest: number;
    freshness: number;
  };
  llm_provider: LlmProviderType;
  llm_endpoint?: string | null;
  llm_model?: string;
  ollama_endpoint: string;
  llm_temperature?: number;
  llm_max_tokens?: number;
  has_api_key?: boolean;
  api_key_masked?: string | null;
  llm_api_key?: string;
  clear_api_key?: boolean;
  default_tone: string;
  default_audience: string;
  auto_fact_check: boolean;
  min_opportunity_score: number;
}

export interface ContentStudioTestLlmRequest {
  provider: LlmProviderType;
  endpoint?: string | null;
  model?: string;
  api_key?: string;
  temperature?: number;
  max_tokens?: number;
}

export interface ContentStudioTestLlmResponse {
  success: boolean;
  provider: string;
  endpoint?: string | null;
  model?: string | null;
  latency_ms: number;
  models_available: string[];
  message: string;
  error_detail?: string | null;
}

export interface OpportunityListResponse {
  items: ContentOpportunity[];
  total: number;
}

export interface ResearchListResponse {
  items: ContentResearchRecord[];
  total: number;
}

export interface DraftListResponse {
  items: GeneratedContentItem[];
  total: number;
}

export interface ScheduleListResponse {
  items: ContentScheduleItem[];
  total: number;
}

export interface PerformanceMetricsResponse {
  items: ContentPerformanceMetric[];
  aggregates: {
    total_views: number;
    avg_retention_rate: number;
    avg_ctr: number;
    avg_engagement_rate: number;
    platform_breakdown: Record<string, { views: number; engagement_rate: number; count: number }>;
    style_performance: Record<string, { avg_ctr: number; count: number }>;
  };
}

// ---------------------------------------------------------------------------
// API Observability, Telemetry & Security Incident Types
// ---------------------------------------------------------------------------

export interface ApiEndpointMetric {
  endpoint: string;
  method: string;
  domain: string;
  health_status: 'HEALTHY' | 'DEGRADED' | 'SLOW' | 'CRITICAL';
  total_calls_24h: number;
  avg_latency_ms: number;
  p50_latency_ms: number;
  p95_latency_ms: number;
  p99_latency_ms: number;
  max_latency_ms: number;
  error_rate: number;
  cache_hit_rate: number;
  status_2xx_count: number;
  status_4xx_count: number;
  status_5xx_count: number;
  last_called_at: string | null;
}

export interface ApiEndpointCatalogResponse {
  endpoints: ApiEndpointMetric[];
  total_endpoints: number;
  healthy_endpoints: number;
  avg_system_latency_ms: number;
  total_queries_24h: number;
  timestamp: string;
}

export interface BackupSnapshotItem {
  filename: string;
  size_bytes: number;
  size_mb: number;
  created_at: string;
  integrity?: string;
}

export interface BackupIntegrityResponse {
  integrity: string;
  anime_count: number;
  user_count: number;
  verified_at: string;
}

export interface ApiQueryLogItem {
  id: string;
  request_id: string;
  timestamp: string;
  method: string;
  path: string;
  endpoint: string;
  status_code: number;
  latency_ms: number;
  client_ip: string;
  user_agent?: string | null;
  actor: string;
  data_source: 'local_db' | 'redis_cache' | 'external_upstream' | string;
  query_params?: Record<string, any> | null;
  request_payload_summary?: Record<string, any> | null;
  response_error?: string | null;
  is_threat: boolean;
  threat_type?: string | null;
  threat_score?: number;
  infrastructure_type?: string;
  asn?: string | null;
  country_code?: string | null;
  is_spoofed_browser?: boolean;
  client_platform?: string | null;
  app_version?: string | null;
  device_id?: string | null;
}

export interface ApiQueryLogPagination {
  items: ApiQueryLogItem[];
  total: number;
  page: number;
  page_size: number;
  pages: number;
  threat_count: number;
}

export interface AttackFlowStage {
  stage_number: number;
  title: string;
  status: 'DETECTED' | 'BLOCKED' | 'CONTAINED' | 'WARNING' | 'MITIGATED' | string;
  detail: string;
  timestamp: string;
  evidence?: Record<string, any> | null;
}

export interface SecurityIncidentItem {
  id: string;
  title: string;
  severity: 'CRITICAL' | 'HIGH' | 'MEDIUM' | 'LOW';
  threat_type: string;
  source_ip: string;
  location_hint?: string | null;
  target_endpoint: string;
  status: 'CONTAINED' | 'BLOCKED' | 'INVESTIGATING' | 'QUARANTINED';
  detected_at: string;
  summary: string;
  attack_flow: AttackFlowStage[];
  threat_score?: number;
  infrastructure_type?: string;
  asn?: string;
  organization?: string;
  country_code?: string;
  is_spoofed_browser?: boolean;
  is_quarantined: boolean;
}

export interface SecurityIncidentPagination {
  incidents: SecurityIncidentItem[];
  total: number;
  critical_count: number;
  high_count: number;
  quarantined_ips_count: number;
}

export interface QuarantineIpResponse {
  success: boolean;
  ip: string;
  is_quarantined: boolean;
  message: string;
}

export interface ThreatActorItem {
  ip: string;
  asn: string;
  organization: string;
  country_code: string;
  country_name: string;
  infrastructure_type: 'DATACENTER_VPS' | 'TOR_VPN_PROXY' | 'RESIDENTIAL_ISP' | 'LOCAL_NETWORK' | string;
  threat_score: number;
  risk_level: 'CRITICAL' | 'HIGH' | 'MEDIUM' | 'LOW';
  total_incidents: number;
  total_queries: number;
  attack_vectors: string[];
  targeted_endpoints: string[];
  first_seen_at: string;
  last_seen_at: string;
  is_quarantined: boolean;
  is_spoofed_browser: boolean;
}

export interface ThreatActorPagination {
  actors: ThreatActorItem[];
  total: number;
  quarantined_count: number;
  high_risk_count: number;
  datacenter_count: number;
  tor_proxy_count: number;
}

export interface ThreatIntelOverview {
  total_threat_actors: number;
  quarantined_ips_count: number;
  critical_risk_count: number;
  datacenter_ips_count: number;
  tor_proxy_ips_count: number;
  avg_threat_score: number;
  auto_quarantine_enabled: boolean;
  auto_quarantine_threshold: number;
  timestamp: string;
}

export interface BackupSnapshotItem {
  filename: string;
  size_bytes: number;
  size_mb: number;
  created_at: string;
  integrity?: string;
}

export interface BackupIntegrityResponse {
  integrity: string;
  anime_count: number;
  user_count: number;
  verified_at: string;
}

export type NotificationCategoryType =
  | 'watchlist_airing'
  | 'episode_reminder'
  | 'episode_drop'
  | 'interest_match'
  | 'blog_news'
  | 'verification'
  | 'system';

export interface AdminNotificationStats {
  total_notifications: number;
  unread_notifications: number;
  by_category: Record<string, number>;
  active_subscriptions: number;
  registered_devices_by_platform: Record<string, number>;
  flags: Record<string, unknown>;
}

export interface AdminNotificationBroadcastPayload {
  category: NotificationCategoryType;
  title: string;
  body: string;
  route?: string | null;
  anime_id?: number | null;
  target_user_id?: number | null;
}

export interface AdminNotificationBroadcastResponse {
  sent_count: number;
}

export interface AdminNotificationDispatchResult {
  watchlist_created: number;
  interest_created: number;
  cleaned_expired: number;
}

export interface AdminTournamentCompetitor {
  anime_id: number;
  title: string;
  cover_image?: string | null;
  seed: number;
  votes: number;
}

export interface AdminTournamentItem {
  id: string;
  title: string;
  season: string;
  year: number;
  status: 'active' | 'draft' | 'completed';
  total_votes: number;
  competitors: AdminTournamentCompetitor[];
  created_at?: string | null;
}

export interface AdminTournamentUpsertPayload {
  title: string;
  season: string;
  year: number;
  status: 'active' | 'draft' | 'completed';
  anime_ids: number[];
}






