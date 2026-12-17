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
