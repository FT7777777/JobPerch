<p align="center">
  <img src="swift/Assets/AppIcon-1024.png" width="128" alt="JobPerch icon: a mint bird perched inside a magnifying glass on deep evergreen">
</p>

<h1 align="center">JobPerch</h1>

<p align="center">
  <b>Find remote, hybrid and in-office jobs in the states you choose.</b><br>
  Native SwiftUI apps for Mac, iPhone and iPad. Mobile builds are available from source; GitHub releases currently publish the Mac app.
</p>

<p align="center">
  <a href="https://github.com/Fahad-Tharani/JobPerch/raw/main/dist/WFHScout.dmg"><b>⬇︎ Download for Mac</b></a> ·
  <a href="https://github.com/Fahad-Tharani/JobPerch/releases">Mac releases</a> ·
  <a href="CHANGELOG.md">Changelog</a>
</p>

<p align="center">
  <img alt="Latest release" src="https://img.shields.io/github/v/release/Fahad-Tharani/JobPerch?label=version&color=0f766e">
  <img alt="macOS 14 or later" src="https://img.shields.io/badge/macOS-14%2B-1d4ed8">
  <img alt="iOS 17 or later" src="https://img.shields.io/badge/iOS-17%2B-7c3aed">
  <img alt="iPadOS 17 or later" src="https://img.shields.io/badge/iPadOS-17%2B-7c3aed">
  <img alt="Built with SwiftUI" src="https://img.shields.io/badge/built%20with-SwiftUI-0e7490">
  <img alt="Free" src="https://img.shields.io/badge/price-free-15803d">
</p>

**Search help: Use the question-mark button beside result search for operator syntax and examples. Choosing a sample applies it to the current results without starting a network search. The same guide is available on Mac, iPhone and iPad.

**Search shortcuts:** Combine shortcuts with your current query from results or a saved search. Up to 50 pins are kept on the device; when the list is full, choose whether to replace the oldest pin. Work setup shortcuts can show hybrid or in-office listings that state both pay and location. See the [changelog](CHANGELOG.md) for the latest changes. Saved results reflect the time of the search, not current availability.

**Search presets:** 67 occupational job types and 112 grouped choices for occupations, date ranges, work arrangements, employment types, pay and benefits, schedules and sources. Presets change the indicated settings; review the active options before searching. Focused searches query role names first. The Mac search filter popover fits its controls, and the waiting logo celebrates randomized one-to-five-minute corner hits, keeping the deadline between searches.

**Latest refinements:** Mac updates save and back up core data before replacement, wait until searches and applications are closed, protect against downgrades, and reopen the installed app after the old process exits. The data directory, browser storage, archives and preferences are unchanged. Browser back/forward and history recovery are updated across all three platforms.

## Get JobPerch

