# WFH Scout

Find real remote jobs with pay listed — straight from employers' own career sites. Free Mac app.

WFH Scout is a native Mac app that checks ~500 employers' own hiring systems (Workday, Greenhouse, Lever, iCIMS, Oracle, UKG, Workable and more) plus free remote job boards (and Adzuna, Jooble and USAJOBS with free keys), and keeps only jobs that are:

- **fully remote** and open anywhere in the US (or in Georgia)
- in the job types you pick, out of 21: customer service, data entry, healthcare billing, insurance claims, IT support, sales, bookkeeping, banking, HR, marketing, writing, design, project coordination, tutoring, translation, legal, logistics, AI training, real estate, software and clinical (plus any titles you add)
- **pay listed**, recently posted, and not senior/manager roles
- free of common scam signs (Telegram/WhatsApp interviews, equipment purchases, check deposits, fees, commission-only)

Also: resume match scores, an Applied tracker with CSV export, automatic morning searches with Mac notifications, bookmark import (Raindrop, Chrome, Safari), and one-click updates. No account, no AI, and your data stays on your Mac.

## Install

1. **[Download WFH Scout (DMG)](https://github.com/FT7777777/WFH-Scout/raw/main/dist/WFHScout.dmg)**
2. Open the downloaded file and double-click **WFH Scout**. It copies itself into your Applications folder and opens.

**First time only:** WFH Scout isn't registered with Apple, so macOS may block the first open. Click **Done**, then go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to WFH Scout, and confirm. You only do this once.

**Updates:** when a new version is out, WFH Scout shows an **Update now** button. One click installs it, with no download, warning or System Settings. It also cleans up old installers for you.

## For developers

Written in Go. The Mac window uses AppKit and WebKit through [purego](https://github.com/ebitengine/purego) (included in `third_party/`, Apache 2.0), so it builds without a Mac. `scripts/build.sh <version> "<notes>"` cross-compiles a universal (Apple silicon + Intel) app into `dist/WFHScout.zip` and `dist/WFHScout.dmg` (built by `scripts/mkdmg.py`, no Mac needed) and writes `dist/latest.json`, which the app checks for updates. No GitHub Actions are used.
