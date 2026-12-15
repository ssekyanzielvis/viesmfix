import os
import sys
import pytest

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

from app.models.schemas import IAMovieItem
from app.services.internet_archive import (
    InternetArchiveService,
    validate_ia_identifier,
    validate_ia_filename,
    build_ia_download_url,
)
from app.services.catalog_store import (
    attach_ia_source_to_movie,
    resolve_preferred_playback_source,
    get_override,
)


def test_validate_ia_identifier_and_filename():
    assert validate_ia_identifier("night_of_the_living_dead") == "night_of_the_living_dead"
    assert validate_ia_identifier("HisGirlFriday1940") == "HisGirlFriday1940"

    with pytest.raises(ValueError):
        validate_ia_identifier("../etc/passwd")

    with pytest.raises(ValueError):
        validate_ia_identifier("bad/identifier")

    assert validate_ia_filename("feature_film_1080p.mp4") == "feature_film_1080p.mp4"
    with pytest.raises(ValueError):
        validate_ia_filename("../../secret.mp4")


def test_select_video_files_distinguishes_full_movie_from_trailers():
    raw_files = [
        {
            "name": "movie_trailer_sample.mp4",
            "format": "h.264",
            "size": str(25 * 1024 * 1024),
            "length": "120",
        },
        {
            "name": "classic_feature_film.mp4",
            "format": "MPEG4",
            "size": str(680 * 1024 * 1024),
            "length": "5400",
            "width": "1280",
            "height": "720",
        },
        {
            "name": "classic_feature_film_512kb.mp4",
            "format": "512Kb MPEG4",
            "size": str(190 * 1024 * 1024),
            "length": "5400",
        },
        {
            "name": "metadata_thumb.jpg",
            "format": "JPEG",
            "size": "40960",
        },
    ]

    selected, preferred = InternetArchiveService.select_video_files(
        "classic_feature_1950", raw_files
    )
    assert len(selected) == 3
    assert preferred is not None

    # Full-length high-quality MP4 must be ranked first and chosen as preferred
    assert preferred.filename == "classic_feature_film.mp4"
    assert preferred.is_Full_Feature_Candidate is True
    assert preferred.is_supplementary is False
    assert preferred.playback_url == build_ia_download_url(
        "classic_feature_1950", "classic_feature_film.mp4"
    )

    # Trailer must be flagged as supplementary and not a full feature candidate
    trailer = next(f for f in selected if f.filename == "movie_trailer_sample.mp4")
    assert trailer.is_supplementary is True
    assert trailer.is_Full_Feature_Candidate is False


def test_extract_rights_metadata_defaults_to_pending_verification():
    raw_meta = {
        "licenseurl": "https://creativecommons.org/publicdomain/mark/1.0/",
        "rights": "Public Domain in the United States",
        "creator": "George A. Romero",
    }
    rights = InternetArchiveService.extract_rights_metadata(
        "night_of_the_living_dead", raw_meta
    )
    assert rights.ia_identifier == "night_of_the_living_dead"
    assert rights.commercial_use_permitted is True
    assert rights.redistribution_permitted is True
    # Even when public domain indicators exist, safety rules require admin verification before publishing
    assert rights.verification_status == "pending_verification"
    assert rights.admin_approved is False


def test_multi_factor_tmdb_matching_never_auto_confirms_title_only():
    default_rights = InternetArchiveService.extract_rights_metadata("charade_test", {})
    # Case 1: Title match only (missing year, director, runtime) -> 45% confidence, requires admin confirmation
    ia_title_only = IAMovieItem(
        identifier="charade_test",
        title="Charade",
        year=None,
        director=None,
        runtime_minutes=None,
        thumbnail_url="https://archive.org/services/img/charade_test",
        source_url="https://archive.org/details/charade_test",
        rights=default_rights,
    )
    title_only = InternetArchiveService.calculate_tmdb_match_confidence(
        ia_item=ia_title_only,
        tmdb_candidate={"id": 4808, "title": "Charade"},
    )
    assert title_only.confidence_score == 45.0
    assert title_only.requires_admin_confirmation is True

    # Case 2: Title + Exact Year + Director + Runtime -> 100% confidence, no manual override required
    ia_full = IAMovieItem(
        identifier="charade_1963",
        title="Charade",
        year=1963,
        director="Stanley Donen",
        runtime_minutes=113,
        thumbnail_url="https://archive.org/services/img/charade_1963",
        source_url="https://archive.org/details/charade_1963",
        rights=default_rights,
    )
    full_match = InternetArchiveService.calculate_tmdb_match_confidence(
        ia_item=ia_full,
        tmdb_candidate={
            "id": 4808,
            "title": "Charade",
            "release_date": "1963-12-05",
            "credits": {"crew": [{"job": "Director", "name": "Stanley Donen"}]},
            "runtime": 113,
        },
    )
    assert full_match.confidence_score >= 95.0
    assert full_match.requires_admin_confirmation is False


def test_hybrid_source_hierarchy_and_safety_gate():
    test_movie_id = 9998881
    ia_url = "https://archive.org/download/test_classic_film/test_classic_film.mp4"

    # 1. Attach unapproved IA source -> must NOT be returned as playable stream
    attach_ia_source_to_movie(
        movie_id=test_movie_id,
        ia_record={
            "ia_identifier": "test_classic_film",
            "title": "Test Classic Film",
            "selected_filename": "test_classic_film.mp4",
            "playback_url": ia_url,
            "video_format": "mp4",
            "verification_status": "pending_verification",
            "admin_approved": False,
            "is_published": False,
        },
        set_as_preferred=False,
    )
    resolved_unapproved = resolve_preferred_playback_source(test_movie_id)
    assert resolved_unapproved is None

    # 2. Approve & publish IA source -> now resolves as playable Internet Archive MP4 stream
    attach_ia_source_to_movie(
        movie_id=test_movie_id,
        ia_record={
            "ia_identifier": "test_classic_film",
            "title": "Test Classic Film",
            "selected_filename": "test_classic_film.mp4",
            "playback_url": ia_url,
            "video_format": "mp4",
            "verification_status": "approved",
            "admin_approved": True,
            "is_published": True,
        },
        set_as_preferred=True,
    )
    resolved_approved = resolve_preferred_playback_source(test_movie_id)
    assert resolved_approved is not None
    assert resolved_approved["source_type"] == "internet_archive"
    assert resolved_approved["playback_url"] == ia_url
    assert resolved_approved["video_format"] == "mp4"

    movie_record = get_override(test_movie_id)
    assert movie_record is not None
    assert movie_record["ia_identifier"] == "test_classic_film"
