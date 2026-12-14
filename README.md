# WFH Scout

**Find real, paid remote jobs you can apply for from your state, straight from employers' own career sites.** A free, native Mac app.

**[Download WFH Scout (DMG)](https://github.com/FT7777777/WFH-Scout/raw/main/dist/WFHScout.dmg)** · macOS 14 or later · Apple silicon and Intel

---

## What it does

WFH Scout checks about 1,000 employers' hiring systems and a set of free remote job boards. It keeps only jobs that are:

- **Fully remote and open to US residents in your state.** Jobs limited to other states or other countries (Canada and others) are left out.
- **Paid, recent and still open.** Pay has to be listed, and senior and manager roles are skipped.
- **Real.** Scam signs are filtered out: Telegram or WhatsApp interviews, check deposits, equipment purchases, fees and too-good-to-be-true pay.

It covers 23 job types, with a focus on call and contact centers, chat and email support, customer service, data entry and admin, and healthcare and insurance work. Employers include banks and credit unions, insurers and health plans, and contact-center companies like Concentrix, Teleperformance, TTEC, Alorica and TELUS Digital.

## Highlights

| | |
|---|---|
| ⭐ **6-star ratings** | Every job is rated for company reputation, pay, degree needed, how real it looks and fit. |
| 🔎 **Filter and group** | By job type, industry, full- or part-time, pay, stars and time to apply. |
| 🔖 **Saved and favorites** | Save jobs to apply to later and favorite companies so their jobs show first. |
| ✅ **Applied tracker** | Statuses, notes, streaks and a spreadsheet export. |
| 🏆 **About 400 achievements** | Earned for searching, applying, streaks and more (and you can reset them). |
| 🤖 **Grows by itself** | Finds new employers and job boards, checks their reputation and adds the good ones. |
| 🎨 **Native and customizable** | Liquid Glass design, light or dark, text size, accent color and dozens of settings. |

No account, no ads, no tracking. Your data stays on your Mac.

## Install

1. Download the DMG above, open it and double-click **WFH Scout**. It moves itself to Applications.
2. **First time only:** if macOS blocks it, go to **System Settings → Privacy & Security** and click **Open Anyway**.

After that, **updates install themselves**. WFH Scout checks when it opens and every few hours. Each update is tested before it replaces the old version, and the previous version is kept as a backup. See the [changelog](CHANGELOG.md) for what changed.

## How the company list grows

- **On your Mac:** each search traces job-board listings back to the real employer and adds employers that pass the checks.
- **Shared list:** every 6 hours a robot on GitHub ([`scripts/discover.py`](scripts/discover.py)) does the same at a larger scale. It also searches the public web index and finds new job boards through their public feeds. The app downloads the list daily.
- **Reputation score (0–100, must be 50+):** listings on several boards, number of openings, pay shown, website age (sites under a year old are rejected), and zero tolerance for scam signs.

## For developers

```
swift/            the app (SwiftUI) and its engine, ScoutCore — `cd swift && swift test`
scripts/          the discovery robot and the employer checker
catalog/          the shared company and job-board list the robot keeps up to date
dist/             the current DMG, update zip and latest.json that installed copies check
```

Builds, tests and releases run on GitHub Actions (`.github/workflows/swift.yml`). Running it with **publish: release** builds a universal app, tests it, posts the DMG and creates a GitHub Release.

## Trademarks

Company names are used only to identify employers. WFH Scout isn't affiliated with or endorsed by any of them, and it doesn't use their logos.
