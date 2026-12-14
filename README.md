# WFH Scout

Find real remote jobs with pay listed, straight from employers' own career sites. Free Mac app.

WFH Scout is a native Mac app that checks about 600 employers' own hiring systems (Workday, Greenhouse, Lever, iCIMS, Oracle, UKG, Workable and more) plus free remote job boards (and Adzuna, Jooble and USAJOBS with free keys). It keeps only jobs that are:

- **fully remote** and open to people in **your state** (pick any of the 50 states or DC; jobs limited to other states, regions or sales territories are left out)
- in the job types you pick, out of 21: customer service, data entry, healthcare billing, insurance claims, IT support, sales, bookkeeping, banking, HR, marketing, writing, design, project coordination, tutoring, translation, legal, logistics, AI training, real estate, software and clinical (plus any titles you add)
- **pay listed**, recently posted, still open, and not senior/manager roles
- free of common scam signs: Telegram/WhatsApp interviews, equipment purchases, check deposits, fees, made-up pay ranges and "$45/hr data entry" bait

## What you get

- **A 6-star rating on every job** for the company, pay, degree needed, how real the listing is, and fit. Sort by **Most stars** to rank every job type in one list. Hover over the stars to see the breakdown.
- **Job details at a glance:** job type (full-time, part-time, contract…), a one-line description, and roughly how long the application takes (e.g. about 25 minutes on Workday, 6 on Lever).
- **Search your way:** click **Find Remote Jobs**, pull down past the top of the list with two fingers, or press **⌘R**. WFH Scout can also search by itself while it's open, and in the morning with a Mac notification.
- **Quick links to LinkedIn, Indeed, ZipRecruiter and Glassdoor**, already filtered to remote US jobs in your date range. These sites don't allow apps to read their listings, so they open in your browser.
- **Applied tracker:** counts for today, this week and total, a streak, statuses (Interview, Offer…), notes and a spreadsheet export.
- **17 achievements** for searching and applying, such as First Scout, Ten Down, Power Hour, Week Warrior and Got the Call.
- **Search history:** your last 30 searches, with what was found and what was left out (and why). Anything flagged as a scam can be marked **Not a scam**.
- Resume match scores, a collapsible Filters & sort panel, bookmark import (Raindrop, Chrome, Safari), and a glass design that follows light and dark mode.

No account and no AI, and your data stays on your Mac.

## Install

1. **[Download WFH Scout (DMG)](https://github.com/FT7777777/WFH-Scout/raw/main/dist/WFHScout.dmg)**
2. Open the downloaded file and double-click **WFH Scout**. It copies itself into your Applications folder and opens.

**First time only:** WFH Scout isn't registered with Apple, so macOS may block the first open. Click **Done**, then go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to WFH Scout, and confirm. You only do this once.

**Updates are automatic:** WFH Scout checks for a new version every time it opens and installs it within seconds, with no download, warning or System Settings. You can turn this off in Settings & Help. See what changed in each version in the [changelog](CHANGELOG.md).

## For developers

Written in Go. The Mac window uses AppKit and WebKit through [purego](https://github.com/ebitengine/purego) (included in `third_party/`, Apache 2.0), so it builds without a Mac. `scripts/build.sh <version> "<notes>"` cross-compiles a universal (Apple silicon + Intel) app into `dist/WFHScout.zip` and `dist/WFHScout.dmg` (built by `scripts/mkdmg.py`, no Mac needed) and writes `dist/latest.json`, which the app checks for updates. No GitHub Actions are used.
