from datetime import datetime
from sqlalchemy import (
    Boolean,
    Column,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
    UniqueConstraint,
)
from sqlalchemy.orm import relationship
from app.core.time_utils import utc_now
from app.models.base import Base, TimestampMixin, UTCDateTime


class FeedPost(Base, TimestampMixin):
    """Rich user social posts & editorial/news feed articles."""

    __tablename__ = "feed_posts"

    id = Column(Integer, primary_key=True, index=True)
    author_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    post_type = Column(String(20), nullable=False, default="social", index=True)  # news | social
    status = Column(String(20), nullable=False, default="published", index=True)  # published | draft
    title = Column(String(300), nullable=True)
    body = Column(Text, nullable=False, default="")
    content_blocks_json = Column(Text, nullable=False, default="[]")
    style_json = Column(Text, nullable=False, default="{}")
    cover_image_url = Column(String(1000), nullable=True)
    category_tag = Column(String(60), nullable=False, default="Discussion", index=True)
    source_name = Column(String(120), nullable=True)
    source_url = Column(String(1000), nullable=True)
    linked_anime_id = Column(
        Integer, ForeignKey("anime.id", ondelete="SET NULL"), nullable=True, index=True
    )
    is_pinned = Column(Boolean, nullable=False, default=False)
    edited_at = Column(UTCDateTime, nullable=True)

    # Verification & Approval Hierarchy
    reviewer_id = Column(
        Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True, index=True
    )
    reviewed_at = Column(UTCDateTime, nullable=True)
    review_notes = Column(Text, nullable=True)

    likes_count = Column(Integer, nullable=False, default=0)
    bookmarks_count = Column(Integer, nullable=False, default=0)
    reposts_count = Column(Integer, nullable=False, default=0)
    comments_count = Column(Integer, nullable=False, default=0)

    author = relationship("User", foreign_keys=[author_id], lazy="noload")
    reviewer = relationship("User", foreign_keys=[reviewer_id], lazy="noload")
    linked_anime = relationship("Anime", foreign_keys=[linked_anime_id], lazy="noload")
    interactions = relationship(
        "PostInteraction",
        back_populates="post",
        cascade="all, delete-orphan",
        lazy="noload",
    )
    comments = relationship(
        "PostComment",
        back_populates="post",
        cascade="all, delete-orphan",
        lazy="noload",
    )

    __table_args__ = (
        Index("idx_feed_type_status_pinned_created", "post_type", "status", "is_pinned", "created_at"),
        Index("ix_feed_posts_author_status_created", "author_id", "status", "created_at"),
    )


class PostInteraction(Base):
    """Likes, bookmarks, reposts, and reactions on a FeedPost."""

    __tablename__ = "post_interactions"

    id = Column(Integer, primary_key=True, index=True)
    post_id = Column(
        Integer, ForeignKey("feed_posts.id", ondelete="CASCADE"), nullable=False, index=True
    )
    user_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    kind = Column(String(20), nullable=False)  # like | bookmark | repost
    reaction_type = Column(String(30), nullable=False, default="heart")
    created_at = Column(
        UTCDateTime,
        default=utc_now,
        nullable=False,
    )

    __table_args__ = (
        UniqueConstraint("post_id", "user_id", "kind", name="uq_post_interaction_user_kind"),
    )

    post = relationship("FeedPost", back_populates="interactions")


class PostComment(Base, TimestampMixin):
    """Full-page discussion comments and threaded replies on a FeedPost."""

    __tablename__ = "post_comments"

    id = Column(Integer, primary_key=True, index=True)
    post_id = Column(
        Integer, ForeignKey("feed_posts.id", ondelete="CASCADE"), nullable=False, index=True
    )
    author_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    parent_id = Column(
        Integer, ForeignKey("post_comments.id", ondelete="CASCADE"), nullable=True, index=True
    )
    body = Column(Text, nullable=False)
    media_url = Column(String(1000), nullable=True)
    media_type = Column(String(20), nullable=True)  # "gif" | "image"
    linked_anime_id = Column(
        Integer, ForeignKey("anime.id", ondelete="SET NULL"), nullable=True, index=True
    )
    likes_count = Column(Integer, nullable=False, default=0)
    is_pinned = Column(Boolean, nullable=False, default=False)
    edited_at = Column(UTCDateTime, nullable=True)
    is_deleted = Column(Boolean, nullable=False, default=False)

    post = relationship("FeedPost", back_populates="comments")
    author = relationship("User", foreign_keys=[author_id], lazy="noload")
    linked_anime = relationship("Anime", foreign_keys=[linked_anime_id], lazy="noload")
    likes = relationship(
        "PostCommentLike",
        back_populates="comment",
        cascade="all, delete-orphan",
        lazy="noload",
    )

    __table_args__ = (
        Index("idx_comment_post_parent_created", "post_id", "parent_id", "created_at"),
    )


