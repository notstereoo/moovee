#!/usr/bin/env python3
"""Собирает редакционные подборки (CineBoard/Resources/curated.json) из каталога TMDB.

Ключ берётся из Config/Secrets.xcconfig и никуда не печатается. Запуск: python3 scripts/build_curated.py
Списки фиксируются в файле, поэтому подборки одинаковы у всех и работают без сети.
"""
import json, os, re, sys, time, urllib.parse, urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
key = re.search(r"TMDB_API_KEY\s*=\s*(\S+)", open(os.path.join(ROOT, "Config/Secrets.xcconfig")).read()).group(1)

def get(path, **params):
    params["language"] = "en-US"
    headers = {"Accept": "application/json"}
    if key.startswith("eyJ"):
        headers["Authorization"] = "Bearer " + key
    else:
        params["api_key"] = key
    url = "https://api.themoviedb.org/3" + path + "?" + urllib.parse.urlencode(params)
    for attempt in range(4):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=20) as r:
                return json.load(r)
        except Exception as e:
            if attempt == 3: raise
            time.sleep(1.5)

# (id, kind, title, description, theme, count, discover params)
M, T = "movie", "tv"
DEFS = [
    ("movie-top", M, "Top 10 films of all time", "The best-reviewed films in history, chosen by millions of votes. If you only watch ten movies, make it these.", "gold", 10, dict(sort_by="vote_average.desc", **{"vote_count.gte": 8000})),
    ("movie-popular", M, "Most popular right now", "What everyone is watching this week. Start here if you want to join the conversation.", "sunset", 10, dict(sort_by="popularity.desc")),
    ("movie-horror", M, "Top 10 horror", "The scariest, smartest and most influential horror films ever made. Lights off is optional, nerves are not.", "violet", 10, dict(with_genres="27", sort_by="vote_average.desc", **{"vote_count.gte": 3000})),
    ("movie-scifi", M, "Sci-fi essentials", "Other worlds, big ideas and unforgettable machines. The science-fiction films everybody should see.", "lagoon", 10, dict(with_genres="878", sort_by="vote_average.desc", **{"vote_count.gte": 6000})),
    ("movie-comedy", M, "Comedy favourites", "Films that are funny the first time and even funnier the fifth.", "lime", 10, dict(with_genres="35", sort_by="vote_average.desc", **{"vote_count.gte": 5000})),
    ("movie-thriller", M, "Gripping thrillers", "Tension from the first scene to the last. Do not check your phone halfway through.", "ember", 10, dict(with_genres="53", sort_by="vote_average.desc", **{"vote_count.gte": 6000})),
    ("movie-animation", M, "Animation for all ages", "Hand-drawn and digital worlds for every age. Proof that animation is cinema.", "rose", 10, dict(with_genres="16", sort_by="vote_average.desc", **{"vote_count.gte": 4000})),
    ("movie-romance", M, "Romance for a rainy night", "Love stories that last longer than the credits.", "peach", 8, dict(with_genres="10749", sort_by="vote_average.desc", **{"vote_count.gte": 4000})),
    ("movie-drama", M, "Powerful dramas", "Films that stay with you for days. Bring tissues and time to think.", "indigo", 10, dict(with_genres="18", sort_by="vote_average.desc", **{"vote_count.gte": 10000})),
    ("movie-crime", M, "Crime and heists", "Clever plans, bad decisions and unforgettable villains.", "forest", 10, dict(with_genres="80", sort_by="vote_average.desc", **{"vote_count.gte": 6000})),
    ("movie-war", M, "War cinema", "Courage and cost. Films that show war as it really feels.", "clay", 7, dict(with_genres="10752", sort_by="vote_average.desc", **{"vote_count.gte": 3000})),
    ("movie-western", M, "Dust and revolvers", "The best westerns: lonely riders, long silences, sudden duels.", "amber", 7, dict(with_genres="37", sort_by="vote_average.desc", **{"vote_count.gte": 1500})),
    ("movie-fantasy", M, "Fantasy adventures", "Magic, quests and dragons. Escape to somewhere far from home.", "magenta", 10, dict(with_genres="14", sort_by="vote_average.desc", **{"vote_count.gte": 5000})),
    ("movie-mystery", M, "Mysteries to solve", "Clues, red herrings and twists you will not see coming.", "teal", 8, dict(with_genres="9648", sort_by="vote_average.desc", **{"vote_count.gte": 4000})),
    ("movie-family", M, "Family movie night", "Something for every age on the couch.", "sky", 8, dict(with_genres="10751", sort_by="vote_average.desc", **{"vote_count.gte": 4000})),
    ("movie-doc", M, "Documentaries", "True stories, told so well they feel like fiction.", "sage", 6, dict(with_genres="99", sort_by="vote_average.desc", **{"vote_count.gte": 1200})),
    ("movie-music", M, "Music on screen", "Stories told in song, rhythm and sweat.", "coral", 7, dict(with_genres="10402", sort_by="vote_average.desc", **{"vote_count.gte": 2500})),
    ("movie-history", M, "History comes alive", "Real events and real people, brought back to the screen.", "moss", 7, dict(with_genres="36", sort_by="vote_average.desc", **{"vote_count.gte": 3000})),
    ("movie-90s", M, "Classics of the 90s", "A golden decade of cinema, from blockbusters to cult favourites.", "cherry", 10, dict(sort_by="vote_average.desc", **{"vote_count.gte": 5000, "primary_release_date.gte": "1990-01-01", "primary_release_date.lte": "1999-12-31"})),
    ("movie-80s", M, "Hits of the 80s", "Neon, synths and fearless blockbusters.", "plum", 10, dict(sort_by="vote_average.desc", **{"vote_count.gte": 3000, "primary_release_date.gte": "1980-01-01", "primary_release_date.lte": "1989-12-31"})),
    ("movie-2000s", M, "The 2000s", "The films that defined the decade.", "ocean", 10, dict(sort_by="vote_average.desc", **{"vote_count.gte": 8000, "primary_release_date.gte": "2000-01-01", "primary_release_date.lte": "2009-12-31"})),
    ("movie-2010s", M, "The 2010s", "Modern favourites you may already call classics.", "mint", 10, dict(sort_by="vote_average.desc", **{"vote_count.gte": 10000, "primary_release_date.gte": "2010-01-01", "primary_release_date.lte": "2019-12-31"})),
    ("movie-gems", M, "Hidden gems", "Excellent films that never got the attention they deserved.", "crimson", 12, dict(sort_by="vote_average.desc", **{"vote_average.gte": 7.6, "vote_count.gte": 1500, "vote_count.lte": 6000})),
    ("movie-short", M, "Under 90 minutes", "Great stories that respect your evening.", "lavender", 8, dict(sort_by="vote_average.desc", **{"vote_count.gte": 3000, "with_runtime.lte": 95})),
    ("movie-korean", M, "Korean cinema", "From Seoul with love, tension and style.", "midnight", 8, dict(with_original_language="ko", sort_by="vote_average.desc", **{"vote_count.gte": 1500})),
    ("movie-japan", M, "Japanese cinema", "Anime masterpieces and quiet live-action classics.", "dustyrose", 8, dict(with_original_language="ja", sort_by="vote_average.desc", **{"vote_count.gte": 2000})),
    ("movie-boxoffice", M, "Box office giants", "The biggest hits in the history of cinema.", "slate", 10, dict(sort_by="revenue.desc")),
    ("tv-top", T, "Top 10 series of all time", "The best-reviewed television ever made.", "ocean", 10, dict(sort_by="vote_average.desc", **{"vote_count.gte": 3000})),
    ("tv-popular", T, "Most popular series", "What everyone is binging this week.", "coral", 10, dict(sort_by="popularity.desc")),
    ("tv-crime", T, "Crime dramas", "Detectives, gangsters and moral grey areas.", "cherry", 8, dict(with_genres="80", sort_by="vote_average.desc", **{"vote_count.gte": 2000})),
    ("tv-scifi", T, "Sci-fi series", "Worlds to get lost in across many episodes.", "magenta", 8, dict(with_genres="10765", sort_by="vote_average.desc", **{"vote_count.gte": 2000})),
    ("tv-comedy", T, "Comedy series", "Laugh track optional.", "mint", 8, dict(with_genres="35", without_genres="16", sort_by="vote_average.desc", **{"vote_count.gte": 2000})),
    ("tv-anime", T, "Anime", "From Japan with imagination: the series that shaped a genre.", "rose", 10, dict(with_genres="16", with_original_language="ja", sort_by="vote_average.desc", **{"vote_count.gte": 800})),
    ("tv-drama", T, "Prestige dramas", "Television at its very best.", "indigo", 10, dict(with_genres="18", sort_by="vote_average.desc", **{"vote_count.gte": 4000})),
    ("tv-doc", T, "Documentary series", "True stories, told in chapters.", "sage", 6, dict(with_genres="99", sort_by="vote_average.desc", **{"vote_count.gte": 300})),
    ("tv-korean", T, "Korean dramas", "K-drama favourites worth the binge.", "peach", 8, dict(with_original_language="ko", sort_by="vote_average.desc", **{"vote_count.gte": 600})),
    ("tv-mystery", T, "Mystery series", "Puzzles, twists and slow reveals.", "violet", 8, dict(with_genres="9648", without_genres="16", sort_by="vote_average.desc", **{"vote_count.gte": 1200})),
    ("tv-family", T, "Family series", "Something for everyone, season after season.", "sky", 6, dict(with_genres="10751", sort_by="vote_average.desc", **{"vote_count.gte": 800})),
    ("tv-gems", T, "Hidden gems", "Great shows you may have missed.", "lime", 10, dict(sort_by="vote_average.desc", **{"vote_average.gte": 8.0, "vote_count.gte": 400, "vote_count.lte": 2500})),
]

