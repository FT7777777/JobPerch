<p align="center">
  <img src="swift/Assets/AppIcon-1024.png" width="128" alt="JobPerch icon">
</p>

<h1 align="center">JobPerch</h1>

<p align="center">
  <b>Find remote, hybrid and in-office jobs open to people in your state, straight from employers' own career sites.</b><br>
  A free, native SwiftUI job-search app for Mac, iPhone and iPad.
</p>

<p align="center">
  <a href="https://github.com/FT7777777/JobPerch/raw/main/dist/WFHScout.dmg"><b>⬇︎ Download for Mac</b></a> ·
  <a href="https://github.com/FT7777777/JobPerch/releases">All releases</a> ·
  <a href="CHANGELOG.md">What's new</a>
</p>

<p align="center">
  <img alt="Latest release" src="https://img.shields.io/github/v/release/FT7777777/JobPerch?label=version&color=0f766e">
  <img alt="macOS 14 or later" src="https://img.shields.io/badge/macOS-14%2B-1d4ed8">
  <img alt="iOS 17 or later (development)" src="https://img.shields.io/badge/iOS-17%2B%20development-7c3aed">
  <img alt="iPadOS 17 or later (development)" src="https://img.shields.io/badge/iPadOS-17%2B%20development-7c3aed">
  <img alt="Built with SwiftUI" src="https://img.shields.io/badge/built%20with-SwiftUI-0e7490">
  <img alt="Free" src="https://img.shields.io/badge/price-free-15803d">
</p>

<p align="center">Apple silicon and Intel · Native iPhone and iPad development builds · No account or ads</p>

---

**Previously WFHbook and WFH Scout.** If you already have either app, use **Check for Updates**. The existing data folder and update archive keep their original names.

## Platforms

| Platform | Requirements | Availability |
|---|---|---|
| Mac (Apple silicon and Intel) | macOS 14+ | DMG and in-app updates |
| iPhone | iOS 17+ | Native development target; signing and device validation pending |
| iPad | iPadOS 17+ | Universal mobile target with adaptive layout; signing and device validation pending |

All three use ScoutCore for search, filtering, matching, and tracking. Mobile is not yet distributed through TestFlight or the App Store and does not yet have every Mac feature. Data is local to each device. See [mobile setup and limitations](mobile/README.md).

## Why JobPerch

Remote job boards are full of expired posts, jobs you can't apply for from your state, and scams. JobPerch goes straight to the source: it checks **over 1,000 employers' own hiring systems** and job boards, then keeps only jobs that are:

- ✅ **Choose Remote, Hybrid, In-office or any combination.** Remote is selected by default. Hybrid and in-office jobs must list your state and show evidence of the work arrangement. Check the city before applying.
- 💵 **Paid, recent and still open.** Pay has to be listed. Senior and manager roles are skipped unless you want them.
- 🛡️ **Real.** Scam signs are filtered out: messaging-app or text interviews, check deposits, equipment purchases, fees, form or chat links, look-alike brands, "tasks for commission" schemes and too-good-to-be-true pay. Each job shows whether its employer is **verified**.
- 🎯 **A fit for you.** Add your resume and every job shows a match %, with jobs that fit you sorted to the top.
- 👻 **Worth your time.** Jobs that have been posted for months, or "talent pool" posts with no real opening, are marked as likely ghost jobs.
- 🔍 **Checked for you.** Got an offer by text, email or WhatsApp? Paste it into **Check a Job** and JobPerch tells you if it looks like a scam, and why.

It covers more than 60 job types, with a focus on **call and contact centers, chat and email support, customer service, data entry and admin, and healthcare, insurance and banking work**. Employers include banks and credit unions, insurers and health plans, and contact-center companies like Concentrix, Teleperformance, TTEC, Alorica and TELUS Digital.

## Features

The sections below describe the full Mac experience. The mobile app shares the core search engine and offers native search, job browsing, saved searches and exports, résumé matching, application tracking and achievements. Compare a snapshot with an older saved search to filter and export added listings. On iPhone and iPad, use Saved for the application queue, Applied for offer comparisons, and Profile for browser settings, bookmarks and optional link history.

### ☀️ Today
- **One page to start your day:** your goal and streak, an energy check-in, interviews and offer deadlines coming up, follow-ups due, and the best new jobs since your last search.
- **Today's plan:** your best jobs for today, as many as you have left for your daily goal, one at a time in Apply mode. On a tired day it picks only quick applications.

