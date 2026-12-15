#!/usr/bin/env python3
"""Checks candidate job boards (scripts/board_candidates.json): does each feed or API answer with job listings,
and how many look like US-friendly support, call center, chat or data entry jobs. Writes catalog/board_results.json."""
import json, re, sys, concurrent.futures as cf
import xml.etree.ElementTree as ET
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from discover import get, jget, ROOT, rss_titles

FOCUS = re.compile(r"(?i)(customer|support|service|call|contact|chat|data entry|admin|assistant|representative|agent|claims|billing)")

def check(spec):
    out = {"name": spec["name"], "url": spec["url"], "ok": False, "items": 0, "focus": 0}
    try:
        if spec.get("kind") == "rss":
            titles, tags, how = rss_titles(get(spec["url"], headers={"Accept": "application/rss+xml, text/xml"}, timeout=20))
            out.update(items=len(titles), focus=sum(bool(FOCUS.search(t)) for t in titles), sample=titles[:4], tags=tags[:30], read=how)
        else:
            d = jget(spec["url"], timeout=20)
            rows = d if isinstance(d, list) else (d or {}).get(spec.get("items") or "jobs", [])
            rows = rows[spec.get("skip", 0):]
            titles = [str(r.get(spec["fields"]["title"], "")) for r in rows if isinstance(r, dict)]
            out.update(items=len(rows), focus=sum(bool(FOCUS.search(t)) for t in titles), sample=titles[:4])
        out["ok"] = out["items"] >= 5
    except Exception as e:
        out["error"] = str(e)[:120]
    return out

def main():
    cands = json.loads((ROOT / "scripts" / "board_candidates.json").read_text())
    with cf.ThreadPoolExecutor(12) as ex:
        res = list(ex.map(check, cands))
    (ROOT / "catalog" / "board_results.json").write_text(json.dumps(res, indent=1))
    print(sum(r["ok"] for r in res), "of", len(res), "boards work")

if __name__ == "__main__":
    main()
