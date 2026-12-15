from datetime import date, datetime
from typing import Any, Optional, List
from pydantic import BaseModel, Field
import uuid

# Profile / Identity Schemas
class ProfileBase(BaseModel):
    username: str
    full_name: Optional[str] = None
    email: Optional[str] = None
    phone_number: Optional[str] = None
    avatar_url: Optional[str] = None
    bio: Optional[str] = None
    language_preference: str = "en"
    theme_preference: str = "dark"
    role: Optional[str] = None

class ProfileResponse(ProfileBase):
    id: str
    created_at: datetime
    
    class Config:
        from_attributes = True

class PlayerPreferences(BaseModel):
    volume: float = 1.0
    stereo_mode: bool = True
    bass_boost: float = 0.0
    treble: float = 0.0
    equalizer: str = "Flat"
    playback_speed: float = 1.0
    audio_language: str = "en"
    subtitle_language: str = "off"
    subtitle_size: str = "medium"
    subtitle_color: str = "white"
    audio_delay_ms: int = 0

class CastMember(BaseModel):
    name: str
    role: str
    character_name: Optional[str] = None
    photo_url: Optional[str] = None
    bio: Optional[str] = None

class MediaAsset(BaseModel):
    type: str  # e.g., trailer, teaser, poster, banner, subtitle, audio_track, etc.
    url: str
    language: Optional[str] = None
    quality: Optional[str] = None

class StreamingAttributes(BaseModel):
    adaptive_formats: List[str] = ["HLS", "DASH"]
    video_qualities: List[str] = ["1080p"]
    audio_formats: List[str] = ["Stereo"]
    subtitle_languages: List[str] = []
    downloadable: bool = False
    download_qualities: List[str] = []
    watch_restrictions: Optional[str] = None

class SubscriptionRules(BaseModel):
    model: str = "free" # free, premium, rental, ppv, subscription
    rental_price: Optional[float] = None
    ppv_price: Optional[float] = None
    currency: str = "USD"
    promotional_plans: Optional[List[dict]] = None
    global_disable_subscriptions: bool = False

class LegalAndSEO(BaseModel):
    age_rating: Optional[str] = None
    parental_controls: bool = False
    content_advisories: List[str] = []
    licensing_info: Optional[str] = None
    copyright_ownership: Optional[str] = None
    streaming_rights: Optional[str] = None
    geo_restrictions: List[str] = []
    license_start: Optional[datetime] = None
    license_expiry: Optional[datetime] = None
    seo_keywords: List[str] = []
    custom_tags: List[str] = []
    recommendation_priority: int = 5
    featured: bool = False
    trending_score: float = 0.0
    community_settings: dict = {"comments": True, "ratings": True, "reviews": True, "watch_parties": False, "live_chat": False, "quizzes": False}

class AIAttributes(BaseModel):
    ai_summary: Optional[str] = None
    themes: List[str] = []
    moods: List[str] = []
    scene_classifications: List[str] = []
    movie_dna: dict = {}
    recommendation_tags: List[str] = []

class ExtendedMetadata(BaseModel):
    tagline: Optional[str] = None
    movie_type: str = "Movie"
    publication_status: str = "Draft"
    visibility: str = "Public"
    country_of_origin: Optional[str] = None
    production_companies: List[str] = []
    studios: List[str] = []
    distributors: List[str] = []
    cast_and_crew: List[CastMember] = []
    custom_genres: List[str] = []
    media_assets: List[MediaAsset] = []
    streaming_attributes: Optional[StreamingAttributes] = None
    subscription_rules: Optional[SubscriptionRules] = None
    legal_and_seo: Optional[LegalAndSEO] = None
    ai_attributes: Optional[AIAttributes] = None

# Catalog/VOD Metadata Schemas
class MovieCreate(BaseModel):
    id: int
    title: str
    overview: Optional[str] = None
    poster_path: Optional[str] = None
    backdrop_path: Optional[str] = None
    release_date: Optional[date] = None
    vote_average: Optional[float] = None
    vote_count: Optional[int] = None
    popularity: Optional[float] = None
    genres: Optional[List[dict]] = None
    runtime: Optional[int] = None
    tags: Optional[str] = None
    streaming_quality: Optional[str] = None
    watch_status: Optional[str] = None
    country: Optional[str] = None
    category_ids: Optional[List[str]] = None
    extended_metadata: Optional[ExtendedMetadata] = None

