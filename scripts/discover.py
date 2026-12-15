#!/usr/bin/env python3
"""Grows WFH Scout's shared list (catalog/catalog.json). Runs daily on GitHub Actions.

1. Reads free remote job boards and traces each listing to the employer's own hiring system.
2. Keeps employers whose hiring system answers, that have several openings, and at least one US-remote job.
3. Tests candidate job boards and lists only the ones that return jobs.
4. Re-checks catalog companies and drops ones whose hiring system stopped working.
"""
import json, re, sys, time, html, datetime, concurrent.futures as cf
import urllib.request, urllib.parse, xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "catalog" / "catalog.json"
UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15"

def get(url, data=None, headers=None, timeout=20):
    h = {"User-Agent": UA, "Accept": "application/json, text/html;q=0.9, */*;q=0.8"}
    if headers: h.update(headers)
    body = None
    if data is not None:
        body = json.dumps(data).encode(); h["Content-Type"] = "application/json"
    req = urllib.request.Request(url, data=body, headers=h)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read().decode("utf-8", "replace")

def jget(url, **kw):
    try: return json.loads(get(url, **kw))
    except Exception: return None

ATS = [
    ("Workday", r"https?://([a-z0-9-]+\.wd\d+\.myworkdayjobs\.com/(?:[a-z]{2}-[A-Z]{2}/)?[A-Za-z0-9_\-]+)"),
    ("Greenhouse", r"https?://(?:job-)?boards(?:-api)?\.greenhouse\.io/(?:v1/boards/|embed/job_board\?for=)?([A-Za-z0-9_\-]+)"),
    ("Lever", r"https?://jobs\.lever\.co/([A-Za-z0-9_\-.]+)"),
    ("Ashby", r"https?://jobs\.ashbyhq\.com/([A-Za-z0-9_\-.%]+)"),
    ("Workable", r"https?://apply\.workable\.com/([A-Za-z0-9_\-]+)"),
    ("SmartRecruiters", r"https?://(?:jobs|careers)\.smartrecruiters\.com/([A-Za-z0-9_\-]+)"),
    ("Recruitee", r"https?://([a-z0-9\-]+)\.recruitee\.com"),
    ("Breezy", r"https?://([a-z0-9\-]+)\.breezy\.hr"),
]
SKIP_TOKENS = {"embed", "v1", "api", "jobs", "careers", "job_board", "j", "o", "p", "www", "app"}

def detect(text):
    found = []
    for name, pat in ATS:
        for m in re.finditer(pat, text):
            tok = m.group(1)
            if tok.lower() in SKIP_TOKENS: continue
            found.append((name, tok))
    return found

def board_url(ats, tok):
    if ats == "Workday": return "https://" + tok
    return {"Greenhouse": f"https://boards.greenhouse.io/{tok}", "Lever": f"https://jobs.lever.co/{tok}",
            "Ashby": f"https://jobs.ashbyhq.com/{tok}", "Workable": f"https://apply.workable.com/{tok}",
            "SmartRecruiters": f"https://jobs.smartrecruiters.com/{tok}", "Recruitee": f"https://{tok}.recruitee.com",
            "Breezy": f"https://{tok}.breezy.hr"}[ats]

US_REMOTE = re.compile(r"(?i)\b(remote|work from home|anywhere)\b")
FOREIGN = re.compile(r"(?i)\b(canada|mexico|india|philippines|united kingdom|uk|ireland|germany|poland|brazil|colombia|argentina|europe|emea|apac|latam|australia|spain|portugal|netherlands|france)\b")
US = re.compile(r"(?i)\b(united states|usa|u\.s\.|us|nationwide|anywhere in the us)\b|, [A-Z]{2}\b")

def us_remote(loc, remote_flag=False):
    loc = loc or ""
    if not (remote_flag or US_REMOTE.search(loc)): return False
    if FOREIGN.search(loc) and not US.search(loc): return False
    return True

TITLES = {}   # (ats, token) -> sample job titles, used to work out the company's industry

