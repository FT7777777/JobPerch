# WFH Scout

Find real remote jobs with pay listed — straight from employers' own career sites. Free Mac app.

WFH Scout checks 250+ employers' own hiring systems (Workday, Greenhouse, Lever, iCIMS, Oracle, UKG, Workable and more) plus 9 free remote job boards, and keeps only jobs that are:

- **fully remote** and open anywhere in the US (or in Georgia)
- in data entry & admin, customer service, healthcare admin & billing, or insurance claims & benefits (plus any job titles you add)
- **pay listed**, recently posted, and not senior/manager roles
- free of common scam signs (Telegram/WhatsApp interviews, equipment purchases, check deposits, fees, commission-only)

Also: resume match scores, an Applied tracker with CSV export, automatic morning searches with Mac notifications, bookmark import (Raindrop, Chrome, Safari), and one-click updates. No account, no AI, and your data stays on your Mac.

## Install

Open **Terminal** and paste:

    curl -fsSL https://raw.githubusercontent.com/FT7777777/WFH-Scout/main/install.sh | bash

It installs WFH Scout in your Applications folder and opens it. Future updates install from inside the app (**Update now**).

## For developers

Written in Go (no dependencies). `scripts/build.sh <version> "<notes>"` cross-compiles a universal (Apple silicon + Intel) app into `dist/WFHScout.zip` and writes `dist/latest.json`, which the app checks for updates. No GitHub Actions are used.
