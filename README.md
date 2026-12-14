<p align="center">
  <img src="swift/Assets/AppIcon-1024.png" width="128" alt="WFH Scout icon">
</p>

<h1 align="center">WFH Scout</h1>

<p align="center">
  <b>Find real, paid remote jobs you can apply for from your state, straight from employers' own career sites.</b><br>
  A free, native Mac app.
</p>

<p align="center">
  <a href="https://github.com/FT7777777/WFH-Scout/raw/main/dist/WFHScout.dmg"><b>⬇︎ Download WFH Scout</b></a> ·
  <a href="https://github.com/FT7777777/WFH-Scout/releases">All releases</a> ·
  <a href="CHANGELOG.md">What's new</a>
</p>

<p align="center">macOS 14 or later · Apple silicon and Intel · No account, no ads, no tracking</p>

---

## What it does

WFH Scout checks **over 1,000 employers'** own hiring systems and **17 free remote job boards**. It keeps only jobs that are:

- **Fully remote and open to US residents in your state.** Jobs limited to other states or other countries (like Canada) are left out.
- **Paid, recent and still open.** Pay has to be listed, and senior and manager roles are skipped.
- **Real.** Scam signs are filtered out: Telegram or WhatsApp interviews, check deposits, equipment purchases, fees and too-good-to-be-true pay.

It covers 23 job types, with a focus on **call and contact centers, chat and email support, customer service, data entry and admin, and healthcare and insurance work**. Employers include banks and credit unions, insurers and health plans, and contact-center companies like Concentrix, Teleperformance, TTEC, Alorica and TELUS Digital.

## Highlights

| | |
|---|---|
| ⭐ **6-star ratings** | Every job is rated for company reputation, pay, degree needed, how real it looks and fit. |
| 👥 **Competition estimate** | Low, Medium or High, with the reasons. Sort by least competition. |
| 🔎 **Filter, sort and group** | By job type, industry, full- or part-time, pay, stars and time to apply. Your view is remembered. |
| 🔖 **Saved and favorites** | Save jobs to apply to later, and favorite companies so their jobs show first. |
| 🌐 **More Job Sites** | Opens LinkedIn, Indeed, ZipRecruiter, Glassdoor, Google Jobs and 20 more in your browser, already searched. |
| ✅ **Applied tracker** | Statuses, notes, streaks and a spreadsheet export. |
| 🏆 **About 480 achievements** | For searching, applying and streaks, plus a Platinum Trophy for earning them all. |
| 🤖 **Grows by itself** | Finds new employers and job boards on your Mac, checks them and adds the good ones. |
| 🎨 **Native and customizable** | Liquid Glass design in blues and greens, light or dark, text size, sounds and dozens of settings. |

## Install

1. [Download the DMG](https://github.com/FT7777777/WFH-Scout/raw/main/dist/WFHScout.dmg), open it and double-click **WFH Scout**. It moves itself to Applications.
2. **First time only:** if macOS blocks it, go to **System Settings → Privacy & Security** and click **Open Anyway**.

After that, **updates install themselves**. WFH Scout checks when it opens and every few hours. Each update is tested before it replaces the old version, and the previous version is kept as a backup. You can also choose **WFH Scout › Check for Updates**.

## How the company list grows

- **On your Mac:** after searches, WFH Scout traces job-board listings back to the real employer. It checks employers it sees for real US-remote openings and looks for job feeds on job sites. It adds the ones that pass. No GitHub or account needed.
- **Shared list (optional):** every 6 hours a robot on GitHub ([`scripts/discover.py`](scripts/discover.py)) does the same on a larger scale. It also searches the public web index. The app picks up the [shared list](catalog/catalog.json) once a day.
- **Reputation score (0–100, must be 50 or more):** listings on several boards, number of openings, pay shown, website age (sites under a year old are rejected), and zero tolerance for scam signs.

## For developers

| Folder | What's in it |
|---|---|
| [`swift/`](swift) | The app (SwiftUI) and its engine, ScoutCore. Run the tests with `cd swift && swift test`. |
| [`scripts/`](scripts) | The discovery robot and the employer and job-board checkers. |
| [`catalog/`](catalog) | The shared company and job-board list the robot keeps up to date. |
| [`dist/`](dist) | The current DMG, the update zip and `latest.json`, which installed copies check. |

Builds, tests and releases run on GitHub Actions ([`swift.yml`](.github/workflows/swift.yml)). Running it with **publish: release** builds a universal app, tests it, posts the DMG, creates a GitHub Release and checks that the update downloads and starts.

## Trademarks

Company and job-site names are used only to identify employers and sites. WFH Scout isn't affiliated with or endorsed by any of them, and it doesn't use their logos.
