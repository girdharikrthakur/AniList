import uuid
import pytest
from httpx import ASGITransport, AsyncClient
from app.auth.jwt import create_access_token
from app.db.database import async_session_factory
from app.main import app
from app.models.user import User


@pytest.mark.asyncio
async def test_block_editor_schema_and_media_library():
    uid = uuid.uuid4().hex[:8]
    async with async_session_factory() as db:
        admin_user = User(
            email=f"editor_admin_{uid}@anitrack.com",
            username=f"editor_admin_{uid}",
            role="super_admin",
            is_active=True,
        )
        db.add(admin_user)
        await db.commit()
        await db.refresh(admin_user)
        admin_token = create_access_token({"sub": str(admin_user.id), "role": "super_admin"})

    headers = {"Authorization": f"Bearer {admin_token}"}

    async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
        # 1. Test rich block creation with layout containers and advanced blocks
        payload = {
            "post_type": "news",
            "status": "draft",
            "title": "Comprehensive Visual Block Test Article",
            "body": "Visual block test body",
            "category_tag": "News",
            "content_blocks": [
                {
                    "id": "blk_sec_1",
                    "type": "section",
                    "children": ["blk_head_1", "blk_cols_1"],
                    "attributes": {"padding": "md", "background": "surface"},
                },
                {
                    "id": "blk_head_1",
                    "type": "heading",
                    "parent_id": "blk_sec_1",
                    "content": "Professional Block Architecture",
                    "level": 2,
                    "align": "left",
                },
                {
                    "id": "blk_cols_1",
                    "type": "columns",
                    "parent_id": "blk_sec_1",
                    "children": ["blk_col_1", "blk_col_2"],
                    "attributes": {"columns_count": 2, "ratio": "60-40", "gap": "16px"},
                },
                {
                    "id": "blk_col_1",
                    "type": "column",
                    "parent_id": "blk_cols_1",
                    "children": ["blk_para_1"],
                    "attributes": {"width_percent": 60},
                },
                {
                    "id": "blk_para_1",
                    "type": "paragraph",
                    "parent_id": "blk_col_1",
                    "content": "This is inline rich text content within a responsive column.",
                },
                {
                    "id": "blk_col_2",
                    "type": "column",
                    "parent_id": "blk_cols_1",
                    "children": ["blk_gallery_1"],
                    "attributes": {"width_percent": 40},
                },
                {
                    "id": "blk_gallery_1",
                    "type": "gallery",
                    "parent_id": "blk_col_2",
                    "attributes": {
                        "images": [
                            {"url": "https://example.com/art1.jpg", "caption": "Concept Art 1"},
                            {"url": "https://example.com/art2.jpg", "caption": "Concept Art 2"},
                        ]
                    },
                },
                {
                    "id": "blk_code_1",
                    "type": "code_block",
                    "content": "const editor = createBlockEditor();",
                    "attributes": {"language": "typescript"},
                },
                {
                    "id": "blk_callout_1",
                    "type": "callout",
                    "content": "Crucial update for readers.",
                    "attributes": {"tone": "info"},
                },
            ],
            "style": {
                "accent": "indigo",
                "font_style": "sans",
                "layout": "editorial",
            },
        }

        create_res = await client.post("/api/v1/community/posts", json=payload, headers=headers)
        assert create_res.status_code == 201
        data = create_res.json()
        assert data["title"] == "Comprehensive Visual Block Test Article"
        assert len(data["content_blocks"]) == 9
        assert data["content_blocks"][0]["type"] == "section"
        assert data["content_blocks"][2]["type"] == "columns"

        post_id = data["id"]

        # 2. Test fetching post detail preserves all block attributes and children
        get_res = await client.get(f"/api/v1/community/posts/{post_id}", headers=headers)
        assert get_res.status_code == 200
        detail = get_res.json()
        assert len(detail["content_blocks"]) == 9
        assert detail["content_blocks"][2]["attributes"]["ratio"] == "60-40"
        assert detail["content_blocks"][6]["attributes"]["images"][0]["caption"] == "Concept Art 1"

        # 3. Test Media Library endpoint
        media_res = await client.get("/api/v1/uploads/media-library", headers=headers)
        assert media_res.status_code == 200
        media_data = media_res.json()
        assert "items" in media_data
        assert "total" in media_data