def verify(ats, tok):
    """Returns (company name or None, total jobs, US-remote jobs)."""
    try:
        return _verify(ats, tok)
    except Exception:
        return None, 0, 0

def _verify(ats, tok):
    def keep(titles): TITLES[(ats, tok)] = [t for t in titles if t][:200]
    if True:
        if ats == "Workday":
            host, _, rest = tok.partition("/")
            site = [p for p in rest.split("/") if p and not re.fullmatch(r"[a-z]{2}-[A-Z]{2}", p)][0]
            tenant = host.split(".")[0]
            api = f"https://{host}/wday/cxs/{tenant}/{site}/jobs"
            allj = jget(api, data={"appliedFacets": {}, "limit": 20, "offset": 0, "searchText": ""}) or {}
            rem = jget(api, data={"appliedFacets": {}, "limit": 20, "offset": 0, "searchText": "remote"}) or {}
            posts = rem.get("jobPostings", [])
            keep([j.get("title", "") for j in (allj.get("jobPostings", []) + posts)])
            usr = sum(1 for j in posts if us_remote(j.get("locationsText", "") + " " + j.get("remoteType", ""), "remote" in (j.get("remoteType") or "").lower()))
            return None, allj.get("total", 0), max(usr, 1 if rem.get("total", 0) and posts else 0)
        if ats == "Greenhouse":
            d = jget(f"https://boards-api.greenhouse.io/v1/boards/{tok}/jobs")
            meta = jget(f"https://boards-api.greenhouse.io/v1/boards/{tok}") or {}
            jobs = (d or {}).get("jobs", [])
            keep([j.get("title", "") for j in jobs])
            return meta.get("name"), len(jobs), sum(us_remote(j.get("location", {}).get("name", "")) for j in jobs)
        if ats == "Lever":
            jobs = jget(f"https://api.lever.co/v0/postings/{tok}?mode=json") or []
            keep([j.get("text", "") for j in jobs])
            return None, len(jobs), sum(us_remote((j.get("categories") or {}).get("location", ""), j.get("workplaceType") == "remote") for j in jobs)
        if ats == "Ashby":
            d = jget(f"https://api.ashbyhq.com/posting-api/job-board/{tok}") or {}
            jobs = d.get("jobs", [])
            keep([j.get("title", "") for j in jobs])
            return None, len(jobs), sum(us_remote(j.get("location", ""), j.get("isRemote")) for j in jobs)
        if ats == "Workable":
            d = jget(f"https://apply.workable.com/api/v3/accounts/{tok}/jobs", data={"query": "", "location": [], "department": [], "worktype": [], "remote": []}) or {}
            jobs = d.get("results", [])
            keep([j.get("title", "") for j in jobs])
            return None, d.get("total", len(jobs)), sum(us_remote((j.get("location") or {}).get("country", ""), j.get("remote")) for j in jobs)
        if ats == "SmartRecruiters":
            d = jget(f"https://api.smartrecruiters.com/v1/companies/{tok}/postings?limit=100") or {}
            jobs = d.get("content", [])
            keep([j.get("name", "") for j in jobs])
            name = jobs[0].get("company", {}).get("name") if jobs else None
            return name, d.get("totalFound", len(jobs)), sum(us_remote((j.get("location") or {}).get("fullLocation", ""), (j.get("location") or {}).get("remote")) for j in jobs)
        if ats == "Recruitee":
            d = jget(f"https://{tok}.recruitee.com/api/offers/") or {}
            jobs = d.get("offers", [])
            keep([j.get("title", "") for j in jobs])
            name = jobs[0].get("company_name") if jobs else None
            return name, len(jobs), sum(us_remote(j.get("location", ""), j.get("remote")) for j in jobs)
        if ats == "Breezy":
            jobs = jget(f"https://{tok}.breezy.hr/json") or []
            keep([j.get("name", "") for j in jobs])
            return None, len(jobs), sum(us_remote((j.get("location") or {}).get("name", ""), (j.get("location") or {}).get("is_remote")) for j in jobs)
    return None, 0, 0

