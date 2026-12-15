"""Real-Time Multi-Source Movies & TV, Global, Regional (Africa/Uganda), Sports,
Tech, Business, Entertainment & Science News API Router for ViesMFlix.

Combines:
1. Configured NewsAPI.org (`NEWS_API_KEY`) `/v2/top-headlines` & `/v2/everything`
2. Real-time Cinema / Movie / TV RSS feeds (Variety, The Hollywood Reporter, Collider, BBC Entertainment & Arts)
3. Real-time ESPN Public Sports News API (`site.api.espn.com/apis/site/v2/sports/soccer/.../news`)
4. Real-time BBC News / Al Jazeera RSS feeds (World, Africa, Business, Technology, Entertainment, Science, Health)
"""
from __future__ import annotations

import asyncio
from datetime import datetime, timezone
from email.utils import parsedate_to_datetime
import html
import os
import re
import time
from typing import Any, Optional
import xml.etree.ElementTree as ET

from fastapi import APIRouter, Query
import httpx

router = APIRouter(prefix="/news", tags=["news"])

_NEWS_CACHE: dict[str, tuple[float, list[dict[str, Any]]]] = {}
_NEWS_CACHE_TTL = 300.0  # 5 minutes
_TAG_RE = re.compile(r"<[^>]+>")

# Public RSS feeds for zero-key multi-category resilience (including Movies & TV)
_RSS_FEEDS: dict[str, list[tuple[str, str]]] = {
    "movies": [
        ("Variety Film", "https://variety.com/v/film/feed/"),
        ("The Hollywood Reporter", "https://www.hollywoodreporter.com/c/movies/feed/"),
        ("Collider", "https://collider.com/feed/"),
        ("BBC Entertainment & Arts", "https://feeds.bbci.co.uk/news/entertainment_and_arts/rss.xml"),
    ],
    "entertainment": [
        ("Variety", "https://variety.com/feed/"),
        ("The Hollywood Reporter", "https://www.hollywoodreporter.com/feed/"),
        ("BBC Entertainment & Arts", "https://feeds.bbci.co.uk/news/entertainment_and_arts/rss.xml"),
    ],
    "all": [
        ("BBC World News", "https://feeds.bbci.co.uk/news/world/rss.xml"),
        ("Al Jazeera English", "https://www.aljazeera.com/xml/rss/all.xml"),
        ("BBC Africa", "https://feeds.bbci.co.uk/news/world/africa/rss.xml"),
        ("Variety Film", "https://variety.com/v/film/feed/"),
    ],
    "general": [
        ("BBC World News", "https://feeds.bbci.co.uk/news/world/rss.xml"),
        ("Al Jazeera English", "https://www.aljazeera.com/xml/rss/all.xml"),
        ("BBC Africa", "https://feeds.bbci.co.uk/news/world/africa/rss.xml"),
    ],
    "world": [
        ("BBC World News", "https://feeds.bbci.co.uk/news/world/rss.xml"),
        ("Al Jazeera English", "https://www.aljazeera.com/xml/rss/all.xml"),
    ],
    "africa": [
        ("BBC Africa", "https://feeds.bbci.co.uk/news/world/africa/rss.xml"),
        ("Al Jazeera English", "https://www.aljazeera.com/xml/rss/all.xml"),
    ],
    "business": [
        ("BBC Business", "https://feeds.bbci.co.uk/news/business/rss.xml"),
    ],
    "technology": [
        ("BBC Technology", "https://feeds.bbci.co.uk/news/technology/rss.xml"),
    ],
    "science": [
        ("BBC Science & Environment", "https://feeds.bbci.co.uk/news/science_and_environment/rss.xml"),
    ],
    "health": [
        ("BBC Health", "https://feeds.bbci.co.uk/news/health/rss.xml"),
    ],
    "sports": [
        ("BBC Sport", "https://feeds.bbci.co.uk/sport/rss.xml"),
    ],
}

