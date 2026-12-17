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

export interface CommunityModerationPolicy {
  social_post_review_required: boolean;
  blocked_post_terms: string[];
}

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

export type OpportunityStatus =
  | 'discovered'
  | 'saved'
  | 'generating'
  | 'in_progress'
  | 'completed'
  | 'dismissed'
  | 'archived'
  | 'active';

export type VerificationStatus = 'verified_fact' | 'theory' | 'speculation';

export interface OpportunityRationale {
  summary?: string;
  why_selected: string | string[];
  why_selected_list?: string[];
  key_drivers?: string[];
  audience_fit?: string;
  audience_appeal?: string;
  recent_changes?: string[];
  recent_spikes?: string;
  data_evidence?: Array<{ label: string; value: string | number; detail?: string; change?: string }>;
  recommended_angle?: string;
  suggested_angles?: string[];
  platform_fit?: Record<string, string>;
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
  claim?: string;
  statement?: string;
  context?: string;
  notes?: string;
  verification_status: VerificationStatus;
  source_name?: string;
  source?: string;
  source_quote?: string;
  confidence?: number;
  reliability_score?: number;
}

export interface ContentResearchRecord {
  id: number;
  opportunity_id?: number | null;
  query: string;
  source_name: string;
  url?: string | null;
  findings_json?: string | ResearchFindingItem[] | Record<string, unknown>;
  reliability_score: number; // 0-100
  verification_status: VerificationStatus;
  publication_date?: string | null;
  created_at: string;
}

export interface CategorizedResearchResponse {
  query: string;
  topic: string;
  confirmed_facts: ResearchFindingItem[];
  manga_developments: ResearchFindingItem[];
  filler: ResearchFindingItem[];
  speculation: ResearchFindingItem[];
  overall_reliability: number;
  sources_cited: Array<Record<string, string>>;
  summary: string;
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
  hashtags?: string[];
  hashtags_json?: string | string[] | null;
  visual_concept?: string | null;
  research_context?: Record<string, unknown> | null;
  research_context_json?: string | Record<string, unknown> | null;
  claims_requiring_verification?: string[];
  claims_requiring_verification_json?: string | Array<string | { claim: string; verified?: boolean }> | null;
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
  content_title?: string;
  title?: string;
  scheduled_for: string; // ISO datetime
  platform: ContentPlatform;
  status: 'scheduled' | 'publishing' | 'published' | 'failed' | 'cancelled';
  notes?: string | null;
  created_at: string;
}

