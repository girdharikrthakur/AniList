import asyncio
import time
from typing import Any, Dict
import httpx
import pytest

from app.services.sync.request_manager import (
    AdaptiveTokenBucket,
    RequestPriority,
    Singleflight,
    SourceProfile,
    UpstreamRequestManager,
)


@pytest.mark.asyncio
async def test_adaptive_token_bucket_pacing():
    """Verify that AdaptiveTokenBucket accurately meters request pacing."""
    profile = SourceProfile(
        name="test_bucket",
        target_rpm=120.0,  # 2 req/sec
        burst_capacity=2.0,
        max_concurrency=1,
    )
    bucket = AdaptiveTokenBucket(profile)

    # 1. Burst of 2 tokens should be acquired without waiting
    t0 = time.monotonic()
    wait1 = await bucket.acquire()
    wait2 = await bucket.acquire()
    assert wait1 == 0.0
    assert wait2 == 0.0
    assert (time.monotonic() - t0) < 0.1

    # 2. 3rd token must wait for refill (approx 0.5s for 2 req/s)
    t1 = time.monotonic()
    wait3 = await bucket.acquire()
    elapsed = time.monotonic() - t1
    assert wait3 > 0.3
    assert elapsed >= 0.4
    assert bucket.total_requests == 3
    assert bucket.throttled_requests >= 1


@pytest.mark.asyncio
async def test_header_adaptation_proactive_throttle():
    """Verify that response headers dynamically calibrate tokens and proactively pause."""
    profile = SourceProfile(
        name="test_headers",
        target_rpm=90.0,
        burst_capacity=5.0,
        max_concurrency=2,
        proactive_throttle_threshold=5,
    )
    bucket = AdaptiveTokenBucket(profile)

    # Normal header update
    headers = {"X-RateLimit-Limit": "90", "X-RateLimit-Remaining": "40"}
    await bucket.update_from_headers(headers)
    assert bucket.tokens == 5.0  # Capped at burst capacity

    # Critical low quota header triggers proactive throttle pause
    future_reset = time.time() + 1.0
    critical_headers = {
        "X-RateLimit-Limit": "90",
        "X-RateLimit-Remaining": "2",
        "X-RateLimit-Reset": str(future_reset),
    }
    await bucket.update_from_headers(critical_headers)
    assert bucket.paused_until > time.monotonic()
    assert bucket.proactive_pauses == 1
    assert bucket.tokens == 0.0


@pytest.mark.asyncio
async def test_singleflight_deduplication():
    """Verify concurrent requests for the same key are coalesced into 1 execution."""
    sf = Singleflight()
    execution_count = 0

    async def slow_fetch():
        nonlocal execution_count
        execution_count += 1
        await asyncio.sleep(0.1)
        return {"data": "anime_1542"}

    # Launch 5 concurrent calls with the exact same key
    results = await asyncio.gather(*[sf.execute("anime:1542", slow_fetch) for _ in range(5)])

    # Exactly 1 physical execution occurred
    assert execution_count == 1
    for r in results:
        assert r == {"data": "anime_1542"}


@pytest.mark.asyncio
async def test_priority_queue_ordering():
    """Verify interactive user queries jump ahead of queued background jobs."""
    manager = UpstreamRequestManager()
    profile = SourceProfile(
        name="test_priority",
        target_rpm=1200.0,  # fast for testing
        burst_capacity=10.0,
        max_concurrency=1,  # Serialized to strictly observe queue order
    )
    manager.register_profile(profile)

    order_of_execution = []

    async def dummy_job(label: str):
        await asyncio.sleep(0.02)
        order_of_execution.append(label)
        return label

    # Stop worker temporarily to fill the queue before dispatching
    manager.start_workers()

    # Enqueue a background sync task
    t_bg1 = asyncio.create_task(
        manager.execute("test_priority", dummy_job, "bg_1", priority=RequestPriority.BACKGROUND)
    )
    await asyncio.sleep(0.005)

    # Enqueue more background tasks
    t_bg2 = asyncio.create_task(
        manager.execute("test_priority", dummy_job, "bg_2", priority=RequestPriority.BACKGROUND)
    )
    t_bg3 = asyncio.create_task(
        manager.execute("test_priority", dummy_job, "bg_3", priority=RequestPriority.BACKGROUND)
    )

    # Enqueue an interactive user task (should jump ahead of bg_2 and bg_3)
    t_interactive = asyncio.create_task(
        manager.execute("test_priority", dummy_job, "interactive_search", priority=RequestPriority.INTERACTIVE)
    )

    await asyncio.gather(t_bg1, t_bg2, t_bg3, t_interactive)
    await manager.shutdown()

    # The interactive query must execute before background jobs that were queued after bg_1
    assert "interactive_search" in order_of_execution
    assert order_of_execution.index("interactive_search") < order_of_execution.index("bg_2")
    assert order_of_execution.index("interactive_search") < order_of_execution.index("bg_3")


@pytest.mark.asyncio
async def test_transparent_retry_on_429():
    """Verify that when an upstream API returns HTTP 429, the request manager pauses, retries, and succeeds."""
    manager = UpstreamRequestManager()
    profile = SourceProfile(
        name="test_retry",
        target_rpm=600.0,
        burst_capacity=5.0,
        max_concurrency=1,
        max_retries=3,
    )
    manager.register_profile(profile)
    manager.start_workers()

    attempts = 0

    class Mock429Response:
        def __init__(self):
            self.status_code = 429
            self.headers = {"Retry-After": "0.1"}

    async def flaky_api_call():
        nonlocal attempts
        attempts += 1
        if attempts == 1:
            req = httpx.Request("POST", "https://graphql.anilist.co")
            res = httpx.Response(429, headers={"Retry-After": "0.1"}, request=req)
            raise httpx.HTTPStatusError("Rate limited", request=req, response=res)
        return {"success": True}

    res = await manager.execute("test_retry", flaky_api_call, priority=RequestPriority.INTERACTIVE)
    await manager.shutdown()

    assert res == {"success": True}
    assert attempts == 2
    metrics = manager.get_metrics()["test_retry"]
    assert metrics["retried_429s"] >= 1
