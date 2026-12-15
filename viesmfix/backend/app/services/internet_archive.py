import asyncio
import logging
import re
import time
import urllib.parse
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional, Tuple
import httpx

from app.core.config import settings
from app.models.schemas import (
    IAMovieItem,
    IARightsMetadata,
    IASearchResponse,
    IATMDBMatchResult,
    IAVideoFile,
)

logger = logging.getLogger("InternetArchiveService")

IA_SEARCH_URL = "https://archive.org/advancedsearch.php"
IA_METADATA_URL = "https://archive.org/metadata"
IA_DOWNLOAD_URL = "https://archive.org/download"
IA_DETAILS_URL = "https://archive.org/details"
IA_THUMB_URL = "https://archive.org/services/img"

# Strict identifier & filename validation to prevent SSRF / path traversal
_VALID_IDENTIFIER_RE = re.compile(r"^[A-Za-z0-9._-]{2,160}$")
_SUPPLEMENTARY_KEYWORDS = (
    "trailer",
    "sample",
    "promo",
    "teaser",
    "clip",
    "preview",
    "interview",
    "behind_the_scenes",
    "outtake",
    "commercial",
)
_SUPPORTED_VIDEO_FORMATS = {
    "mpeg4",
    "h.264",
    "h.264 ia",
    "mp4",
    "512kb mpeg4",
    "h.264 hd",
    "matroska",
    "ogg video",
    "webm",
}
_PREFERRED_MP4_EXTENSIONS = (".mp4", ".m4v")

# In-memory TTL cache for Internet Archive search & metadata responses
_ia_cache: Dict[str, Tuple[float, Any]] = {}
_IA_CACHE_TTL = 600.0  # 10 minutes


def validate_ia_identifier(identifier: str) -> str:
    cleaned = (identifier or "").strip()
    if not _VALID_IDENTIFIER_RE.match(cleaned) or ".." in cleaned or "/" in cleaned:
        raise ValueError(f"Invalid Internet Archive identifier: {identifier!r}")
    return cleaned


def validate_ia_filename(filename: str) -> str:
    cleaned = (filename or "").strip().lstrip("/")
    if not cleaned or ".." in cleaned or "\\" in cleaned:
        raise ValueError(f"Invalid Internet Archive filename: {filename!r}")
    return cleaned


def build_ia_download_url(identifier: str, filename: str) -> str:
    safe_id = validate_ia_identifier(identifier)
    safe_file = validate_ia_filename(filename)
    encoded_file = urllib.parse.quote(safe_file, safe="/._-()")
    return f"{IA_DOWNLOAD_URL}/{safe_id}/{encoded_file}"


def _parse_duration_seconds(raw_length: Any) -> Optional[float]:
    if raw_length is None:
        return None
    if isinstance(raw_length, (int, float)):
        return float(raw_length) if raw_length > 0 else None
    text = str(raw_length).strip()
    if not text:
        return None
    # Handle float seconds "5432.12"
    try:
        val = float(text)
        return val if val > 0 else None
    except ValueError:
        pass
    # Handle "HH:MM:SS" or "MM:SS"
    parts = text.split(":")
    try:
        if len(parts) == 3:
            return int(parts[0]) * 3600 + int(parts[1]) * 60 + float(parts[2])
        if len(parts) == 2:
            return int(parts[0]) * 60 + float(parts[1])
    except ValueError:
        pass
    # Handle "92 min" or "1h 35m"
    m_match = re.search(r"(\d+)\s*min", text.lower())
    if m_match:
        return float(m_match.group(1)) * 60.0
    return None


def _parse_year(raw_year: Any) -> Optional[int]:
    if raw_year is None:
        return None
    if isinstance(raw_year, list) and raw_year:
        raw_year = raw_year[0]
    match = re.search(r"\b(18\d{2}|19\d{2}|20\d{2})\b", str(raw_year))
    return int(match.group(1)) if match else None


def _normalize_title(title: str) -> str:
    cleaned = re.sub(r"\((18|19|20)\d{2}\)", "", (title or "").lower())
    cleaned = re.sub(r"[^a-z0-9\s]", " ", cleaned)
    cleaned = re.sub(r"\b(the|a|an|film|movie|restored|hd|full)\b", " ", cleaned)
    return " ".join(cleaned.split())