# Industry from what a company hires for (group names match the app's industry filters).
INDUSTRY_WORDS = [
    ("Call & contact centers", r"call cent|contact cent|customer service rep|customer care|chat (agent|support)|inbound|csr\b|bpo"),
    ("Health insurance & healthcare", r"nurse|\brn\b|lpn|clinical|patient|medical|health|pharm|therap|care coordinator|physician|dental"),
    ("Insurance", r"insurance|claims|underwrit|actuar|adjuster|policy (service|holder)|agency"),
    ("Finance & banking", r"bank|teller|loan|mortgage|credit|lending|financial|collections|accountant|payroll|tax"),
    ("Education", r"teacher|tutor|instructor|curriculum|academic|admissions|student|faculty"),
    ("Retail & e-commerce", r"store|merchandis|retail|e-?commerce|fulfillment|warehouse"),
    ("Travel & hospitality", r"travel|hotel|reservation|hospitality|airline|guest"),
    ("Tech & SaaS (support, sales, ops)", r"engineer|developer|software|devops|data scien|product manager|saas|it support|technical support"),
]

def industry_group(titles):
    titles = [t.lower() for t in titles]
    if not titles: return "Shared list"
    best, hits = "Shared list", 0
    for group, pat in INDUSTRY_WORDS:
        n = sum(1 for t in titles if re.search(pat, t))
        if n > hits: best, hits = group, n
    return best if hits >= 3 and hits >= 0.15 * len(titles) else "Shared list"

def website(board):
    """The employer's own website, from the logo/home link on its job board page."""
    try: page = get(board, timeout=15)
    except Exception: return None
    for m in re.finditer(r'href="(https?://[^"/]+)/?["?]', page):
        host = urllib.parse.urlparse(m.group(1)).hostname or ""
        if not any(x in host for x in ["greenhouse", "lever.co", "ashbyhq", "workable", "smartrecruiters", "recruitee", "breezy",
                                       "google", "facebook", "twitter", "linkedin", "instagram", "youtube", "cloudflare", "jsdelivr", "gstatic", "x.com"]):
            return host.removeprefix("www.")
    return None

def domain_age_days(host):
    """Days since the domain was registered (public RDAP records), or None."""
    parts = host.split(".")
    dom = ".".join(parts[-2:]) if len(parts) >= 2 else host
    d = jget("https://rdap.org/domain/" + dom)
    for e in (d or {}).get("events", []):
        if e.get("eventAction") == "registration":
            try:
                t = datetime.datetime.fromisoformat(e["eventDate"].replace("Z", "+00:00"))
                return (datetime.datetime.now(datetime.timezone.utc) - t).days
            except Exception: return None
    return None

def reputation(board, openings, sig, prev):
    """0–100 from public signals. Listings with scam signs or brand-new websites are left out."""
    score, why = 40, []
    if sig["scams"]: return 0, ["listings with scam warning signs"], None
    if len(sig["boards"]) >= 2: score += 15; why.append(f"posts on {len(sig['boards'])} job boards")
    if openings >= 10: score += 15; why.append(f"{openings} openings")
    elif openings >= 3: score += 8; why.append(f"{openings} openings")
    if sig["paid"]: score += 10; why.append("lists pay")
    host = prev.get("website") or website(board)
    if host:
        age = domain_age_days(host)
        if age is not None:
            if age < 365: return 0, [f"website {host} is under a year old"], host
            score += 15 if age >= 3 * 365 else 8
            why.append(f"website {host} registered {age // 365}+ years ago")
    if prev.get("firstSeen"): score += 5; why.append("seen on earlier days")
    return min(score, 100), why, host

GENERIC = re.compile(r"(?i)^(remote|work from home|wfh|online|data entry|hiring|jobs?|careers?|staffing|confidential|private|stealth|undisclosed)\b")

# ---------- 1. collect listings from job boards ----------

