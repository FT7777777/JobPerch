# WFH Scout

Find real remote jobs with pay listed, straight from employers' own career sites. Free Mac app.

WFH Scout is a native Mac app (Swift and SwiftUI) that checks about 600 employers' own hiring systems (Workday, Greenhouse, Lever, iCIMS, Oracle, UKG, Workable and more) plus free remote job boards (and Adzuna, Jooble and USAJOBS with free keys). It keeps only jobs that are:

- **fully remote** and open to people in **your state** (pick any of the 50 states or DC; jobs limited to other states, regions or sales territories are left out)
- in the job types you pick, out of 21: customer service, data entry, healthcare billing, insurance claims, IT support, sales, bookkeeping, banking, HR, marketing, writing, design, project coordination, tutoring, translation, legal, logistics, AI training, real estate, software and clinical (plus any titles you add)
- **pay listed**, recently posted, still open, and not senior/manager roles
- free of common scam signs: Telegram/WhatsApp interviews, equipment purchases, check deposits, fees, made-up pay ranges and "$45/hr data entry" bait

## What you get

- **A 6-star rating on every job** for the company, pay, degree needed, how real the listing is, and fit. Sort by **Most stars** to rank every job type in one list. Hover over the stars to see the breakdown.
- **Job details at a glance:** job type (full-time, part-time, contract…), a one-line description, and roughly how long the application takes (e.g. about 25 minutes on Workday, 6 on Lever).
- **Search your way:** click **Find Remote Jobs** or press **⌘R**. WFH Scout can also search by itself while it's open, and in the morning with a Mac notification.
- **Quick links to LinkedIn, Indeed, ZipRecruiter and Glassdoor**, already filtered to remote US jobs in your date range. These sites don't allow apps to read their listings, so they open in your browser.
- **Applied tracker:** counts for today, this week and total, a streak, statuses (Interview, Offer…), notes and a spreadsheet export.
- **17 achievements** for searching and applying, such as First Scout, Ten Down, Power Hour, Week Warrior and Got the Call.
- **Search history:** your last 30 searches, with what was found and what was left out (and why). Anything flagged as a scam can be marked **Not a scam**.
- **Grows by itself:** a robot on GitHub looks for new employers and job boards every 6 hours (by tracing job-board listings back to the employer and searching the public web index), checks each one's reputation, and shares the list. WFH Scout picks it up once a day and adds only companies that pass, so the list keeps growing without you adding anything.
- **Straight to the employer:** jobs found on job boards link to the company's own application page. Listings that only lead back to a job board are left out.
- **Make it yours:** scam-check strictness, minimum company reputation, how much each part of the star rating counts, minimum stars, hide jobs that need a degree, which job boards to use, accent color and compact rows.
- Resume match scores, filters and sort, bookmark import (Raindrop, Chrome, Safari), and a Liquid Glass design that follows light and dark mode.

No account and no AI, and your data stays on your Mac.

## Install

1. **[Download WFH Scout (DMG)](https://github.com/FT7777777/WFH-Scout/raw/main/dist/WFHScout.dmg)**
2. Open the downloaded file and double-click **WFH Scout**. It copies itself into your Applications folder and opens.

**First time only:** WFH Scout isn't registered with Apple, so macOS may block the first open. Click **Done**, then go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to WFH Scout, and confirm. You only do this once.

**Updates are automatic:** WFH Scout checks for a new version every time it opens and installs it within seconds, with no download, warning or System Settings. You can turn this off in Settings & Help. See what changed in each version in the [changelog](CHANGELOG.md).

## How it's kept up to date

- **Company reputation score (0–100, must be 50+):** listed on 2 or more job boards, number of open jobs, pay shown, website age (checked through public domain records; sites under a year old are rejected), seen before, and zero for any listing with scam signs. You can raise the minimum in Settings.
- **New job boards** are found through their public job feeds and only kept if most items are real job titles with a company named.

## For developers

- `swift/`: the app (SwiftUI) and its engine `ScoutCore`, a Swift package for macOS 14 and later. `swift test` runs the tests.
- `.github/workflows/swift.yml` builds, tests and packages a universal app on GitHub's Macs; running it with **publish: release** posts the DMG, updates `dist/latest.json` (which installed copies check at launch) and creates a GitHub Release.
- `scripts/discover.py` and `.github/workflows/catalog.yml`: the robot that grows `catalog/catalog.json`.
- The original Go version (1.x) is still in the repo root for reference.