class MovieResponse(MovieCreate):
    cached_at: datetime
    
    class Config:
        from_attributes = True

# Phase 3: Extended Content Metadata
class TVSeriesCreate(BaseModel):
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    title: str
    slug: str
    description: Optional[str] = None
    release_date: Optional[date] = None
    language: Optional[str] = None
    country: Optional[str] = None
    poster_url: Optional[str] = None
    banner_url: Optional[str] = None
    trailer_url: Optional[str] = None
    background_url: Optional[str] = None
    is_featured: bool = False
    is_published: bool = False
    tags: Optional[str] = None
    streaming_quality: Optional[str] = None
    watch_status: Optional[str] = None
    category_ids: Optional[List[str]] = None

class EpisodeCreate(BaseModel):
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    season_id: str
    episode_number: int
    title: str
    slug: str
    description: Optional[str] = None
    duration: Optional[int] = None
    thumbnail_url: Optional[str] = None
    video_url: Optional[str] = None
    air_date: Optional[date] = None

class ActorCreate(BaseModel):
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    name: str
    slug: str
    bio: Optional[str] = None
    photo_url: Optional[str] = None
    birth_date: Optional[date] = None

# Phase 4: CMS Workflow & Bulk Actions
class ContentWorkflowUpdate(BaseModel):
    action: str  # submit, approve, reject, publish, archive
    reason: Optional[str] = None

class BulkActionRequest(BaseModel):
    ids: List[str]
    action: str  # publish, delete, archive

# Phase 6: Subscriptions & Payments
class CouponCreate(BaseModel):
    code: str
    discount_type: str  # percentage, fixed
    discount_value: float
    duration: str = "once" # once, repeating, forever
    duration_in_months: Optional[int] = None
    max_redemptions: Optional[int] = None

# Phase 5: Streaming Analytics
class QoSTelemetryEvent(BaseModel):
    movie_id: int
    event_type: str  # buffer, bitrate_switch, playback_start, playback_error
    playback_position: float
    current_bitrate: Optional[int] = None
    device_info: Optional[str] = None

class PlaybackProgressCreate(BaseModel):
    movie_id: int
    current_position: int
    duration: int

class PlaybackProgressResponse(BaseModel):
    movie_id: int
    user_id: str
    current_position: int
    duration: int
    last_watched: datetime

    class Config:
        from_attributes = True

# Phase 9: Downloads & Offline Viewing
class DownloadCreate(BaseModel):
    content_id: int
    content_type: str = "movie"  # movie, episode
    quality: str = "1080p"       # 480p, 720p, 1080p, 4k
    title: Optional[str] = None
    series_id: Optional[int] = None
    season_id: Optional[int] = None
    season_number: Optional[int] = None
    episode_number: Optional[int] = None


class SeasonDownloadCreate(BaseModel):
    series_id: int
    season_number: int
    quality: str = "720p"


class MediaStreamCreate(BaseModel):
    movie_id: int
    episode_id: Optional[int] = None
    stream_url: str
    cloudflare_stream_id: Optional[str] = None
    drm_key_id: Optional[str] = None
    drm_license_url: Optional[str] = None
    is_premium: bool = True
    watermark_enabled: bool = False

class MediaStreamResponse(MediaStreamCreate):
    id: str
    created_at: datetime
    
    class Config:
        from_attributes = True

# Live Ingestion Schedule Schemas
class LiveScheduleCreate(BaseModel):
    title: str
    description: Optional[str] = None
    stream_url: str
    category: str  # 'sports', 'news', 'tv'
    start_time: datetime
    end_time: datetime
    is_live: bool = False
    archived_vod_id: Optional[int] = None

class LiveScheduleResponse(LiveScheduleCreate):
    id: str
    created_at: datetime
    
    class Config:
        from_attributes = True

# Pricing and Subscription Schemas
class SubscriptionTierCreate(BaseModel):
    name: str
    description: Optional[str] = None
    duration_days: int
    price: float
    currency: str = "USD"
    discount_percent: float = 0.0
    is_active: bool = True

