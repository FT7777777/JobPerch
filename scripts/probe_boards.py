#!/usr/bin/env python3
"""Checks candidate job boards (scripts/board_candidates.json): does each feed or API answer with job listings,
and how many look like US-friendly support, call center, chat or data entry jobs. Writes catalog/board_results.json."""
import json, re, sys, concurrent.futures as cf
import xml.etree.ElementTree as ET
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from discover import get, jget, ROOT

FOCUS = re.compile(r"(?i)(customer|support|service|call|contact|chat|data entry|admin|assistant|representative|agent|claims|billing)")

ENT = {"nbsp": "#160", "rsquo": "#8217", "lsquo": "#8216", "rdquo": "#8221", "ldquo": "#8220", "ndash": "#8211",
       "mdash": "#8212", "hellip": "#8230", "bull": "#8226", "copy": "#169", "reg": "#174", "trade": "#8482"}

def clean_xml(s):
    s = re.sub(r"[\x00-\x08\x0b\x0c\x0e-\x1f]", "", s)
    s = re.sub(r"&([A-Za-z][A-Za-z0-9]*);", lambda m: "&" + ENT[m.group(1).lower()] + ";" if m.group(1).lower() in ENT else m.group(0), s)
    return re.sub(r"&(?!(?:amp|lt|gt|quot|apos|#[0-9]+|#x[0-9A-Fa-f]+);)", "&amp;", s)

def loose_items(s):
    """Items of a feed too broken for an XML parser, read tag by tag (same as the app does)."""
    out = []
    for _, body in re.findall(r"(?is)<(item|entry)\b[^>]*>(.*?)</\1\s*>", s):
        cur = {}
        for tag, attrs, text in re.findall(r"(?is)<([A-Za-z][\w:.\-]*)\b([^>]*?)(?:/>|>(.*?)</\1\s*>)", body):
            m = re.search(r"(?s)<!\[CDATA\[(.*?)\]\]>", text)
            text = (m.group(1) if m else text).strip()
            if text: cur.setdefault(tag, text); cur.setdefault(tag.split(":")[-1], text)
        if cur: out.append(cur)
    return out

def rss_titles(raw):
    """(titles, tags, how) for a feed, trying strict, cleaned, then loose reading."""
    text = raw.decode("utf-8", "replace") if isinstance(raw, bytes) else raw
    for how, src in (("strict", text), ("cleaned", None)):
        try:
            root = ET.fromstring(src if src is not None else clean_xml(text))
            items = list(root.iter("item")) or list(root.iter("{http://www.w3.org/2005/Atom}entry"))
            titles = [(i.findtext("title") or i.findtext("{http://www.w3.org/2005/Atom}title") or "") for i in items]
            return titles, sorted({c.tag for i in items[:3] for c in i}), how
        except ET.ParseError:
            pass
    items = loose_items(clean_xml(text))
    return [i.get("title", "") for i in items], sorted({k for i in items[:3] for k in i}), "loose"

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
