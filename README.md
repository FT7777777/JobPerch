<p align="center">
  <img src="swift/Assets/AppIcon-1024.png" width="128" alt="WFHbook icon">
</p>

<h1 align="center">WFHbook</h1>

<p align="center">
  <b>Find real, paid remote jobs you can apply for from your state, straight from employers' own career sites.</b><br>
  A free, native Mac app.
</p>

<p align="center">
  <a href="https://github.com/FT7777777/WFH-Scout/raw/main/dist/WFHScout.dmg"><b>⬇︎ Download WFHbook</b></a> ·
  <a href="https://github.com/FT7777777/WFH-Scout/releases">All releases</a> ·
  <a href="CHANGELOG.md">What's new</a>
</p>

<p align="center">
  <img alt="Latest release" src="https://img.shields.io/github/v/release/FT7777777/WFH-Scout?label=version&color=0f766e">
  <img alt="macOS 14 or later" src="https://img.shields.io/badge/macOS-14%2B-1d4ed8">
  <img alt="Built with SwiftUI" src="https://img.shields.io/badge/built%20with-SwiftUI-0e7490">
  <img alt="Free" src="https://img.shields.io/badge/price-free-15803d">
</p>

<p align="center">Apple silicon and Intel · No account, no ads, no tracking</p>

---

## Why WFHbook

Remote job boards are full of expired posts, jobs you can't apply for from your state, and scams. WFHbook goes straight to the source: it checks **over 1,000 employers' own hiring systems** and **17 free remote job boards**, then keeps only jobs that are:

- ✅ **Fully remote and open to US residents in your state.** Jobs limited to other states or other countries (like Canada) are left out.
- 💵 **Paid, recent and still open.** Pay has to be listed. Senior and manager roles are skipped unless you want them.
- 🛡️ **Real.** Scam signs are filtered out: messaging-app or text interviews, check deposits, equipment purchases, fees, form or chat links, look-alike brands, "tasks for commission" schemes and too-good-to-be-true pay. Each job shows whether its employer is **verified**.
- 🎯 **Resume match.** Add your resume and every job shows a match %, with jobs that fit you sorted to the top.
- 🔍 **Check a Job.** Got an offer by text, email or WhatsApp? Paste it in and WFHbook tells you if it looks like a scam, and why.

It covers 23 job types, with a focus on **call and contact centers, chat and email support, customer service, data entry and admin, and healthcare, insurance and banking work**. Employers include banks and credit unions, insurers and health plans, and contact-center companies like Concentrix, Teleperformance, TTEC, Alorica and TELUS Digital.

## Features

### 🔎 Find
- **One click** searches every company and job board, usually in 1–2 minutes, with results appearing as they're found.
- **Top picks for you:** the 3 best new jobs right now.
- **Filter, sort and group** by job type, industry, full- or part-time, pay, stars, competition and time to apply. Your view is remembered.
- **Job alerts** tell you about new jobs that match your saved searches.
- **Quick searches** open LinkedIn, Indeed, ZipRecruiter, Glassdoor, Google Jobs and 20 more in your browser, already searched.

### ⭐ Judge
- **6-star rating** for company reputation, pay, degree needed, how real it looks and fit.
- **Verified employer** tag and **company pages** with all of a company's open jobs.
- **Competition estimate** (Low, Medium or High) with the reasons.
- **Resume fit:** which of the job's skills your resume covers.

### ✍️ Apply
- **Apply mode:** go through jobs one at a time with keyboard shortcuts.
- **Apply** opens the employer's own page, not a job-board middleman.
- **Copy a cover note** and **My details** (name, email, LinkedIn…) for quick form filling.
- **Save for later** and **favorite companies.**

### 📈 Track
- **Applied tracker** with statuses, notes, follow-up reminders and a spreadsheet export.
- **Daily goal** with a progress ring and an evening reminder.
- **Two-week activity chart** and **over 500 achievements**, with a completion badge for every category and Hall of Fame for finishing them all.

### 🤖 Grows by itself
- Finds new employers and job boards **on your Mac** after searches, and checks them before adding them.
- A free **shared list** of hundreds more vetted employers, updated every 6 hours.

## Install

1. [Download the DMG](https://github.com/FT7777777/WFH-Scout/raw/main/dist/WFHScout.dmg), open it and double-click **WFHbook**. It moves itself to Applications.
2. **First time only:** if macOS says it can't check the app, go to **System Settings → Privacy & Security** and click **Open Anyway**.
3. Click **Find Remote Jobs**. That's it.

**Updates install themselves.** WFHbook checks when it opens and every few hours. Each update is tested before it replaces the old version, the previous version is kept, and **your data is backed up first**.

## How it works

```mermaid
flowchart LR
    A[1,000+ employer<br/>hiring systems] --> S{WFHbook}
    B[17 remote<br/>job boards] --> S
    S -->|traces each listing<br/>to the employer| C[Checks: remote for your state,<br/>pay listed, recent, open,<br/>no scam signs]
    C --> D[⭐ Rated jobs<br/>on your Mac]
    S -.->|after searches| E[Finds new employers<br/>and job boards]
    E -.-> A
```

- **Company reputation (0–100, must be 50 or more):** listings on several boards, number of openings, pay shown, website age (sites under a year old are rejected), and zero tolerance for scam signs.
- **Shared list:** a robot on GitHub ([`scripts/discover.py`](scripts/discover.py)) searches job boards and the public web index for employers' hiring pages, checks each one, and labels its industry. Its results are in [`catalog/catalog.json`](catalog/catalog.json).

## Keyboard shortcuts

| Shortcut | Does |
|---|---|
| ⌘R | Find remote jobs |
| ⌘. | Stop a search |
| ⌘1 – ⌘8 | Switch pages |
| ⌘, | Settings |
| Return · A · → · S · H | In Apply mode: Apply · Mark applied & next · Skip · Save · Hide |

## Questions

**Is it really free?** Yes. No account, no subscription, no ads.

**Is my data private?** Yes. Everything (your applications, saved jobs, resume skills, details) stays on your Mac, in *Library › Application Support › WFHbook*. The app only contacts employers' hiring sites, job boards and GitHub (for updates and the shared list).

**Does it apply for me?** No. It finds and checks jobs and opens the employer's application page. You apply yourself, and WFHbook helps you track it.

**Why can't it search LinkedIn or Indeed directly?** Those sites don't allow apps to read their listings. **Quick searches** open them in your browser, already searched for you.

**What happens to my settings when it updates?** Nothing. They stay in your data folder, and a backup is saved before every update. You can also back up or restore by hand in *Settings › Comfort & data*.

## For developers

| Folder | What's in it |
|---|---|
| [`swift/`](swift) | The app (SwiftUI) and its engine, ScoutCore. Run the tests with `cd swift && swift test`. |
| [`scripts/`](scripts) | The discovery robot and the employer and job-board checkers. |
| [`catalog/`](catalog) | The shared company and job-board list the robot keeps up to date. |
| [`dist/`](dist) | The current DMG, the update zip and `latest.json`, which installed copies check. |

Releases are built and tested on GitHub Actions ([`swift.yml`](.github/workflows/swift.yml)). Running it with **publish: release** builds a universal app, tests it, posts the DMG, creates a GitHub Release, and checks that the update downloads and starts.

## Trademarks

Company and job-site names are used only to identify employers and sites. WFHbook isn't affiliated with or endorsed by any of them, and it doesn't use their logos.