export interface RepurposedContentBundle {
  topic: string;
  research_summary: string;
  verified_claims_count: number;
  [key: string]: unknown;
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

export type GoblinListCategory =
  | 'weekly_pick'
  | 'hidden_gem'
  | 'binge_trap'
  | 'chaos_pick'
  | 'zero_filler';

export type GoblinTabIconKey =
  | 'crest'
  | 'flame'
  | 'compass'
  | 'bolt'
  | 'bookmark'
  | 'layers'
  | 'goblin'
  | 'hobgoblin'
  | 'goblin_king'
  | 'bugbear'
  | 'goblin_shaman'
  | 'goblin_tinker'
  | 'goblin_scout'
  | 'goblin_berserker'
  | 'scimitar'
  | 'twin_daggers'
  | 'spiked_club'
  | 'cleaver'
  | 'totem_staff'
  | 'goblin_bomb'
  | 'shortbow'
  | 'crossbow'
  | 'war_horn'
  | 'buckler'
  | 'spear'
  | 'iron_crown'
  | 'potion_flask'
  | 'treasure_chest'
  | 'loot_pouch'
  | 'dungeon_torch'
  | 'skeleton_key'
  | 'goblin_banner'
  | 'campfire'
  | 'conspiracy_web';

export type GoblinSectionLayoutStyle = 'grid' | 'rail' | 'ranked';

export interface GoblinListEntryItem {
  id: number;
  section_id?: number | null;
  anime_id: number;
  anime_title: string;
  anime_title_english?: string | null;
  anime_cover?: string | null;
  anime_banner?: string | null;
  anime_format?: string | null;
  anime_episodes?: number | null;
  anime_score?: number | null;
  anime_genres: string[];
  week_label: string;
  category: GoblinListCategory | string;
  is_hero: boolean;
  priority: number;
  goblin_verdict: string;
  chaos_score: number;
  binge_minutes_estimate?: number | null;
  custom_badge?: string | null;
  is_active: boolean;
  updated_at: string;
}

export interface GoblinListSectionItem {
  id: number;
  tab_id: number;
  title: string;
  subtitle?: string | null;
  layout_style: GoblinSectionLayoutStyle | string;
  sort_order: number;
  is_active: boolean;
  items: GoblinListEntryItem[];
  updated_at: string;
}

export interface GoblinListTabItem {
  id: number;
  slug: string;
  title: string;
  icon_key: GoblinTabIconKey | string;
  sort_order: number;
  is_active: boolean;
  hero_enabled: boolean;
  hero_badge?: string | null;
  hero_title?: string | null;
  hero_subtitle?: string | null;
  hero_anime_id?: number | null;
  hero_anime_title?: string | null;
  hero_anime_cover?: string | null;
  hero_anime_banner?: string | null;
  hero_anime_score?: number | null;
  hero_anime_episodes?: number | null;
  hero_banner_url?: string | null;
  hero_cta_label?: string | null;
  sections: GoblinListSectionItem[];
  updated_at: string;
}

export interface GoblinPuzzleNode {
  id: string;
  column: number;
  label: string;
  sublabel: string;
  tag: string;
}

export interface GoblinPuzzleLink {
  from_id: string;
  to_id: string;
}

export interface GoblinConspiracyCaseItem {
  id: number;
  slug: string;
  case_number: string;
  title: string;
  codename: string;
  category: string;
  briefing: string;
  confession_epilogue: string;
  difficulty: 'recruit' | 'agent' | 'mastermind' | string;
  time_limit_seconds: number;
  nodes: GoblinPuzzleNode[];
  links: GoblinPuzzleLink[];
  distractor_hints: string[];
  is_daily: boolean;
  priority: number;
  is_active: boolean;
  updated_at: string;
}

export interface GoblinConspiracyStoryItem {
  id: number;
  issue_number: string;
  title: string;
  department: string;
  clearance_level: 'LEAKED' | 'CLASSIFIED' | 'TOP SECRET' | string;
  summary: string;
  body: string;
  redacted_secret?: string | null;
  credible_votes: number;
  tinfoil_votes: number;
  priority: number;
  is_active: boolean;
  updated_at: string;
}

export interface GoblinAdminOverviewResponse {
  flags: Record<string, boolean>;
  tabs: GoblinListTabItem[];
  list_entries: GoblinListEntryItem[];
  cases: GoblinConspiracyCaseItem[];
  stories: GoblinConspiracyStoryItem[];
}

export interface AdminWatchPartyRoomItem {
  id: string;
  anime_id: number;
  anime_title: string;
  anime_cover?: string | null;
  episode_number: number;
  room_title: string;
  host_handle: string;
  co_host_handles: string[];
  member_count: number;
  is_playing: boolean;
  current_timestamp_seconds: number;
  duration_seconds: number;
  companion_youtube_id?: string | null;
  is_closed: boolean;
  created_at: string;
}

export interface AdminTierListItem {
  id: string;
  title: string;
  description?: string | null;
  user_handle: string;
  visibility: string;
  likes_count: number;
  bookmarks_count: number;
  comments_count: number;
  remixes_count: number;
  remixed_from_id?: string | null;
  is_featured: boolean;
  is_hidden: boolean;
  created_at: string;
  updated_at?: string | null;
}

export interface AdminTierListUpdatePayload {
  is_featured?: boolean;
  is_hidden?: boolean;
}

export interface AdminCommentModItem {
  id: number;
  post_id: number;
  post_title?: string | null;
  author_id: number;
  author_username: string;
  body: string;
  likes_count: number;
  is_pinned: boolean;
  created_at: string;
}
