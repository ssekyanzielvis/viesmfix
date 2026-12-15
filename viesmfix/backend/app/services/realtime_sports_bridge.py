"""Real-Time Public Soccer & Sports Bridge (ESPN Public API + TheSportsDB).

Bridges API-Football Free-Plan restrictions (which block current 2025/2026 dates
and seasons) with 100% real-time, zero-key live scores, today/yesterday/tomorrow
fixtures, full current-season league tables, match timeline events, starting XI
lineups, formations, and match statistics, normalized into the exact API-Football
V3 response schema and persisted to Supabase.
"""
from __future__ import annotations

import asyncio
from datetime import datetime, timedelta, timezone
import logging
import re
from typing import Any

import httpx

logger = logging.getLogger("RealtimeSportsBridge")

# Map ViesMFlix / API-Football League IDs -> ESPN league slugs & metadata
LEAGUE_ID_TO_ESPN: dict[int, dict[str, Any]] = {
    39:  {"slug": "eng.1",            "name": "Premier League",                "country": "England", "logo": "https://media.api-sports.io/football/leagues/39.png"},
    2:   {"slug": "uefa.champions",   "name": "UEFA Champions League",         "country": "World",   "logo": "https://media.api-sports.io/football/leagues/2.png"},
    140: {"slug": "esp.1",            "name": "La Liga",                       "country": "Spain",   "logo": "https://media.api-sports.io/football/leagues/140.png"},
    135: {"slug": "ita.1",            "name": "Serie A",                       "country": "Italy",   "logo": "https://media.api-sports.io/football/leagues/135.png"},
    78:  {"slug": "ger.1",            "name": "Bundesliga",                    "country": "Germany", "logo": "https://media.api-sports.io/football/leagues/78.png"},
    61:  {"slug": "fra.1",            "name": "Ligue 1",                       "country": "France",  "logo": "https://media.api-sports.io/football/leagues/61.png"},
    3:   {"slug": "uefa.europa",      "name": "UEFA Europa League",            "country": "World",   "logo": "https://media.api-sports.io/football/leagues/3.png"},
    848: {"slug": "uefa.europa.conf", "name": "UEFA Europa Conference League", "country": "World",   "logo": "https://media.api-sports.io/football/leagues/848.png"},
    12:  {"slug": "caf.champions",    "name": "CAF Champions League",          "country": "World",   "logo": "https://media.api-sports.io/football/leagues/12.png"},
    6:   {"slug": "caf.nations",      "name": "Africa Cup of Nations",         "country": "World",   "logo": "https://media.api-sports.io/football/leagues/6.png"},
    20:  {"slug": "caf.confed",       "name": "CAF Confederation Cup",         "country": "World",   "logo": "https://media.api-sports.io/football/leagues/20.png"},
    1:   {"slug": "fifa.world",       "name": "FIFA World Cup",                "country": "World",   "logo": "https://media.api-sports.io/football/leagues/1.png"},
    45:  {"slug": "eng.fa",           "name": "FA Cup",                        "country": "England", "logo": "https://media.api-sports.io/football/leagues/45.png"},
    585: {"slug": "uga.1",            "name": "Uganda Premier League",         "country": "Uganda",  "logo": "https://media.api-sports.io/football/leagues/585.png"},
}

ESPN_SLUG_TO_LEAGUE_ID: dict[str, int] = {
    v["slug"]: k for k, v in LEAGUE_ID_TO_ESPN.items()
}


