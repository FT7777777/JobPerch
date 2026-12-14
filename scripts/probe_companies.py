#!/usr/bin/env python3
"""Checks a list of employers (name, website) and finds the hiring-system page WFH Scout can read.
Writes catalog/probe_results.json. Run by .github/workflows/probe.yml."""
import json, re, sys, concurrent.futures as cf
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from discover import get, detect, board_url, verify, ROOT

# Other systems the app reads; finding one of these on a careers page is enough.
MORE = [
    ("iCIMS", r"https?://[a-z0-9\-]+\.icims\.com"), ("Oracle", r"https?://[a-z0-9\-]+\.fa\.[a-z0-9\-]+\.oraclecloud\.com/hcmUI/CandidateExperience/[a-z\-]+/sites/[A-Za-z0-9_]+"),
    ("Eightfold", r"https?://[a-z0-9\-]+\.eightfold\.ai/careers"), ("UKG", r"https?://recruiting2?\.ultipro\.com/[A-Z0-9]+/JobBoard/[a-f0-9\-]+"),
    ("Paylocity", r"https?://recruiting\.paylocity\.com/recruiting/jobs/All/[a-f0-9\-]+"), ("Jobvite", r"https?://jobs\.jobvite\.com/[a-z0-9\-]+"),
    ("BambooHR", r"https?://[a-z0-9\-]+\.bamboohr\.com/careers"), ("Rippling", r"https?://ats\.rippling\.com/[a-z0-9\-]+"),
    ("Phenom", r"phenompeople|cdn\.phenompeople\.com"), ("Radancy", r"tbcdn\.talentbrew\.com|radancy"),
]

def pages(domain):
    d = domain.removeprefix("www.")
    return [f"https://careers.{d}", f"https://jobs.{d}", f"https://www.{d}/careers", f"https://www.{d}/careers/", f"https://www.{d}/jobs",
            f"https://www.{d}/about/careers", f"https://{d}/careers", f"https://www.{d}/company/careers", f"https://www.{d}/about-us/careers"]

def tokens(name):
    base = re.sub(r"[^a-z0-9 ]", "", name.lower()).split()
    out = {"".join(base), "-".join(base)}
    if base: out.add(base[0])
    return [t for t in out if len(t) > 2]

def probe(item):
    name, domain, group = item["name"], item["domain"], item.get("group", "Call & contact centers")
    best = None
    # 1. hiring-system links on the careers pages
    for u in pages(domain):
        try: html = get(u, timeout=15)
        except Exception: continue
        if best is None: best = {"url": u, "ats": ""}
        for ats, tok in detect(html):
            _, total, rem = verify(ats, tok)
            if total > 0:
                return {"name": name, "group": group, "url": board_url(ats, tok), "ats": ats, "openings": total, "remote": rem}
        for ats, pat in MORE:
            m = re.search(pat, html)
            if m:
                link = m.group(0) if m.group(0).startswith("http") else u
                return {"name": name, "group": group, "url": link, "ats": ats, "openings": None, "remote": None}
    # 2. guess the hiring-system name
    for tok in tokens(name):
        for ats in ["Greenhouse", "Lever", "Ashby", "SmartRecruiters", "Workable"]:
            _, total, rem = verify(ats, tok)
            if total >= 3:
                return {"name": name, "group": group, "url": board_url(ats, tok), "ats": ats, "openings": total, "remote": rem}
    if best:
        return {"name": name, "group": group, "url": best["url"], "ats": "", "openings": None, "remote": None}
    return {"name": name, "group": group, "url": "", "ats": "", "error": "no careers page found"}

def main():
    items = json.loads((ROOT / "scripts" / "probe_list.json").read_text())
    with cf.ThreadPoolExecutor(16) as ex:
        res = list(ex.map(probe, items))
    out = ROOT / "catalog" / "probe_results.json"
    out.write_text(json.dumps(res, indent=1))
    ok = sum(1 for r in res if r.get("ats")); page = sum(1 for r in res if r.get("url") and not r.get("ats"))
    print(f"{len(res)} checked: {ok} with a hiring system, {page} with a careers page only, {len(res) - ok - page} not found")

if __name__ == "__main__":
    main()