SCAM = [re.compile(p, re.I) for p in [
    r"(interview|recruiter|hiring manager|contact|reach out|message)[^.]{0,60}\b(telegram|whatsapp|signal app|google hangouts|wire app)\b",
    r"(send (you )?a check|deposit (the|a|your) check|cashier'?s check|mobile deposit)",
    r"(purchase|buy) (your own |the |necessary )?(equipment|software|laptop|supplies|gift cards?)",
    r"(starter kit|training fee|registration fee|application fee|processing fee)",
    r"(reship|package (handler|forwarding|inspector)|parcel forwarding)",
    r"(no interview( required| needed)?|hired (on the spot|immediately))",
    r"(commission[- ]only|unlimited (earning|income)|be your own boss|network marketing|\bmlm\b)",
    r"(mystery shopper|envelope stuffing|typing captchas?|onlyfans|fan chat)",
    r"\b[\w.+-]+@(gmail|yahoo|outlook|hotmail|aol|icloud)\.com\b",
]]
PAY = re.compile(r"\$\s?\d")

def board_listings():
    out = []   # (company, title, link, board, text)
    def add(c, t, l, board="", text=""):
        if l: out.append(((c or "").strip(), (t or "").strip(), l.strip(), board, text or ""))
    d = jget("https://remotive.com/api/remote-jobs") or {}
    for j in d.get("jobs", []): add(j.get("company_name"), j.get("title"), j.get("url"), "Remotive", (j.get("salary") or "") + " " + (j.get("description") or ""))
    d = jget("https://remoteok.com/api") or []
    for j in d[1:] if isinstance(d, list) else []: add(j.get("company"), j.get("position"), j.get("apply_url") or j.get("url"), "RemoteOK", ("$1" if j.get("salary_min") else "") + " " + (j.get("description") or ""))
    for q in ["customer service", "call center", "data entry", "medical billing", "claims", "support", "sales", "administrative", "billing", "recruiter", "operations"]:
        d = jget("https://himalayas.app/jobs/api/search?country=US&q=" + urllib.parse.quote(q)) or {}
        for j in d.get("jobs", []): add(j.get("companyName"), j.get("title"), j.get("applicationLink") or j.get("guid"), "Himalayas", ("$1" if j.get("minSalary") else "") + " " + (j.get("description") or ""))
    for ind in ["supporting", "admin", "healthcare", "accounting-finance", "insurance", "marketing", "sales", "hr"]:
        d = jget("https://jobicy.com/api/v2/remote-jobs?count=50&geo=usa&industry=" + ind) or {}
        for j in d.get("jobs", []): add(j.get("companyName"), j.get("jobTitle"), j.get("url"), "Jobicy", ("$1" if j.get("salaryMin") or j.get("annualSalaryMin") else "") + " " + (j.get("jobDescription") or ""))
    d = jget("https://www.workingnomads.com/api/exposed_jobs/") or []
    for j in d if isinstance(d, list) else []: add(j.get("company_name"), j.get("title"), j.get("url"), "Working Nomads", j.get("description") or "")
    for cat in ["remote-customer-support-jobs", "remote-sales-and-marketing-jobs", "all-other-remote-jobs", "remote-management-and-finance-jobs"]:
        try:
            root = ET.fromstring(get(f"https://weworkremotely.com/categories/{cat}.rss"))
            for it in root.iter("item"):
                t = it.findtext("title") or ""
                c, _, t2 = t.partition(": ")
                add(c, t2 or t, it.findtext("link"), "We Work Remotely", it.findtext("description") or "")
        except Exception: pass
    return out

CANDIDATES = ROOT / "catalog" / "candidates.json"

import random, time