def _infer_league_from_espn(ev: dict[str, Any], default_lid: int | None = None) -> dict[str, Any]:
    if default_lid and default_lid in LEAGUE_ID_TO_ESPN:
        meta = LEAGUE_ID_TO_ESPN[default_lid]
        return {
            "id": default_lid,
            "name": meta["name"],
            "country": meta["country"],
            "logo": meta["logo"],
            "season": 2025,
            "round": "Regular Season",
        }
    season_slug = str((ev.get("season") or {}).get("slug") or "").lower()
    comp = ((ev.get("competitions") or [{}])[0]) if isinstance(ev.get("competitions"), list) and ev.get("competitions") else {}
    notes = comp.get("notes") or []
    note_hdr = str((notes[0] if notes and isinstance(notes[0], dict) else {}).get("headline") or "")
    text_hint = f"{season_slug} {note_hdr}".lower()

    if "champions league" in text_hint or "uefa.champions" in text_hint:
        lid = 2
    elif "europa league" in text_hint:
        lid = 3
    elif "conference" in text_hint:
        lid = 848
    elif "premier league" in text_hint or "eng.1" in text_hint:
        lid = 39
    elif "laliga" in text_hint or "la liga" in text_hint or "esp.1" in text_hint:
        lid = 140
    elif "serie a" in text_hint or "ita.1" in text_hint:
        lid = 135
    elif "bundesliga" in text_hint or "ger.1" in text_hint:
        lid = 78
    elif "ligue 1" in text_hint or "fra.1" in text_hint:
        lid = 61
    elif "caf" in text_hint:
        lid = 12
    elif "africa" in text_hint or "afcon" in text_hint:
        lid = 6
    elif "fa cup" in text_hint:
        lid = 45
    else:
        lid = default_lid or 2

    meta = LEAGUE_ID_TO_ESPN.get(lid, LEAGUE_ID_TO_ESPN[2])
    return {
        "id": lid,
        "name": note_hdr if (note_hdr and len(note_hdr) < 42) else meta["name"],
        "country": meta["country"],
        "logo": meta["logo"],
        "season": 2025,
        "round": note_hdr or "Matchday",
    }


def _convert_espn_event_to_api_football(ev: dict[str, Any], default_lid: int | None = None) -> dict[str, Any] | None:
    try:
        raw_id = str(ev.get("id") or "").strip()
        if not raw_id.isdigit():
            return None
        fid = int(raw_id)
        comps = ev.get("competitions") or []
        comp = comps[0] if comps and isinstance(comps[0], dict) else {}
        competitors = comp.get("competitors") or []
        if len(competitors) < 2:
            return None

        home_c = next((c for c in competitors if c.get("homeAway") == "home"), competitors[0])
        away_c = next((c for c in competitors if c.get("homeAway") == "away"), competitors[1])
        home_t = home_c.get("team") or {}
        away_t = away_c.get("team") or {}

        status_obj = comp.get("status") or ev.get("status") or {}
        st_type = status_obj.get("type") or {}
        state = str(st_type.get("state") or "pre").lower()
        name_code = str(st_type.get("name") or "").upper()
        display_clock = str(status_obj.get("displayClock") or "")
        elapsed_num: int | None = None
        m = re.search(r"(\d+)", display_clock)
        if m:
            elapsed_num = int(m.group(1))

        if state == "in":
            if "HALFTIME" in name_code or display_clock.upper() == "HT":
                status_short = "HT"
                status_long = "Halftime"
            else:
                status_short = "2H" if (elapsed_num and elapsed_num > 45) else "1H"
                status_long = st_type.get("description") or "In Progress"
        elif state == "post":
            if "POSTPONED" in name_code:
                status_short = "PST"
                status_long = "Match Postponed"
            elif "CANCELED" in name_code or "CANCELLED" in name_code:
                status_short = "CANC"
                status_long = "Match Cancelled"
            else:
                status_short = "FT"
                status_long = "Match Finished"
        else:
            status_short = "NS"
            status_long = "Not Started"

        def _parse_score(c: dict[str, Any]) -> int | None:
            if state == "pre":
                return None
            val = c.get("score")
            if val is not None and str(val).isdigit():
                return int(val)
            try:
                return int(float(str(val)))
            except Exception:
                return 0

        h_goals = _parse_score(home_c)
        a_goals = _parse_score(away_c)

        venue_obj = comp.get("venue") or {}
        venue_addr = venue_obj.get("address") or {}
        league_info = _infer_league_from_espn(ev, default_lid)

        # Parse key details/events if embedded in competition.details
        events_list: list[dict[str, Any]] = []
        for det in (comp.get("details") or []):
            if not isinstance(det, dict):
                continue
            clock_val = (det.get("clock") or {}).get("displayValue") or ""
            cm = re.search(r"(\d+)", str(clock_val))
            minute = int(cm.group(1)) if cm else 0
            athletes = det.get("athletesInvolved") or []
            p_name = (athletes[0].get("displayName") if athletes and isinstance(athletes[0], dict) else "Player")
            a_name = (athletes[1].get("displayName") if len(athletes) > 1 and isinstance(athletes[1], dict) else None)
            det_team_id = (det.get("team") or {}).get("id")
            t_name = home_t.get("displayName") if str(det_team_id) == str(home_t.get("id")) else away_t.get("displayName")
            is_goal = bool(det.get("scoringPlay"))
            is_red = bool(det.get("redCard"))
            is_yellow = bool(det.get("yellowCard"))
            ev_type = "Goal" if is_goal else ("Card" if (is_red or is_yellow) else "subst")
            ev_detail = (
                "Penalty" if (is_goal and det.get("penaltyKick"))
                else ("Own Goal" if (is_goal and det.get("ownGoal"))
                      else ("Normal Goal" if is_goal
                            else ("Red Card" if is_red else ("Yellow Card" if is_yellow else "Match Event"))))
            )
            events_list.append({
                "time": {"elapsed": minute, "extra": None},
                "team": {"id": int(det_team_id) if str(det_team_id).isdigit() else 0, "name": t_name},
                "player": {"id": 0, "name": p_name},
                "assist": {"id": 0, "name": a_name},
                "type": ev_type,
                "detail": ev_detail,
            })

        raw_date = str(comp.get("date") or ev.get("date") or datetime.now(timezone.utc).isoformat())
        try:
            dt = datetime.fromisoformat(raw_date.replace("Z", "+00:00"))
            ts = int(dt.timestamp())
        except Exception:
            ts = int(datetime.now(timezone.utc).timestamp())

        ht_id = int(home_t["id"]) if str(home_t.get("id", "")).isdigit() else (fid * 10 + 1)
        at_id = int(away_t["id"]) if str(away_t.get("id", "")).isdigit() else (fid * 10 + 2)

        return {
            "fixture": {
                "id": fid,
                "referee": None,
                "timezone": "UTC",
                "date": raw_date,
                "timestamp": ts,
                "venue": {
                    "id": int(venue_obj["id"]) if str(venue_obj.get("id", "")).isdigit() else None,
                    "name": venue_obj.get("fullName") or "Stadium",
                    "city": venue_addr.get("city") or venue_addr.get("country"),
                },
                "status": {
                    "long": status_long,
                    "short": status_short,
                    "elapsed": elapsed_num,
                    "extra": None,
                },
            },
            "league": league_info,
            "teams": {
                "home": {
                    "id": ht_id,
                    "name": home_t.get("displayName") or home_t.get("name") or "Home Team",
                    "logo": home_t.get("logo") or "",
                    "winner": bool(home_c.get("winner")) if state == "post" else None,
                },
                "away": {
                    "id": at_id,
                    "name": away_t.get("displayName") or away_t.get("name") or "Away Team",
                    "logo": away_t.get("logo") or "",
                    "winner": bool(away_c.get("winner")) if state == "post" else None,
                },
            },
            "goals": {
                "home": h_goals,
                "away": a_goals,
            },
            "score": {
                "halftime": {"home": None, "away": None},
                "fulltime": {"home": h_goals if state == "post" else None, "away": a_goals if state == "post" else None},
                "extratime": {"home": None, "away": None},
                "penalty": {"home": None, "away": None},
            },
            "events": events_list,
        }
    except Exception as exc:
        logger.debug(f"ESPN event parse error: {exc}")
        return None


