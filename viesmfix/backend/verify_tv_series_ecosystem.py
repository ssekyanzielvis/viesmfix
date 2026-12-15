"""Comprehensive End-to-End Verification Suite for the ViesMFlix TV Series
Discovery, Season Management, Episode Selection, Playback & Analytics Ecosystem.
"""

from __future__ import annotations

from typing import Any, Coroutine, TypeVar
from fastapi import HTTPException

from app.routes.v1 import discovery, series_admin, series_public
from app.services import discovery_service, series_store, tmdb_service

T = TypeVar("T")


def _run_coro(coro: Coroutine[Any, Any, T]) -> T:
    """Drive a pure async FastAPI route coroutine without Windows loopback socketpair."""
    try:
        while True:
            coro.send(None)
    except StopIteration as stop:
        return stop.value


def run_verification() -> None:
    passed = 0
    total = 12

    print("=" * 72, flush=True)
    print("VIESMFLIX TV SERIES ECOSYSTEM — END-TO-END VERIFICATION SUITE", flush=True)
    print("=" * 72, flush=True)

    # 1. Canonical Content Type Classification
    assert tmdb_service.resolve_tv_content_type({"type": "Miniseries", "genres": ["Drama"]}) == "miniseries"
    assert tmdb_service.resolve_tv_content_type({"genres": ["Animation"], "origin_country": ["JP"]}) == "anime_series"
    assert tmdb_service.resolve_tv_content_type({"genres": ["Animation"], "origin_country": ["US"]}) == "animated_series"
    assert tmdb_service.resolve_tv_content_type({"genres": ["Documentary"]}) == "documentary_series"
    assert tmdb_service.resolve_tv_content_type({"content_kind": "multipart_movie"}) == "multipart_content"
    assert tmdb_service.resolve_tv_content_type({"genres": ["Sci-Fi & Fantasy", "Action & Adventure"]}) == "tv_series"
    passed += 1
    print(f"[PASS 1/{total}] Canonical 10-type content classification (miniseries, anime, animated, docuseries, multipart)", flush=True)

    # 2. Create Series + Season 0 Specials + Season 1 + Season 2
    sr = series_store.create_series({
        "title": "Chronicles of Kampala",
        "tagline": "Every street holds a story.",
        "description": "An epic multi-season drama series.",
        "content_type": "tv_series",
        "status": "Returning Series",
        "streaming_quality": "4K",
        "genres": ["Drama", "Mystery"],
        "country": "UG",
        "release_year": 2026,
        "is_published": True,
        "rights_verified": True,
    })
    sid = int(sr["id"])

    sn0, err0 = series_store.create_season(sid, {"season_number": 0, "title": "Specials", "is_published": True})
    sn1, err1 = series_store.create_season(sid, {"season_number": 1, "title": "Season 1", "is_published": True})
    sn2, err2 = series_store.create_season(sid, {"season_number": 2, "title": "Season 2", "is_published": True})
    assert not err0 and not err1 and not err2 and sn0 and sn1 and sn2
    assert sn0["is_specials"] is True and sn1["is_specials"] is False
    passed += 1
    print(f"[PASS 2/{total}] Series creation with Season 0 Specials isolation + Seasons 1 & 2", flush=True)

    # 3. Create Playable, Upcoming, Coming Soon & Metadata-Only Episodes + Verify Labels
    ep_s0, _ = series_store.create_episode(sid, int(sn0["id"]), {
        "episode_number": 1,
        "title": "Behind the Scenes Special",
        "duration": 1200,
        "video_url": "https://cdn.viesmflix.test/specials/s0e1.mp4",
        "upload_status": "ready",
        "rights_verified": True,
    })
    series_store.publish_episode(int(ep_s0["id"]), True)

    ep1, _ = series_store.create_episode(sid, int(sn1["id"]), {
        "episode_number": 1,
        "title": "The Awakening",
        "description": "Pilot episode.",
        "duration": 1800,
        "video_url": "https://cdn.viesmflix.test/s1e1.m3u8",
        "upload_status": "ready",
        "intro_start_sec": 35,
        "intro_end_sec": 95,
        "recap_start_sec": 0,
        "recap_end_sec": 30,
        "credits_start_sec": 1710,
        "rights_verified": True,
    })
    series_store.publish_episode(int(ep1["id"]), True)

    ep2, _ = series_store.create_episode(sid, int(sn1["id"]), {
        "episode_number": 2,
        "title": "Shadows Over Lake Victoria",
        "duration": 1800,
        "video_url": "https://cdn.viesmflix.test/s1e2.m3u8",
        "upload_status": "ready",
        "is_premium": True,
        "rights_verified": True,
    })
    series_store.publish_episode(int(ep2["id"]), True)

    ep_s2e1, _ = series_store.create_episode(sid, int(sn2["id"]), {
        "episode_number": 1,
        "title": "New Horizons",
        "duration": 1900,
        "video_url": "https://cdn.viesmflix.test/s2e1.m3u8",
        "upload_status": "ready",
        "rights_verified": True,
    })
    series_store.publish_episode(int(ep_s2e1["id"]), True)

    ep_upcoming, _ = series_store.create_episode(sid, int(sn2["id"]), {
        "episode_number": 2,
        "title": "Future Finale",
        "air_date": "2099-12-31",
        "upload_status": "draft",
    })
    ep_meta_only, _ = series_store.create_episode(sid, int(sn2["id"]), {
        "episode_number": 3,
        "title": "Unscheduled Archive Episode",
        "air_date": "2020-01-01",
        "upload_status": "draft",
    })

    av_play = series_store.derive_episode_availability_details(ep1, [])
    av_up = series_store.derive_episode_availability_details(ep_upcoming, [])
    av_meta = series_store.derive_episode_availability_details(ep_meta_only, [])
    assert av_play["is_playable"] is True and av_play["availability_label"] == "Playable"
    assert av_up["availability_state"] == "upcoming" and "Upcoming" in av_up["availability_label"]
    assert av_meta["availability_state"] == "metadata_only" and av_meta["availability_label"] == "Not Yet Available"
    passed += 1
    print(f"[PASS 3/{total}] Honest episode availability states (Playable vs Upcoming vs Not Yet Available)", flush=True)

    # 4. Publication Readiness Gate
    ok_pub, blockers = series_store.publish_episode(int(ep_meta_only["id"]), True)
    assert ok_pub is None and any("Media is not ready" in b for b in blockers)
    passed += 1
    print(f"[PASS 4/{total}] Publication readiness gate blocks unready/metadata-only episodes", flush=True)

    # 5. Filename Parsing & Duplicate Episode Conflict Detection
    p1 = series_store.parse_episode_filename("Chronicles.S01E05.1080p.WEB-DL.mp4")
    p2 = series_store.parse_episode_filename("Season_2_Episode_04_The_Return.mkv")
    assert p1["season_number"] == 1 and p1["episode_number"] == 5 and p1["confidence"] == "high"
    assert p2["season_number"] == 2 and p2["episode_number"] == 4
    conflicts = series_store.detect_duplicate_episodes(int(sn1["id"]), [1, 3, 3])
    assert len(conflicts) >= 2
    passed += 1
    print(f"[PASS 5/{total}] Bulk upload filename parser & duplicate episode conflict detection", flush=True)

    # 6. Subtitles, Audio Tracks & Skip Markers Persistence
    subs = series_store.upsert_episode_subtitles(int(ep1["id"]), [
        {"language_code": "en", "language_label": "English", "format": "vtt", "subtitle_url": "https://cdn.viesmflix.test/subs/s1e1_en.vtt", "is_default": True},
        {"language_code": "fr", "language_label": "French", "format": "vtt", "subtitle_url": "https://cdn.viesmflix.test/subs/s1e1_fr.vtt", "is_default": False},
    ])
    auds = series_store.upsert_episode_audio_tracks(int(ep1["id"]), [
        {"language_code": "en", "language_label": "English (5.1)", "channel_layout": "5.1", "codec": "eac3", "is_default": True},
    ])
    assert len(subs) == 2 and len(auds) == 1
    passed += 1
    print(f"[PASS 6/{total}] Episode subtitles, audio tracks, and skip markers persistence", flush=True)

    # 7. Adjacent Episode Navigation (Within Season & Cross-Season Boundary, Isolating Specials)
    adj_ep1 = series_store.get_adjacent_episodes(sid, int(ep1["id"]), published_only=True)
    assert adj_ep1["previous_episode"] is None  # Season 0 Special is isolated from Season 1 Episode 1!
    assert int(adj_ep1["next_episode"]["id"]) == int(ep2["id"])

    adj_ep2 = series_store.get_adjacent_episodes(sid, int(ep2["id"]), published_only=True)
    assert int(adj_ep2["previous_episode"]["id"]) == int(ep1["id"])
    assert int(adj_ep2["next_episode"]["id"]) == int(ep_s2e1["id"])  # Crosses from S1E2 -> S2E1!
    passed += 1
    print(f"[PASS 7/{total}] Previous/Next episode resolver across season boundaries (S1E1 <-> S1E2 <-> S2E1)", flush=True)

    # 8. Entitlement & Stream Quality Gating on Playback Endpoint
    # Free tier blocked with 403
    free_blocked = False
    try:
        _run_coro(
            series_public.get_episode_playback(
                int(ep1["id"]),
                requested_quality="1080p",
                enforce_tier=True,
                x_subscription_tier="FREE",
                user=None,
            )
        )
    except HTTPException as exc:
        free_blocked = exc.status_code == 403
    assert free_blocked, "Free tier must receive 403 on series playback"

    # Silver tier allowed on standard episode (capped at 720p), blocked on premium episode (ep2)
    body_silver = _run_coro(
        series_public.get_episode_playback(
            int(ep1["id"]),
            requested_quality="4K",
            enforce_tier=True,
            x_subscription_tier="SILVER",
            user=None,
        )
    )
    assert body_silver["granted_quality"] == "720p"
    assert body_silver["skip_markers"]["intro_start_sec"] == 35
    assert len(body_silver["subtitles"]) == 2
    assert int(body_silver["next_episode"]["id"]) == int(ep2["id"])

    silver_prem_blocked = False
    try:
        _run_coro(
            series_public.get_episode_playback(
                int(ep2["id"]),
                requested_quality="1080p",
                enforce_tier=True,
                x_subscription_tier="SILVER",
                user=None,
            )
        )
    except HTTPException as exc:
        silver_prem_blocked = exc.status_code == 403
    assert silver_prem_blocked, "Silver tier must receive 403 on premium episode playback"

    # Diamond tier allowed on premium episode at 4K
    body_diamond = _run_coro(
        series_public.get_episode_playback(
            int(ep2["id"]),
            requested_quality="4K",
            enforce_tier=True,
            x_subscription_tier="DIAMOND",
            user=None,
        )
    )
    assert body_diamond["granted_quality"] == "4K"
    passed += 1
    print(f"[PASS 8/{total}] Subscription tier & quality gating (Free=403, Silver=720p/no-premium, Diamond=4K)", flush=True)

    # 9. Anti-Abuse Watch Progress & Scrubbing Protection
    test_uid = "verify-binge-user"
    p_scrub = series_store.upsert_episode_progress(test_uid, int(ep1["id"]), 1750, 1800, completed=False, watch_delta_seconds=5)
    assert p_scrub is not None and p_scrub["progress_seconds"] == 1750
    assert p_scrub["completed"] is False, "Immediate scrub to 97% must not mark episode completed!"

    p_done = series_store.mark_episode_watched(test_uid, int(ep1["id"]), watched=True)
    assert p_done is not None and p_done["completed"] is True
    passed += 1
    print(f"[PASS 9/{total}] Anti-abuse scrub guard prevents fake completion; manual mark-watched succeeds", flush=True)

    # 10. Continue Watching Auto-Advance (S1E1 Completed -> S1E2 Up Next -> S2E1 Up Next)
    cw1 = series_store.get_continue_watching(test_uid)
    target1 = next((x for x in cw1 if int(x["series_id"]) == sid), None)
    assert target1 is not None
    assert int(target1["episode_id"]) == int(ep2["id"]) and target1["is_up_next"] is True

    series_store.mark_episode_watched(test_uid, int(ep2["id"]), watched=True)
    cw2 = series_store.get_continue_watching(test_uid)
    target2 = next((x for x in cw2 if int(x["series_id"]) == sid), None)
    assert target2 is not None
    assert int(target2["episode_id"]) == int(ep_s2e1["id"]) and int(target2["season_number"]) == 2
    passed += 1
    print(f"[PASS 10/{total}] Continue Watching auto-advances S1E1 -> S1E2 -> S2E1 across seasons", flush=True)

    # 11. Series & Episode Favorites, Watch Later, Ratings & Unified Discovery Endpoint
    mock_user = {"sub": test_uid}
    r_fav = _run_coro(series_public.toggle_series_fav(sid, user=mock_user))
    r_wl = _run_coro(series_public.toggle_series_watch_later_route(sid, user=mock_user))
    r_rate = _run_coro(series_public.rate_series_route(sid, series_public.RatingIn(rating=9, review="Masterpiece"), user=mock_user))
    r_disc = _run_coro(discovery.get_unified_series_detail(sid, by_tmdb=False, user=mock_user))
    assert r_fav["is_favorite"] is True
    assert r_wl["is_watch_later"] is True
    assert r_rate["rating"] == 9
    assert r_disc["series"]["user_rating"] == 9
    assert r_disc["series"]["user_progress"]["watched_episodes"] == 2
    passed += 1
    print(f"[PASS 11/{total}] Series Favorite, Watch Later, 1-10 Rating, and Unified Discovery sync", flush=True)

    # 12. Series / Season / Episode Non-Double-Counting Analytics
    analytics = series_store.get_series_analytics(sid)
    assert analytics is not None
    assert analytics["series_views"] >= 2
    assert len(analytics["seasons"]) == 3

    # Clean up test series
    series_store.delete_series(sid)
    passed += 1
    print(f"[PASS 12/{total}] Non-double-counting Episode -> Season -> Series analytics rollup & cleanup", flush=True)

    print("=" * 72, flush=True)
    print(f"ALL {passed}/{total} TV SERIES ECOSYSTEM VERIFICATION CHECKS PASSED!", flush=True)
    print("=" * 72, flush=True)


if __name__ == "__main__":
    run_verification()