class PostCommentLike(Base):
    """Per-user upvote/like on a PostComment."""

    __tablename__ = "post_comment_likes"

    id = Column(Integer, primary_key=True, autoincrement=True)
    comment_id = Column(
        Integer, ForeignKey("post_comments.id", ondelete="CASCADE"), nullable=False, index=True
    )
    user_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    created_at = Column(
        UTCDateTime,
        default=utc_now,
        nullable=False,
    )

    comment = relationship("PostComment", back_populates="likes")

    __table_args__ = (
        UniqueConstraint("comment_id", "user_id", name="uq_comment_like_user"),
    )


class PostHashtag(Base):
    """Normalized hashtag index for FeedPost filtering and X-style tag suggestions."""

    __tablename__ = "post_hashtags"

    id = Column(Integer, primary_key=True, autoincrement=True)
    post_id = Column(
        Integer, ForeignKey("feed_posts.id", ondelete="CASCADE"), nullable=False, index=True
    )
    tag = Column(String(64), nullable=False, index=True)
    created_at = Column(
        UTCDateTime,
        default=utc_now,
        nullable=False,
    )

    __table_args__ = (
        UniqueConstraint("post_id", "tag", name="uq_post_hashtag_post_tag"),
    )


class UserBlock(Base):
    """Directional mute/block graph hiding a blocked user's posts, comments, tier lists, and chat."""

    __tablename__ = "user_blocks"

    id = Column(Integer, primary_key=True, autoincrement=True)
    blocker_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    blocked_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    reason = Column(String(200), nullable=True)
    created_at = Column(
        UTCDateTime,
        default=utc_now,
        nullable=False,
    )

    __table_args__ = (
        UniqueConstraint("blocker_id", "blocked_id", name="uq_user_block_pair"),
    )


class CommunityPoll(Base):
    """Interactive community poll embedded inside social or news FeedPost rich blocks."""

    __tablename__ = "community_polls"

    id = Column(String(64), primary_key=True)
    post_id = Column(
        Integer, ForeignKey("feed_posts.id", ondelete="CASCADE"), nullable=True, index=True
    )
    author_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    question = Column(String(280), nullable=False)
    allow_multiple = Column(Boolean, nullable=False, default=False)
    blind_until_voted = Column(Boolean, nullable=False, default=False)
    closes_at = Column(UTCDateTime, nullable=True)
    total_votes = Column(Integer, nullable=False, default=0)
    created_at = Column(
        UTCDateTime,
        default=utc_now,
        nullable=False,
        index=True,
    )

    options = relationship(
        "CommunityPollOption",
        back_populates="poll",
        cascade="all, delete-orphan",
        lazy="noload",
        order_by="CommunityPollOption.sort_order.asc()",
    )


class CommunityPollOption(Base):
    """Choice item inside a CommunityPoll."""

    __tablename__ = "community_poll_options"

    id = Column(Integer, primary_key=True, autoincrement=True)
    poll_id = Column(
        String(64), ForeignKey("community_polls.id", ondelete="CASCADE"), nullable=False, index=True
    )
    label = Column(String(120), nullable=False)
    sort_order = Column(Integer, nullable=False, default=0)
    votes_count = Column(Integer, nullable=False, default=0)

    poll = relationship("CommunityPoll", back_populates="options")


class CommunityPollVote(Base):
    """Atomic user vote record for CommunityPollOption."""

    __tablename__ = "community_poll_votes"

    id = Column(Integer, primary_key=True, autoincrement=True)
    poll_id = Column(
        String(64), ForeignKey("community_polls.id", ondelete="CASCADE"), nullable=False, index=True
    )
    option_id = Column(
        Integer, ForeignKey("community_poll_options.id", ondelete="CASCADE"), nullable=False, index=True
    )
    user_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    single_slot = Column(Integer, nullable=True)
    created_at = Column(
        UTCDateTime,
        default=utc_now,
        nullable=False,
    )

    __table_args__ = (
        UniqueConstraint("poll_id", "user_id", "option_id", name="uq_poll_vote_user_option"),
        UniqueConstraint("poll_id", "user_id", "single_slot", name="uq_poll_vote_single_choice"),
    )