def commoncrawl_tokens(state=None, pages_per_pattern=8):
    """Careers sites on hiring systems, from the public Common Crawl web index (free, no key).
    Big wildcard queries time out, so this asks one result page at a time, works through different pages
    each run (remembered in `state`), retries, and falls back to older crawls."""
    info = []
    for attempt in range(5):                      # the index is often slow to answer; keep trying
        info = jget("https://index.commoncrawl.org/collinfo.json", timeout=90) or []
        if info: break
        time.sleep(15 * (attempt + 1))
    if not info:
        print("common crawl: index list unavailable this run", file=sys.stderr); return []
    state = state if state is not None else {}
    offsets = state.setdefault("ccPages", {})
    out = []
    patterns = [("boards.greenhouse.io/*", None), ("job-boards.greenhouse.io/*", None), ("jobs.lever.co/*", None), ("jobs.ashbyhq.com/*", None),
                ("apply.workable.com/*", None), ("jobs.smartrecruiters.com/*", None), ("myworkdayjobs.com", "domain"),
                ("recruitee.com", "domain"), ("breezy.hr", "domain")]
    def fetch(url):
        for attempt in range(3):
            try: return get(url, timeout=90)
            except Exception as e:
                last = e; time.sleep(4 * (attempt + 1))
        raise last
    for pattern, match in patterns:
        got = False
        for crawl in info[:3]:                      # newest crawl first, then older ones
            api = crawl["cdx-api"]
            base = {"url": pattern, "output": "json", "fl": "url", "collapse": "urlkey"}
            if match: base["matchType"] = match
            try:
                n = int(json.loads(fetch(api + "?" + urllib.parse.urlencode(dict(base, showNumPages="true")))).get("pages", 0))
            except Exception as e:
                print("common crawl pages:", pattern, crawl.get("id"), e, file=sys.stderr); continue
            if n <= 0: continue
            key = crawl.get("id", "") + "|" + pattern
            start = offsets.get(key, random.randrange(n))
            for i in range(min(pages_per_pattern, n)):
                page = (start + i) % n
                try: text = fetch(api + "?" + urllib.parse.urlencode(dict(base, page=str(page))))
                except Exception as e:
                    print("common crawl:", pattern, "page", page, e, file=sys.stderr); continue
                got = True
                for line in text.splitlines():
                    try: u = json.loads(line)["url"]
                    except Exception: continue
                    out.extend(detect(u)[:1])
            offsets[key] = (start + pages_per_pattern) % n
            if got: break
        print(f"common crawl: {pattern} -> {len(out)} so far", file=sys.stderr)
    return list(dict.fromkeys(out))

def trace(link):
    hits = detect(link)
    if hits: return hits
    try: page = get(link, timeout=15)
    except Exception: return []
    return detect(page)

# ---------- reading job feeds, even slightly broken ones ----------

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


# ---------- 3. candidate job boards to test ----------

CANDIDATE_SOURCES = [
    {"name": "Jobspresso", "kind": "rss", "url": "https://jobspresso.co/?feed=job_feed",
     "fields": {"id": "guid|link", "title": "title", "company": "job_listing:company", "location": "job_listing:location", "desc": "description", "posted": "pubDate", "url": "link"}},
    {"name": "Remote.co", "kind": "rss", "url": "https://remote.co/remote-jobs/feed/",
     "fields": {"id": "guid|link", "title": "title", "company": "job_listing:company", "desc": "description", "posted": "pubDate", "url": "link"}},
    {"name": "NoDesk", "kind": "rss", "url": "https://nodesk.co/remote-jobs/index.xml",
     "fields": {"id": "guid|link", "title": "title", "desc": "description", "posted": "pubDate", "url": "link"}, "companyFromTitle": True},
    {"name": "Real Work From Anywhere", "kind": "rss", "url": "https://www.realworkfromanywhere.com/rss.xml",
     "fields": {"id": "guid|link", "title": "title", "desc": "description", "posted": "pubDate", "url": "link"}, "companyFromTitle": True},
    {"name": "Remote First Jobs", "kind": "rss", "url": "https://remotefirstjobs.com/rss/jobs.rss",
     "fields": {"id": "guid|link", "title": "title", "desc": "description", "posted": "pubDate", "url": "link"}, "companyFromTitle": True},
    {"name": "Dynamite Jobs", "kind": "rss", "url": "https://dynamitejobs.com/feed",
     "fields": {"id": "guid|link", "title": "title", "desc": "description", "posted": "pubDate", "url": "link"}, "companyFromTitle": True},
    {"name": "Authentic Jobs", "kind": "rss", "url": "https://authenticjobs.com/feed/",
     "fields": {"id": "guid|link", "title": "title", "company": "job_listing:company", "desc": "description", "posted": "pubDate", "url": "link"}},
]