async def fetch_realtime_fixtures(
    *,
    target_date: str | None = None,
    league_id: int | None = None,
    live_only: bool = False,
) -> list[dict[str, Any]]:
    """Fetch real-time fixtures across global or specific competitions from ESPN public API."""
    date_param = None
    if target_date:
        clean = target_date.replace("-", "").strip()
        if len(clean) == 8 and clean.isdigit():
            date_param = clean

    slugs_to_fetch: list[tuple[str, int | None]] = []
    if league_id and league_id in LEAGUE_ID_TO_ESPN:
        slugs_to_fetch.append((LEAGUE_ID_TO_ESPN[league_id]["slug"], league_id))
    else:
        # Global scoreboard + top priority leagues so league metadata is exact
        slugs_to_fetch.extend([
            ("eng.1", 39),
            ("uefa.champions", 2),
            ("esp.1", 140),
            ("ita.1", 135),
            ("ger.1", 78),
            ("fra.1", 61),
            ("uefa.europa", 3),
            ("caf.champions", 12),
            ("all", None),
        ])

    params = {"dates": date_param} if date_param else {}
    by_fid: dict[int, dict[str, Any]] = {}

    async with httpx.AsyncClient(timeout=10.0) as client:
        async def _get_one(slug: str, lid: int | None) -> tuple[list[dict[str, Any]], int | None]:
            try:
                r = await client.get(
                    f"https://site.api.espn.com/apis/site/v2/sports/soccer/{slug}/scoreboard",
                    params=params,
                )
                if r.status_code == 200:
                    return (r.json().get("events") or []), lid
            except Exception:
                pass
            return [], lid

        results = await asyncio.gather(*[_get_one(s, l) for s, l in slugs_to_fetch])
        for events, lid in results:
            for ev in events:
                if not isinstance(ev, dict):
                    continue
                converted = _convert_espn_event_to_api_football(ev, default_lid=lid)
                if not converted:
                    continue
                fid = int(converted["fixture"]["id"])
                if fid not in by_fid:
                    by_fid[fid] = converted

    all_items = list(by_fid.values())
    if live_only:
        all_items = [
            it for it in all_items
            if (it.get("fixture", {}).get("status", {}).get("short") in {"1H", "HT", "2H", "ET", "P", "LIVE"})
        ]
    return all_items


