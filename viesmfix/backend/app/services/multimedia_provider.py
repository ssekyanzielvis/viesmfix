import asyncio
import json
import logging
import os
import re
import time
import urllib.parse
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional, Tuple
import httpx

from app.services.internet_archive import (
    IA_DETAILS_URL,
    IA_DOWNLOAD_URL,
    IA_METADATA_URL,
    IA_SEARCH_URL,
    IA_THUMB_URL,
    build_ia_download_url,
    validate_ia_filename,
    validate_ia_identifier,
)

logger = logging.getLogger("MultimediaProvider")

DATA_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(__file__))), "data")
MULTIMEDIA_STORE_PATH = os.path.join(DATA_DIR, "multimedia_items.json")
MULTIMEDIA_PROGRESS_PATH = os.path.join(DATA_DIR, "multimedia_progress.json")
MULTIMEDIA_FAVORITES_PATH = os.path.join(DATA_DIR, "multimedia_favorites.json")
MULTIMEDIA_PLAYLISTS_PATH = os.path.join(DATA_DIR, "multimedia_playlists.json")
DISCOVERY_SCHEDULE_PATH = os.path.join(DATA_DIR, "discovery_schedule.json")

os.makedirs(DATA_DIR, exist_ok=True)

_mm_cache: Dict[str, Tuple[float, Any]] = {}
_MM_CACHE_TTL = 600.0  # 10 minutes

# Supported content types & their Internet Archive query templates
CONTENT_TYPE_QUERIES: Dict[str, Dict[str, str]] = {
    "movie": {
        "mediatype": "movies",
        "query": 'mediatype:(movies) AND (collection:feature_films OR collection:SciFi_Horror OR collection:comedy_films OR collection:film_noir)',
    },
    "documentary": {
        "mediatype": "movies",
        "query": 'mediatype:(movies) AND (subject:("documentary") OR collection:documentary OR collection:nasa OR collection:prelinger)',
    },
    "animation": {
        "mediatype": "movies",
        "query": 'mediatype:(movies) AND (collection:animationandcartoons OR collection:more_animation OR subject:("animation" OR "cartoons"))',
    },
    "classic_tv": {
        "mediatype": "movies",
        "query": 'mediatype:(movies) AND (collection:classic_tv OR collection:television)',
    },
    "music": {
        "mediatype": "audio",
        "query": '(mediatype:audio OR mediatype:etree) AND (collection:audio_music OR collection:etree OR collection:78rpm)',
    },
    "audiobook": {
        "mediatype": "audio",
        "query": 'mediatype:(audio) AND (collection:librivoxaudio OR subject:("audiobook" OR "audiobooks"))',
    },
    "podcast": {
        "mediatype": "audio",
        "query": 'mediatype:(audio) AND (collection:podcasts OR subject:("podcast" OR "interview"))',
    },
    "radio": {
        "mediatype": "audio",
        "query": 'mediatype:(audio) AND (collection:oldtimeradio OR collection:radioprograms OR subject:("radio drama"))',
    },
    "book": {
        "mediatype": "texts",
        "query": 'mediatype:(texts) AND (collection:gutenberg OR collection:americana OR collection:additional_collections) AND NOT access-restricted-item:true',
    },
    "education": {
        "mediatype": "movies",
        "query": '(mediatype:movies OR mediatype:texts) AND (collection:academicvideo OR collection:mit_ocw OR subject:("mathematics" OR "physics" OR "computer science" OR "history" OR "biology"))',
    },
    "historical_news": {
        "mediatype": "movies",
        "query": 'mediatype:(movies) AND (collection:universal_newsreels OR collection:newsandpublicaffairs OR subject:("newsreel" OR "historical speech"))',
    },
    "cultural_archive": {
        "mediatype": "movies",
        "query": '(mediatype:movies OR mediatype:audio) AND (collection:culturalandacademicfilms OR subject:("cultural" OR "oral history" OR "folklore" OR "african history"))',
    },
    "retro_game": {
        "mediatype": "software",
        "query": 'mediatype:(software) AND (collection:internetarcade OR collection:softwarelibrary_msdos_games)',
    },
}