SEED_BOARDS = ["https://jobspresso.co", "https://remote.co", "https://nodesk.co", "https://www.realworkfromanywhere.com",
    "https://remotefirstjobs.com", "https://dynamitejobs.com", "https://authenticjobs.com", "https://www.virtualvocations.com",
    "https://remoteleaf.com", "https://www.workingnomads.com", "https://justremote.co", "https://remotive.com", "https://www.remotehub.com",
    "https://jobgether.com", "https://www.flexjobs.com", "https://remoteyeah.com", "https://www.skipthedrive.com", "https://www.remotejobs.org",
    "https://4dayweek.io", "https://remotebase.com", "https://workew.com", "https://www.powertofly.com", "https://www.hireremote.io",
    "https://remote.io", "https://www.remotewoman.com", "https://jobsforher.com", "https://www.remoterocketship.com", "https://www.workremotely.io",
    "https://remotejobs.io", "https://www.remotecrew.io", "https://www.remotesource.com", "https://remoteafrica.io", "https://www.wfh.io",
    "https://www.hiringcafe.com", "https://hiring.cafe", "https://www.builtin.com", "https://www.themuse.com", "https://www.idealist.org",
    "https://www.workforgood.org", "https://www.higheredjobs.com", "https://www.schoolspring.com", "https://www.govtjobs.com",
    "https://www.governmentjobs.com", "https://www.healthecareers.com", "https://www.healthjobsnationwide.com", "https://www.insurancejobs.com",
    "https://www.greatinsurancejobs.com", "https://www.bankjobs.com", "https://www.efinancialcareers.com", "https://www.callcenterjobs.com",
    "https://www.customerservicejobs.com", "https://www.dataentryjobs.org", "https://www.ratracerebellion.com", "https://www.thepennyhoarder.com/jobs",
    "https://www.workathomewoman.com", "https://www.remotejobs.com", "https://www.jobspresso.co", "https://www.jobbatical.com",
    "https://www.wellfound.com", "https://www.ycombinator.com/jobs", "https://www.dice.com", "https://www.techjobsforgood.com",
    "https://www.otta.com", "https://welcometothejungle.com", "https://www.outerjoin.us", "https://www.remotive.io", "https://landing.jobs",
    "https://www.whoishiring.io", "https://www.remotepython.com", "https://larajobs.com", "https://vuejobs.com", "https://www.golangprojects.com",
    "https://www.flexhired.com", "https://www.virtualassistantjobs.com", "https://www.chatsupportjobs.com", "https://www.remoteok.io"]
JOBBY = re.compile(r"(?i)(job|remote|career|work|hire|hiring|talent)")
NOT_BOARDS = re.compile(r"(?i)(greenhouse|lever\.co|ashbyhq|workable|smartrecruiters|recruitee|breezy|myworkday|icims|linkedin|indeed|glassdoor|facebook|twitter|google|apple|youtube|medium|github)")

def discover_feeds(listings):
    """Finds job boards on their own: hosts seen in listings plus a seed list, then RSS autodiscovery on each home page."""
    hosts = set()
    for _, _, l, _, text in listings:
        for u in [l] + re.findall(r'https?://[^\s"\'<>]+', text)[:20]:
            h = urllib.parse.urlparse(u).hostname or ""
            h = h.removeprefix("www.")
            if h and JOBBY.search(h) and not NOT_BOARDS.search(h): hosts.add(h)
    homes = list(dict.fromkeys(SEED_BOARDS + ["https://" + h for h in sorted(hosts)]))[:400]
    def probe(home):
        try: page = get(home, timeout=12)
        except Exception: return None
        feeds = re.findall(r'<link[^>]+type="application/(?:rss|atom)\+xml"[^>]+href="([^"]+)"', page)
        feeds += [urllib.parse.urljoin(home, p) for p in ["/feed/", "/?feed=job_feed", "/jobs.rss", "/rss", "/remote-jobs/feed/", "/feed.xml", "/jobs/feed"]]
        for f in dict.fromkeys(urllib.parse.urljoin(home, f) for f in feeds):
            spec = feed_spec(home, f)
            if spec: return spec
        return None
    with cf.ThreadPoolExecutor(10) as ex:
        return [s for s in ex.map(probe, homes) if s]