async def fetch_realtime_standings(league_id: int) -> list[dict[str, Any]]:
    """Fetch real current-season league table from ESPN public standings API and format in API-Football schema."""
    meta = LEAGUE_ID_TO_ESPN.get(league_id)
    if not meta:
        return []
    slug = meta["slug"]
    try:
        async with httpx.AsyncClient(timeout=10.0) as client:
            r = await client.get(f"https://site.api.espn.com/apis/v2/sports/soccer/{slug}/standings")
            if r.status_code != 200:
                return []
            data = r.json()
            children = data.get("children") or []
            if not children and isinstance(data.get("standings"), dict):
                children = [data]

            all_groups: list[list[dict[str, Any]]] = []
            for child in children:
                entries = ((child.get("standings") or {}).get("entries")) or []
                if not entries:
                    continue
                table_rows: list[dict[str, Any]] = []
                for idx, entry in enumerate(entries, start=1):
                    team = entry.get("team") or {}
                    logos = team.get("logos") or []
                    logo_url = (logos[0].get("href") if logos and isinstance(logos[0], dict) else "") or ""
                    stats_map: dict[str, Any] = {}
                    for st in (entry.get("stats") or []):
                        if isinstance(st, dict) and st.get("name"):
                            stats_map[str(st["name"])] = st.get("value") if st.get("value") is not None else st.get("displayValue")

                    def _int_stat(key: str, default: int = 0) -> int:
                        val = stats_map.get(key)
                        if val is None:
                            return default
                        try:
                            return int(float(str(val)))
                        except Exception:
                            return default

                    rank = _int_stat("rank", idx)
                    played = _int_stat("gamesPlayed", 0)
                    wins = _int_stat("wins", 0)
                    ties = _int_stat("ties", 0)
                    losses = _int_stat("losses", 0)
                    gf = _int_stat("pointsFor", 0)
                    ga = _int_stat("pointsAgainst", 0)
                    gd = _int_stat("pointDifferential", gf - ga)
                    pts = _int_stat("points", wins * 3 + ties)
                    tid = int(team["id"]) if str(team.get("id", "")).isdigit() else idx

                    table_rows.append({
                        "rank": rank,
                        "team": {
                            "id": tid,
                            "name": team.get("displayName") or team.get("name") or f"Team {idx}",
                            "logo": logo_url,
                        },
                        "points": pts,
                        "goalsDiff": gd,
                        "group": child.get("name") or meta["name"],
                        "form": str(stats_map.get("overall") or ""),
                        "status": "same",
                        "description": (entry.get("note") or {}).get("description") if isinstance(entry.get("note"), dict) else None,
                        "all": {
                            "played": played,
                            "win": wins,
                            "draw": ties,
                            "lose": losses,
                            "goals": {"for": gf, "against": ga},
                        },
                    })
                table_rows.sort(key=lambda r: int(r.get("rank") or 999))
                if table_rows:
                    all_groups.append(table_rows)

            if not all_groups:
                return []

            return [
                {
                    "league": {
                        "id": league_id,
                        "name": meta["name"],
                        "country": meta["country"],
                        "logo": meta["logo"],
                        "season": 2025,
                        "standings": all_groups,
                    }
                }
            ]
    except Exception as exc:
        logger.debug(f"ESPN standings fetch error ({league_id}): {exc}")
        return []


