"""
Unit & Integration Tests for the 13-Category Multimedia Platform Expansion
(Parts 3 – 26)
"""

import asyncio
import os
import sys

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

from app.services.multimedia_provider import (
    CONTENT_TYPE_QUERIES,
    classify_ia_item,
    extract_multimedia_files,
    extract_rights_and_compliance,
    get_discovery_schedule_config,
    get_user_multimedia_progress,
    list_multimedia_items,
    load_multimedia_store,
    save_user_multimedia_progress,
    save_user_playlist,
    toggle_user_favorite,
)


def test_all_13_content_types_configured():
    expected = {
        "movie",
        "documentary",
        "animation",
        "classic_tv",
        "music",
        "audiobook",
        "podcast",
        "radio",
        "book",
        "education",
        "historical_news",
        "cultural_archive",
        "retro_game",
    }
    assert expected.issubset(set(CONTENT_TYPE_QUERIES.keys()))


def test_multi_signal_content_classification():
    # Audiobook classification
    assert (
        classify_ia_item(
            {
                "mediatype": "audio",
                "collection": ["librivoxaudio"],
                "title": "The Art of War Audiobook",
            }
        )
        == "audiobook"
    )
    # Historical radio classification
    assert (
        classify_ia_item(
            {
                "mediatype": "audio",
                "collection": ["oldtimeradio"],
                "title": "Dimension X 1950 Broadcast",
            }
        )
        == "radio"
    )
    # Digital book classification
    assert (
        classify_ia_item(
            {
                "mediatype": "texts",
                "collection": ["gutenberg"],
                "title": "Classical Literature Reader",
            }
        )
        == "book"
    )
    # Documentary classification
    assert (
        classify_ia_item(
            {
                "mediatype": "movies",
                "subject": ["Documentary", "Space", "NASA"],
                "title": "Apollo 11 Moon Landing",
            }
        )
        == "documentary"
    )
    # Retro game classification
    assert (
        classify_ia_item(
            {
                "mediatype": "software",
                "collection": ["internetarcade"],
                "title": "Classic Coin-Op 1982",
            }
        )
        == "retro_game"
    )


def test_controlled_digital_lending_and_rights_enforcement():
    # Restricted lending item must set borrowing_restricted=True and pending_verification
    restricted = extract_rights_and_compliance(
        "restricted_book_01",
        {
            "collection": ["inlibrary", "printdisabled"],
            "access-restricted-item": "true",
        },
    )
    assert restricted["borrowing_restricted"] is True
    assert restricted["commercial_use_permitted"] is False
    assert restricted["verification_status"] == "pending_verification"

    # Public domain item
    open_pd = extract_rights_and_compliance(
        "open_book_01",
        {
            "licenseurl": "http://creativecommons.org/publicdomain/mark/1.0/",
            "collection": ["gutenberg"],
        },
    )
    assert open_pd["borrowing_restricted"] is False
    assert open_pd["commercial_use_permitted"] is True
    assert open_pd["redistribution_permitted"] is True


def test_extract_multimedia_files_for_audio_and_books():
    audio_files = extract_multimedia_files(
        "art_of_war_librivox",
        "audiobook",
        [
            {"name": "chapter_02.mp3", "length": "620", "size": "5000000", "title": "Chapter 2"},
            {"name": "chapter_01.mp3", "length": "685", "size": "5500000", "title": "Chapter 1"},
            {"name": "sample.mp3", "length": "15", "size": "120000"},
        ],
    )
    assert len(audio_files) == 2
    assert audio_files[0]["filename"] == "chapter_01.mp3"
    assert audio_files[0]["is_primary"] is True

    book_files = extract_multimedia_files(
        "gutenberg_book_1",
        "book",
        [
            {"name": "book_djvu.txt", "size": "420000"},
            {"name": "book.pdf", "size": "1800000"},
        ],
    )
    assert len(book_files) == 2
    assert book_files[0]["file_format"] == "txt"


def test_catalog_api_and_personal_library_endpoints():
    # 1. Catalog listing across all 13 categories
    all_items = list_multimedia_items(published_only=True)
    assert len(all_items) >= 10

    # 2. Filter by content_type=audiobook
    ab_items = list_multimedia_items(content_type="audiobook", published_only=True)
    assert len(ab_items) >= 1
    assert ab_items[0]["content_type"] == "audiobook"

    # 3. Digital book reader text verification
    store = load_multimedia_store()
    book_item = store.get("the_art_of_war_giles_pd_text")
    assert book_item is not None
    assert book_item.get("borrowing_restricted") is False
    assert len(book_item.get("sample_text") or book_item.get("readable_text") or "") > 50

    # 4. Save progress, favorites & playlists in Personal Library
    saved_prog = save_user_multimedia_progress(
        "test_user_mm",
        {
            "content_external_id": "art_of_war_librivox",
            "content_type": "audiobook",
            "title": "The Art of War",
            "position_seconds": 125,
            "duration_seconds": 3960,
            "current_track_index": 1,
            "playback_speed": 1.25,
        },
    )
    assert saved_prog["position_seconds"] == 125
    user_prog = get_user_multimedia_progress("test_user_mm")
    assert len(user_prog) >= 1

    fav_state = toggle_user_favorite(
        "test_user_mm",
        {
            "content_external_id": "art_of_war_librivox",
            "content_type": "audiobook",
            "title": "The Art of War",
        },
    )
    assert "is_favorite" in fav_state

    pl = save_user_playlist(
        "test_user_mm",
        "pl_test_1",
        {"title": "Study Audiobooks", "tracks": [{"external_id": "art_of_war_librivox"}]},
    )
    assert pl["title"] == "Study Audiobooks"

    # 5. Scheduled discovery is disabled by default (Part 21.2)
    sched = get_discovery_schedule_config()
    assert sched["is_enabled"] is False