class SubscriptionTierResponse(SubscriptionTierCreate):
    id: str
    created_at: datetime
    
    class Config:
        from_attributes = True

class UserSubscriptionCreate(BaseModel):
    user_id: str
    tier_id: str
    starts_at: datetime
    ends_at: datetime
    status: str = "active"
    payment_method: str = "flutterwave"
    payment_ref: Optional[str] = None
    auto_renew: bool = True

class UserSubscriptionResponse(UserSubscriptionCreate):
    id: str
    created_at: datetime
    
    class Config:
        from_attributes = True

class FeatureFlagSchema(BaseModel):
    key: str
    value: Any
    description: Optional[str] = None

# Support and Live Chat Schemas
class SupportTicketCreate(BaseModel):
    subject: str

class SupportTicketResponse(BaseModel):
    id: str
    user_id: str
    subject: str
    status: str
    assigned_to: Optional[str] = None
    created_at: datetime
    
    class Config:
        from_attributes = True

class SupportMessageCreate(BaseModel):
    ticket_id: str
    message: str
    is_ai: bool = False

class SupportMessageResponse(SupportMessageCreate):
    id: str
    sender_id: Optional[str] = None
    created_at: datetime
    
    class Config:
        from_attributes = True

# Audit Trail Log Schemas
class AuditLogResponse(BaseModel):
    id: str
    admin_id: Optional[str] = None
    action_type: str
    target_table: str
    target_id: Optional[str] = None

# =========================================================
# SPORTS STREAMING & LIVE MATCH CENTER SCHEMAS
# =========================================================

class MatchEventBase(BaseModel):
    match_id: str
    minute: int
    extra_minute: Optional[int] = None
    event_type: str # 'GOAL', 'YELLOW_CARD', 'RED_CARD', 'VAR', 'SUBSTITUTION'
    player_name: str
    secondary_player: Optional[str] = None # For substitutions (player coming off) or assists
    team_id: str
    description: Optional[str] = None

class MatchEventResponse(MatchEventBase):
    id: str
    created_at: datetime
    class Config:
        from_attributes = True

class MatchStatsBase(BaseModel):
    match_id: str
    team_home_id: str
    team_away_id: str
    possession_home: int # Percentage, e.g. 62
    possession_away: int # Percentage, e.g. 38
    shots_home: int
    shots_away: int
    corners_home: int
    corners_away: int
    fouls_home: int
    fouls_away: int
    xg_home: float # Expected goals
    xg_away: float

class MatchStatsResponse(MatchStatsBase):
    id: str
    updated_at: datetime
    class Config:
        from_attributes = True
    before_state: Optional[dict] = None
    after_state: Optional[dict] = None
    ip_address: Optional[str] = None
    user_agent: Optional[str] = None
    created_at: datetime
    
    class Config:
        from_attributes = True

# Admin / System Management Schemas
class UserStatusUpdate(BaseModel):
    status: str = Field(..., description="active, suspended, or banned")
    reason: Optional[str] = None

class MetricsResponse(BaseModel):
    total_users: int
    active_subscriptions: int
    total_movies: int
    total_streams: int

# User Engagement & Social Schemas
class CommentCreate(BaseModel):
    content: str
    parent_id: Optional[int] = None
    title: Optional[str] = None
    username: Optional[str] = None

class CommentResponse(BaseModel):
    id: int
    user_id: str
    movie_id: int
    parent_id: Optional[int] = None
    content: str
    created_at: datetime
    likes: int = 0
    loves: int = 0
    laughs: int = 0
    dislikes: int = 0
    
    class Config:
        from_attributes = True

class CommentReactionCreate(BaseModel):
    reaction_type: str  # like, love, laugh, dislike

class MovieRatingCreate(BaseModel):
    rating: int  # 1 to 5

class ContentReportCreate(BaseModel):
    reason: str
    details: Optional[str] = None

# Notification Schemas
class NotificationResponse(BaseModel):
    id: int
    user_id: str
    type: str
    title: str
    body: str
    is_read: bool
    reference_id: Optional[int] = None
    created_at: datetime
    
    class Config:
        from_attributes = True