### 🔎 Find
- **One click** searches enabled employers and job boards. A unified progress panel and colorful bouncing JobPerch logo appear while the search runs; completed results are revealed together. Recent negative employer checks can be reused to speed up repeat searches.
- **Search presets** cover fresh listings, work arrangements and occupations, including call/contact center, phone, chat and email support across industries.
- **Pull down to search** with adjustable sensitivity. Mac shows a large release indicator; mobile uses native pull-to-refresh with confirmation in firmer modes.
- **Save and export results:** keep named snapshots outside the rolling history, rename and search archives, and export all or filtered results as CSV, JSON or plain text.
- **Top picks for you** and **job alerts** for your saved searches, including "only jobs that match my resume 75% or better".
- **Filter, sort and group** by job type, industry, pay, stars, resume match, competition, effort and more. Every job type and industry has its own icon.
- **Requirement filters:** hide jobs that won't work on a Mac, night shifts, weekends, contractor (1099) jobs or likely ghost jobs, or show only jobs with health insurance.
- **Low-energy mode** shows only quick applications.
- **Job market insights:** typical pay and the usual range for each job type, how many jobs come with health insurance or need no degree, and the best-paying companies.
- **Quick searches** open LinkedIn, Indeed, ZipRecruiter, Glassdoor, Google Jobs and more in your browser, already searched.

### ⭐ Judge
- **Requirements & schedule** read from each full posting: experience, shifts and hours, your setup (your own computer or equipment provided, internet speed, Mac or Windows), typing speed, languages, background checks and benefits.
- **Effort per job:** Quick apply, Medium effort or Draining, counting the form, tests, cover letters and video interviews.
- **6-star rating**, **verified employer** tag, **competition estimate** and **resume match %** with the reasons.
- **Ghost job warnings** for jobs listed 45 days or more (reposts included) and talent pool posts.
- **Company pages** with all of a company's open jobs, plus one-click research: employee reviews on Glassdoor and Indeed, Reddit, Better Business Bureau complaints and scam reports.

### ✍️ Apply
- **Apply mode:** go through jobs one at a time. **Apply** opens the employer's own page, not a job-board middleman.
- **"Did you apply?"** When you come back from an application, JobPerch asks, so nothing goes untracked.
- **Ready-made answers** to the questions every application asks (tell us about yourself, why us, salary expectations and more), filled in for each job from your resume. Edit them once in Settings › Answers.
- **Cover notes**, **My details** for quick form filling, **Save for later** and **favorite companies**.
- **Keyboard-friendly:** ↑ ↓ to move, Space for details, Return to apply.

### 🗓️ Interviews and offers
- **Interview times** go to your Mac's Calendar in one click, with a reminder an hour before and a prep page with practice questions.
- **Thank-you and follow-up emails**, ready to copy.
- **Offers side by side:** pay per hour and per year, benefits, employee or contractor, schedule and equipment, with a reminder before your answer is due.

### 📈 Track and learn
- **Applied tracker** with statuses (including No response), notes, time spent per application, follow-up reminders, and a spreadsheet or unemployment work-search log export.
- **Your week:** applications, interviews, time spent, energy and scams blocked, next to the week before, with a Sunday summary.
- **What's working:** your own interview rates by job type, where you applied, resume match, effort and how soon you applied.
- **Daily goal**, energy check-ins and **over 500 achievements**, with game-style popups, a completion badge for every category and Hall of Fame for finishing them all.

### 🤖 Grows by itself
- Finds new employers and job boards **on your Mac** after searches, and checks them before adding them.
- A free **shared list** of hundreds more vetted employers, updated every 6 hours.

## Install

### Mac