JOB_TITLE = re.compile(r"(?i)\b(representative|specialist|agent|assistant|coordinator|manager|analyst|engineer|developer|designer|writer|support|associate|clerk|nurse|recruiter|accountant|sales)\b")

def feed_spec(home, feed):
    """A source description for a feed that really lists jobs, or None."""
    try:
        titles, tags, _ = rss_titles(get(feed, headers={"Accept": "application/rss+xml, text/xml"}, timeout=12))
    except Exception:
        return None
    if len(titles) < 10 or sum(bool(JOB_TITLE.search(t)) for t in titles) < len(titles) * 0.6:
        return None   # not a job feed
    fields = {"id": "guid|link", "title": "title", "desc": "content:encoded|description", "posted": "pubDate|published|updated", "url": "link"}
    spec = {"name": (urllib.parse.urlparse(home).hostname or home).removeprefix("www.").split(".")[0].replace("-", " ").title(),
            "kind": "rss", "url": feed, "fields": fields, "remote": False, "note": "found automatically"}
    local = {re.split(r"[}:]", str(t))[-1] for t in tags}
    comp = next((n for n in ("company", "company_name", "companyName") if n in local), None)
    if comp:
        fields["company"] = comp
        if "location" in local: fields["location"] = "location"
    elif sum(": " in t for t in titles) > len(titles) * 0.6: spec["companyFromTitle"] = True
    elif sum(" at " in t for t in titles) > len(titles) * 0.6: spec["titleFormat"] = "title at company"
    else: return None   # can't tell which company posted it
    return spec

def source_works(spec):
    try:
        if spec.get("kind") == "rss":
            return len(rss_titles(get(spec["url"], headers={"Accept": "application/rss+xml, text/xml"}))[0]) >= 3
        d = jget(spec["url"])
        return bool(d)
    except Exception:
        return False