| Platform | Requirements | Availability |
| --- | --- | --- |
| Mac | macOS 14 or later, Apple silicon or Intel | [Download the DMG](https://github.com/Fahad-Tharani/JobPerch/raw/main/dist/WFHScout.dmg) |
| iPhone | iOS 17 or later | [Build from source](mobile/README.md) |
| iPad | iPadOS 17 or later | [Build from source](mobile/README.md) |

JobPerch searches employer career pages and job boards, compares openings with your résumé, and keeps your shortlist and application history on your device. No JobPerch account, subscription or ads.

JobPerch’s default evergreen accent adapts to light and dark appearance on Mac, iPhone and iPad. Choose a different accent in Settings if you prefer.

## Install

**Mac** — Open the DMG and double-click JobPerch. Existing WFH Scout or WFHbook users can choose **Check for Updates**. The installer and update files retain the WFHScout name for compatibility. Updates replace only the app bundle, not the Application Support folder or preferences. Core JSON data is backed up before installation; browser cookies and individual archives stay in their existing locations but are not included in that JSON backup. See the [current Mac update feed](dist/latest.json) for the version available to installed copies.

**iPhone and iPad** — Open [JobPerch.xcodeproj](mobile/JobPerch.xcodeproj) in Xcode 16 or later and select an iOS simulator. Physical devices require signing. TestFlight and App Store distribution are pending.

## Search and filter

Remotive and We Work Remotely use their full public listings feeds rather than narrow role-specific requests. Remotive's delayed public feed is cached for up to six hours on-device; its original retrieval timestamp is retained. Coverage depends on provider availability, eligibility, credentials and filters—no app can search every job or employer.

All sidebar destinations use compact inline headings on Mac, iPhone and iPad; the iPad subtitle sits beside its title. In Jobs, filter current results directly beside the network search controls; choose the suggestion menu or press Command-F to focus the field. Keyword relevance sorting prioritizes matching titles and employers.

Use `retrieved:24h`, `retrieved:7d` or `has:retrieved` to filter by last successful retrieval. Retrieval is not proof a listing is still open. Choose **Recently retrieved** to order listings by the last successful retrieval; unknown and future times sort last. Use `has:hourlypay` to require a positive normalized hourly pay estimate, and `has:application` (or `has:applylink`) for a supported HTTPS application address. Neither proves a job is available or legitimate. Use `has:education` (or `has:degree`) to find stated education details and `has:location` for nonblank location text. Two shortcuts combine education with location or pay. Use `has:experience` for listings with stated experience details, `has:direct` for direct-source/application-link signals, and `is:entrylevel` for listings that explicitly indicate entry level or no experience needed. Unknown flag groups do not silently match all listings. Search selection is reused when only surrounding whitespace changes. Company and skill refinements are prepared once per result pass and match with or without accents.

In **Search shortcuts → Pay & applications**, find paid training with listed pay, paid time off with health insurance, or retirement benefits. Try `has:pto|retirement` for either benefit or `has:paidtraining has:pto` for both paid training and time off. These filters match mentions in the posting. Check eligibility with the employer.

Use `has:equipment has:healthinsurance` to look for listings mentioning both benefits, or `has:equipment|healthinsurance` for either.

Use `mode:remote is:nationwide` to narrow results to remote listings that accept applicants across the United States. Use `-is:nationwide` to hide those listings.

These instructions describe the source on the main branch. Changes can appear here before they reach the [latest Mac release](https://github.com/Fahad-Tharani/JobPerch/releases/latest).

1. Open **Jobs**. Choose **Options** (the sliders on mobile) to select states, work arrangements, job types and search speed. Remote is the default. The contact center preset covers phone, chat and email roles across industries. Use search shortcuts to isolate chat and email roles or part-time jobs with listed pay.
2. Start a search. The progress bar and bouncing logo stay visible until results are ready. Use the **Find Remote Jobs** button or press **⌘R** to start a search with your saved options. Scrolling the Jobs list never starts a new search.
3. Look for the **NEW** badge. With notifications enabled, a completed scan reports the total and new listings before you filter the list, even when there are zero new jobs. Stopping a scan skips the completion alert.
4. Use **Filters** to narrow the current results. Search text and filters work locally without another network scan. Quoted phrases match within a single listing field. When the title or employer is enough to decide a match, the app skips processing the full posting, including when a title or employer already matches an exclusion. As you type a more specific title or employer filter, JobPerch rechecks the current matches instead of the whole list when safe. On mobile, swipe a job to hide it. Choose **Filters → Hidden jobs only** and swipe again to restore it.

| Try this query | Find |
| --- | --- |
| `is:new -is:expired` | New listings without a past closing date |
| `mode:remote minpay:20` | Remote roles with listed hourly pay of at least $20 |
| `mode:remote state:ga` | Remote listings that accept applicants in Georgia, based on available eligibility information |
| `title:"customer service" -sales` | Customer service titles without sales matches |
| `posted:7d has:pay maxapply:10` | Recent listings with pay and an estimated application time of ten minutes or less |
| `seen:24h` | Jobs that JobPerch first found in the last 24 hours, even if they lack a posted date |
| `is:retained` or `-is:retained` | Show or hide listings carried over because a source search didn’t finish |

**More Job Sites** brings quick topics and browser searches together. Choose a topic or type your own, then pick a site such as LinkedIn, Indeed or Glassdoor. Open it from the sidebar on any platform. On iPhone, tap the sidebar button at the bottom. These web searches open separately from the automatic scan. Filter sites by name or purpose, including employer career-page platforms; opening more than ten searches at once requires confirmation on Mac. Some sites use Google results or ignore date filters.

## Save a search or follow new jobs

- **Pin search text** to reuse a filter on another list. Choose **Edit a pinned search** to adjust a stored query without changing its position or the current results, or **Move pinned search to top** for a frequently used shortcut. Three new shortcuts cover recently retrieved paid jobs, direct entry-level roles, and equipment with health insurance.
- **Save search** to keep a snapshot of all or filtered jobs. Choose **Save and review** to open it right away and count the review toward new achievement tiers. Compare two snapshots by listing ID and export added, missing, changed or common jobs as CSV, JSON or plain text. CSV exports include first-seen and retrieval timestamps, state eligibility, education, experience, benefits and skills. Changes include title, employer, employment type, category, eligibility, location, work arrangement, pay and closing date. Saved search names support multiple search words; renaming large archives runs off the interface thread. Select **Compare with previous search** for a quick baseline. JobPerch prefers the most recent earlier snapshot with the same name and shows added, missing, changed and shared counts in the picker before applying filters. The **Changed details** and **In both searches** views show the previous and current values. Use **Unchanged** for listings that stayed the same. Choose **Save as new search** to keep the jobs you’re looking at as a named shortlist without modifying the original. Completed comparison exports count toward four dedicated badges. Reviewing newly saved snapshots and exporting comparisons also earns three archive insight badges. Use **Reopen last saved search** to return to your last snapshot, or clear the shortcut from the **View** menu. Use **Whole comparison report (text)** to export counts and before/after changes without application links. A missing job may simply fall outside your latest filters.
- In **Saved searches**, choose **View → Pinned only** to find a shortlist, or **Search job titles and employers** to find past searches that contain a specific job. When you open a matching snapshot, its job-title and employer filter stays on until you clear it. Within a snapshot, filter by work arrangement, application effort, minimum or maximum pay, employment type, benefits, schedule, rating, posting or retrieval age and deadline. The shared mobile results menu offers the same additional filters. The NEW filter reflects when the snapshot was saved. In the archive menu, choose **Contains jobs new when saved** to narrow the snapshots themselves. Saved application buttons respect your configured browser.
- **Saved → Job alerts** lets you choose title phrases, job types, pay, rating, employer verification and résumé match. Hidden, applied and expired jobs are excluded from alert counts. Paused alerts remain available for browsing.
- **Save a job** to revisit it in your application queue. Review the listing, check the employer and prepare answers or a cover note. You decide when to submit and mark it applied. In the JobPerch browser, choose **Autofill** and turn off any proposed answer you want to skip. Multiline answers and cover notes are supported. On iPhone and iPad, open **Cover note and answers** for the job first. Changed or replaced controls are skipped. You submit the form yourself.

**Search shortcuts** groups the built-in filters by timing, pay and applications, work setup and eligibility, or roles and qualifications. Personal pins stay above the groups. **Add to current search** combines a shortcut with your existing query without replacing it. Finish an unfinished filter before combining, and an already appended shortcut isn’t added again just because its spaces differ. Extra spaces between filters no longer create a duplicate pin or restart local filtering; spacing inside quoted phrases is preserved. Shortcuts include direct applications closing within three days, listings JobPerch first saw in the last day, and remote jobs with recorded U.S.-wide eligibility. First seen is not the employer’s posting date, and recorded eligibility is not independent verification.

Relevance ranking stops scoring an obsolete query when you type a new one, for both live results and saved searches. Ranking sorts compact scores and positions rather than storing whole jobs in its temporary score buffer. Saved searches can sort by unique employer count. Sorted and filtered archive rows stay attached to their original listing. Each saved search shows when it was captured and reminds you that the saved results don’t establish current availability. If filtering leaves no saved jobs, clear the filters without changing the sort; an empty comparison category can show jobs in both searches or return directly to the saved snapshot. Search to Shortlist badges recognize completed scans and saved snapshots. Unfinished starter-search and Search to Shortlist badges now open Jobs directly. Starter goals sort by actions remaining, breaking ties in favor of started goals and in-app shortcuts. Saved-search comparisons also identify changes in education, state eligibility, experience, schedule, equipment, benefits, requirements and skills without counting reordered labels as changes.

**Recently opened** lists up to five saved searches for quick access. Choose **Recently opened only**, **Name A–Z**, **Smallest first**, or **Recently opened first** from View; pinned searches still come first. Choose **View → Clear recently opened** to remove those shortcuts without deleting saved searches. You can also **Pin this search** right from a saved search’s detail view.

## Finding your way around

Mac, iPhone and iPad share sidebar destinations, company initials and daily progress. Mac page headings are slightly larger and scale with text settings. On Mac, click the progress ring in the lower-left corner to open **Today**. Choose the résumé to replace it, the gear for Settings or the clock for search history. Each device reopens your last sidebar tab after quitting or updating. Turn off **Reopen the last tab after quitting or updating** in **Settings → Appearance** to use your chosen start page every time. The progress and résumé panel stays at the bottom while the sidebar scrolls. The application switcher appears above the panel when a form is open.

On iPhone, the bottom shortcuts take you to Today, Jobs, Saved and Applied. Open the sidebar for the remaining pages. On mobile, use **Settings → Appearance** to choose a start page, accent and job card details. Use the plus on two or three job cards to compare them. Open **Today** for daily picks, your achievement goal and market insights.

## Applications and progress

Open listings inside JobPerch or in your external browser. If the Mac app quits when you click **Apply**, use **Open in External Browser** from the listing while you update. The 2.5.146 source changes isolate the application and sign-in window sizing and use stable, compact toolbar controls. They retain the in-app browser’s existing privacy and application tools. Use the checklist to keep track of each application. Record notes and follow-ups, prepare for interviews, export calendar invitations and compare offers. Today suggests the closest unfinished achievement. When no badge is pinned, you can also pin the suggested goal in one step from Achievements. Tap **Set goal** to keep it in view, or pick another in Achievements. Use **Browse this goal’s category** to see related badges without your other achievement filters. After earning it, use **Pin next goal** to continue, preferably with a badge in the same category, or return to suggestions. Choose **Recently earned** in Achievements to see your eight latest badges, or **In progress** to see started badges closest to completion. Progress labels show what’s left, including a **One away** badge marker. Choose **Quick wins** to order unfinished badges by remaining steps. Choose **Not started** to discover untouched goals, shortest first, or **Starter goals** to find unfinished badges with goals of one to three steps. Some pinned goals also give you a shortcut to the JobPerch tool that can help you earn them.

On iPhone and iPad, go to **Settings → Application browser and history → Use JobPerch browser controls** for zoom, Find on Page, page-load progress, parameter-free link copying, privacy-conscious browser diagnostics, an editable address with local suggestions, site change notices, bookmarks and optional tracker blocking. Visited-page history is independently opt-in and excludes private sessions. Failed mobile loads no longer enter history; navigation errors use safe, shared messages without exposing raw URL text. Normal JobPerch web views use their own website data. Clear that data in the same settings screen. Long-press an application link for a private session with temporary website data and no entry in launch history. The optional JobPerch browser confirms reloads and returns to the original listing before leaving the current page. If a page fails, retry it without resubmitting the form. On iPhone and iPad, **Pages in this tab** shows the current tab’s back and forward history without adding it to saved history. Filter this tab’s pages by title or domain. Use the optional iPhone and iPad browser’s **Page zoom** presets, tap the zoom percentage to reset, or choose **Reload without cache** for a fresh copy of the page. Use **Manage bookmarks** in the optional iPhone and iPad browser to search, pin, rename or remove bookmarks without leaving your tab. Bookmark management is unavailable in private tabs. On all three platforms, search bookmarks by name or address and choose Pinned only to narrow the list. **Saved browsing history** lets you search, reopen or remove saved pages in the optional iPhone and iPad browser, or clear the list without deleting cookies. You can copy the full page address as well as a clean link. Full copies that may contain private information ask for confirmation on Mac, iPhone and iPad; full mobile copies stay on the device and expire after two minutes. Tap the hostname or open **Website and privacy** to review domain changes, tracker protection and how the session stores data. The default mobile browser is still the Safari view.

In the optional iPhone and iPad browser, choose **Browser Actions (…) → Open original job privately** to reopen the original listing in a separate private view. Close it to return to your current page. The private view does not use your regular JobPerch cookies or save browser history or bookmarks. Mac already offers this action.

Choose **Browser Actions → Enter focus mode** on iPhone or iPad to get more page space. **Show browser controls** restores the toolbar without navigating or reloading.

Open **Website and privacy** to see **Recent sites in this session**. It lists up to eight unique domains from the current browser session, not full links; revisiting a domain moves it to the newest position. Saved history searches also recognize percent-encoded accented text. The list disappears when the browser closes. Choose **Copy current domain** to copy the hostname alone; address suggestions recognize accented bookmark names and decoded page paths.

Mac also supports scheduled searches, multiple open application windows and downloads. If optional tracker protection fails to initialize on mobile, retry it, continue without protection for that session only, or open externally. Mobile searches run in the foreground. Data stays separate across devices. Mobile Settings now includes Mac-compatible JSON backup and restore for the main data store, with a local safety copy before restore. Saved search archive files and browser data are not included. See the [mobile feature and testing checklist](mobile/README.md) for remaining differences.

## Privacy and listing quality

JobPerch contacts job sources during a search. The sites you visit receive browser requests, and information you submit goes to the application site. Résumé matching runs locally. Review exported files before sharing them.

Pay requirements are configurable. Location checks, employer-source labels, scam warnings and match scores are estimates. Screening can reduce exposure to scams, but it cannot verify that a listing is legitimate or catch every scam. Explicit requests for remote control of an applicant’s device or disclosure of existing private account credentials are filtered even from reviewed companies. Confirm the opening on the employer’s official careers site before applying, and never pay to get a job. **Check a Job** can review pasted offers or optionally read a supported public HTTPS listing on Mac, iPhone and iPad using a separate nonpersistent request. Checks can contribute to the Research Regular achievement. If a page cannot be read, paste its text.

## Mac keyboard shortcuts

| Shortcut | Does |
|---|---|
| ⌘R | Find jobs |
| ⌘. | Stop a search |
| ⌘1 – ⌘9 | Switch pages |
| ⇧⌘K | Check a job for scams |
| ⇧⌘U | Add or replace your resume |
| ⌘, | Settings |
| ↑ ↓ · Space · Return · S · H · C | Move · Details · Apply · Save · Hide · Company page |
| Return · A · → · S · H | Apply · Mark applied & next · Skip · Save · Hide |

## Development

Search detail cache maintenance removes expired pages and aims to keep the cache within 128 MiB. Local browser suggestions prioritize pinned bookmarks, then exact and prefix name/domain matches and decoded path matches. A bounded top-k pass keeps large history responsive; future-dated, duplicate and unsafe addresses are excluded. Job-title and employer suggestions on all three platforms ignore accents, collapse case/accent/whitespace duplicates and prefer entries that start with your text. When fewer matches start there, suggestions beginning at a later word come before matches inside a word. Blank result searches skip unnecessary matching. Superseded result sorts stop early so newer searches and sort choices don’t have to wait for work you no longer need. Filter the saved-search archive by age, pin searches to the top, or sort by newest, oldest or largest; archive names match regardless of accents. Search recognizes explicit split-day hybrid schedules and skips irrelevant work-schedule pattern checks. Achievement search prioritizes matching badge names. Mobile shows dismissible in-app achievement notifications. Saving and successfully exporting search snapshots unlocks four archive achievement tiers, including Archive Curator at ten. Filtered snapshot names can start with the active search text. CSV and text exports construct output incrementally, and saved-search comparisons count each listing ID once and whole reports classify changes in one pass. Follow-up, interview preparation and organized application records contribute to new achievement tiers.

The [shared Swift package](swift/Sources/ScoutCore) powers search, alerts, résumé matching, saved results and achievements. The [Mac interface](swift/Sources/WFHScout) and [universal mobile target](mobile) use SwiftUI.

Run `swift test --package-path swift` on a Mac. [Mac builds](.github/workflows/swift.yml) and [mobile simulator builds](.github/workflows/mobile.yml) use Intel and Apple silicon runners, and validation continues independently even when another architecture has already published. A successful simulator build still requires follow-up testing on physical devices.

The [catalog](catalog) contains employer and board data. [Swift tools](tools) maintain that catalog. The [distribution folder](dist) contains the Mac installer and update feed.

Company and job-site names identify the sources. JobPerch is independent of those companies.

After a scan, Jobs keeps the result total in view. Choose **Search details** for the full breakdown of excluded listings; **Search options** still controls what the next scan looks for. On Mac, page subtitles wrap when the window is narrow.

The sidebar separates **Search** from **Your job search**. Open **Search History** directly from the sidebar or the Mac **Go** menu. **Today**, **Saved**, and **Applied** are grouped with your progress.

JobPerch flags requests to deposit a check and forward the surplus, including on reviewed employer listings. Warning signals can reduce risk; an unflagged listing is not guaranteed safe. Résumé matching distinguishes skills you use from those you explicitly say you’re still learning or lack, and avoids a near-perfect score when the listing clearly requires a skill the profile does not establish. Refresh an existing résumé profile to pick up improved text extraction.

Scoped skill searches recognize equivalent wording, such as `skill:kyc`, `skill:aml`, or `skill:"contact centre"`. Résumé matching uses the same labels for customer support, financial operations, and common tools, without treating distinct skills like payment disputes and chargebacks as interchangeable. Refresh your résumé profile to pick up newly recognized skills.

Open **Settings → Updates → What's New** to browse or search the full bundled release history through your installed version. Release notes work offline.

The application browser gives different guidance for going offline, an unreachable site, an address it can’t find, and failed redirects. It also distinguishes a missing or removed application page from a temporary server problem. Copied browser diagnostics report a permitted hostname, valid HTTP status, known error label or code, and browser protection settings. If a response is unsupported, the report omits the hostname and status instead of attributing it to a different page. Raw errors and full URLs are not included. Private iPhone/iPad diagnostic copies stay on-device and expire after two minutes.