1. [Download the DMG](https://github.com/FT7777777/JobPerch/raw/main/dist/WFHScout.dmg), open it and double-click **JobPerch**. It moves itself to Applications.
2. **First time only:** if macOS says it can't check the app, go to **System Settings → Privacy & Security** and click **Open Anyway**.
3. Add your resume (drag it onto the window) and choose your work arrangements on Jobs, then click **Find Jobs**. Run it again after expanding your search.

**Sources.** Jobs Every Hour provides [recent openings](https://jobseveryhour.com/). Local searches include The Muse and USAJOBS (when configured). The Job Sites page opens additional web searches, where results may include other schedules.

**Mac updates install themselves.** JobPerch checks when it opens and every few hours. Each update is tested before it replaces the old version, the previous version is kept, and **your data is backed up first**. After an update, a **What's new** window shows what changed (also in Help › What's New in JobPerch).

### iPhone and iPad (development)

Open [`mobile/JobPerch.xcodeproj`](mobile/JobPerch.xcodeproj) in Xcode 16 or later, select an iOS 17+ simulator and build. Physical devices require signing with your Apple development team. The mobile app is not yet publicly distributed. See [mobile README](mobile/README.md).

## How it works

```mermaid
flowchart LR
    A[1,000+ employer<br/>hiring systems] --> S{JobPerch}
    B[Job boards] --> S
    S -->|traces each listing<br/>to the employer| C[Checks: work arrangement and state,<br/>pay listed, recent, open,<br/>no scam signs]
    C --> D[⭐ Rated jobs<br/>on your device]
    S -.->|after searches| E[Finds new employers<br/>and job boards]
    E -.-> A
```

- **Company reputation (0–100, must be 50 or more):** listings on several boards, number of openings, pay shown, website age (sites under a year old are rejected), and zero tolerance for scam signs.
- **Shared list:** a robot on GitHub ([`tools/`](tools), written in Swift like the app) searches job boards and the public web index for employers' hiring pages, checks each one, and labels its industry. Its results are in [`catalog/catalog.json`](catalog/catalog.json).

## Mac keyboard shortcuts

| Shortcut | Does |
|---|---|
| ⌘R | Find jobs |
| ⌘. | Stop a search |
| ⌘1 – ⌘9 | Switch pages |
| ⇧⌘K | Check a job for scams |
| ⇧⌘U | Add or replace your resume |
| ⌘, | Settings |
| ↑ ↓ · Space · Return · S · H · C | In the job list: Move · Details · Apply · Save · Hide · Company page |
| Return · A · → · S · H | In Apply mode: Apply · Mark applied & next · Skip · Save · Hide |

## Questions

**Is it really free?** Yes. No account, no subscription, no ads.

**Where is my data stored?** Application tracking, saved jobs, saved searches and résumé details are stored locally on your device. On Mac, the existing application support folder retains its old name. Mobile data is not synchronized with Mac. Searches make network requests to job sources; exports are saved wherever you choose.

**Does it apply for me?** No. It finds and checks jobs, opens the employer's application page and gives you ready-made answers to paste. You apply yourself, and JobPerch helps you track it.

**Why can't it search LinkedIn or Indeed directly?** Those sites don't allow apps to read their listings. **Quick searches** open them in your browser, already searched for you.

**What happens to my settings when it updates?** Nothing. They stay in your data folder, and a backup is saved before every update. You can also back up or restore by hand in *Settings › Comfort & data*.

## For developers

| Folder | What's in it |
|---|---|
| [`swift/`](swift) | The app (SwiftUI) and its engine, ScoutCore. Run the tests with `cd swift && swift test`. |
| [`mobile/`](mobile) | Native universal iPhone/iPad SwiftUI app and Xcode project. |
| [`tools/`](tools) | The shared-list robot and the employer and job-board checkers, in Swift: `swift run --package-path tools scout-tools discover` (or `probe-companies`, `probe-boards`). |
| [`scripts/`](scripts) | Employers and job boards waiting to be checked by `probe-companies` and `probe-boards`. |
| [`catalog/`](catalog) | The shared company and job-board list the robot keeps up to date. |
| [`dist/`](dist) | The current DMG, the update zip and `latest.json`, which installed copies check. |

Everything is Swift. Releases are built and tested on GitHub Actions ([`swift.yml`](.github/workflows/swift.yml)). Running it with **publish: release** builds a universal app, tests it, posts the DMG, creates a GitHub Release, and checks that the update downloads and starts.

Mobile simulator builds run on Intel and Apple silicon through [mobile.yml](.github/workflows/mobile.yml). Physical-device tests and mobile distribution are separate from Mac releases.

## Trademarks

Company and job-site names are used only to identify employers and sites. JobPerch isn't affiliated with or endorsed by any of them, and it doesn't use their logos.

## Mac, iPhone and iPad

Keep search, matching, achievements and tracking rules in ScoutCore so changes reach all three platforms. Review both the Mac interface and the [iPhone and iPad app](mobile/README.md) when changing visible behavior. Run the shared tests, verify the Mac build, and check compact and regular layouts before release.

The Mac updater delivers Mac releases. The universal mobile target is in development and needs separate signing and distribution. Device data is local.