class UserFollow(Base):
    """Directional follower graph for the Social community feed."""

    __tablename__ = "user_follows"

    id = Column(Integer, primary_key=True, index=True)
    follower_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    following_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    created_at = Column(
        UTCDateTime,
        default=utc_now,
        nullable=False,
    )

    __table_args__ = (
        UniqueConstraint("follower_id", "following_id", name="uq_user_follow_pair"),
    )


class CommunityTournament(Base):
    """Multi-worker SQL table for seasonal & admin-managed anime bracket tournaments."""

    __tablename__ = "community_tournaments"

    id = Column(String(64), primary_key=True)
    title = Column(String(200), nullable=False)
    season = Column(String(30), nullable=False)
    year = Column(Integer, nullable=False)
    status = Column(String(20), nullable=False, default="active", index=True)  # draft | active | completed
    host_handle = Column(String(80), nullable=True)
    created_by_admin = Column(Boolean, nullable=False, default=True)
    competitors_json = Column(Text, nullable=False, default="[]")
    created_at = Column(
        UTCDateTime,
        default=utc_now,
        nullable=False,
        index=True,
    )
    updated_at = Column(
        UTCDateTime,
        default=utc_now,
        onupdate=utc_now,
        nullable=False,
    )

    votes = relationship(
        "CommunityTournamentVote",
        back_populates="tournament",
        cascade="all, delete-orphan",
        lazy="noload",
    )


