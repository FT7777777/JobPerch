# JobPerch for iPhone and iPad

Open JobPerch.xcodeproj in Xcode 16 or later. Select JobPerch and an iOS 17+ simulator. Run with Command-R. For a physical device, start with the [first iPhone or iPad test](FIRST-DEVICE-TEST.md). Use one disposable test bundle identifier throughout the test so reinstalls can verify persistence. The production bundle ID is provisional.

The universal target uses the Mac sidebar groups at all widths and compact inline navigation titles, with bottom shortcuts on compact screens. It links the local ScoutCore package used by the Mac app. The shared posting cache is maintained at startup and after a scan, with a 128 MiB target. The mobile build check compiles for the simulator and checks both device families and packaged resources. Mac releases and mobile distribution are independent.

The same 67 occupational job types and 112 grouped search presets and role-first source queries are available on iPhone and iPad. Keyword relevance sorting and tracker-setup recovery are shared with the corresponding search and browser tools. More Job Sites supports multiword provider filtering and employer career-page web searches. Archives can sort by distinct employers, and Search to Shortlist badges reward scans and snapshots. The shared waiting logo schedules a randomized corner hit every one to five minutes, keeping the deadline between searches. Overdue hits wait for the next visible search; actual search progress is independent.

Each device remembers its last tab across launches and updates. Disable this in Settings → Appearance for a fixed start page.

The default evergreen accent adapts to light and dark appearance. You can still choose a different accent in Settings.

## Mac feature parity roadmap

The goal is equivalent user-facing capabilities on iPhone and iPad, with native mobile alternatives where macOS-only APIs cannot be ported directly. Implementation and validation are tracked separately.

| Area | Mobile status |
|---|---|
| Shared search, job presets, advanced filters, state selection and speed modes | Implemented, including shared title and employer autocomplete; build and device validation pending |
| Saved jobs, search archives, CSV/JSON/text exports, résumé matching, tracking and achievements | Implemented, including off-main archive renames, unique listing comparisons, incremental exports and preparation badges; device validation pending |
| Today dashboard, goals, energy, weekly reports and insights | Daily goals, energy, daily picks, deadlines, follow-ups, weekly report, history and market insights implemented |
| Employer directory, discovery controls and quick job-site searches | Searchable employer directory, add/enable employers, catalog refresh, discovery and job-board controls and More Job Sites implemented. Advanced management remains |
| Full scam-check UI, company research and verification details | Manual scam check, explicit linked-page reading and achievement counters implemented; employer research links implemented. Other verification details remain |
| Application browser, apply queue, prepared answers and cover notes | Safari view, external fallback, optional grouped launch history, editable bookmarks, per-job checklist, saved-job queue, ranked local address suggestions inside the WebKit browser, optional visited-page history, cleaned history, editable per-job drafts and shared cover notes implemented. Optional WebKit controls include Find, zoom, loading progress, parameter-free link copying, privacy-conscious HTTP diagnostics, host changes, private sessions, tracker blocking and website data removal. Reload and original-page actions confirm before leaving a loaded page; failed pages have a retry action that does not resubmit forms. **Pages in this tab** lets you jump through this session’s back and forward history without saving it, including in private tabs. Filter this tab’s pages by title or domain. Use zoom presets or reset from the percentage button, and confirm **Reload without cache** for a fresh copy of the page. Multiple windows, file downloads and session restoration remain |
| Alerts, reminders, calendar integration and interview/offer tools | Follow-up dates, interview prep, meeting links, calendar file export, offer tracking and comparison implemented. Job alert editing and scan completion notifications implemented. Scheduled reminders remain |
| Full settings, data backup/restore, accessibility and customization | Start page, theme, accent and job cards implemented. Mac-compatible main data store backup and restore implemented; saved archive and browser data backup and additional preferences remain |
| Background scheduling and app updates | Need iOS-compatible equivalents; iOS background execution is system-controlled and distribution uses App Store/TestFlight, not the Mac updater |

Before paying for distribution, require successful current Mac and mobile CI, essential parity implementation, a stable bundle identifier and a documented device-test plan. Physical-device testing and signing remain separate.

## Where to find features