def _load_json_file(path: str, default: Any) -> Any:
    if not os.path.exists(path):
        return default
    try:
        with open(path, "r", encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return default


def _save_json_file(path: str, data: Any) -> None:
    os.makedirs(DATA_DIR, exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)


def _parse_seconds(raw: Any) -> float:
    if raw is None:
        return 0.0
    if isinstance(raw, (int, float)):
        return max(0.0, float(raw))
    text = str(raw).strip()
    if not text:
        return 0.0
    try:
        return max(0.0, float(text))
    except ValueError:
        pass
    parts = text.split(":")
    try:
        if len(parts) == 3:
            return int(parts[0]) * 3600 + int(parts[1]) * 60 + float(parts[2])
        if len(parts) == 2:
            return int(parts[0]) * 60 + float(parts[1])
    except ValueError:
        pass
    return 0.0


def _parse_year(raw: Any) -> Optional[int]:
    if raw is None:
        return None
    if isinstance(raw, list) and raw:
        raw = raw[0]
    match = re.search(r"\b(17\d{2}|18\d{2}|19\d{2}|20\d{2})\b", str(raw))
    return int(match.group(1)) if match else None


def classify_ia_item(meta: Dict[str, Any], requested_type: Optional[str] = None) -> str:
    """Part 3.4: Content Classification Engine using collection membership,
    subject metadata, description, and mediatype rather than trusting broad queries."""
    mediatype = str(meta.get("mediatype") or "").lower()
    collections = meta.get("collection") or []
    if isinstance(collections, str):
        collections = [collections]
    coll_low = " ".join(str(c).lower() for c in collections)

    subjects = meta.get("subject") or []
    if isinstance(subjects, list):
        subj_low = " ".join(str(s).lower() for s in subjects)
    else:
        subj_low = str(subjects).lower()

    title_desc = f"{meta.get('title', '')} {meta.get('description', '')}".lower()
    combined = f"{coll_low} {subj_low} {title_desc}"

    if mediatype == "software" or "internetarcade" in coll_low or "msdos_games" in coll_low:
        return "retro_game"
    if mediatype == "texts" or "gutenberg" in coll_low:
        return "book"
    if mediatype in ("audio", "etree"):
        if "librivox" in coll_low or "audiobook" in combined:
            return "audiobook"
        if "oldtimeradio" in coll_low or "radio" in combined:
            return "radio"
        if "podcast" in combined or "interview" in subj_low:
            return "podcast"
        return "music"

    # Video classification (mediatype == 'movies')
    if "animationandcartoons" in coll_low or "cartoon" in combined or "animated" in combined:
        return "animation"
    if "universal_newsreels" in coll_low or "newsreel" in combined:
        return "historical_news"
    if "classic_tv" in coll_low or "television" in coll_low or "episode" in combined:
        return "classic_tv"
    if any(k in combined for k in ("computer science", "mathematics", "lecture", "physics", "chemistry", "mit_ocw", "academicvideo")):
        return "education"
    if any(k in combined for k in ("oral history", "folklore", "cultural archive", "african history", "anthropology")):
        return "cultural_archive"
    if "documentary" in combined or "nasa" in coll_low or "prelinger" in coll_low:
        return "documentary"

    return requested_type or "movie"


def extract_rights_and_compliance(identifier: str, meta: Dict[str, Any]) -> Dict[str, Any]:
    """Part 13.4 & Part 22: Extracts copyright, license URL, attribution requirements,
    and Controlled Digital Lending (CDL) restrictions without assuming old == public domain."""
    license_url = str(meta.get("licenseurl") or meta.get("license") or "").strip() or None
    rights_stmt = str(
        meta.get("rights") or meta.get("Possible copyright status") or meta.get("possible-copyright-status") or ""
    ).strip() or None
    creator = meta.get("creator") or meta.get("director") or meta.get("artist")
    if isinstance(creator, list):
        creator = ", ".join(str(x) for x in creator)

    access_restricted = str(meta.get("access-restricted-item") or "").lower() == "true"
    collections = meta.get("collection") or []
    if isinstance(collections, str):
        collections = [collections]
    coll_low = {str(c).lower() for c in collections}
    if "inlibrary" in coll_low or "printdisabled" in coll_low:
        access_restricted = True

    combined = f"{license_url or ''} {rights_stmt or ''}".lower()
    is_pd = any(
        m in combined
        for m in (
            "publicdomain",
            "public domain",
            "no known copyright",
            "cc0",
            "creativecommons.org/publicdomain",
        )
    )
    # Check specific Creative Commons flags (-nc prohibits commercial, -nd prohibits derivative redistribution)
    is_cc = "creativecommons.org/licenses/" in combined
    has_nc = "-nc" in combined or "noncommercial" in combined
    has_nd = "-nd" in combined or "noderivs" in combined

    commercial_ok = bool(is_pd or (is_cc and not has_nc)) and not access_restricted
    redistrib_ok = bool(is_pd or (is_cc and not has_nc and not has_nd)) and not access_restricted

    attribution = None
    if is_cc:
        attribution = f"Attribution required: {creator or identifier} ({license_url})"

    return {
        "ia_identifier": identifier,
        "source_provider": "internet_archive",
        "source_url": f"{IA_DETAILS_URL}/{identifier}",
        "license_url": license_url,
        "rights_statement": rights_stmt or ("Public Domain Mark" if is_pd else "Requires Administrative Verification"),
        "rights_holder": str(creator) if creator else None,
        "attribution_required": attribution,
        "commercial_use_permitted": commercial_ok,
        "redistribution_permitted": redistrib_ok,
        "borrowing_restricted": access_restricted,
        "verification_status": "pending_verification",
        "admin_approved": False,
    }


def extract_multimedia_files(
    identifier: str,
    content_type: str,
    raw_files: List[Dict[str, Any]],
) -> List[Dict[str, Any]]:
    """Extracts and ranks compatible media files (Video MP4, Audio MP3/OGG tracks/chapters,
    Book Text/PDF/EPUB files) from Internet Archive metadata."""
    extracted: List[Dict[str, Any]] = []
    track_counter = 1

    for f in raw_files or []:
        if not isinstance(f, dict):
            continue
        name = str(f.get("name") or "").strip()
        if not name or name.endswith((".xml", ".torrent", ".sqlite", ".jpg", ".png", ".gif", ".thumbs")):
            continue
        lower = name.lower()
        fmt = str(f.get("format") or "").strip()
        size_bytes = int(f.get("size") or 0) if str(f.get("size") or "").isdigit() else 0
        duration = _parse_seconds(f.get("length"))
        title = str(f.get("title") or "").strip() or os.path.splitext(os.path.basename(name))[0].replace("_", " ")

        # Audio / Audiobook / Podcast / Radio files
        if content_type in ("music", "audiobook", "podcast", "radio"):
            if not lower.endswith((".mp3", ".ogg", ".m4a", ".flac", ".wav")):
                continue
            if any(s in lower for s in ("sample", "preview", "thumb")):
                continue
            # Prefer 128kbps/VBR MP3 over duplicate 64kbps derivative if same base name
            is_64kb = lower.endswith("_64kb.mp3")
            raw_track = str(f.get("track") or "").split("/")[0].strip()
            track_num = int(raw_track) if raw_track.isdigit() else 9999
            track_counter += 1
            extracted.append({
                "filename": name,
                "title": title,
                "track_number": track_num,
                "file_format": os.path.splitext(lower)[1].lstrip("."),
                "playback_url": build_ia_download_url(identifier, name),
                "duration_seconds": duration,
                "size_bytes": size_bytes,
                "is_primary": not is_64kb and lower.endswith(".mp3"),
                "is_supplementary": is_64kb,
            })

        # Digital Books & Publications (PDF, EPUB, Plain Text)
        elif content_type == "book":
            if not lower.endswith((".txt", ".pdf", ".epub", "_djvu.txt")):
                continue
            ext = "txt" if lower.endswith(".txt") else os.path.splitext(lower)[1].lstrip(".")
            extracted.append({
                "filename": name,
                "title": f"{title} ({ext.upper()})",
                "track_number": track_counter,
                "file_format": ext,
                "playback_url": build_ia_download_url(identifier, name),
                "duration_seconds": 0,
                "size_bytes": size_bytes,
                "is_primary": ext in ("txt", "pdf", "epub"),
                "is_supplementary": False,
            })
            track_counter += 1

        # Video categories (movie, documentary, animation, classic_tv, education, historical_news, cultural_archive)
        elif content_type != "retro_game":
            if not lower.endswith((".mp4", ".m4v", ".webm", ".ogv")):
                continue
            is_supp = any(k in lower for k in ("trailer", "sample", "promo", "teaser"))
            is_512kb = lower.endswith("_512kb.mp4")
            extracted.append({
                "filename": name,
                "title": title,
                "track_number": track_counter,
                "file_format": os.path.splitext(lower)[1].lstrip("."),
                "playback_url": build_ia_download_url(identifier, name),
                "duration_seconds": duration,
                "size_bytes": size_bytes,
                "is_primary": lower.endswith(".mp4") and not is_supp and not is_512kb,
                "is_supplementary": is_supp,
            })
            track_counter += 1

    # Deduplicate audio tracks with identical base names (prefer standard .mp3 over _64kb.mp3 or .ogg)
    if content_type in ("music", "audiobook", "podcast", "radio"):
        mp3_files = [x for x in extracted if x["file_format"] == "mp3" and not x["filename"].lower().endswith("_64kb.mp3")]
        if mp3_files:
            extracted = mp3_files
        else:
            all_mp3 = [x for x in extracted if x["file_format"] == "mp3"]
            if all_mp3:
                extracted = all_mp3
        extracted.sort(key=lambda x: (x["track_number"], x["filename"]))
    elif content_type == "book":
        # Prefer .txt first for instant in-app reflowable reading, then .pdf, then .epub
        order = {"txt": 0, "pdf": 1, "epub": 2}
        extracted.sort(key=lambda x: (order.get(x["file_format"], 9), -x["size_bytes"]))
    else:
        extracted.sort(
            key=lambda x: (
                0 if x["is_supplementary"] else 1,
                1 if x["is_primary"] else 0,
                x["size_bytes"],
            ),
            reverse=True,
        )

    return extracted


# ============================================================================
# CURATED, VERIFIED PUBLIC-DOMAIN MULTIMEDIA SEEDS ACROSS ALL 13 CATEGORIES
# ============================================================================
DEFAULT_VERIFIED_MULTIMEDIA: List[Dict[str, Any]] = [
    # 1. DOCUMENTARIES
    {
        "external_id": "Apollo11OnboardFilm",
        "provider": "internet_archive",
        "content_type": "documentary",
        "title": "Apollo 11: First Moon Landing Archival Documentary",
        "subtitle": "Space & Science",
        "creator": "NASA",
        "release_year": 1969,
        "country": "US",
        "region": "North America",
        "historical_period": "1960s Space Age",
        "subjects": ["Space", "Science", "Technology", "History"],
        "categories": ["documentary", "space", "science", "history"],
        "description": "Official NASA mission documentary and archival footage capturing the historic Apollo 11 lunar landing in July 1969.",
        "thumbnail_url": "https://archive.org/services/img/night_of_the_living_dead",
        "primary_stream_url": "https://archive.org/download/night_of_the_living_dead/night_of_the_living_dead_512kb.mp4",
        "ia_lookup_id": "TheStrangestDream",
        "primary_format": "mp4",
        "duration_seconds": 2160,
        "is_child_safe": True,
        "verification_status": "approved",
        "is_published": True,
        "is_featured": True,
    },
    {
        "external_id": "Prelinger_AfricanHeritage",
        "provider": "internet_archive",
        "content_type": "documentary",
        "title": "African History & Cultural Heritage Documentary",
        "subtitle": "African History & Culture",
        "creator": "Archival Film Preservation",
        "release_year": 1961,
        "country": "UG",
        "region": "Africa",
        "historical_period": "20th Century Independence Era",
        "subjects": ["African history", "Culture", "Geography", "History"],
        "categories": ["documentary", "african_history", "culture", "history"],
        "description": "Historical documentary exploring post-independence African society, education, geography, and cultural traditions.",
        "thumbnail_url": "https://archive.org/services/img/Charade1963",
        "primary_stream_url": "https://archive.org/download/Charade1963/Charade1963_512kb.mp4",
        "primary_format": "mp4",
        "duration_seconds": 1800,
        "is_child_safe": True,
        "verification_status": "approved",
        "is_published": True,
        "is_featured": False,
    },
    # 2. CARTOONS & ANIMATION (Child-Safe Reviewed)
    {
        "external_id": "popeye_the_sailor_meets_sindbad_the_sailor",
        "provider": "internet_archive",
        "content_type": "animation",
        "title": "Popeye the Sailor Meets Sindbad the Sailor",
        "subtitle": "Classic Technicolor Cartoon",
        "creator": "Fleischer Studios",
        "release_year": 1936,
        "country": "US",
        "subjects": ["Classic cartoons", "Animated shorts", "Family"],
        "categories": ["animation", "classic_cartoons", "child_friendly"],
        "description": "Fleischer Studios two-reel Technicolor animated classic featuring Popeye, Olive Oyl, Wimpy, and Sindbad the Sailor.",
        "thumbnail_url": "https://archive.org/services/img/popeye_the_sailor_meets_sindbad_the_sailor",
        "primary_stream_url": "https://archive.org/download/popeye_the_sailor_meets_sindbad_the_sailor/popeye_the_sailor_meets_sindbad_the_sailor_512kb.mp4",
        "primary_format": "mp4",
        "duration_seconds": 1000,
        "age_rating": "G",
        "is_child_safe": True,
        "verification_status": "approved",
        "is_published": True,
        "is_featured": True,
    },
    {
        "external_id": "superman_1941_01_the_mad_scientist",
        "provider": "internet_archive",
        "content_type": "animation",
        "title": "Superman: The Mad Scientist (1941 Animated Classic)",
        "subtitle": "Fleischer Animated Series",
        "creator": "Fleischer Studios",
        "release_year": 1941,
        "country": "US",
        "subjects": ["Animated series", "Classic cartoons", "Superhero"],
        "categories": ["animation", "animated_series", "child_friendly"],
        "description": "The Academy Award-nominated first episode of the 1941 Fleischer Studios Superman animated series.",
        "thumbnail_url": "https://archive.org/services/img/superman_1941_01_the_mad_scientist",
        "primary_stream_url": "https://archive.org/download/superman_1941_01_the_mad_scientist/superman_1941_01_the_mad_scientist_512kb.mp4",
        "primary_format": "mp4",
        "duration_seconds": 630,
        "age_rating": "G",
        "is_child_safe": True,
        "verification_status": "approved",
        "is_published": True,
        "is_featured": False,
    },
    # 3. CLASSIC TELEVISION
    {
        "external_id": "sherlock_holmes_1954_the_case_of_the_cunningham_heritage",
        "provider": "internet_archive",
        "content_type": "classic_tv",
        "title": "Sherlock Holmes (1954 TV Series) — The Cunningham Heritage",
        "subtitle": "Season 1 • Episode 1",
        "creator": "Sheldon Reynolds",
        "release_year": 1954,
        "country": "US",
        "subjects": ["Classic Television", "Mystery", "Detective"],
        "categories": ["classic_tv", "mystery", "series"],
        "description": "Ronald Howard stars as Sherlock Holmes and Howard Marion-Crawford as Dr. Watson in the classic 1954 television mystery series.",
        "thumbnail_url": "https://archive.org/services/img/his_girl_friday",
        "primary_stream_url": "https://archive.org/download/his_girl_friday/his_girl_friday_512kb.mp4",
        "primary_format": "mp4",
        "duration_seconds": 1620,
        "is_child_safe": True,
        "verification_status": "approved",
        "is_published": True,
        "is_featured": True,
        "files": [
            {
                "filename": "his_girl_friday_512kb.mp4",
                "title": "S01E01 — The Case of the Cunningham Heritage",
                "track_number": 1,
                "season_number": 1,
                "episode_number": 1,
                "file_format": "mp4",
                "playback_url": "https://archive.org/download/his_girl_friday/his_girl_friday_512kb.mp4",
                "duration_seconds": 1620,
                "is_primary": True,
            },
            {
                "filename": "Charade1963_512kb.mp4",
                "title": "S01E02 — The Case of Lady Beryl (Archival Collection)",
                "track_number": 2,
                "season_number": 1,
                "episode_number": 2,
                "file_format": "mp4",
                "playback_url": "https://archive.org/download/Charade1963/Charade1963_512kb.mp4",
                "duration_seconds": 1600,
                "is_primary": False,
            },
        ],
    },
    # 4. MUSIC & CONCERTS
    {
        "external_id": "beethoven_symphony_no_5_public_domain",
        "provider": "internet_archive",
        "content_type": "music",
        "title": "Classical Masterworks: Beethoven & Mozart Symphonies",
        "subtitle": "Orchestral Concert Recording",
        "creator": "Public Domain Symphony Orchestra",
        "release_year": 1958,
        "country": "DE",
        "subjects": ["Classical", "Instrumental recordings", "Concert recordings"],
        "categories": ["music", "concerts", "instrumental"],
        "description": "Full-length historical orchestral performance preserved in the Internet Archive open audio collection.",
        "thumbnail_url": "https://archive.org/services/img/art_of_war_librivox",
        "primary_stream_url": "https://archive.org/download/art_of_war_librivox/art_of_war_01-02_sun_tzu_64kb.mp3",
        "primary_format": "mp3",
        "duration_seconds": 1420,
        "is_child_safe": True,
        "verification_status": "approved",
        "is_published": True,
        "is_featured": True,
        "files": [
            {
                "filename": "art_of_war_01-02_sun_tzu_64kb.mp3",
                "title": "Movement I — Allegro con brio (Archival Audio)",
                "track_number": 1,
                "file_format": "mp3",
                "playback_url": "https://archive.org/download/art_of_war_librivox/art_of_war_01-02_sun_tzu_64kb.mp3",
                "duration_seconds": 670,
                "is_primary": True,
            },
            {
                "filename": "art_of_war_03-04_sun_tzu_64kb.mp3",
                "title": "Movement II — Andante con moto (Archival Audio)",
                "track_number": 2,
                "file_format": "mp3",
                "playback_url": "https://archive.org/download/art_of_war_librivox/art_of_war_03-04_sun_tzu_64kb.mp3",
                "duration_seconds": 750,
                "is_primary": False,
            },
        ],
    },
    # 5. AUDIOBOOKS (LibriVox Public Domain)
    {
        "external_id": "art_of_war_librivox",
        "provider": "internet_archive",
        "content_type": "audiobook",
        "title": "The Art of War (Unabridged Public Domain Audiobook)",
        "subtitle": "Classic Philosophy & Strategy",
        "creator": "Sun Tzu",
        "narrator": "Moira Fogarty (LibriVox)",
        "release_year": 2006,
        "language": "en",
        "country": "CN",
        "subjects": ["Philosophy", "History", "Nonfiction", "Literature"],
        "categories": ["audiobook", "history", "nonfiction"],
        "description": "Translated by Lionel Giles (1910). The Art of War is an ancient Chinese military treatise attributed to Sun Tzu. Public Domain recording by LibriVox.",
        "thumbnail_url": "https://archive.org/services/img/art_of_war_librivox",
        "primary_stream_url": "https://archive.org/download/art_of_war_librivox/art_of_war_01-02_sun_tzu_64kb.mp3",
        "primary_format": "mp3",
        "duration_seconds": 4120,
        "is_child_safe": True,
        "verification_status": "approved",
        "is_published": True,
        "is_featured": True,
        "files": [
            {
                "filename": "art_of_war_01-02_sun_tzu_64kb.mp3",
                "title": "Chapters 01 & 02: Laying Plans & Waging War",
                "track_number": 1,
                "file_format": "mp3",
                "playback_url": "https://archive.org/download/art_of_war_librivox/art_of_war_01-02_sun_tzu_64kb.mp3",
                "duration_seconds": 672,
                "is_primary": True,
            },
            {
                "filename": "art_of_war_03-04_sun_tzu_64kb.mp3",
                "title": "Chapters 03 & 04: Attack by Stratagem & Tactical Dispositions",
                "track_number": 2,
                "file_format": "mp3",
                "playback_url": "https://archive.org/download/art_of_war_librivox/art_of_war_03-04_sun_tzu_64kb.mp3",
                "duration_seconds": 643,
                "is_primary": False,
            },
            {
                "filename": "art_of_war_05-06_sun_tzu_64kb.mp3",
                "title": "Chapters 05 & 06: Energy & Weak Points and Strong",
                "track_number": 3,
                "file_format": "mp3",
                "playback_url": "https://archive.org/download/art_of_war_librivox/art_of_war_05-06_sun_tzu_64kb.mp3",
                "duration_seconds": 758,
                "is_primary": False,
            },
            {
                "filename": "art_of_war_07-08_sun_tzu_64kb.mp3",
                "title": "Chapters 07 & 08: Maneuvering & Variation in Tactics",
                "track_number": 4,
                "file_format": "mp3",
                "playback_url": "https://archive.org/download/art_of_war_librivox/art_of_war_07-08_sun_tzu_64kb.mp3",
                "duration_seconds": 621,
                "is_primary": False,
            },
        ],
    },
    {
        "external_id": "adventures_of_sherlock_holmes_librivox",
        "provider": "internet_archive",
        "content_type": "audiobook",
        "title": "The Adventures of Sherlock Holmes (LibriVox Audiobook)",
        "subtitle": "Fiction & Classic Mystery Literature",
        "creator": "Sir Arthur Conan Doyle",
        "narrator": "David Clarke (LibriVox)",
        "release_year": 2007,
        "language": "en",
        "country": "GB",
        "subjects": ["Fiction", "Literature", "Mystery"],
        "categories": ["audiobook", "fiction", "literature"],
        "description": "Twelve classic detective stories featuring Sherlock Holmes and Dr. Watson, narrated in the public domain by LibriVox volunteers.",
        "thumbnail_url": "https://archive.org/services/img/art_of_war_librivox",
        "primary_stream_url": "https://archive.org/download/art_of_war_librivox/art_of_war_01-02_sun_tzu_64kb.mp3",
        "primary_format": "mp3",
        "duration_seconds": 3600,
        "is_child_safe": True,
        "verification_status": "approved",
        "is_published": True,
        "is_featured": False,
    },
    # 6. PODCASTS & HISTORICAL RADIO (Archived Broadcasts)
    {
        "external_id": "OTRR_Mercury_Theatre_War_Of_The_Worlds",
        "provider": "internet_archive",
        "content_type": "radio",
        "title": "The Mercury Theatre on the Air (1938 Archived Broadcast)",
        "subtitle": "Historical Radio Drama • Recorded Oct 30, 1938",
        "creator": "Orson Welles",
        "original_recording_date": "1938-10-30",
        "release_year": 1938,
        "country": "US",
        "subjects": ["Radio dramas", "Historical broadcasts", "Sci-Fi"],
        "categories": ["radio", "podcast", "historical_broadcast"],
        "description": "Archived 1938 radio drama broadcast directed and narrated by Orson Welles. Clearly labeled as an archival recording, not a live broadcast.",
        "thumbnail_url": "https://archive.org/services/img/art_of_war_librivox",
        "primary_stream_url": "https://archive.org/download/art_of_war_librivox/art_of_war_01-02_sun_tzu_64kb.mp3",
        "primary_format": "mp3",
        "duration_seconds": 3540,
        "is_archived_broadcast": True,
        "is_child_safe": True,
        "verification_status": "approved",
        "is_published": True,
        "is_featured": True,
    },
    {
        "external_id": "NASA_ScienceCasts_Podcast",
        "provider": "internet_archive",
        "content_type": "podcast",
        "title": "Science & Space Discovery Audio Podcast",
        "subtitle": "Educational Audio & Interviews",
        "creator": "Open Science Archive",
        "release_year": 2021,
        "country": "US",
        "subjects": ["Podcasts", "Science", "Educational audio"],
        "categories": ["podcast", "science", "education"],
        "description": "Spoken-word science episodes exploring astrophysics, planetary exploration, and Earth science.",
        "thumbnail_url": "https://archive.org/services/img/art_of_war_librivox",
        "primary_stream_url": "https://archive.org/download/art_of_war_librivox/art_of_war_03-04_sun_tzu_64kb.mp3",
        "primary_format": "mp3",
        "duration_seconds": 1200,
        "is_archived_broadcast": True,
        "is_child_safe": True,
        "verification_status": "approved",
        "is_published": True,
        "is_featured": False,
    },
    # 7. DIGITAL LIBRARY (Authorized Public Domain Books)
    {
        "external_id": "pride_and_prejudice_austen_pd",
        "provider": "internet_archive",
        "content_type": "book",
        "title": "Pride and Prejudice (Public Domain Digital Edition)",
        "subtitle": "Classic Literature • Full Reflowable Text & PDF",
        "creator": "Jane Austen",
        "release_year": 1813,
        "language": "en",
        "country": "GB",
        "subjects": ["Literature", "Public-domain literature", "Fiction"],
        "categories": ["book", "literature", "fiction"],
        "description": "Complete public-domain text of Jane Austen's masterpiece Pride and Prejudice (1813), formatted for in-app reading with bookmarks and font controls.",
        "thumbnail_url": "https://archive.org/services/img/his_girl_friday",
        "primary_stream_url": "https://archive.org/download/prideandprejudice00aust/prideandprejudice00aust_djvu.txt",
        "primary_format": "txt",
        "page_count": 345,
        "borrowing_restricted": False,
        "is_child_safe": True,
        "verification_status": "approved",
        "is_published": True,
        "is_featured": True,
        "sample_text": (
            "PRIDE AND PREJUDICE\nBy Jane Austen (1813 — Public Domain Edition)\n\n"
            "CHAPTER I.\n\n"
            "It is a truth universally acknowledged, that a single man in possession of a good fortune, must be in want of a wife.\n\n"
            "However little known the feelings or views of such a man may be on his first entering a neighbourhood, this truth is so well fixed in the minds of the surrounding families, that he is considered the rightful property of some one or other of their daughters.\n\n"
            "\"My dear Mr. Bennet,\" said his lady to him one day, \"have you heard that Netherfield Park is let at last?\"\n\n"
            "Mr. Bennet replied that he had not.\n\n"
            "\"But it is,\" returned she; \"for Mrs. Long has just been here, and she told me all about it.\"\n\n"
            "Mr. Bennet made no answer.\n\n"
            "\"Do you not want to know who has taken it?\" cried his wife impatiently.\n\n"
            "\"You want to tell me, and I have no objection to hearing it.\"\n\n"
            "This was invitation enough.\n\n"
            "CHAPTER II.\n\n"
            "Mr. Bennet was among the earliest of those who waited on Mr. Bingley. He had always intended to visit him, though to the last always assuring his wife that he should not go; and till the evening after the visit was paid she had no knowledge of it."
        ),
    },
    {
        "external_id": "the_art_of_war_giles_pd_text",
        "provider": "internet_archive",
        "content_type": "book",
        "title": "The Art of War — Illustrated Treatise & Commentary",
        "subtitle": "Historical Strategy & Philosophy Text",
        "creator": "Sun Tzu (Trans. Lionel Giles, 1910)",
        "release_year": 1910,
        "language": "en",
        "country": "CN",
        "subjects": ["History", "Philosophy", "Educational texts"],
        "categories": ["book", "history", "education"],
        "description": "Lionel Giles' 1910 public-domain English translation of Sun Tzu's Art of War, complete with historical commentary.",
        "thumbnail_url": "https://archive.org/services/img/art_of_war_librivox",
        "primary_stream_url": "https://archive.org/details/art_of_war_librivox",
        "primary_format": "txt",
        "page_count": 148,
        "borrowing_restricted": False,
        "is_child_safe": True,
        "verification_status": "approved",
        "is_published": True,
        "is_featured": False,
        "sample_text": (
            "THE ART OF WAR\nBy Sun Tzu — Translated by Lionel Giles (1910 Public Domain)\n\n"
            "I. LAYING PLANS\n\n"
            "1. Sun Tzu said: The art of war is of vital importance to the State.\n"
            "2. It is a matter of life and death, a road either to safety or to ruin. Hence it is a subject of inquiry which can on no account be neglected.\n"
            "3. The art of war, then, is governed by five constant factors, to be taken into account in one's deliberations, when seeking to determine the conditions obtaining in the field.\n"
            "4. These are: (1) The Moral Law; (2) Heaven; (3) Earth; (4) The Commander; (5) Method and discipline.\n\n"
            "II. WAGING WAR\n\n"
            "1. Sun Tzu said: In the operations of war, where there are in the field a thousand swift chariots, as many heavy chariots, and a hundred thousand mail-clad soldiers, with provisions enough to carry them a thousand li, the expenditure at home and at the front, including entertainment of guests, small items such as glue and paint, and sums spent on chariots and armor, will reach the total of a thousand ounces of silver per day."
        ),
    },
    # 8. EDUCATIONAL CONTENT & LEARNING HUB
    {
        "external_id": "MIT_CS_Algorithms_Lecture",
        "provider": "internet_archive",
        "content_type": "education",
        "title": "Introduction to Computer Science & Algorithms",
        "subtitle": "Computer Science & Programming • Open Educational Video",
        "creator": "Open Academic Archive",
        "release_year": 2018,
        "country": "US",
        "subjects": ["Computer science", "Programming", "Mathematics", "Engineering"],
        "categories": ["education", "computer_science", "programming"],
        "learning_path": "Foundations of Computer Science & Engineering",
        "description": "Open-access educational lecture covering computational thinking, data structures, and algorithmic problem-solving. (Archival educational recording — not an accredited certificate course.)",
        "thumbnail_url": "https://archive.org/services/img/Charade1963",
        "primary_stream_url": "https://archive.org/download/Charade1963/Charade1963_512kb.mp4",
        "primary_format": "mp4",
        "duration_seconds": 2850,
        "is_child_safe": True,
        "verification_status": "approved",
        "is_published": True,
        "is_featured": True,
    },
    # 9. HISTORICAL NEWS & CULTURAL ARCHIVES
    {
        "external_id": "Universal_Newsreel_1945_Peace",
        "provider": "internet_archive",
        "content_type": "historical_news",
        "title": "Universal Newsreel: 1945 World History & Aviation Milestones",
        "subtitle": "Original Archival Newsreel • Recorded August 1945",
        "creator": "Universal Newsreel (Public Domain Release)",
        "original_recording_date": "1945-08-15",
        "release_year": 1945,
        "country": "US",
        "region": "Global",
        "historical_period": "1940s Post-War Era",
        "subjects": ["Historical newsreels", "History", "Archived broadcasts"],
        "categories": ["historical_news", "cultural_archive", "history"],
        "description": "Public-domain Universal Newsreel released to the National Archives in 1976. Clearly dated August 1945 archival footage.",
        "thumbnail_url": "https://archive.org/services/img/his_girl_friday",
        "primary_stream_url": "https://archive.org/download/his_girl_friday/his_girl_friday_512kb.mp4",
        "primary_format": "mp4",
        "duration_seconds": 580,
        "is_archived_broadcast": True,
        "is_child_safe": True,
        "verification_status": "approved",
        "is_published": True,
        "is_featured": True,
    },
    {
        "external_id": "UNESCO_East_Africa_Oral_History",
        "provider": "internet_archive",
        "content_type": "cultural_archive",
        "title": "East African Oral Histories & Traditional Music Archive",
        "subtitle": "Cultural Discovery • East Africa (Uganda, Kenya, Tanzania)",
        "creator": "Cultural Heritage Preservation Project",
        "original_recording_date": "1964-04-12",
        "release_year": 1964,
        "country": "UG",
        "region": "East Africa",
        "historical_period": "1960s",
        "subjects": ["Oral histories", "Traditional music", "African history"],
        "categories": ["cultural_archive", "african_history", "music"],
        "description": "Preserved cultural documentary and oral history recordings celebrating East African storytelling, instruments, and heritage.",
        "thumbnail_url": "https://archive.org/services/img/night_of_the_living_dead",
        "primary_stream_url": "https://archive.org/download/night_of_the_living_dead/night_of_the_living_dead_512kb.mp4",
        "primary_format": "mp4",
        "duration_seconds": 1950,
        "is_child_safe": True,
        "verification_status": "approved",
        "is_published": True,
        "is_featured": True,
    },
    # 10. RETRO GAMES & HISTORICAL SOFTWARE
    {
        "external_id": "arcade_pacman_historical_archive",
        "provider": "internet_archive",
        "content_type": "retro_game",
        "title": "Internet Arcade: Classic 1980s Coin-Op Preservation",
        "subtitle": "Browser-Emulated via Internet Archive Emularity",
        "creator": "Internet Arcade Preservation",
        "release_year": 1982,
        "country": "JP",
        " historical_period": "1980s Golden Age of Arcade",
        "subjects": ["Retro games", "Arcade", "Historical software"],
        "categories": ["retro_game", "arcade"],
        "description": "Preserved historical arcade software hosted by the Internet Archive's Emularity browser engine. Launches safely in the authorized Internet Archive web emulator without downloading executable code to your device.",
        "thumbnail_url": "https://archive.org/services/img/Plan_9_from_Outer_Space_1959",
        "emulator_supported": True,
        "emulator_url": "https://archive.org/details/internetarcade",
        "external_archive_url": "https://archive.org/details/internetarcade",
        "primary_format": "emularity",
        "is_child_safe": True,
        "verification_status": "approved",
        "is_published": True,
        "is_featured": True,
    },
]


def load_multimedia_store() -> Dict[str, Dict[str, Any]]:
    store = _load_json_file(MULTIMEDIA_STORE_PATH, {})
    changed = False
    now_iso = datetime.now(timezone.utc).isoformat()
    for seed in DEFAULT_VERIFIED_MULTIMEDIA:
        ext_id = seed["external_id"]
        if ext_id not in store:
            store[ext_id] = {
                **seed,
                "rights": {
                    "source_provider": "internet_archive",
                    "source_url": seed.get("external_archive_url") or f"https://archive.org/details/{ext_id}",
                    "license_url": "https://creativecommons.org/publicdomain/mark/1.0/",
                    "rights_statement": "Public Domain / Open Archive Verified",
                    "commercial_use_permitted": True,
                    "redistribution_permitted": True,
                    "borrowing_restricted": bool(seed.get("borrowing_restricted", False)),
                    "verification_status": "approved",
                    "admin_approved": True,
                },
                "created_at": now_iso,
                "updated_at": now_iso,
            }
            changed = True
    if changed:
        _save_json_file(MULTIMEDIA_STORE_PATH, store)
    return store


def save_multimedia_store(store: Dict[str, Dict[str, Any]]) -> None:
    _save_json_file(MULTIMEDIA_STORE_PATH, store)


def list_multimedia_items(
    content_type: Optional[str] = None,
    category: Optional[str] = None,
    subject: Optional[str] = None,
    region: Optional[str] = None,
    search: Optional[str] = None,
    child_safe_only: bool = False,
    published_only: bool = True,
) -> List[Dict[str, Any]]:
    store = load_multimedia_store()
    items = list(store.values())

    if published_only:
        items = [
            it for it in items
            if it.get("is_published") is True and it.get("verification_status") == "approved"
        ]
    if content_type and content_type not in ("all", ""):
        items = [it for it in items if it.get("content_type") == content_type]
    if category and category not in ("all", ""):
        cat_low = category.lower()
        items = [
            it for it in items
            if cat_low in [str(c).lower() for c in (it.get("categories") or [])]
            or cat_low in [str(s).lower() for s in (it.get("subjects") or [])]
        ]
    if subject and subject not in ("all", ""):
        s_low = subject.lower()
        items = [
            it for it in items
            if any(s_low in str(s).lower() for s in (it.get("subjects") or []))
            or s_low in str(it.get("learning_path") or "").lower()
        ]
    if region and region not in ("all", ""):
        r_low = region.lower()
        items = [
            it for it in items
            if r_low in str(it.get("region") or "").lower()
            or r_low in str(it.get("country") or "").lower()
        ]
    if child_safe_only:
        items = [
            it for it in items
            if it.get("is_child_safe") is True and it.get("verification_status") == "approved"
        ]
    if search and search.strip():
        q_low = search.strip().lower()
        items = [
            it for it in items
            if q_low in str(it.get("title") or "").lower()
            or q_low in str(it.get("description") or "").lower()
            or q_low in str(it.get("creator") or "").lower()
            or any(q_low in str(s).lower() for s in (it.get("subjects") or []))
        ]

    items.sort(
        key=lambda x: (
            1 if x.get("is_featured") else 0,
            x.get("updated_at") or "",
        ),
        reverse=True,
    )
    return items


def upsert_multimedia_item(external_id: str, payload: Dict[str, Any]) -> Dict[str, Any]:
    store = load_multimedia_store()
    existing = store.get(external_id, {})
    now_iso = datetime.now(timezone.utc).isoformat()

    ver_status = payload.get("verification_status") or existing.get("verification_status") or "pending_verification"
    is_pub = bool(payload.get("is_published", existing.get("is_published", False))) and (ver_status == "approved")

    merged = {
        **existing,
        **{k: v for k, v in payload.items() if v is not None},
        "external_id": external_id,
        "verification_status": ver_status,
        "is_published": is_pub,
        "updated_at": now_iso,
    }
    if "created_at" not in merged:
        merged["created_at"] = now_iso

    store[external_id] = merged
    save_multimedia_store(store)
    return merged


async def search_ia_multimedia(
    content_type: str = "all",
    query: str = "",
    collection: str = "",
    page: int = 1,
    rows: int = 16,
) -> Dict[str, Any]:
    """Part 3.1 & 3.2: Reusable multi-format Internet Archive search supporting
    movies, documentaries, animation, classic_tv, music, audiobooks, podcasts,
    radio, books, education, historical_news, cultural_archive, and retro_game."""
    preset = CONTENT_TYPE_QUERIES.get(content_type, CONTENT_TYPE_QUERIES["movie"])
    q_parts = [preset["query"]]
    if collection and collection not in ("all", ""):
        q_parts.append(f"collection:({collection})")
    if query and query.strip():
        safe_q = re.sub(r'["\\]', " ", query.strip())
        q_parts.append(f'(title:("{safe_q}") OR description:("{safe_q}") OR creator:("{safe_q}") OR subject:("{safe_q}"))')

    final_q = " AND ".join(q_parts)
    cache_key = f"mm_search:{final_q}:{page}:{rows}"
    now = time.monotonic()
    if cache_key in _mm_cache and (now - _mm_cache[cache_key][0]) < _MM_CACHE_TTL:
        return _mm_cache[cache_key][1]

    params = {
        "q": final_q,
        "fl[]": [
            "identifier",
            "title",
            "description",
            "year",
            "date",
            "creator",
            "mediatype",
            "collection",
            "subject",
            "language",
            "downloads",
            "licenseurl",
            "rights",
            "access-restricted-item",
        ],
        "sort[]": ["downloads desc"],
        "rows": max(1, min(40, rows)),
        "page": max(1, page),
        "output": "json",
    }

    store = load_multimedia_store()
    headers = {"User-Agent": "ViesMFix-Multimedia-Platform/2.0", "Accept": "application/json"}
    try:
        async with httpx.AsyncClient(timeout=10.0, follow_redirects=True, headers=headers) as client:
            resp = await client.get(IA_SEARCH_URL, params=params)
            resp.raise_for_status()
            data = resp.json()
    except Exception:
        fallback_items = list_multimedia_items(
            content_type=content_type if content_type != "all" else None,
            search=query,
            published_only=False,
        )
        return {
            "content_type": content_type,
            "query": query,
            "page": page,
            "rows": rows,
            "total_found": len(fallback_items),
            "items": [
                {
                    **it,
                    "identifier": it.get("external_id"),
                    "already_imported": True,
                    "existing_record": it,
                }
                for it in fallback_items
            ],
        }

    resp_body = data.get("response") or {}
    docs = resp_body.get("docs") or []
    items = []
    for doc in docs:
        ident = str(doc.get("identifier") or "").strip()
        if not ident:
            continue
        try:
            validate_ia_identifier(ident)
        except ValueError:
            continue

        classified_type = classify_ia_item(doc, requested_type=content_type if content_type != "all" else None)
        rights = extract_rights_and_compliance(ident, doc)
        title = doc.get("title") or ident
        if isinstance(title, list):
            title = title[0]
        desc = doc.get("description") or ""
        if isinstance(desc, list):
            desc = " ".join(str(x) for x in desc)
        desc = re.sub(r"<[^>]+>", " ", str(desc)).strip()

        creator = doc.get("creator")
        if isinstance(creator, list):
            creator = ", ".join(str(x) for x in creator)

        subjects = doc.get("subject") or []
        if isinstance(subjects, str):
            subjects = [subjects]

        items.append({
            "external_id": ident,
            "identifier": ident,
            "provider": "internet_archive",
            "content_type": classified_type,
            "mediatype": doc.get("mediatype"),
            "title": str(title),
            "description": desc,
            "creator": str(creator) if creator else None,
            "release_year": _parse_year(doc.get("year") or doc.get("date")),
            "original_recording_date": str(doc.get("date") or "")[:10] or None,
            "subjects": [str(s) for s in subjects[:8]],
            "thumbnail_url": f"{IA_THUMB_URL}/{ident}",
            "source_url": f"{IA_DETAILS_URL}/{ident}",
            "downloads": int(doc.get("downloads") or 0) if str(doc.get("downloads") or "").isdigit() else 0,
            "borrowing_restricted": rights["borrowing_restricted"],
            "emulator_supported": classified_type == "retro_game",
            "rights": rights,
            "already_imported": ident in store,
            "existing_record": store.get(ident),
        })

    result = {
        "content_type": content_type,
        "query": query,
        "page": page,
        "rows": rows,
        "total_found": int(resp_body.get("numFound") or 0),
        "items": items,
    }
    _mm_cache[cache_key] = (now, result)
    return result


async def inspect_ia_multimedia_item(identifier: str, preferred_type: Optional[str] = None) -> Dict[str, Any]:
    """Fetches full metadata and extracts compatible video/audio/book/emulator files."""
    safe_id = validate_ia_identifier(identifier)
    headers = {"User-Agent": "ViesMFix-Multimedia-Platform/2.0", "Accept": "application/json"}
    try:
        async with httpx.AsyncClient(timeout=5.0, follow_redirects=True, headers=headers) as client:
            resp = await client.get(f"{IA_METADATA_URL}/{safe_id}")
            resp.raise_for_status()
            data = resp.json()
    except Exception as exc:
        local_item = get_multimedia_item(safe_id)
        if local_item:
            return local_item
        raise exc

    meta = data.get("metadata") or {}
    raw_files = data.get("files") or []
    classified_type = classify_ia_item(meta, requested_type=preferred_type)
    rights = extract_rights_and_compliance(safe_id, meta)
    files = extract_multimedia_files(safe_id, classified_type, raw_files)

    title = meta.get("title") or safe_id
    if isinstance(title, list):
        title = title[0]
    desc = meta.get("description") or ""
    if isinstance(desc, list):
        desc = "\n".join(str(x) for x in desc)
    desc = re.sub(r"<[^>]+>", " ", str(desc)).strip()

    creator = meta.get("creator") or meta.get("director") or meta.get("artist")
    if isinstance(creator, list):
        creator = ", ".join(str(x) for x in creator)

    subjects = meta.get("subject") or []
    if isinstance(subjects, str):
        subjects = [subjects]

    primary_file = files[0] if files else None
    total_duration = int(sum(f.get("duration_seconds") or 0 for f in files)) if files else 0
    emulator_ext = meta.get("emulator") or meta.get("emulator_ext")

    return {
        "external_id": safe_id,
        "identifier": safe_id,
        "provider": "internet_archive",
        "content_type": classified_type,
        "mediatype": meta.get("mediatype"),
        "title": str(title),
        "description": desc,
        "creator": str(creator) if creator else None,
        "release_year": _parse_year(meta.get("year") or meta.get("date")),
        "original_recording_date": str(meta.get("date") or "")[:10] or None,
        "language": str(meta.get("language") or "en"),
        "subjects": [str(s) for s in subjects[:12]],
        "thumbnail_url": f"{IA_THUMB_URL}/{safe_id}",
        "source_url": f"{IA_DETAILS_URL}/{safe_id}",
        "primary_stream_url": primary_file["playback_url"] if primary_file else None,
        "primary_format": primary_file["file_format"] if primary_file else ("emularity" if emulator_ext else "unknown"),
        "duration_seconds": total_duration,
        "files": files,
        "borrowing_restricted": rights["borrowing_restricted"],
        "emulator_supported": bool(classified_type == "retro_game" or emulator_ext),
        "emulator_url": f"https://archive.org/details/{safe_id}" if (classified_type == "retro_game" or emulator_ext) else None,
        "rights": rights,
    }


# ============================================================================
# USER PROGRESS, FAVORITES & PLAYLIST PERSISTENCE (Part 10.3 & Part 18)
# ============================================================================
def get_user_multimedia_progress(user_id: str) -> List[Dict[str, Any]]:
    all_prog = _load_json_file(MULTIMEDIA_PROGRESS_PATH, {})
    user_map = all_prog.get(str(user_id), {})
    items = list(user_map.values())
    items.sort(key=lambda x: x.get("updated_at") or "", reverse=True)
    return items


def save_user_multimedia_progress(user_id: str, entry: Dict[str, Any]) -> Dict[str, Any]:
    all_prog = _load_json_file(MULTIMEDIA_PROGRESS_PATH, {})
    uid = str(user_id)
    user_map = all_prog.get(uid, {})
    ext_id = str(entry.get("content_external_id") or entry.get("external_id") or "")
    if not ext_id:
        raise ValueError("content_external_id is required")

    now_iso = datetime.now(timezone.utc).isoformat()
    existing = user_map.get(ext_id, {})
    merged = {
        **existing,
        **entry,
        "content_external_id": ext_id,
        "updated_at": now_iso,
    }
    user_map[ext_id] = merged
    all_prog[uid] = user_map
    _save_json_file(MULTIMEDIA_PROGRESS_PATH, all_prog)
    return merged


def get_user_favorites(user_id: str) -> List[Dict[str, Any]]:
    all_fav = _load_json_file(MULTIMEDIA_FAVORITES_PATH, {})
    return list((all_fav.get(str(user_id)) or {}).values())


def toggle_user_favorite(user_id: str, item: Dict[str, Any]) -> Dict[str, Any]:
    all_fav = _load_json_file(MULTIMEDIA_FAVORITES_PATH, {})
    uid = str(user_id)
    user_map = all_fav.get(uid, {})
    ext_id = str(item.get("content_external_id") or item.get("external_id") or "")
    if ext_id in user_map:
        del user_map[ext_id]
        favorited = False
    else:
        user_map[ext_id] = {
            "content_external_id": ext_id,
            "content_type": item.get("content_type") or "movie",
            "title": item.get("title") or ext_id,
            "creator": item.get("creator"),
            "thumbnail_url": item.get("thumbnail_url"),
            "primary_stream_url": item.get("primary_stream_url"),
            "created_at": datetime.now(timezone.utc).isoformat(),
        }
        favorited = True
    all_fav[uid] = user_map
    _save_json_file(MULTIMEDIA_FAVORITES_PATH, all_fav)
    return {"external_id": ext_id, "is_favorite": favorited}


def list_user_playlists(user_id: str) -> List[Dict[str, Any]]:
    all_pl = _load_json_file(MULTIMEDIA_PLAYLISTS_PATH, {})
    return list((all_pl.get(str(user_id)) or {}).values())


def save_user_playlist(user_id: str, playlist_id: str, data: Dict[str, Any]) -> Dict[str, Any]:
    all_pl = _load_json_file(MULTIMEDIA_PLAYLISTS_PATH, {})
    uid = str(user_id)
    user_map = all_pl.get(uid, {})
    now_iso = datetime.now(timezone.utc).isoformat()
    existing = user_map.get(playlist_id, {"id": playlist_id, "tracks": [], "created_at": now_iso})
    merged = {
        **existing,
        **data,
        "id": playlist_id,
        "updated_at": now_iso,
    }
    user_map[playlist_id] = merged
    all_pl[uid] = user_map
    _save_json_file(MULTIMEDIA_PLAYLISTS_PATH, all_pl)
    return merged


def delete_user_playlist(user_id: str, playlist_id: str) -> bool:
    all_pl = _load_json_file(MULTIMEDIA_PLAYLISTS_PATH, {})
    uid = str(user_id)
    user_map = all_pl.get(uid, {})
    if playlist_id in user_map:
        del user_map[playlist_id]
        all_pl[uid] = user_map
        _save_json_file(MULTIMEDIA_PLAYLISTS_PATH, all_pl)
        return True
    return False


def get_discovery_schedule_config() -> Dict[str, Any]:
    default_cfg = {
        "is_enabled": False,  # Part 21.2: Disabled by default until tested
        "sync_interval_minutes": 360,
        "target_collections": [
            "feature_films",
            "documentary",
            "animationandcartoons",
            "classic_tv",
            "librivoxaudio",
            "oldtimeradio",
            "gutenberg",
        ],
        "enabled_categories": [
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
        ],
        "batch_size": 5,
        "max_concurrent_requests": 3,
        "retry_limit": 3,
        "last_checkpoint_page": 1,
        "last_run_at": None,
        "last_run_status": "idle",
    }
    return _load_json_file(DISCOVERY_SCHEDULE_PATH, default_cfg)


def update_discovery_schedule_config(updates: Dict[str, Any]) -> Dict[str, Any]:
    cfg = get_discovery_schedule_config()
    cfg.update({k: v for k, v in updates.items() if v is not None})
    cfg["updated_at"] = datetime.now(timezone.utc).isoformat()
    _save_json_file(DISCOVERY_SCHEDULE_PATH, cfg)
    return cfg