def main():
    old = {}
    if OUT.exists():
        try: old = json.loads(OUT.read_text())
        except Exception: old = {}
    known = set()
    for f in (ROOT / "swift/Sources/ScoutCore/Resources").glob("seed_*.json"):
        for c in json.loads(f.read_text()):
            known.add(c["name"].lower()); known.add(c["url"].lower().rstrip("/"))
    companies = {c["atsUrl"]: c for c in old.get("companies", []) if c.get("atsUrl")}

    listings = board_listings()
    print(f"{len(listings)} job board listings", file=sys.stderr)
    by_link = {}
    signals = {}   # company (lowercase) -> {"boards": set, "listings": n, "paid": n, "scams": n}
    for c, t, l, board, text in listings:
        if not c or GENERIC.search(c): continue
        by_link.setdefault(l, c)
        s = signals.setdefault(c.lower(), {"boards": set(), "listings": 0, "paid": 0, "scams": 0})
        s["boards"].add(board); s["listings"] += 1
        if PAY.search(text): s["paid"] += 1
        if any(p.search(t + " " + text) for p in SCAM): s["scams"] += 1
    found = {}
    for c, t, l, board, text in listings:          # hiring-system links inside descriptions
        if c and not GENERIC.search(c):
            for ats, tok in detect(text)[:1]: found.setdefault((ats, tok), c)
    with cf.ThreadPoolExecutor(24) as ex:
        for link, hits in zip(by_link, ex.map(trace, list(by_link)[:5000])):
            for ats, tok in hits[:1]:
                found.setdefault((ats, tok), by_link[link])
    print(f"{len(found)} hiring systems found", file=sys.stderr)

    # Careers sites from the web index: check a fresh batch each run (thousands over a few days).
    cands = json.loads(CANDIDATES.read_text()) if CANDIDATES.exists() else {"checked": {}}
    pool = [t for t in commoncrawl_tokens(cands) if "|".join(t) not in cands["checked"]]
    print(f"{len(pool)} unchecked careers sites from the web index", file=sys.stderr)
    for ats, tok in pool[:4000]:
        found.setdefault((ats, tok), "")
        cands["checked"]["|".join((ats, tok))] = datetime.date.today().isoformat()

    # Verify new candidates and re-check existing ones.
    todo = list(found.items()) + [((c["ats"], c["token"]), c["name"]) for c in old.get("companies", []) if c.get("token")]
    seen = set(); checked = []
    for (ats, tok), name in todo:
        if (ats, tok) in seen: continue
        seen.add((ats, tok)); checked.append(((ats, tok), name))
    with cf.ThreadPoolExecutor(32) as ex:
        results = list(ex.map(lambda x: (x, verify(*x[0])), checked))
    eligible = []
    for ((ats, tok), name), (api_name, total, usr) in results:
        url = board_url(ats, tok)
        name = (api_name or name or (tok.split(".")[0] if ats == "Workday" else tok)).strip()
        if total < 3 or usr < 1 or GENERIC.search(name): continue          # established employers with US-remote openings
        if name.lower() in known or url.lower() in known: continue           # already built into the app
        sig = signals.get(name.lower()) or signals.get((found.get((ats, tok)) or "").lower()) or {"boards": set(), "listings": 0, "paid": 0, "scams": 0}
        prev = next((c for c in old.get("companies", []) if c.get("atsUrl") == url), {})
        eligible.append((ats, tok, url, name, total, usr, sig, prev))

    def score(e):
        ats, tok, url, name, total, usr, sig, prev = e
        return e, reputation(url, total, sig, prev)
    keep = {}
    with cf.ThreadPoolExecutor(24) as ex:
        for (ats, tok, url, name, total, usr, sig, prev), (rep, why, host) in ex.map(score, eligible):
            if rep < 50: continue
            keep[url] = {"name": name, "group": industry_group(TITLES.get((ats, tok), [])), "url": url, "ats": ats, "atsUrl": url, "token": tok,
                         "openings": total, "usRemote": usr, "reputation": rep, "signals": why, "website": host,
                         "firstSeen": prev.get("firstSeen") or datetime.date.today().isoformat(),
                         "checked": datetime.date.today().isoformat()}
    print(f"{len(keep)} companies kept", file=sys.stderr)

    with cf.ThreadPoolExecutor(8) as ex:
        works = list(ex.map(source_works, CANDIDATE_SOURCES))
    sources = [s for s, ok in zip(CANDIDATE_SOURCES, works) if ok]
    def host(u): return (urllib.parse.urlparse(u).hostname or "").removeprefix("www.")
    built_in = {"remotive.com", "himalayas.app", "remoteok.com", "jobicy.com", "themuse.com", "weworkremotely.com",
                "workingnomads.com", "arbeitnow.com", "usajobs.gov", "adzuna.com", "jooble.org"}
    hosts = built_in | {host(x["url"]) for x in sources}
    for spec in discover_feeds(listings):
        h = host(spec["url"])
        if h and h not in hosts:
            sources.append(spec); hosts.add(h)
    print("working new boards:", [s["name"] for s in sources], file=sys.stderr)

    cat = {"version": 1, "updated": datetime.datetime.utcnow().strftime("%Y-%m-%dT%H:%M:%SZ"),
           "companies": sorted(keep.values(), key=lambda c: c["name"].lower()),
           "sources": sources, "disabledSources": old.get("disabledSources", [])}
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(cat, indent=1) + "\n")
    CANDIDATES.write_text(json.dumps(cands))

if __name__ == "__main__":
    main()