Open More Job Sites from the sidebar for browser searches. On iPhone, tap the bottom sidebar button. Saved contains job alerts and the application queue. Settings contains browser preferences and the résumé profile. Jobs keeps search, save, export and filter actions in two compact rows. Swipe to hide or restore. Use Filters for favorites, saved or hidden jobs. Today shows a shared achievement goal card. New achievements show a dismissible in-app banner. Saving snapshots and successful search-result exports count toward archive badges. Choose **Save and review** to open a new snapshot immediately and progress toward dedicated review badges. Archive names match without accents and sort by newest, oldest or largest. Use the archive’s **View** menu to search within saved job titles and employers. Use **Reopen last saved search** to get back to the last snapshot, or clear the shortcut in the archive’s **View** menu. Achievement search ranks matching badge names first, and **Recently earned** shows up to eight badges. **In progress** shows only started badges you haven’t earned, closest to completion first. Settings includes local JSON export and confirmed restore for the main data store. Search preferences include completion notifications and sound.

On iPhone and iPad, **Recently opened** shortcuts and **Pin next goal** work the same way as Mac. **Website and privacy** lists up to eight recently visited domains, only for the current browser session.

Use **Browser Actions → Enter focus mode** for more page space, then **Show browser controls** to restore the toolbar without leaving the page. **Pin this search** is available in a saved search’s detail view; supported pinned goals can open the corresponding JobPerch page.

The same new structured search flags (`has:experience`, `has:direct`, `is:entrylevel`), **Quick wins** achievement mode, archive name/size sorting and recently opened filter, and domain-only browser copy are shared across Mac, iPhone and iPad. Saved-search comparisons now include changed requirements, skills, benefits and state eligibility, ignoring reordered labels. Native mobile pull-to-refresh retains confirmation in deliberate modes; the firmer custom distance threshold applies to Mac. Shared result and snapshot menus add employment type, benefits, schedule, known posting date, retrieval age and maximum hourly pay. Recent browser domains are unique, saved history search handles accented addresses, and archive review/comparison badges have a ten-step tier. The shared retrieval-date query, three new shortcuts, pinned-query reordering, recently-opened archive sort, Starter goals mode, and decoded browser suggestions are also available on mobile. Mobile browser navigation now ignores stale completion callbacks and records only successful allowed visits; errors are sanitized using the same messages as Mac. Recently retrieved ordering, richer CSV fields and Archive Curator are shared. Device testing remains necessary.

Record the installed version and mobile build when testing search shortcuts, saved results, browser recovery and achievement navigation. These features share logic across Mac, iPhone and iPad; mobile distribution is not included in the Mac release.

## Device checks before distribution

- Enable JobPerch browser controls. Verify back, forward, zoom, Find, site change notices, failed page handling and reopening a sign-in session. Open a private session and confirm that no bookmarks or launch history are added. Verify website data removal leaves Safari and bookmarks untouched.
- In a normal JobPerch browser view, enter harmless text on a test form. Open **Browser Actions → Open original job privately**. Confirm the private view opens the original address without regular browser cookies, the option is unavailable there, and closing it leaves the original form in place and adds no saved history or bookmarks.

- Hide one listing, show hidden jobs and restore it. Check favorite companies and saved-only filters. Confirm that filtering a snapshot by arrangement, rating and application time updates the filtered export.
- Compare two snapshots with a changed deadline or pay range. Use Compare with previous search, check the pre-filter comparison counts and old/new values, including the Unchanged view and whole comparison text export, then switch baselines and verify the comparison updates.

- Switch between sidebar and compact widths. Check page icons, counts, appearance and start page after relaunch. Compare two jobs from different lists and remove one.
- Combine a keyword with Only new jobs, hourly pay and Hide closed jobs. Clear the filters and confirm the original list returns. Open a prior scan and confirm the current results stay unchanged.
- Set an achievement goal, favorite a company and add application notes. Check Today and Achievements. Open an application from Drafts, then close it and verify the edits remain.

- Allow notifications, finish a search and compare the reported totals with the unfiltered list. Check a repeat with no new jobs, a stopped search and denied notification permission.
- Create overlapping alerts, pause one, edit its title phrases and confirm a new job counts only once on Today. Verify NEW badges, filtering and saved snapshot pins.
- Open More Job Sites, add a topic, test a multi-state query and relaunch. Save a checklist, rename a bookmark, filter history by date and set a badge goal.