class CommunityTournamentVote(Base):
    """Atomic per-user matchup vote inside a CommunityTournament."""

    __tablename__ = "community_tournament_votes"

    id = Column(Integer, primary_key=True, autoincrement=True)
    tournament_id = Column(
        String(64),
        ForeignKey("community_tournaments.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    user_id = Column(
        Integer,
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    matchup_id = Column(String(32), nullable=False)
    anime_id = Column(Integer, nullable=False)
    updated_at = Column(
        UTCDateTime,
        default=utc_now,
        onupdate=utc_now,
        nullable=False,
    )

    tournament = relationship("CommunityTournament", back_populates="votes")

    __table_args__ = (
        UniqueConstraint("tournament_id", "user_id", "matchup_id", name="uq_tournament_vote_user_matchup"),
        Index("idx_tournament_vote_matchup_anime", "tournament_id", "matchup_id", "anime_id"),
    )


class CommunityTierList(Base):
    """Multi-worker SQL table for user & community saved anime tier lists."""

    __tablename__ = "community_tier_lists"
    __table_args__ = (
        Index("ix_tier_lists_vis_hidden_created", "visibility", "is_hidden", "created_at"),
    )

    id = Column(String(64), primary_key=True)
    user_id = Column(
        Integer,
        ForeignKey("users.id", ondelete="CASCADE"),
        nullable=True,
        index=True,
    )
    user_handle = Column(String(80), nullable=False, index=True)
    title = Column(String(200), nullable=False)
    description = Column(Text, nullable=True)
    visibility = Column(String(20), nullable=False, default="public", index=True)
    rows_json = Column(Text, nullable=False, default="[]")
    likes_count = Column(Integer, nullable=False, default=0)
    bookmarks_count = Column(Integer, nullable=False, default=0)
    comments_count = Column(Integer, nullable=False, default=0)
    remixes_count = Column(Integer, nullable=False, default=0)
    remixed_from_id = Column(String(64), nullable=True, index=True)
    is_featured = Column(Boolean, nullable=False, default=False, index=True)
    is_hidden = Column(Boolean, nullable=False, default=False, index=True)
    created_at = Column(
        UTCDateTime,
        default=utc_now,
        nullable=False,
        index=True,
    )
    updated_at = Column(
        UTCDateTime,
        default=utc_now,
        onupdate=utc_now,
        nullable=False,
    )

    interactions = relationship(
        "CommunityTierListInteraction",
        back_populates="tier_list",
        cascade="all, delete-orphan",
        lazy="noload",
    )
    comments = relationship(
        "CommunityTierListComment",
        back_populates="tier_list",
        cascade="all, delete-orphan",
        lazy="noload",
    )


class CommunityTierListInteraction(Base):
    """Likes and bookmarks on a public CommunityTierList."""

    __tablename__ = "community_tier_list_interactions"

    id = Column(Integer, primary_key=True, autoincrement=True)
    tier_list_id = Column(
        String(64), ForeignKey("community_tier_lists.id", ondelete="CASCADE"), nullable=False, index=True
    )
    user_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    kind = Column(String(20), nullable=False)  # like | bookmark
    created_at = Column(
        UTCDateTime,
        default=utc_now,
        nullable=False,
    )

    tier_list = relationship("CommunityTierList", back_populates="interactions")

    __table_args__ = (
        UniqueConstraint("tier_list_id", "user_id", "kind", name="uq_tier_list_interaction_user_kind"),
    )


class CommunityTierListComment(Base):
    """Discussion comment on a public CommunityTierList."""

    __tablename__ = "community_tier_list_comments"

    id = Column(Integer, primary_key=True, autoincrement=True)
    tier_list_id = Column(
        String(64), ForeignKey("community_tier_lists.id", ondelete="CASCADE"), nullable=False, index=True
    )
    author_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    body = Column(Text, nullable=False)
    is_deleted = Column(Boolean, nullable=False, default=False)
    created_at = Column(
        UTCDateTime,
        default=utc_now,
        nullable=False,
        index=True,
    )

    tier_list = relationship("CommunityTierList", back_populates="comments")
    author = relationship("User", foreign_keys=[author_id], lazy="noload")


class WatchPartyRoom(Base):
    """Multi-worker SQL table for synchronized watch party rooms."""

    __tablename__ = "watch_party_rooms"

    id = Column(String(64), primary_key=True)
    anime_id = Column(
        Integer,
        ForeignKey("anime.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    anime_title = Column(String(300), nullable=False)
    anime_cover = Column(String(1000), nullable=True)
    episode_number = Column(Integer, nullable=False, default=1)
    room_title = Column(String(200), nullable=False)
    host_user_id = Column(
        Integer,
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
    )
    host_handle = Column(String(80), nullable=False, index=True)
    is_playing = Column(Boolean, nullable=False, default=False)
    current_timestamp_seconds = Column(Integer, nullable=False, default=0)
    duration_seconds = Column(Integer, nullable=False, default=1440)
    companion_youtube_id = Column(String(32), nullable=True)
    co_host_handles_json = Column(Text, nullable=False, default="[]")
    banned_handles_json = Column(Text, nullable=False, default="[]")
    is_closed = Column(Boolean, nullable=False, default=False, index=True)
    synced_at = Column(
        UTCDateTime,
        default=utc_now,
        nullable=False,
    )
    active_viewers_json = Column(Text, nullable=False, default="{}")
    created_at = Column(
        UTCDateTime,
        default=utc_now,
        nullable=False,
        index=True,
    )

    messages = relationship(
        "WatchPartyMessage",
        back_populates="room",
        cascade="all, delete-orphan",
        lazy="noload",
    )


class WatchPartyMessage(Base):
    """Timestamp-tagged chat messages inside a WatchPartyRoom."""

    __tablename__ = "watch_party_messages"

    id = Column(String(64), primary_key=True)
    room_id = Column(
        String(64),
        ForeignKey("watch_party_rooms.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    user_id = Column(
        Integer,
        ForeignKey("users.id", ondelete="SET NULL"),
        nullable=True,
        index=True,
    )
    user_handle = Column(String(80), nullable=False)
    user_avatar = Column(String(1000), nullable=True)
    timestamp_seconds = Column(Integer, nullable=False, default=0)
    message = Column(Text, nullable=False)
    media_url = Column(String(1000), nullable=True)
    media_type = Column(String(20), nullable=True)  # "gif" | "image"
    linked_anime_id = Column(
        Integer, ForeignKey("anime.id", ondelete="SET NULL"), nullable=True, index=True
    )
    created_at = Column(
        UTCDateTime,
        default=utc_now,
        nullable=False,
        index=True,
    )

    room = relationship("WatchPartyRoom", back_populates="messages")
    linked_anime = relationship("Anime", foreign_keys=[linked_anime_id], lazy="noload")