class NotificationPreferenceSchema(BaseModel):
    push_enabled: bool = True
    email_enabled: bool = False
    in_app_enabled: bool = True

# Live Streaming Schemas
class LiveStreamCreate(BaseModel):
    id: str = Field(default_factory=lambda: str(uuid.uuid4()))
    title: str
    description: Optional[str] = None
    thumbnail_url: Optional[str] = None
    category: str # Movies, TV Shows, Live Sports, Live News, Live TV, Events
    start_time: Optional[datetime] = None
    end_time: Optional[datetime] = None
    status: str = "scheduled" # scheduled, live, ended
    viewer_count: int = 0
    viewer_count_available: bool = False
    stream_url: str
    stream_available: bool = False
    home_team: Optional[str] = None
    away_team: Optional[str] = None
    home_score: Optional[int] = None
    away_score: Optional[int] = None
    league: Optional[str] = None
    match_status: Optional[str] = None

class LiveStreamResponse(LiveStreamCreate):
    class Config:
        from_attributes = True


# =========================================================
# INTERNET ARCHIVE HYBRID STREAMING SCHEMAS
# =========================================================

class IAVideoFile(BaseModel):
    filename: str
    format: str
    size_bytes: int = 0
    duration_seconds: Optional[float] = None
    width: Optional[int] = None
    height: Optional[int] = None
    source: str = "original"  # original, derivative
    is_Full_Feature_Candidate: bool = False
    is_supplementary: bool = False  # trailer, sample, promo, clip
    playback_url: str


class IARightsMetadata(BaseModel):
    ia_identifier: str
    source_url: str
    copyright_statement: Optional[str] = None
    license_url: Optional[str] = None
    rights_holder: Optional[str] = None
    commercial_use_permitted: bool = False
    redistribution_permitted: bool = False
    geo_restrictions: List[str] = []
    verification_status: str = "pending_verification"  # pending_verification, approved, rejected, revoked
    admin_approved: bool = False
    verified_by: Optional[str] = None
    verified_at: Optional[datetime] = None


class IAMovieItem(BaseModel):
    identifier: str
    title: str
    description: Optional[str] = None
    year: Optional[int] = None
    director: Optional[str] = None
    creator: Optional[str] = None
    runtime_minutes: Optional[int] = None
    collection: List[str] = []
    mediatype: str = "movies"
    thumbnail_url: str
    source_url: str
    downloads: int = 0
    video_files: List[IAVideoFile] = []
    preferred_file: Optional[IAVideoFile] = None
    has_playable_feature: bool = False
    rights: IARightsMetadata


class IASearchResponse(BaseModel):
    query: str
    collection: str
    page: int
    rows: int
    total_found: int
    items: List[IAMovieItem]


class IATMDBMatchResult(BaseModel):
    ia_identifier: str
    ia_title: str
    ia_year: Optional[int] = None
    ia_director: Optional[str] = None
    ia_runtime_minutes: Optional[int] = None
    tmdb_id: int
    tmdb_title: str
    tmdb_original_title: Optional[str] = None
    tmdb_release_year: Optional[int] = None
    tmdb_director: Optional[str] = None
    tmdb_runtime_minutes: Optional[int] = None
    tmdb_poster_path: Optional[str] = None
    confidence_score: float = 0.0  # 0.0 to 100.0
    match_reasons: List[str] = []
    requires_admin_confirmation: bool = True
    already_exists_in_catalog: bool = False


class IAImportApproveRequest(BaseModel):
    ia_identifier: str
    tmdb_id: Optional[int] = None
    movie_id: Optional[int] = None
    selected_filename: Optional[str] = None
    copyright_statement: Optional[str] = None
    license_url: Optional[str] = None
    rights_holder: Optional[str] = None
    commercial_use_permitted: bool = False
    redistribution_permitted: bool = False
    geo_restrictions: List[str] = []
    verification_status: str = "pending_verification"  # pending_verification, approved, rejected
    publish_after_approval: bool = False
    set_as_preferred_source: bool = False


class IASourcePreferenceRequest(BaseModel):
    movie_id: int
    preferred_source: str  # cloudflare, internet_archive, direct
    disable_source: Optional[str] = None