- On iPhone, select two states, change the primary state, and choose job types and work arrangements. Run a foreground search, stop it, and repeat. Check network failure messages and results.
- On iPad, rotate and resize the window during a search; verify that the bouncing logo stays inside the available area and results remain hidden until completion. Open a job, save it and check the application link in the system browser.
- Save, rename and filter a search snapshot; export all and filtered jobs in each format. Save filtered or compared jobs as a separate named shortlist and verify that the original snapshot is unchanged. Verify pull-to-search confirmation and Reduce Motion.
- Paste a sample résumé, sort by match, and try title:"customer service" -sales and skill:Excel.
- Mark a job applied, add notes, mark a follow-up and set an interview. Verify badges and saved data after relaunch.
- Compare two saved snapshots, pick a baseline, filter added, missing, changed and common jobs and check the filtered export contains just visible jobs.
- From Saved, open the queue. Review a draft, save a template and open a listing. Verify Done returns to the job, external opening works, and history starts off. Test bookmarking, pinning, clearing history and relaunch.
- Check interview calendar export in Calendar and compare two offers. Confirm a newly tracked job leaves the queue.
- Confirm removal of an application and removal of the profile. Check Dynamic Type and VoiceOver.

This development build has device-local storage, multi-state job searches, shared occupation and search presets, foreground scans, a unified progress panel with an animated JobPerch wordmark, saved-search archives, and CSV/JSON/plain-text exports. It does not sync, schedule background searches, or include the Mac updater. Applications use the system Safari view by default. Device testing, a distribution icon check, signing and TestFlight distribution are pending.

Shared result filters include `has:education` and `has:location`; the archive can show only snapshots containing jobs new when saved. Achievement lists include Not started. Job-title and employer suggestions collapse spelling variants that differ only by case, accents or surrounding whitespace.

Shared search shortcuts can be edited in place. The hourly-pay estimate and supported application address flags, decoded path ranking in browser suggestions, and four archive insight badges are available on both mobile device families.

Shared result shortcuts now include recorded state coverage and captured requirements. Archives can sort by jobs new when saved, and browser bookmark edits retain the pinned entry when older data contains duplicates. Device testing remains separate from simulator build validation.

The shared requirement query, state-limited remote filter, cached archive counts and With shortcuts achievement view are available on both mobile device families. Mac's firmer downward trackpad gesture is platform-specific; mobile retains its native confirmation gesture.

Browser history navigation and failed-page recovery use explicit navigation tracking on iPhone and iPad. Core data writes and backup creation report failures; the Mac self-updater is not used on mobile, where installation is handled by Xcode or Apple distribution.

After a scan, **Search details** in Jobs reveals the full breakdown of excluded listings without opening Filters or Search options. The result total stays visible as the breakdown opens and closes.

On iPhone, **More** opens the full navigation list, including **Search History**, job sites, companies, and achievements. **Today**, **Jobs**, **Saved**, and **Applied** stay on the bottom bar. iPad shows the same destinations in the sidebar.

JobPerch flags requests to deposit a check and forward the surplus, including on reviewed employer listings. Warning signals can reduce risk; an unflagged listing is not guaranteed safe. Résumé matching distinguishes skills you use from those you explicitly say you’re still learning or lack, and avoids a near-perfect score when the listing clearly requires a skill the profile does not establish. Refresh an existing résumé profile to pick up improved text extraction.

Scoped skill searches recognize equivalent wording, such as `skill:kyc`, `skill:aml`, or `skill:"contact centre"`. Résumé matching uses the same labels for customer support, financial operations, and common tools, without treating distinct skills like payment disputes and chargebacks as interchangeable. Refresh your résumé profile to pick up newly recognized skills.

Open **Settings → Updates → What's New** to browse or search the full bundled release history through your installed version. Release notes work offline.

Changing a search while results are being ranked by relevance cancels the old ranking, including in saved searches. Relevance sorting keeps a compact temporary score buffer.

The shared Search shortcuts menu groups built-in filters into four categories and keeps personal pins separate, including in saved-search results. Use **Add to current search** to combine a shortcut with your current query. If you’re still typing a filter, the menu tells you to finish it first. Extra spaces between filters don’t create duplicate pins or restart local filtering. The shared menu includes direct applications closing soon, jobs first found in the last day, remote jobs with recorded U.S.-wide eligibility, and hybrid or in-office jobs with pay and location listed.

Starter-search and Search to Shortlist achievement shortcuts open Jobs on iPhone and iPad without changing badge progress. Starter goals put badges with fewer actions left first.

Sorted and filtered saved rows keep their listing identity, and job titles are VoiceOver headings. Saved-search details show the capture date and time and distinguish the snapshot from current availability. An empty saved-search result shows a direct way to clear filters without resetting the sort, or to see jobs in both searches from an empty comparison category.

The optional in-app browser gives distinct guidance for offline, address, connection and redirect failures. A missing or removed page gets different guidance from a temporary server failure. Copied browser diagnostics report a permitted hostname, valid HTTP status, known error label or code, and browser protection settings. Raw errors and full URLs are not included. Private iPhone/iPad diagnostic copies stay on-device and expire after two minutes.