_CATEGORY_FALLBACK_IMAGES: dict[str, str] = {
    "movies": "https://images.unsplash.com/photo-1536440136628-849c177e76a1?w=800&q=80",
    "entertainment": "https://images.unsplash.com/photo-1489599849927-2ee91cede3ba?w=800&q=80",
    "sports": "https://images.unsplash.com/photo-1522778119026-d647f0596c20?w=800&q=80",
    "technology": "https://images.unsplash.com/photo-1518770660439-4636190af475?w=800&q=80",
}


def _clean_text(raw: str | None) -> str:
    if not raw:
        return ""
    stripped = _TAG_RE.sub(" ", raw)
    return " ".join(html.unescape(stripped).split()).strip()


def _normalize_date(raw_date: str | None) -> str:
    if not raw_date or not raw_date.strip():
        return datetime.now(timezone.utc).isoformat()
    text = raw_date.strip()
    try:
        dt = datetime.fromisoformat(text.replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt.astimezone(timezone.utc).isoformat()
    except Exception:
        pass
    try:
        dt = parsedate_to_datetime(text)
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt.astimezone(timezone.utc).isoformat()
    except Exception:
        return datetime.now(timezone.utc).isoformat()


async def _fetch_rss_articles(
    client: httpx.AsyncClient,
    source_name: str,
    rss_url: str,
    category: str,
) -> list[dict[str, Any]]:
    articles: list[dict[str, Any]] = []
    fallback_img = _CATEGORY_FALLBACK_IMAGES.get(
        category,
        "https://images.unsplash.com/photo-1495020689067-958852a7765e?w=800&q=80",
    )
    try:
        r = await client.get(
            rss_url,
            timeout=8.0,
            follow_redirects=True,
            headers={"User-Agent": "ViesMFlix-NewsBot/1.0 (+https://viesmfix.com)"},
        )
        if r.status_code != 200:
            return []
        root = ET.fromstring(r.text)
        channel = root.find("channel")
        items = channel.findall("item") if channel is not None else root.findall(".//item")
        for it in items[:20]:
            title = _clean_text(it.findtext("title"))
            desc = _clean_text(it.findtext("description"))
            link = (it.findtext("link") or "").strip()
            pub_date = _normalize_date(it.findtext("pubDate"))
            author = _clean_text(it.findtext("{http://purl.org/dc/elements/1.1/}creator")) or source_name
            img_url = ""
            for child in it:
                tag_l = child.tag.lower()
                if "thumbnail" in tag_l or "content" in tag_l or "enclosure" in tag_l:
                    u = child.attrib.get("url")
                    if u and u.startswith("http"):
                        img_url = u
                        break
            if not img_url:
                raw_desc = it.findtext("description") or ""
                m = re.search(r'<img[^>]+src=["\'](https?://[^"\']+)["\']', raw_desc, re.IGNORECASE)
                if m:
                    img_url = m.group(1)
            if not title:
                continue
            articles.append({
                "source": {"id": source_name.lower().replace(" ", "_"), "name": source_name},
                "author": author,
                "title": title,
                "description": desc,
                "url": link or rss_url,
                "urlToImage": img_url or fallback_img,
                "publishedAt": pub_date,
                "content": desc,
                "category": category,
            })
    except Exception:
        pass
    return articles


async def _fetch_espn_sports_news(client: httpx.AsyncClient) -> list[dict[str, Any]]:
    articles: list[dict[str, Any]] = []
    for slug in ("eng.1", "uefa.champions", "esp.1"):
        try:
            r = await client.get(f"https://site.api.espn.com/apis/site/v2/sports/soccer/{slug}/news", timeout=8.0)
            if r.status_code == 200:
                for item in (r.json().get("articles") or [])[:12]:
                    images = item.get("images") or []
                    img_url = (images[0].get("url") if images and isinstance(images[0], dict) else "") or ""
                    links = ((item.get("links") or {}).get("web") or {}).get("href") or ""
                    articles.append({
                        "source": {"id": "espn", "name": "ESPN Football"},
                        "author": item.get("byline") or "ESPN Desk",
                        "title": item.get("headline") or "Sports Update",
                        "description": item.get("description") or "",
                        "url": links,
                        "urlToImage": img_url or _CATEGORY_FALLBACK_IMAGES["sports"],
                        "publishedAt": _normalize_date(item.get("published")),
                        "content": item.get("description") or "",
                        "category": "sports",
                    })
        except Exception:
            pass
    return articles


async def _fetch_newsapi_articles(
    client: httpx.AsyncClient,
    category: str | None,
    query: str | None,
    country: str,
    page: int,
    page_size: int,
    from_date: str | None = None,
    to_date: str | None = None,
    sort_by: str = "publishedAt",
) -> list[dict[str, Any]]:
    news_api_key = (os.getenv("NEWS_API_KEY") or "").strip()
    if not news_api_key or news_api_key in {"your_news_api_key_here", "mock"}:
        return []
    try:
        cat_norm = (category or "all").lower().strip()
        fallback_img = _CATEGORY_FALLBACK_IMAGES.get(
            cat_norm,
            "https://images.unsplash.com/photo-1495020689067-958852a7765e?w=800&q=80",
        )
        if query and query.strip():
            params: dict[str, Any] = {
                "apiKey": news_api_key,
                "q": query.strip(),
                "language": "en",
                "sortBy": sort_by or "publishedAt",
                "page": page,
                "pageSize": page_size,
            }
            if from_date:
                params["from"] = from_date
            if to_date:
                params["to"] = to_date
            r = await client.get("https://newsapi.org/v2/everything", params=params, timeout=8.0)
        elif cat_norm == "movies":
            r = await client.get(
                "https://newsapi.org/v2/everything",
                params={
                    "apiKey": news_api_key,
                    "q": 'movies OR cinema OR "box office" OR "TV series" OR Netflix OR Hollywood OR trailer',
                    "language": "en",
                    "sortBy": "publishedAt",
                    "page": page,
                    "pageSize": page_size,
                },
                timeout=8.0,
            )
        elif cat_norm in {"africa", "uganda"}:
            r = await client.get(
                "https://newsapi.org/v2/everything",
                params={
                    "apiKey": news_api_key,
                    "q": "Uganda OR East Africa OR Africa",
                    "language": "en",
                    "sortBy": "publishedAt",
                    "page": page,
                    "pageSize": page_size,
                },
                timeout=8.0,
            )
        else:
            params = {
                "apiKey": news_api_key,
                "country": country or "us",
                "page": page,
                "pageSize": page_size,
            }
            if cat_norm not in {"all", "world", ""}:
                params["category"] = "general" if cat_norm == "world" else cat_norm
            r = await client.get("https://newsapi.org/v2/top-headlines", params=params, timeout=8.0)

        if r.status_code == 200:
            raw_list = r.json().get("articles") or []
            out: list[dict[str, Any]] = []
            for a in raw_list:
                if not isinstance(a, dict):
                    continue
                title = str(a.get("title") or "").strip()
                if not title or title == "[Removed]":
                    continue
                src = a.get("source")
                if not isinstance(src, dict):
                    src = {"id": "newsapi", "name": "News Desk"}
                out.append({
                    **a,
                    "source": {"id": src.get("id"), "name": src.get("name") or "News Desk"},
                    "urlToImage": a.get("urlToImage") or fallback_img,
                    "publishedAt": _normalize_date(a.get("publishedAt")),
                    "category": cat_norm,
                })
            return out
    except Exception:
        pass
    return []


async def _gather_articles(
    *,
    cat_key: str,
    q: Optional[str],
    country: str,
    page: int,
    page_size: int,
    from_date: Optional[str] = None,
    to_date: Optional[str] = None,
    sort_by: str = "publishedAt",
) -> list[dict[str, Any]]:
    articles: list[dict[str, Any]] = []
    async with httpx.AsyncClient() as client:
        tasks = [
            _fetch_newsapi_articles(
                client,
                cat_key,
                q,
                country,
                page,
                page_size,
                from_date=from_date,
                to_date=to_date,
                sort_by=sort_by,
            ),
        ]
        if cat_key in {"all", "sports"}:
            tasks.append(_fetch_espn_sports_news(client))

        rss_list = _RSS_FEEDS.get(cat_key, _RSS_FEEDS["all"])
        if q and q.strip():
            # When searching, also scan movies + world feeds in case NewsAPI rate-limits
            rss_list = list({*rss_list, *_RSS_FEEDS["movies"], *_RSS_FEEDS["general"]})
        for src_name, rss_url in rss_list:
            tasks.append(_fetch_rss_articles(client, src_name, rss_url, cat_key))

        batches = await asyncio.gather(*tasks, return_exceptions=True)
        seen_titles: set[str] = set()
        for b in batches:
            if not isinstance(b, list):
                continue
            for item in b:
                if not isinstance(item, dict):
                    continue
                t_norm = str(item.get("title") or "").strip().lower()
                if not t_norm or t_norm in seen_titles:
                    continue
                if q and q.strip():
                    ql = q.strip().lower()
                    haystack = f"{t_norm} {str(item.get('description') or '').lower()}"
                    if ql not in haystack:
                        continue
                seen_titles.add(t_norm)
                articles.append(item)

    articles.sort(key=lambda a: str(a.get("publishedAt") or ""), reverse=True)
    return articles


@router.get("/top-headlines")
async def get_top_headlines(
    category: Optional[str] = None,
    q: Optional[str] = None,
    country: Optional[str] = "us",
    page: int = 1,
    page_size: int = Query(30, alias="pageSize"),
) -> dict[str, Any]:
    cat_key = (category or "all").lower().strip()
    cache_key = f"headlines:{cat_key}:{(q or '').strip().lower()}:{country or 'us'}"
    now_mono = time.monotonic()
    cached = _NEWS_CACHE.get(cache_key)
    if cached and (now_mono - cached[0]) < _NEWS_CACHE_TTL:
        full_list = cached[1]
    else:
        full_list = await _gather_articles(
            cat_key=cat_key,
            q=q,
            country=country or "us",
            page=1,
            page_size=max(page_size, 40),
        )
        if full_list:
            _NEWS_CACHE[cache_key] = (now_mono, full_list)

    start = max(0, (page - 1) * page_size)
    sliced = full_list[start : start + page_size]
    return {
        "status": "ok",
        "totalResults": len(full_list),
        "articles": sliced,
    }


@router.get("/search")
async def search_news(
    q: str = Query(..., min_length=1),
    from_date: Optional[str] = Query(None, alias="from"),
    to_date: Optional[str] = Query(None, alias="to"),
    sort_by: str = Query("publishedAt", alias="sortBy"),
    page: int = 1,
    page_size: int = Query(20, alias="pageSize"),
) -> dict[str, Any]:
    cache_key = f"search:{q.strip().lower()}:{from_date}:{to_date}:{sort_by}"
    now_mono = time.monotonic()
    cached = _NEWS_CACHE.get(cache_key)
    if cached and (now_mono - cached[0]) < _NEWS_CACHE_TTL:
        full_list = cached[1]
    else:
        full_list = await _gather_articles(
            cat_key="all",
            q=q.strip(),
            country="us",
            page=page,
            page_size=max(page_size, 30),
            from_date=from_date,
            to_date=to_date,
            sort_by=sort_by,
        )
        if full_list:
            _NEWS_CACHE[cache_key] = (now_mono, full_list)

    start = max(0, (page - 1) * page_size)
    sliced = full_list[start : start + page_size]
    return {
        "status": "ok",
        "totalResults": len(full_list),
        "articles": sliced,
    }


@router.get("/sources")
async def get_news_sources(
    category: Optional[str] = None,
    language: Optional[str] = "en",
    country: Optional[str] = None,
) -> dict[str, Any]:
    cat_key = (category or "all").lower().strip()
    feeds = _RSS_FEEDS.get(cat_key, _RSS_FEEDS["all"])
    sources = [
        {
            "id": name.lower().replace(" ", "_"),
            "name": name,
            "description": f"Live {cat_key.title()} coverage from {name}",
            "url": url,
            "category": cat_key,
            "language": language or "en",
            "country": country or "us",
        }
        for name, url in feeds
    ]
    return {"status": "ok", "sources": sources}