async def fetch_realtime_match_summary(fixture_id: int) -> dict[str, Any]:
    """Fetch complete Match Centre (events, statistics, lineups) from ESPN summary API."""
    out: dict[str, Any] = {"events": [], "statistics": [], "lineups": []}
    try:
        async with httpx.AsyncClient(timeout=10.0) as client:
            r = await client.get(
                "https://site.api.espn.com/apis/site/v2/sports/soccer/all/summary",
                params={"event": str(fixture_id)},
            )
            if r.status_code != 200:
                return out
            data = r.json()

            # 1. Key Events / Commentary
            key_events = data.get("keyEvents") or []
            events_list: list[dict[str, Any]] = []
            for ke in key_events:
                if not isinstance(ke, dict):
                    continue
                clock_str = str((ke.get("clock") or {}).get("displayValue") or "")
                m = re.search(r"(\d+)", clock_str)
                minute = int(m.group(1)) if m else 0
                ev_type_raw = str((ke.get("type") or {}).get("text") or "Event")
                team_obj = ke.get("team") or {}
                participants = ke.get("participants") or []
                p_name = (
                    ((participants[0].get("athlete") or {}).get("displayName"))
                    if participants and isinstance(participants[0], dict)
                    else (ke.get("shortText") or ev_type_raw)
                )
                a_name = (
                    ((participants[1].get("athlete") or {}).get("displayName"))
                    if len(participants) > 1 and isinstance(participants[1], dict)
                    else None
                )
                ev_type = (
                    "Goal" if "goal" in ev_type_raw.lower()
                    else ("Card" if "card" in ev_type_raw.lower()
                          else ("subst" if "sub" in ev_type_raw.lower() else ev_type_raw))
                )
                events_list.append({
                    "time": {"elapsed": minute, "extra": None},
                    "team": {
                        "id": int(team_obj["id"]) if str(team_obj.get("id", "")).isdigit() else 0,
                        "name": team_obj.get("displayName") or "",
                    },
                    "player": {"id": 0, "name": p_name},
                    "assist": {"id": 0, "name": a_name},
                    "type": ev_type,
                    "detail": ev_type_raw,
                })
            out["events"] = events_list

            # 2. Match Statistics (boxscore.teams)
            box_teams = (data.get("boxscore") or {}).get("teams") or []
            if len(box_teams) >= 2:
                stats_out: list[dict[str, Any]] = []
                for bt in box_teams[:2]:
                    t_info = bt.get("team") or {}
                    t_stats = bt.get("statistics") or []
                    stats_out.append({
                        "team": {
                            "id": int(t_info["id"]) if str(t_info.get("id", "")).isdigit() else 0,
                            "name": t_info.get("displayName") or "Team",
                            "logo": t_info.get("logo") or "",
                        },
                        "statistics": [
                            {
                                "type": st.get("label") or st.get("name") or "Stat",
                                "value": st.get("displayValue") or st.get("value") or "0",
                            }
                            for st in t_stats
                            if isinstance(st, dict)
                        ],
                    })
                out["statistics"] = stats_out

            # 3. Starting Lineups & Substitutes (rosters)
            rosters = data.get("rosters") or []
            lineups_out: list[dict[str, Any]] = []
            for rst in rosters[:2]:
                if not isinstance(rst, dict):
                    continue
                t_info = rst.get("team") or {}
                formation = str(rst.get("formation") or "4-3-3")
                start_xi: list[dict[str, Any]] = []
                subs: list[dict[str, Any]] = []
                for p in (rst.get("roster") or []):
                    if not isinstance(p, dict):
                        continue
                    ath = p.get("athlete") or {}
                    pos = (p.get("position") or {}).get("abbreviation") or ""
                    jersey = p.get("jersey") or ""
                    entry = {
                        "player": {
                            "id": int(ath["id"]) if str(ath.get("id", "")).isdigit() else 0,
                            "name": ath.get("displayName") or "Player",
                            "number": int(jersey) if str(jersey).isdigit() else jersey,
                            "pos": pos,
                        }
                    }
                    if p.get("starter"):
                        start_xi.append(entry)
                    else:
                        subs.append(entry)
                if start_xi or subs:
                    lineups_out.append({
                        "team": {
                            "id": int(t_info["id"]) if str(t_info.get("id", "")).isdigit() else 0,
                            "name": t_info.get("displayName") or "Team",
                            "logo": t_info.get("logo") or "",
                        },
                        "formation": formation,
                        "startXI": start_xi,
                        "substitutes": subs,
                    })
            out["lineups"] = lineups_out
    except Exception as exc:
        logger.debug(f"ESPN summary fetch error ({fixture_id}): {exc}")
    return out