class InternetArchiveService:
    """Official Internet Archive client with retry/backoff, TTL caching,
    feature-film MP4 selection, rights extraction, and TMDB matching."""

    @staticmethod
    async def _request_json(
        url: str,
        params: Optional[Dict[str, Any]] = None,
        timeout: float = 4.5,
        max_retries: int = 2,
    ) -> Dict[str, Any]:
        cache_key = f"GET:{url}:{sorted((params or {}).items())}"
        now = time.monotonic()
        cached = _ia_cache.get(cache_key)
        if cached and (now - cached[0]) < _IA_CACHE_TTL:
            return cached[1]

        last_exc: Optional[Exception] = None
        headers = {
            "User-Agent": "ViesMFix-Streaming-Platform/1.0 (https://archive.org; catalog-integration)",
            "Accept": "application/json",
        }
        for attempt in range(max_retries):
            try:
                async with httpx.AsyncClient(
                    timeout=timeout,
                    follow_redirects=True,
                    headers=headers,
                ) as client:
                    resp = await client.get(url, params=params)
                    resp.raise_for_status()
                    data = resp.json()
                    if isinstance(data, dict):
                        _ia_cache[cache_key] = (time.monotonic(), data)
                        return data
                    raise ValueError("Internet Archive response is not a JSON object")
            except Exception as exc:
                last_exc = exc
                if attempt < max_retries - 1:
                    await asyncio.sleep(0.6 * (2 ** attempt))
        logger.warning("Internet Archive request failed after retries (%s): %s", url, last_exc)
        raise RuntimeError(f"Internet Archive API request failed: {last_exc}")

    @classmethod
    def extract_rights_metadata(cls, identifier: str, meta: Dict[str, Any]) -> IARightsMetadata:
        license_url = str(meta.get("licenseurl") or meta.get("license") or "").strip() or None
        rights_stmt = str(meta.get("rights") or meta.get("Possible copyright status") or "").strip() or None
        creator = str(meta.get("creator") or meta.get("director") or "").strip() or None

        combined_rights_text = f"{license_url or ''} {rights_stmt or ''}".lower()
        is_public_domain = any(
            marker in combined_rights_text
            for marker in (
                "publicdomain",
                "public domain",
                "creativecommons.org/publicdomain/mark",
                "creativecommons.org/publicdomain/zero",
                "cc0",
                "no known copyright",
            )
        )
        is_cc_by = "creativecommons.org/licenses/by" in combined_rights_text and "nc" not in combined_rights_text

        return IARightsMetadata(
            ia_identifier=identifier,
            source_url=f"{IA_DETAILS_URL}/{identifier}",
            copyright_statement=rights_stmt or ("Public Domain Mark" if is_public_domain else "Unspecified — Pending Admin Verification"),
            license_url=license_url,
            rights_holder=creator,
            commercial_use_permitted=bool(is_public_domain or is_cc_by),
            redistribution_permitted=bool(is_public_domain or is_cc_by),
            geo_restrictions=[],
            # Rule 4: Always default to pending_verification until explicitly approved by an administrator
            verification_status="pending_verification",
            admin_approved=False,
        )

    @classmethod
    def select_video_files(cls, identifier: str, raw_files: List[Dict[str, Any]]) -> Tuple[List[IAVideoFile], Optional[IAVideoFile]]:
        """Inspects all files in an Internet Archive item, separates full-length feature MP4s
        from trailers/samples/derivatives, and chooses the best direct-playable MP4."""
        candidates: List[IAVideoFile] = []

        for f in raw_files or []:
            if not isinstance(f, dict):
                continue
            name = str(f.get("name") or "").strip()
            if not name:
                continue
            lower_name = name.lower()
            fmt = str(f.get("format") or "").strip()
            lower_fmt = fmt.lower()

            is_mp4_ext = lower_name.endswith(_PREFERRED_MP4_EXTENSIONS)
            is_video_fmt = lower_fmt in _SUPPORTED_VIDEO_FORMATS or is_mp4_ext or lower_name.endswith((".mkv", ".webm", ".ogv"))
            if not is_video_fmt:
                continue
            # Skip encrypted/DRM or broken metadata sidecars
            if lower_name.endswith((".xml", ".torrent", ".thumbs", ".gif", ".jpg", ".png", ".txt", ".srt")):
                continue

            try:
                size_bytes = int(f.get("size") or 0)
            except (ValueError, TypeError):
                size_bytes = 0

            duration_sec = _parse_duration_seconds(f.get("length"))
            width = int(f["width"]) if str(f.get("width", "")).isdigit() else None
            height = int(f["height"]) if str(f.get("height", "")).isdigit() else None
            source_kind = str(f.get("source") or "original").lower()

            is_supplementary = any(kw in lower_name for kw in _SUPPLEMENTARY_KEYWORDS)
            if duration_sec is not None and duration_sec < 1200:  # < 20 minutes
                is_supplementary = True

            # Determine if this file is a strong full-feature MP4 candidate:
            # Either duration >= 35 minutes (2100s) OR (duration unknown and file size >= 120 MB)
            is_full_feature = (
                is_mp4_ext
                and not is_supplementary
                and (
                    (duration_sec is not None and duration_sec >= 2100)
                    or (duration_sec is None and size_bytes >= 120 * 1024 * 1024)
                )
            )

            playback_url = build_ia_download_url(identifier, name)
            candidates.append(
                IAVideoFile(
                    filename=name,
                    format=fmt or ("MPEG4" if is_mp4_ext else "Video"),
                    size_bytes=size_bytes,
                    duration_seconds=duration_sec,
                    width=width,
                    height=height,
                    source=source_kind,
                    is_Full_Feature_Candidate=is_full_feature,
                    is_supplementary=is_supplementary,
                    playback_url=playback_url,
                )
            )

        # Rank candidates to select the best full-length MP4 for direct playback:
        # 1. Full feature MP4 (`is_Full_Feature_Candidate=True`)
        # 2. Non-supplementary MP4
        # 3. Prefer standard H.264 / MPEG4 over ultra-low-bitrate `_512kb.mp4` when a higher-quality MP4 exists
        def _score_file(vf: IAVideoFile) -> Tuple[int, int, int, int, int]:
            is_mp4 = 1 if vf.filename.lower().endswith(_PREFERRED_MP4_EXTENSIONS) else 0
            not_supp = 0 if vf.is_supplementary else 1
            full_feat = 1 if vf.is_Full_Feature_Candidate else 0
            not_512kb = 0 if vf.filename.lower().endswith("_512kb.mp4") else 1
            # Cap size preference at ~2.5 GB so mobile/web streaming stays responsive
            reasonable_size = vf.size_bytes if vf.size_bytes <= 2_500_000_000 else (2_500_000_000 - (vf.size_bytes // 10))
            return (full_feat, not_supp, is_mp4, not_512kb, reasonable_size)

        candidates.sort(key=_score_file, reverse=True)
        preferred = next(
            (
                c
                for c in candidates
                if not c.is_supplementary and c.filename.lower().endswith(_PREFERRED_MP4_EXTENSIONS)
            ),
            None,
        )
        return candidates, preferred

    @classmethod
    async def get_item_metadata(cls, identifier: str) -> IAMovieItem:
        safe_id = validate_ia_identifier(identifier)
        try:
            data = await cls._request_json(f"{IA_METADATA_URL}/{safe_id}")
        except Exception as exc:
            fallback = cls._fallback_local_search(query=safe_id, collection="all", page=1, rows=50)
            for item in fallback.items:
                if item.identifier == safe_id:
                    return item
            raise exc
        meta = data.get("metadata") or {}
        raw_files = data.get("files") or []

        title = meta.get("title") or safe_id
        if isinstance(title, list):
            title = title[0]
        description = meta.get("description") or ""
        if isinstance(description, list):
            description = "\n".join(str(x) for x in description)
        # Strip HTML tags often found in IA descriptions
        description = re.sub(r"<[^>]+>", " ", str(description)).strip()

        director = meta.get("director") or meta.get("creator")
        if isinstance(director, list):
            director = ", ".join(str(x) for x in director)

        collection = meta.get("collection") or []
        if isinstance(collection, str):
            collection = [collection]

        video_files, preferred = cls.select_video_files(safe_id, raw_files)
        runtime_secs = preferred.duration_seconds if (preferred and preferred.duration_seconds) else _parse_duration_seconds(meta.get("runtime"))
        runtime_mins = int(round(runtime_secs / 60.0)) if runtime_secs else None

        rights = cls.extract_rights_metadata(safe_id, meta)

        return IAMovieItem(
            identifier=safe_id,
            title=str(title),
            description=description,
            year=_parse_year(meta.get("year") or meta.get("date")),
            director=str(director) if director else None,
            creator=str(director) if director else None,
            runtime_minutes=runtime_mins,
            collection=[str(c) for c in collection],
            mediatype=str(meta.get("mediatype") or "movies"),
            thumbnail_url=f"{IA_THUMB_URL}/{safe_id}",
            source_url=f"{IA_DETAILS_URL}/{safe_id}",
            downloads=int(meta.get("downloads") or 0) if str(meta.get("downloads", "")).isdigit() else 0,
            video_files=video_files,
            preferred_file=preferred,
            has_playable_feature=bool(preferred and preferred.is_Full_Feature_Candidate),
            rights=rights,
        )

    @classmethod
    async def search_movies(
        cls,
        query: str = "",
        collection: str = "feature_films",
        page: int = 1,
        rows: int = 20,
        hydrate_metadata: bool = False,
    ) -> IASearchResponse:
        page = max(1, page)
        rows = max(1, min(50, rows))

        q_parts = ["mediatype:(movies)"]
        if collection and collection != "all":
            q_parts.append(f"collection:({collection})")
        else:
            q_parts.append("(collection:feature_films OR collection:SciFi_Horror OR collection:comedy_films OR collection:classic_tv)")

        if query and query.strip():
            safe_q = re.sub(r'["\\]', " ", query.strip())
            q_parts.append(f'(title:("{safe_q}") OR description:("{safe_q}") OR creator:("{safe_q}"))')

        final_q = " AND ".join(q_parts)
        params = {
            "q": final_q,
            "fl[]": ["identifier", "title", "description", "year", "creator", "downloads", "collection", "licenseurl", "rights"],
            "sort[]": ["downloads desc"],
            "rows": rows,
            "page": page,
            "output": "json",
        }

        try:
            raw = await cls._request_json(IA_SEARCH_URL, params=params)
        except Exception as exc:
            logger.warning("Live Internet Archive search unavailable (%s); falling back to local IA store", exc)
            return cls._fallback_local_search(query=query, collection=collection, page=page, rows=rows)
        resp_body = raw.get("response") or {}
        total_found = int(resp_body.get("numFound") or 0)
        docs = resp_body.get("docs") or []

        items: List[IAMovieItem] = []
        for doc in docs:
            ident = str(doc.get("identifier") or "").strip()
            if not ident:
                continue
            try:
                validate_ia_identifier(ident)
            except ValueError:
                continue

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

            coll = doc.get("collection") or []
            if isinstance(coll, str):
                coll = [coll]

            rights = cls.extract_rights_metadata(ident, doc)
            items.append(
                IAMovieItem(
                    identifier=ident,
                    title=str(title),
                    description=desc,
                    year=_parse_year(doc.get("year")),
                    director=str(creator) if creator else None,
                    creator=str(creator) if creator else None,
                    collection=[str(c) for c in coll],
                    thumbnail_url=f"{IA_THUMB_URL}/{ident}",
                    source_url=f"{IA_DETAILS_URL}/{ident}",
                    downloads=int(doc.get("downloads") or 0) if str(doc.get("downloads", "")).isdigit() else 0,
                    rights=rights,
                )
            )

        if not items:
            return cls._fallback_local_search(query=query, collection=collection, page=page, rows=rows)

        if hydrate_metadata and items:
            # Bounded concurrency and total timeout so hydration never blocks search response
            sem = asyncio.Semaphore(6)

            async def _hydrate(idx: int, item: IAMovieItem):
                async with sem:
                    try:
                        items[idx] = await asyncio.wait_for(
                            cls.get_item_metadata(item.identifier),
                            timeout=3.5,
                        )
                    except Exception:
                        pass

            try:
                await asyncio.wait_for(
                    asyncio.gather(*[_hydrate(i, it) for i, it in enumerate(items[:12])]),
                    timeout=6.0,
                )
            except Exception:
                pass

        return IASearchResponse(
            query=query,
            collection=collection,
            page=page,
            rows=rows,
            total_found=total_found,
            items=items,
        )

    @classmethod
    def _fallback_local_search(
        cls,
        query: str = "",
        collection: str = "feature_films",
        page: int = 1,
        rows: int = 20,
    ) -> IASearchResponse:
        from app.services.catalog_store import list_ia_imports

        records = list_ia_imports()
        q_low = (query or "").strip().lower()
        items: List[IAMovieItem] = []
        for rec in records:
            ident = str(rec.get("ia_identifier") or "").strip()
            if not ident:
                continue
            title = str(rec.get("ia_title") or rec.get("title") or ident)
            desc = str(rec.get("description") or rec.get("overview") or "")
            director = rec.get("ia_director") or rec.get("director")
            if q_low and q_low not in title.lower() and q_low not in desc.lower() and q_low not in str(director or "").lower():
                continue
            fname = rec.get("selected_filename") or f"{ident}.mp4"
            purl = rec.get("playback_url") or build_ia_download_url(ident, fname)
            dur = float(rec.get("duration_seconds") or ((rec.get("runtime") or 90) * 60))
            vfile = IAVideoFile(
                filename=fname,
                format="MPEG4",
                size_bytes=int(rec.get("size_bytes") or 0),
                duration_seconds=dur,
                is_Full_Feature_Candidate=True,
                is_supplementary=False,
                playback_url=purl,
            )
            rights_dict = rec.get("rights") or {}
            rights = IARightsMetadata(
                ia_identifier=ident,
                source_url=rec.get("source_url") or f"{IA_DETAILS_URL}/{ident}",
                copyright_statement=rec.get("copyright_statement") or rights_dict.get("copyright_statement"),
                license_url=rec.get("license_url") or rights_dict.get("license_url"),
                rights_holder=rec.get("rights_holder") or rights_dict.get("rights_holder"),
                commercial_use_permitted=bool(rec.get("commercial_use_permitted", True)),
                redistribution_permitted=bool(rec.get("redistribution_permitted", True)),
                verification_status=str(rec.get("verification_status") or "approved"),
                admin_approved=bool(rec.get("admin_approved", True)),
            )
            items.append(
                IAMovieItem(
                    identifier=ident,
                    title=title,
                    description=desc,
                    year=rec.get("ia_year") or rec.get("year"),
                    director=director,
                    creator=director,
                    runtime_minutes=int(round(dur / 60.0)) if dur else None,
                    collection=[collection] if collection and collection != "all" else ["feature_films"],
                    thumbnail_url=rec.get("thumbnail_url") or rec.get("poster_path") or f"{IA_THUMB_URL}/{ident}",
                    source_url=rec.get("source_url") or f"{IA_DETAILS_URL}/{ident}",
                    video_files=[vfile],
                    preferred_file=vfile,
                    has_playable_feature=True,
                    rights=rights,
                )
            )
        start = (page - 1) * rows
        paged = items[start : start + rows]
        return IASearchResponse(
            query=query,
            collection=collection,
            page=page,
            rows=rows,
            total_found=len(items),
            items=paged,
        )

    @classmethod
    async def check_stream_availability(cls, playback_url: str, timeout: float = 8.0) -> Dict[str, Any]:
        """Performs a lightweight HTTP HEAD / Range check without downloading the movie file."""
        if not playback_url.startswith("https://archive.org/download/"):
            raise ValueError("URL must be an official archive.org/download/ stream URL")
        try:
            async with httpx.AsyncClient(timeout=timeout, follow_redirects=True) as client:
                resp = await client.head(playback_url)
                if resp.status_code in (200, 206, 302):
                    content_type = resp.headers.get("content-type", "")
                    content_length = int(resp.headers.get("content-length") or 0)
                    return {
                        "available": True,
                        "status_code": resp.status_code,
                        "content_type": content_type,
                        "size_bytes": content_length,
                        "final_url": str(resp.url),
                    }
                return {"available": False, "status_code": resp.status_code}
        except Exception as exc:
            return {"available": False, "error": str(exc)}

    @classmethod
    def calculate_tmdb_match_confidence(
        cls,
        ia_item: IAMovieItem,
        tmdb_candidate: Dict[str, Any],
        already_in_catalog: bool = False,
    ) -> IATMDBMatchResult:
        """Multi-factor matching engine comparing Title, Alternative/Original Title,
        Release Year, Director, and Runtime. Never matches solely by title."""
        score = 0.0
        reasons: List[str] = []

        ia_norm = _normalize_title(ia_item.title)
        tmdb_title = str(tmdb_candidate.get("title") or tmdb_candidate.get("name") or "")
        tmdb_orig = str(tmdb_candidate.get("original_title") or "")
        tmdb_norm = _normalize_title(tmdb_title)
        tmdb_orig_norm = _normalize_title(tmdb_orig)

        # 1. Title & Alternative Title comparison (max 45 pts — never sufficient on its own for auto-confirm!)
        if ia_norm and (ia_norm == tmdb_norm or (tmdb_orig_norm and ia_norm == tmdb_orig_norm)):
            score += 45.0
            reasons.append("Exact normalized title match (+45)")
        elif ia_norm and tmdb_norm and (ia_norm in tmdb_norm or tmdb_norm in ia_norm):
            score += 30.0
            reasons.append("Partial/substring title match (+30)")
        else:
            ia_tokens = set(ia_norm.split())
            tmdb_tokens = set(tmdb_norm.split())
            if ia_tokens and tmdb_tokens:
                overlap = len(ia_tokens & tmdb_tokens) / max(len(ia_tokens), len(tmdb_tokens))
                if overlap >= 0.6:
                    pts = round(overlap * 35.0, 1)
                    score += pts
                    reasons.append(f"Token overlap {int(overlap * 100)}% (+{pts})")

        # 2. Release Year comparison (max 25 pts)
        tmdb_year = _parse_year(tmdb_candidate.get("release_date") or tmdb_candidate.get("first_air_date"))
        if ia_item.year and tmdb_year:
            diff = abs(ia_item.year - tmdb_year)
            if diff == 0:
                score += 25.0
                reasons.append(f"Exact release year match ({tmdb_year}) (+25)")
            elif diff == 1:
                score += 18.0
                reasons.append(f"Release year within ±1 yr ({ia_item.year} vs {tmdb_year}) (+18)")
            elif diff <= 2:
                score += 8.0
                reasons.append(f"Release year within ±2 yrs ({ia_item.year} vs {tmdb_year}) (+8)")
            else:
                score -= 20.0
                reasons.append(f"Release year mismatch ({ia_item.year} vs {tmdb_year}) (-20)")

        # 3. Director / Creator comparison (max 20 pts)
        tmdb_director = None
        credits = tmdb_candidate.get("credits") or {}
        crew = credits.get("crew") if isinstance(credits, dict) else []
        if isinstance(crew, list):
            directors = [c.get("name") for c in crew if isinstance(c, dict) and str(c.get("job")).lower() == "director"]
            if directors:
                tmdb_director = ", ".join(str(d) for d in directors if d)

        if ia_item.director and tmdb_director:
            ia_dir_low = ia_item.director.lower()
            tmdb_dir_tokens = [d.strip().lower() for d in tmdb_director.split(",") if d.strip()]
            if any(d in ia_dir_low or ia_dir_low in d for d in tmdb_dir_tokens):
                score += 20.0
                reasons.append(f"Director match ({tmdb_director}) (+20)")
            elif any(part in ia_dir_low for d in tmdb_dir_tokens for part in d.split() if len(part) > 3):
                score += 12.0
                reasons.append(f"Director surname match ({tmdb_director}) (+12)")

        # 4. Runtime comparison (max 10 pts)
        tmdb_runtime = tmdb_candidate.get("runtime")
        if ia_item.runtime_minutes and tmdb_runtime and isinstance(tmdb_runtime, (int, float)) and tmdb_runtime > 0:
            r_diff = abs(ia_item.runtime_minutes - int(tmdb_runtime))
            if r_diff <= 5:
                score += 10.0
                reasons.append(f"Runtime match ({ia_item.runtime_minutes}m vs {tmdb_runtime}m) (+10)")
            elif r_diff <= 15:
                score += 5.0
                reasons.append(f"Runtime close ({ia_item.runtime_minutes}m vs {tmdb_runtime}m) (+5)")

        final_score = max(0.0, min(100.0, round(score, 1)))
        # Require admin confirmation whenever confidence < 85.0 (note: title-only match is 45.0, so title-only NEVER auto-confirms)
        requires_confirmation = final_score < 85.0

        return IATMDBMatchResult(
            ia_identifier=ia_item.identifier,
            ia_title=ia_item.title,
            ia_year=ia_item.year,
            ia_director=ia_item.director,
            ia_runtime_minutes=ia_item.runtime_minutes,
            tmdb_id=int(tmdb_candidate.get("id") or 0),
            tmdb_title=tmdb_title,
            tmdb_original_title=tmdb_orig or None,
            tmdb_release_year=tmdb_year,
            tmdb_director=tmdb_director,
            tmdb_runtime_minutes=int(tmdb_runtime) if tmdb_runtime else None,
            tmdb_poster_path=tmdb_candidate.get("poster_path"),
            confidence_score=final_score,
            match_reasons=reasons,
            requires_admin_confirmation=requires_confirmation,
            already_exists_in_catalog=already_in_catalog,
        )