def build(d):
    cid, kind, title, desc, theme, n, params = d
    items, page = [], 1
    while len(items) < n and page <= 5:
        res = get("/discover/" + kind, include_adult="false", page=page, **params)
        for r in res["results"]:
            if not r.get("poster_path") or r.get("adult"): continue
            items.append(r)
            if len(items) == n: break
        page += 1
    out = []
    for r in items:
        det = get(f"/{kind}/{r['id']}")
        if kind == T:
            runtime = (det.get("episode_run_time") or [None])[0]
            name, date, mid = det.get("name") or r.get("name"), det.get("first_air_date") or "", -r["id"]
        else:
            runtime = det.get("runtime")
            name, date, mid = det.get("title") or r.get("title"), det.get("release_date") or "", r["id"]
        out.append({"id": mid, "title": name, "year": date[:4] or None, "poster": r["poster_path"],
                    "rating": round(r.get("vote_average") or 0, 1), "runtime": runtime or None,
                    "genres": [g["name"] for g in det.get("genres", [])]})
        time.sleep(0.05)
    return {"id": cid, "kind": kind, "title": title, "description": desc, "theme": theme, "items": out}

result = []
for d in DEFS:
    c = build(d)
    print(f"{c['id']:18} {len(c['items']):2}  " + ", ".join(i["title"] for i in c["items"][:4]), file=sys.stderr)
    result.append(c)
path = os.path.join(ROOT, "CineBoard/Resources/curated.json")
json.dump({"version": 1, "collections": result}, open(path, "w"), ensure_ascii=False, indent=1)
print("saved", path, file=sys.stderr)
