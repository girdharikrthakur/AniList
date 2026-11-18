from datetime import datetime, timezone
from sqlalchemy import (
    Boolean,
    Column,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
    UniqueConstraint,
)
from sqlalchemy.orm import relationship
from app.models.base import Base, TimestampMixin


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
    edited_at = Column(DateTime(timezone=True), nullable=True)

    likes_count = Column(Integer, nullable=False, default=0)
    bookmarks_count = Column(Integer, nullable=False, default=0)
    reposts_count = Column(Integer, nullable=False, default=0)
    comments_count = Column(Integer, nullable=False, default=0)

    author = relationship("User", foreign_keys=[author_id], lazy="selectin")
    linked_anime = relationship("Anime", foreign_keys=[linked_anime_id], lazy="selectin")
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
        DateTime(timezone=True),
        default=lambda: datetime.now(timezone.utc),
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
    likes_count = Column(Integer, nullable=False, default=0)
    is_deleted = Column(Boolean, nullable=False, default=False)

    post = relationship("FeedPost", back_populates="comments")
    author = relationship("User", foreign_keys=[author_id], lazy="selectin")

    __table_args__ = (
        Index("idx_comment_post_parent_created", "post_id", "parent_id", "created_at"),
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
        DateTime(timezone=True),
        default=lambda: datetime.now(timezone.utc),
        nullable=False,
    )

    __table_args__ = (
        UniqueConstraint("follower_id", "following_id", name="uq_user_follow_pair"),
    )
