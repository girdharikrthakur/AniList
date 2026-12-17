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
  trailer_thumbnail?: string | null;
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

export interface BrokenStorageAsset {
  kind: string;
  key?: string | null;
  url: string;
  reason: string;
}

export type CatalogIntegrityStatus =
  | 'HEALTHY'
  | 'PARTIAL'
  | 'NEEDS_REPAIR'
  | 'FAILED'
  | 'PENDING';

export type CatalogIntegrityMode =
  | 'verify_only'
  | 'repair_storage'
  | 'heal_missing'
  | 'full'
  | 'banners_only'
  | 'integrity_only';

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
  integrity_status?: CatalogIntegrityStatus;
  completeness_score?: number;
  db_verified?: boolean;
  storage_verified?: boolean;
  continuation_ok?: boolean;
  storage_enabled?: boolean;
  uncached_assets_count?: number;
  missing_fields?: string[];
  broken_assets?: BrokenStorageAsset[];
  last_audited_at?: string | null;
}

export interface CatalogIntegrityStatusResponse {
  is_running: boolean;
  stop_requested?: boolean;
  mode: string;
  rpm: number;
  total_candidates: number;
  scanned_count: number;
  healed_count: number;
  healthy_count: number;
  failed_count: number;
  banners_recovered: number;
  episodes_healed: number;
  stills_healed: number;
  cast_healed: number;
  relations_healed: number;
  trailers_healed: number;
  corrupted_files_fixed: number;
  current_anime_id?: number | null;
  current_anime_title?: string | null;
  elapsed_seconds: number;
  percent_complete: number;
  last_error?: string | null;
}

export interface SourceRateLimitTelemetry {
  target_rpm: number;
  burst_capacity: number;
  max_concurrency: number;
  current_tokens: number;
  queue_depth: number;
  is_paused: boolean;
  paused_remaining_s: number;
  circuit_state: 'CLOSED' | 'HALF_OPEN' | 'OPEN' | string;
  is_congested: boolean;
  total_requests: number;
  throttled_requests: number;
  retried_429s: number;
  proactive_pauses: number;
}

export interface CatalogIntegritySummaryResponse {
  total_active_anime: number;
  audited_count: number;
  unaudited_count: number;
  healthy_count: number;
  partial_count: number;
  needs_repair_count: number;
  failed_count: number;
  storage_verified_count: number;
  average_completeness_score: number;
  job_status: CatalogIntegrityStatusResponse;
  rate_limits: Record<string, SourceRateLimitTelemetry>;
}

export type OnlineFetchScope =
  | 'metadata'
  | 'artwork'
  | 'episodes'
  | 'stills'
  | 'relations'
  | 'themes_and_ratings'
  | 'continuation'
  | 'media_cache';

export interface OnlineFetchAnimeRequest {
  scopes?: OnlineFetchScope[];
  cache_media?: boolean;
  force_refresh?: boolean;
}

export interface OnlineFetchResultResponse {
  anime_id?: number | null;
  status: string;
  sources_used: string[];
  scopes_applied: string[];
  media_cached_count: number;
  errors: string[];
  duration_ms: number;
}

export interface UpcomingAnimeItem {
  id: number;
  anilist_id?: number | null;
  mal_id?: number | null;
  title_romaji: string;
  title_english?: string | null;
  title_native?: string | null;
  description?: string | null;
  cover_image_large?: string | null;
  cover_image_medium?: string | null;
  banner_image?: string | null;
  status?: string | null;
  format?: string | null;
  episodes?: number | null;
  duration?: number | null;
  season?: string | null;
  season_year?: number | null;
  start_date?: string | null;
  end_date?: string | null;
  avg_score?: number | null;
  popularity?: number | null;
  broadcast_day?: string | null;
  broadcast_time?: string | null;
  next_airing_episode?: number | null;
  next_airing_at?: number | null;
  release_tag?: string | null;
  release_status?: string | null;
  trailer_url?: string | null;
  source: string;
  is_custom: boolean;
  genres: string[];
  studios: string[];
  updated_at?: string | null;
}

export interface UpcomingKpiSummary {
  total_upcoming: number;
  confirmed_date: number;
  season_locked: number;
  tba_or_production: number;
  custom_count: number;
  weekly_schedule_count: number;
}

export interface AdminUpcomingListResponse {
  items: UpcomingAnimeItem[];
  total: number;
  page: number;
  per_page: number;
  total_pages: number;
  kpis: UpcomingKpiSummary;
}

export interface WeeklyScheduleSlotItem {
  id: number;
  anime_id: number;
  anilist_id?: number | null;
  anilist_schedule_id?: number | null;
  title_romaji: string;
  title_english?: string | null;
  cover_image_large?: string | null;
  banner_image?: string | null;
  format?: string | null;
  status?: string | null;
  episodes?: number | null;
  episode: number;
  airing_at: number;
  time_until_airing: number;
  broadcast_day?: string | null;
  broadcast_time?: string | null;
  avg_score?: number | null;
  popularity?: number | null;
  genres: string[];
  studios: string[];
  available_languages: string[];
  is_dubbed: boolean;
  is_custom_override: boolean;
  is_custom_anime: boolean;
  source: string;
  synced_at?: string | null;
}

export interface WeeklyScheduleDayBucket {
  day_index: number;
  date_iso: string;
  weekday: string;
  is_today: boolean;
  count: number;
  items: WeeklyScheduleSlotItem[];
}

export interface WeeklyScheduleCacheMeta {
  cache_source: string;
  cached_at?: string | null;
  expires_at?: string | null;
  ttl_seconds: number;
  last_daily_sync_at?: string | null;
  last_daily_sync_date?: string | null;
  last_daily_sync_status: string;
  synced_today: boolean;
  next_scheduled_sync_at?: string | null;
  sync_hour_utc: number;
  upcoming_synced_count: number;
  schedule_synced_count: number;
}

export interface AdminWeeklyScheduleResponse {
  days: WeeklyScheduleDayBucket[];
  total_slots: number;
  tz_offset_min: number;
  cache_meta: WeeklyScheduleCacheMeta;
}

export interface AdminScheduleSlotUpsertPayload {
  episode: number;
  airing_at: number;
  broadcast_day?: string | null;
  broadcast_time?: string | null;
  is_custom_override?: boolean;
}

export interface UpcomingSyncTriggerResponse {
  status: string;
  skipped: boolean;
  reason?: string | null;
  synced_at?: string | null;
  upcoming_synced: number;
  schedule_synced: number;
  cache_meta: WeeklyScheduleCacheMeta;
}

export interface UpcomingSyncStatusResponse {
  cache_meta: WeeklyScheduleCacheMeta;
  recent_logs: Array<{
    id: number;
    job_name: string;
    status: string;
    items_synced: number;
    error_msg?: string | null;
    started_at: string;
    completed_at?: string | null;
  }>;
}
