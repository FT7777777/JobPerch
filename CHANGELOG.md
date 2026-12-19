# JobPerch releases (formerly WFHbook and WFH Scout)

Every version installs itself automatically. To install fresh, download the latest DMG from the [README](README.md#install).

## 2.5.182 — Dec 19, 2026
- Choose individual answers in the autofill preview on Mac, iPhone and iPad. Fill multiline answers, cover notes and numeric years of experience.
- Skip changed or replaced fields and recheck dropdown choices before filling. Applications stay under your control.

## 2.5.181 — Dec 19, 2026
- Recheck field visibility, sensitive labels and the displayed label immediately before filling a reviewed application form. Skip fields that changed after preview, even when the page address did not change.
- Report when fields became hidden or changed between preview and fill.

## 2.5.180 — Dec 19, 2026
- When all 50 saved-search pins are used, offer an explicit option to replace the oldest. Reusing an existing pin moves it to the top without removing another query.
- Reviewed browser autofill skips fields hidden visually or from assistive technology, so only visible, empty fields are offered for review; existing sensitive-field and ambiguous-choice safeguards remain.
- Keep the saved-search behavior shared across Mac, iPhone and iPad, with regression coverage for the replacement policy.

## 2.5.177 — Dec 19, 2026
- Remove pull-to-search gestures and their settings from Mac, iPhone and iPad.
- Keep repeat searches available through the Jobs search button and the ⌘R shortcut on Mac.

## 2.5.176 — Dec 19, 2026
- Give the JobPerch bird a stronger, springy squash and rebound when it reaches a corner during search.
- Make Mac pull-to-search recognize the device's actual trackpad direction, accommodate the Jobs list's top inset, and keep the full deliberate-pull threshold.
- Make iPhone and iPad start a new search when a native pull completes, without an extra confirmation step; expose the feature as a clear on/off control.

## 2.5.175 — Dec 19, 2026
- Make the Mac page heading slightly larger and keep it legible at every text scale.
- Keep the change in the shared navigation layout while iPhone and iPad retain their native inline title treatment.

## 2.5.174 — Dec 19, 2026
- Keep update archive URLs on the old owner alias so versions before 2.5.173 accept the package; newer versions check the renamed repository first and accept both official owner paths.
- Verify compatibility redirects and downloaded package checksums as part of release publishing.

## 2.5.173 — Dec 19, 2026
- Point in-app updates, catalog checks, release links and documentation to the renamed GitHub owner, while retaining old-owner aliases so existing installations can still locate official releases.
- Add regression coverage for the new repository and legacy update URLs.

## 2.5.172 — Dec 19, 2026
- Add shared search syntax help beside result search on Mac, iPhone and iPad. Apply an example directly to the current list; the guide clarifies that result filters don’t start a new scan.
- Add regression coverage for the guide examples. Search, saved-search pins, browser autofill and achievement filters remain powered by shared cross-platform logic.

## 2.5.171 — Dec 19, 2026
- Fix test-source escaping in the large-history browser regression fixture.

## 2.5.170 — Dec 19, 2026
- Fix a regression-test escaping issue found by the release build before publishing.

## 2.5.169 — Dec 19, 2026
- Keep browser address suggestions responsive with thousands of local history entries. Rank only the best requested matches instead of sorting the full history, while deduplicating URLs before selection.
- Add regression coverage for large duplicate histories; behavior and ordering stay aligned on Mac, iPhone and iPad.

## 2.5.168 — Dec 19, 2026
- Correct a saved-search bounds regression found during release review and remove outdated mobile-development labels.

## 2.5.167 — Dec 19, 2026
- Keep pinned search storage bounded to 50 queries and 512 UTF-8 bytes per query, so a long-lived shortcut menu stays responsive. Existing short pins are preserved across devices and app updates.
- Refresh the platform matrix and browser, saved-search, résumé matching, and achievement descriptions for Mac, iPhone, and iPad.

## 2.5.166 — Dec 19, 2026
- Preview browser autofill matches before filling. JobPerch applies only reviewed fields that remain blank, reports skipped fields, and keeps sensitive, ambiguous, street-address and employer-website fields manual.
- Add browser autofill buttons to Mac, iPhone and iPad using saved details and résumé-based drafts.

## 2.5.165 — Dec 18, 2026
- Reopen the last tab on Mac, iPhone and iPad after quitting or updating. Turn this off in Settings → Appearance to use a fixed start page.
- Keep the Mac progress and résumé panel anchored at the bottom left while the sidebar scrolls. The application switcher now appears above the panel so opening or closing a form leaves the controls in place.

## 2.5.164 — Dec 18, 2026
- Filter listings by paid time off (`has:pto`), paid training (`has:paidtraining`) or retirement benefits (`has:retirement`). New Pay & applications shortcuts pair paid time off with health insurance and paid training with listed pay, or show jobs mentioning retirement benefits.

## 2.5.163 — Dec 18, 2026
- Add two Work setup shortcuts for hybrid and in-office jobs that list both pay and location. Combine either shortcut with your current search or use it on saved results. Listings with a known past closing date are excluded.

## 2.5.162 — Dec 18, 2026
- Group built-in search shortcuts and add them to the current query without replacing it. New shortcuts cover direct applications closing within three days, jobs first found in the last 24 hours, and recorded U.S.-wide remote eligibility.
- Stop ranking results for a superseded query and keep temporary sort data compact. Extra spaces between filters reuse cached results and don’t create duplicate pinned queries; quoted phrases retain their spacing.
- Show when a saved search was captured, keep each row tied to the same listing after sorting or filtering, and make it easier to clear filters or move to the jobs in both searches from an empty comparison.
- Distinguish offline, unreachable, missing-page and temporary server failures in the application browser. Copied diagnostics omit full URLs and avoid attributing unsupported responses to the wrong site.
- Put starter achievements closest to completion first and link unfinished starter-search and Search to Shortlist goals directly to Jobs.
- Show the mobile build number in Settings for iPhone and iPad testing. Mobile distribution remains separate.

## 2.5.161 — Dec 18, 2026
- Shrink the Mac page heading and wrap subtitles in narrow windows. Keep search totals visible on all platforms and put the full excluded-listing breakdown behind a separate Search details control, independent of Search options.
- Group search and application pages more clearly, put Search History directly in the navigation, add a Mac Go menu, and label the iPhone More control.
- Flag explicit check-overpayment requests, including in reviewed listings. These warnings reduce risk but do not establish that any listing is safe.
- Use shared skill aliases in search and résumé matching, including contact-centre, KYC, and AML in its finance context. Don’t equate chargebacks with all payment disputes or treat learning-only statements as demonstrated experience.
- Browse or search the full bundled What's New history offline under Settings → Updates, without changing when the existing upgrade notice appears.

## 2.5.160 — Dec 18, 2026
- The waiting bird now has a randomized corner-hit deadline between one and five minutes. The app-level wall-clock deadline keeps advancing between searches without a background animation or timer task. If due while idle, the next visible search animates to a corner and celebrates before scheduling the next hit. Reduce Motion remains respected.

## 2.5.159 — Dec 18, 2026
- Add 50 occupation-specific presets for a total of 112, grouped into professional, creative/technology, health/science and field/service menus. Preserve states, arrangements, custom keywords and safety filters. Remote only clears the special no-in-person requirement; Any benefits clears the equipment requirement.
- Broaden automatic Remotive and We Work Remotely coverage to their documented all-listings endpoints instead of narrow queries. Upgrade older catalog specifications at runtime. Cache validated Remotive responses for six hours on-device with actual retrieval timestamps. Coverage depends on available listings, credentials, supported feeds and employer systems.
- Add six published employer career boards to the built-in seed list without re-adding removed companies. Add eleven browser-only search routes via specialist boards and employer platforms. Filter sites by name or purpose; Mac confirms large batches of browser searches.
- Saved-search archives show distinct employer counts and offer Most employers sorting, preserving pinned searches and deduplicating stored job IDs. Add three Search to Shortlist badge tiers.
- Improve safe recovery and browser failure feedback for unsupported main-frame responses. Mobile keeps external fallback; Mac continues supporting downloads.

## 2.5.158 — Dec 18, 2026
- Use a single compact title row for every Mac sidebar destination, with a smaller icon and inline subtitle. Move result search into the Jobs control panel; retain query suggestions, clearing and Command-F. Keep iPhone and iPad section titles compact and align the iPad subtitle beside the title rather than below it. Wrap controls at narrow widths; move Expand/Collapse all into the existing actions row and reduce panel spacing.
- Expand to 67 job types and 62 grouped search presets. Add medical records/coding, underwriting, travel planning, document control, grants/research and digital accessibility; add focused presets for the new types plus recruiting, dispatch, education, customer success, e-commerce and cybersecurity.
- Sort by keyword relevance across live and saved results, preferring title and employer matches without reading descriptions again. Existing filters and occupation choices remain intact.
- Keep the intended safe GET destination when Mac navigation fails. Mobile browser tracker-rule setup failures offer retry, a deliberate session-only unprotected fallback, and external browsing; diagnostics report actual protection.

## 2.5.157 — Dec 18, 2026
- Mac updates now require a successful save and verified backup of core JobPerch data before replacing the application bundle. The existing Application Support folder, bundle identity, saved-search archives, browser data and preferences remain in place; the backup covers core JSON files, not WebKit cookies or archives.
- Defer updates while a search or application window is open, including a final check after download and startup validation. Prevent duplicate checks and distinguish an unreachable/unverified update feed from being up to date.
- Prefer checksum-matched version-specific GitHub release assets over the rolling archive, reject malformed versions and wrong-tag links, and prevent opening an older installer from downgrading an installed version.
- Restart from the installed bundle only after the prior process exits, suppress restored duplicate windows, and use a process-held GUI instance lock before loading shared data. Report if the relaunch helper cannot start.
- Track back/forward/history navigation explicitly on Mac, iPhone and iPad, preserve the intended recovery destination, ignore nil or stale completion/commit callbacks, and retain external-browser fallback.

## 2.5.156 — Dec 18, 2026
- Search the posting's captured requirements directly with `requirement:zendesk` or a quoted phrase. Include captured requirement sentences in `has:requirements`; use `is:restrictedremote` for recorded limited remote state coverage, not unknown legacy coverage. Add a result shortcut. Eligibility estimates still need employer confirmation.
- Prepare unique-job and historical-new counts off the UI thread when loading saved searches. Use cached counts to sort and filter, show new-when-saved counts on archive rows, and count duplicate legacy listing IDs once while preserving the stored archive.
- Use the canonical pinned bookmark name in local address suggestions, ignoring stale duplicate labels.
- Add With shortcuts in Achievements and routes to Saved for shortlist badges.
- Require more actual downward movement on Mac pull-to-search (100 accumulated points for Deliberate, 240 for Extra firm) even on diagonal pulls; the Standard setting and mobile confirmation flows are unchanged.

## 2.5.155 — Dec 18, 2026
- Add `has:stateeligibility` for recorded US state coverage and `has:requirements` for captured skills, education, experience, schedule or setup requirements, plus two result shortcuts. Recorded coverage is not independent verification of employer eligibility.
- Build autocomplete suggestions without temporary arrays of job titles and employers; skip repeated labels before accent/case normalization.
- Sort saved searches by most jobs marked NEW when saved, keeping pinned searches first. Count each job ID once and use the first archived row consistently in detail and filtering; stored exports remain intact.
- Repair duplicate and unsafe legacy browser bookmarks when saving or editing; retain the pinned entry and its pin status.
- Add Archive Expert for ten saved-search reviews and ten comparison exports, and link research achievement goals directly to Scam Check.

## 2.5.154 — Dec 18, 2026
- Use `has:hourlypay` for a positive normalized hourly pay estimate and `has:application` (alias `has:applylink`) for a syntactically supported HTTPS application address. Add a combined shortcut. These signals do not verify wages, vacancies or employer identity.
- Edit pinned result queries in place, keeping their position and rejecting empty or duplicate shortcuts. This does not change the current results until the edited shortcut is chosen.
- Normalize and validate each browser suggestion once; prefer exact or prefix name/domain matches, then decoded path matches. Skip history duplicates already shown as bookmarks.
- Earn three archive insight badges for reviewing newly saved searches and exporting comparisons: Search Reviewer, Pattern Finder and Archive Analyst.

## 2.5.153 — Dec 18, 2026
- Filter listings with stated education or location using `has:education` (alias `has:degree`) and `has:location`. Add two shared result shortcuts for education plus location or pay.
- Collapse case, accents and surrounding whitespace in duplicate job-title and employer suggestions. Keep the first display spelling and prepare only unique normalized suggestions before sorting.
- Find saved searches containing jobs marked NEW when saved, not necessarily new today. Mac saved-search application buttons now respect the configured application browser, like live results; mobile continues using its browser preference.
- Filter unsafe legacy browser-history rows before matching query text, even with a blank query, without repeating URL parsing during grouping.
- Choose Not started in Achievements to discover untouched goals, shortest first, on all three platforms.

## 2.5.152 — Dec 18, 2026
- Screen explicit requests to disclose existing private account passwords or login credentials, including listings from reviewed companies. Safety notices are not treated as requests. Screening is not a guarantee.
- Read supported public HTTPS job pages explicitly from Check a Job on all three platforms, using an isolated, nonpersistent session and rejecting visibly unsafe redirect addresses. Mobile checks now contribute to the same achievement counters as Mac.
- Search browser bookmarks by accent-insensitive names and decoded addresses, filter to pinned bookmarks, and exclude unsafe stored addresses from search. Mobile can copy saved bookmark addresses.
- Build whole saved-search comparison reports with a single comparison pass and preserve their ordering.
- Earn Research Regular by checking ten jobs and opening ten job sites.

## 2.5.151 — Dec 18, 2026
- Share safe browser error messages with Mac, iPhone and iPad. Mobile ignores stale navigation completions, preserves the failed destination for explicit GET retry, and records only successful eligible pages in visited history. Error text and diagnostics no longer expose localized messages that can contain sensitive URLs.
- Add Recently retrieved ordering on all platforms and within saved searches, keeping unknown or future retrieval times at the end. This is independent of posted date and does not prove that a job remains open.
- Prepare detail refinements once for the Mac job list, rather than trimming company and skill criteria per row.
- Append first seen, last retrieved, eligible states, education, experience, benefits and skills to CSV exports. Existing columns and spreadsheet formula protection are preserved.
- Add the Archive Curator badge for saving and exporting ten searches.

## 2.5.150 — Dec 18, 2026
- Filter current results by last successful retrieval using `retrieved:24h`, `retrieved:7d` or `has:retrieved`. Retrieval is not proof of posting date or current availability. Rolling retrieval windows are recalculated rather than reused.
- Add three shared search shortcuts for recently retrieved paid roles, direct entry-level roles and roles mentioning equipment and health insurance. Move a pinned query to the top without duplicating it.
- Sort saved-search archives by recently opened first, with pinned items still first and the newest unopened snapshots following.
- Browser address suggestions match decoded, accented path text while retaining existing safe-URL checks and private history rules.
- Choose Starter goals to find unfinished badges with goals of one to three steps. Avoid rebuilding fresh application identities if there are no prior results to recover.

## 2.5.149 — Dec 18, 2026
- Prepare company and skill refinements once per filtering pass, and match without requiring accents. Existing direct filter calls keep the same matching behavior.
- Add employment type, benefits, schedule, known posting date, retrieval age and maximum hourly pay to the shared results and saved-search filter menus. These narrow current results without another network scan.
- Revisit a browser domain to move it to the newest position rather than filling the recent-sites list with duplicates. Find saved history by decoded, accent-insensitive address text; private session behavior is unchanged.
- Add ten-comparison-export and ten-immediate-archive-review achievements, with existing progress retained.

## 2.5.148 — Dec 18, 2026
- Make Mac pull-to-search more deliberate: the default distance is 62.5% higher and requires sustained movement. Standard and Extra firm also require a longer pull. Search starts only on release; the manual search button is unchanged.
- Saved-search comparisons now report meaningful changes to eligible states, education, experience, schedule, equipment, benefits, requirements and skills across all three platforms. Reordered or duplicate labels alone do not count as changes.
- iPhone and iPad retain native pull-to-refresh with confirmation for the deliberate modes.

## 2.5.147 — Dec 18, 2026
- Reuse result-filter selections when only outer whitespace changes. Add `has:experience`, `has:direct`, and `is:entrylevel` search flags; entirely unknown negated flag or work-mode groups no longer silently match every listing. Recognized alternatives remain supported.
- Filter matching, safe browser suggestions before ranking; match accented bookmark names without needing to type the accents. Copy only the current domain from Website and privacy on Mac, iPhone and iPad.
- Filter the shared saved-search archive to recently opened searches and sort by name or smallest result count. Pinned searches still come first.
- Choose Quick wins in Achievements to sort unfinished badges by remaining steps on all three platforms.

## 2.5.146 — Dec 18, 2026
- Address a remaining Mac Apply crash by isolating the browser and sign-in windows from SwiftUI window sizing, keeping toolbar controls compact during resizing, and reducing redundant browser state changes.
- Extend the browser smoke test to resize a visible application window and render a local HTML fixture without using real account data.

## 2.5.145 — Dec 18, 2026
- Fix a Mac crash when Apply opens the in-app browser. Browser windows keep their dimensions independently so changing the toolbar layout does not resize the whole window.

## 2.5.144 — Dec 17, 2026
- Filter for listings that mention employer-provided equipment or health insurance with `has:equipment` and `has:healthinsurance`. Structured search flags are parsed once per query instead of for each listing.
- Pin or unpin a saved search directly from its detail view. Supported pinned achievement goals can open the relevant JobPerch tool in one tap.
- Enter Focus Mode in the optional iPhone and iPad browser to hide the lower toolbar without reloading the page. The website, privacy cues, and a way to restore controls stay visible. Mac already supports Focus Mode.

## 2.5.143 — Dec 17, 2026
- Use `is:nationwide` for remote jobs that accept applicants across the United States, or `-is:nationwide` to exclude them. State checks avoid building temporary sets for listings outside the selected states.
- Open any of the last five viewed saved searches directly from Recently opened, and clear that list from the archive’s View menu.
- After earning a pinned achievement, pin the next suggested goal in one step. Suggestions prefer unfinished badges in the same category.
- See up to eight recent domains in Website and privacy, for the current browser session only. Mac also labels the current site and the original application side by side.

## 2.5.142 — Dec 17, 2026
- On iPhone and iPad, choose **Open original job privately** from Browser Actions to check the original application in a separate private view, without navigating away from the current page. Close the private view to return. Mac already supports opening the original job privately.

## 2.5.141 — Dec 17, 2026
- Refresh the perched-bird icon with a deeper evergreen and brighter mint palette across Mac, iPhone and iPad.
- Give the default in-app tint different shades in light and dark mode for clearer controls and selections. Custom accent choices remain available.

## 2.5.140 — Dec 17, 2026
- Use `is:retained` or `-is:retained` to show or hide older listings carried forward when a source search was incomplete.
- Save filtered or compared jobs as a separate named shortlist without changing the original snapshot. A successful save counts toward archive achievements.
- Open Website and privacy in the optional iPhone and iPad browser to compare the destination with the original domain and review tracker protection and private-session storage.

## 2.5.139 — Dec 17, 2026
- Use `seen:` to filter by when JobPerch found a listing, separately from when the employer posted it.
- Reopen your last saved search from the archive, or forget it from the View menu. Pin a suggested unfinished achievement goal in one step.
- Copy the full page address on iPhone and iPad while keeping the clean-link option. Mac and mobile confirm copies that may include private information; full mobile copies stay on the device clipboard and expire after two minutes.

## 2.5.138 — Dec 17, 2026
- Filter listings by hiring eligibility with state names or abbreviations using `state:`, without confusing an employer’s office location with where an applicant may work.
- Export a whole saved-search comparison as text with added, missing, changed and unchanged counts and before/after details, without application links.
- Show what’s left to earn a badge, including one-step-away labels and clearer accessibility descriptions across Mac, iPhone and iPad.
- Search, reopen or remove saved browsing history from the optional iPhone and iPad browser, with date filters and a confirmed clear-all option. Private tabs do not show saved history.

## 2.5.137 — Dec 17, 2026
- Skip parsing full job descriptions when a search exclusion already matches the job title or employer.
- Choose Save and review to open a new saved search immediately; reviewing fresh snapshots counts toward new achievement tiers.
- Manage, search, rename, pin and remove bookmarks inside the iPhone and iPad application browser, without leaving the tab. Bookmark management is unavailable in private tabs.

## 2.5.136 — Dec 17, 2026
- Stop sorting results when a newer search or sort choice supersedes the old one, and limit preallocated storage when filters may leave only a small set of results.
- Carry the title and employer filter into a saved snapshot’s job list, comparisons and filtered exports, with a visible control to clear it.
- Add a shortcut from a pinned achievement goal to the rest of its category.
- Add page zoom presets and a reset button on iPhone and iPad, plus a confirmed reload without cached content in the optional browser.

## 2.5.135 — Dec 17, 2026
- Make job-title and employer suggestions faster for common prefixes, and prioritize matches at the start of a word over matches inside a word.
- Search this tab’s back and forward pages by title or domain on Mac, iPhone and iPad without searching URL paths, query parameters or fragments.
- Show unchanged jobs separately from all jobs in both saved searches, label filtered comparison exports more clearly, and award three new badges for completed comparison exports.

## 2.5.134 — Dec 17, 2026
- Reuse the current shortlist when you refine straightforward job filters, and avoid reserving memory for every listing on selective searches. Queries that may broaden results scan the full list again.
- Quick comparisons prefer an earlier saved search with the same name. The comparison picker shows counts before filters.
- Add a session-only list of pages to the iPhone and iPad application browser so you can jump back or forward, including in private tabs, without saving that list. Mac and mobile share readable page-title fallbacks.
- Use In progress to see achievements you’ve started but not earned, starting with those closest to completion.

## 2.5.133 — Dec 17, 2026
- Keep quoted search phrases within individual listing fields and skip full-text processing when the title or employer already resolves a search term.
- Find past searches by the job titles and employers they contain. Browse recently earned badges using the same achievement filters on Mac, iPhone and iPad.
- Bring the Mac browser's reload and original-page confirmations and page recovery to iPhone and iPad. An explicit retry loads the page without resubmitting a form.
- Replace the house inside the JobPerch magnifier with a perched bird on Mac, iPhone and iPad.
- Filter listings that explicitly request remote control of an applicant’s device, including listings under previously reviewed employer names.
- Clarify that scam screening can miss scams; describe filtered listings and job checks as warning signals, not proof.

## 2.5.131 — Dec 17, 2026
- Expand to 50 grouped search presets across all platforms; add role-first source queries for focused searches and avoid classifying inbound/outbound logistics jobs as call-center jobs.
- Fix the nested Mac search-filter popover sizing; expose advanced search options and move display-only degree and rating filters to the list tab.
- Celebrate a bouncing logo corner hit with “Congrats, you finally did it!” without altering search progress.
- Add regression tests and refresh documentation. Native validation pending.

## 2.5.130 — Dec 17, 2026
- Recognize explicit split-day hybrid schedules and avoid unnecessary work-arrangement regular expression checks.
- Sort saved search archives by age or result count, match names without accents and keep pinned entries first.
- Add privacy-conscious mobile browser diagnostics and prioritize achievement name matches on all platforms; clear empty mobile badge filters.
- Add work-mode regression tests and update documentation. Native validation pending.

## 2.5.129 — Dec 17, 2026
- Add address entry and local bookmark/history suggestions within the mobile WebKit browser, with optional visited-page history that excludes private sessions.
- Prevent overlapping search archive saves and exports, prefill filtered snapshot names and count completed saves and exports toward three new achievement tiers on all platforms.
- Continue Mac validation on both architectures even when the other runner has already published the same version.
- Add regression tests and refresh documentation. Native validation pending.

## 2.5.128 — Dec 17, 2026
- Add Mac-compatible main-store backup and confirmed restore to iPhone and iPad, with the work performed off the UI thread.
- Validate backup file contents before replacement, require a safety backup and attempt rollback on write errors.
- Skip query matching for blank result searches, filter saved search archives by age and avoid rewriting unchanged names.
- Display dismissible achievement notifications on mobile. Native validation pending.

## 2.5.127 — Dec 17, 2026
- Rank employer and title autocomplete prefixes first and match accented names without requiring accent input; add shared autocomplete on iPhone and iPad.
- Build CSV and text exports incrementally to avoid keeping a second full copy of the exported strings in memory.
- Count unique listing IDs in archive comparisons; distinguish filtered comparison exports by filename and prevent overlapping exports.
- Drop unsafe and future-dated browser history entries, preserve newest visits and deduplicate older rows.
- Add three organized preparation achievement tiers and regression tests. Native validation pending.

## 2.5.126 — Dec 17, 2026
- Remove expired and oldest search detail cache entries toward a 128 MiB budget; run maintenance off the UI thread after scans on all platforms. Skip sorting already-prioritized scan candidates.
- Rename large saved-search archives asynchronously and keep management actions disabled while the rename completes.
- Rank exact and prefix browser suggestions ahead of partial matches within pinned, ordinary bookmark and history groups.
- Add three follow-up preparation achievement tiers. Respect Reduce Transparency and Reduce Motion on Mac, stop confetti scheduling after the celebration, and exercise solid cards in Intel UI smoke tests.
- Add cache and browser regression tests. Native build and release validation pending.

## 2.5.125 — Dec 17, 2026
- Bound the normalized posting-text cache in both result indexes, retaining complete matching even after the cache fills.
- Show a quick previous-search comparison and pre-filter added, missing, changed and common job counts in shared saved-search archives.
- Add mobile WebKit loading progress and a parameter-free copy action. Reduce unnecessary browser observation updates.
- Keep progress on already-earned achievements complete when later statistics decrease; clamp negative progress.
- Add regression tests and refresh platform documentation.

## 2.5.124 — Dec 17, 2026
- Fix a Mac jobs-screen compile regression. Avoid copying already-ranked scan results.
- Add chat/email and paid part-time result shortcuts. Compare saved listings by employer, employment type, category and eligibility as well as existing fields.
- Search saved archive names by multiple words and offer a clear-filters action. Keep browser history suggestions deterministic and exclude future-dated entries.
- Earn three research and job-check achievements across Mac, iPhone and iPad. Add regression tests.

## 2.5.123 — Dec 17, 2026
- Rate each new listing once after duplicate removal. Keep distinct job routes in application links and reuse normalized fields across repeated search terms.
- Filter saved results by arrangement, time, pay, rating and deadline. Show before-and-after changes and a pinned-only archive view.
- Add optional iPhone and iPad WebKit controls for private sessions, zoom, Find, tracker blocking, bookmarks and site change notices. Keep Safari as the default.
- Hide and restore mobile listings or narrow results to saved jobs and favorite employers. Show a suggested or pinned achievement on Today across all three platforms.

## 2.5.122 — Dec 17, 2026
- Turn the Mac sidebar footer into a progress card with Today, résumé, settings and search history shortcuts.
- Share sidebar groups, icons, company initials and progress across Mac, iPhone and iPad. Add mobile job comparison, favorites, daily picks, market insights, search history and appearance settings.
- Skip exact duplicate postings before evaluation. Combine mobile keywords with sorting and filters. Compare saved results by added, missing, changed or shared listings.
- Suggest local bookmarks and optional history on mobile. Edit answers while applying and track a badge goal on Today. Earn three new achievements for applying to favorite employers and keeping notes.

## 2.5.121 — Dec 17, 2026
- Show total and new job counts in one completion notification for full searches. Skip stopped searches and problem-only retries. Highlight new listings.
- Compact the search and filter controls. Combine browser search topics into More Job Sites and share the 50-site catalog with mobile.
- Reduce scan allocations and share résumé scoring between overlapping alerts. Exclude applied, hidden and expired listings from alert counts.
- Pin saved snapshots, open readable archives even when one file fails, set a badge goal and earn three new badges.
- Add mobile alert management, a per-job checklist, bookmark renaming, history periods and individual visit removal. Mobile distribution is pending.

## 2.5.120 — Dec 17, 2026
- Skip unnecessary scan indexes and sorting for already ordered feeds. Reuse previous result filters on backspace and add shortcuts for support roles, pay and quick applications.
- Compare saved snapshots by listing ID, filter additions off the UI thread and export the comparison. Add six badges for preparation and interview planning.
- Add an optional parameter-free copy action to the Mac browser.
- Bring the application queue, Safari view, local bookmarks, optional launch history, employer research, cover notes, reusable answers, interview prep, calendar export and offer comparison to the iPhone and iPad development target. Add badge categories and deadline details.

## 2.5.119 — Dec 17, 2026
- Prioritize fresh matching board listings for application-link verification without dropping undated or older eligible jobs. Reduce temporary allocations in duplicate handling and employer discovery bookkeeping.
- Add native mobile employer directory, company search, employer addition and enable controls, catalog refresh, on-device discovery and job-board controls.
- Update mobile parity roadmap and add coverage for stable fresh-first candidate ordering.

## 2.5.118 — Dec 17, 2026
- Replace fixed keyword batches with a bounded sliding request window after a successful probe. Preserve query order, deadlines, cancellation and rate-limit stops while filling available slots sooner.
- Reuse employer application-effort lookup across accepted listings.
- Add native mobile Today dashboard, daily goals, energy check-in, interview and offer deadlines, follow-ups, weekly report and manual scam screening. Reuse shared stats calculations.
- Update mobile parity roadmap and add sliding-window regression coverage.

## 2.5.117 — Dec 17, 2026
- Bring Mac advanced search controls to iPhone and iPad: date range, speed, sources, scam settings, pay, posting phrases, custom keywords, employment types, benefits and schedules.
- Document the remaining mobile feature parity and distribution requirements.
- Reduce broad board keyword rotation allocations without changing term order or search budgets; add regression coverage.
- Expand the bouncing animation to 24 colors and add a more elastic edge response.

## 2.5.116 — Dec 17, 2026
- Clarify Mac, iPhone and iPad support and mobile distribution limitations in the README; document current search presets, waiting screen and saved-result exports.
- Enlarge the Mac pull-to-search indicator from 31 to 76 points, with a stronger ring, larger release icon and accessible progress feedback. Gesture sensitivity is unchanged.
- Improve the bouncing wordmark with adaptive sizing, more varied motion, gradient accent, stronger squash and stretch, and safe bounds on compact displays.

## 2.5.115 — Dec 17, 2026
- Refresh the bouncing JobPerch wordmark with a bird emblem, randomized initial position, speed and edge colors, and a subtle squash effect near edges.
- Rename, search and sort saved searches by size; search jobs within saved snapshots and export all or filtered jobs as CSV, JSON or plain text. Use timestamped, sanitized export filenames.
- Keep the Mac header steady during pull-to-search and tolerate small sideways jitter after arming while preserving the firmer threshold and reversal guards.
- Add archive rename, text export and gesture regression tests.

## 2.5.114 — Dec 17, 2026
- Save named completed search-result snapshots locally outside the rolling search history; reopen, export or delete them from Saved searches.
- Export all or filtered results as CSV or JSON on Mac, iPhone and iPad. CSV escapes quoted fields and protects spreadsheet cells from formula injection.
- Make the default Mac pull-to-search firmer (320 distance, 230 ms sustained movement) and reject stale releases. On mobile, deliberate and extra-firm modes confirm before starting a search; Standard retains immediate native pull-to-refresh.
- Add archive, export and gesture regression tests.

## 2.5.113 — Dec 17, 2026
- Replace the waiting illustration with a DVD-style bouncing JobPerch wordmark that changes color at each edge and uses the available results area.
- Use a lightweight time-based animation with resize-safe bounds and a static centered wordmark for Reduce Motion. The unified progress panel and hidden-until-complete results remain unchanged.
- Add regression coverage for edge reflection and collapsed animation bounds.

## 2.5.112 — Dec 17, 2026
- Show one unified search progress bar at the top of the active page across Mac, iPhone and iPad. Remove the duplicate sidebar progress and circular search progress.
- Hide existing and incoming job rows while a network search is running. Publish the final result snapshot after completion (or after stopping); avoid live job-list rebuilds and stale mobile results.
- Fill the waiting area with a lightweight animated search illustration, with a static alternative for Reduce Motion. Saved jobs and other pages remain accessible.

## 2.5.111 — Dec 17, 2026
- Consolidate the two overlapping contact-center and customer-support presets into one Call / Contact Center · All Industries preset. It selects phone, general customer service, chat and email support occupations, clears industry and job-category display restrictions, and preserves states, work arrangements and other settings.
- Expose the same preset from Job Type Presets and Search Presets on all platforms. Expand phone, voice, email and messaging keyword coverage.
- Add regression tests for channel matching and preservation of unrelated filters.

## 2.5.110 — Dec 17, 2026
- Remove the duplicate Call / Contact Center checkbox from the Mac search card. Keep the occupation in Job Types and offer a Call / Contact Center Only preset.
- Add shared occupational presets and scoped search presets for date range, search speed, work arrangements, listed pay and entry-level jobs.
- Add searchable grouped job types and selected-only/bulk selection on iPhone and iPad. Presets do not start a search or reset unrelated filters.
- Add regression tests for unique category presets and preservation of search settings.

## 2.5.109 — Dec 17, 2026
- SmartRecruiters searches independent keyword pages concurrently after an endpoint probe, keeping breadth-first pagination, existing three-round and 22-second limits, and stopping deeper pages after a rate-limit or authorization response. Gentle mode remains sequential.
- Oracle and Eightfold prioritize newer eligible details and reuse parsed posting dates. No changes to matching or safety rules.
- Add regression coverage for preserving partial keyword results and signaling endpoint-wide stops.

## 2.5.108 — Dec 17, 2026
- iCIMS, Phenom and Radancy use the shared bounded keyword search engine: up to three concurrent keyword requests in Normal and four in Fast after a successful probe. Gentle remains sequential. Existing request limits, deadlines and rate-limit handling remain in place.
- Phenom filters outdated listings before scheduling detail requests and prioritizes newer eligible postings, with stable ID ordering for ties. Screening and keyword selection remain unchanged.

## 2.5.107 — Dec 17, 2026
- Mac default pull-to-search threshold decreases from 280 to 260 and minimum motion duration from 0.19 to 0.18 seconds. Permit a small initial sideways wobble without accepting sideways swipes; reject out-of-order idle samples.
- Suppress redundant pull-progress callbacks before reaching SwiftUI and skip unnecessary job-list flattening for unrelated keyboard input. Use set membership for group ordering.
- Add regression tests for light diagonal starts and out-of-order samples.

## 2.5.106 — Dec 17, 2026
- Oracle Recruiting Cloud and Eightfold now probe the first working keyword, then search up to three keywords concurrently in Normal mode or four in Fast mode. Gentle remains sequential. Preserve keyword budgets, 22-second discovery deadline, per-request timeout and per-host limit.
- Merge successful pages in original keyword order; stop scheduling new batches on authorization or rate-limit errors. Keep all matching and screening rules unchanged.
- Add regression coverage for query order, fallback and rate-limit handling.

## 2.5.105 — Dec 17, 2026
- Share concurrent application-link resolutions for identical listing URLs within each scan, avoiding duplicate page fetches and parsing. Exact requisition URLs remain separate; failed lookups are retryable. Cancel shared work only when its last caller cancels.
- Check job-board hostnames using exact and parent-domain set lookups instead of scanning every known board.
- Add regression coverage for shared requests, retryable failures and domain classification.

## 2.5.104 — Dec 17, 2026
- Fast mode allows eight simultaneous Workday keyword/page requests instead of six, retaining the same request budget, deadlines, retry rules and per-host connection limit.
- Normalize Workday posting paths outside the shared lock; batch rejection counters per source instead of locking for every rejected posting. Preserve all rejection groups and safety records.
- Retain only evaluated jobs for board link verification rather than retaining redundant raw posting copies. Add regression coverage for search speed and rejection classification.

## 2.5.103 — Dec 17, 2026
- Fast search verifies up to 24 job-board application links concurrently instead of 16, keeping the existing per-host connection limit, retry rules and all safety checks. Normal and gentle modes retain their previous concurrency.
- Avoid repeated safety checks for already verified resolved destinations and skip unnecessary blocked-result key generation when no listings were rejected.
- Avoid launching parallel work after cancellation, with regression coverage for search-speed configuration and bounded work.

## 2.5.102 — Dec 17, 2026
- Default Mac pull-to-search uses 280 instead of 320 accumulated distance, 0.19 instead of 0.22 seconds minimum motion, and earlier feedback. Standard, Extra firm and Off are unchanged.
- Skip view hit testing during captured pulls to reduce work on the UI thread.
- Compute the search settings fingerprint once per scan, normalize blocked-result keys outside the scanner lock, and skip known duplicate IDs before normalizing application URLs. Search coverage and safety criteria are unchanged.
- Add coverage for shorter default gestures and earlier feedback.

## 2.5.101 — Dec 17, 2026
- Keep an intentional diagonal pull alive across brief sideways-only trackpad samples without counting them toward activation. Preserve cancellation for purely sideways starts, reversals, pauses and sideways motion after arming.
- Skip redundant application URL normalization and safety-key generation for retained search results when possible; reserve combined result capacity. Matching and safety rules remain unchanged.
- Add regression coverage for interrupted diagonal pulls in both directions.

## 2.5.100 — Dec 17, 2026
- Mac pull-to-search: default distance threshold 320 instead of 420 and minimum duration 0.22 instead of 0.30 seconds. Standard mode is lighter still; Extra firm and Off remain available.
- Keep a started pull attached to its original scroll view when diagonal movement crosses controls or the page edge; accept a slightly larger top-edge tolerance. Momentum, upward pulls and sideways-only gestures remain guarded.
- Regression coverage for quick light pulls and out-of-order gesture events.

## 2.5.99 — Dec 17, 2026
- Workday keyword and paging requests can run six at a time in normal and fast search modes, retaining the same request budget, deadlines, per-host connection cap and rate-limit handling. Gentle mode stays at four.
- Memoize repeated title cleanup within a scan, avoid allocating capture groups for whole-match regex searches, reuse tracking-parameter lookup and reserve duplicate-check storage. Matching and screening rules are unchanged.
- Add regression coverage for cached title cleanup and whole-match regex output.

## 2.5.98 — Dec 17, 2026
- Fetch employer posting details with up to six simultaneous requests in normal mode and eight in fast mode, retaining the existing per-host cap and gentle mode limits.
- Reuse employer keyword plans throughout a scan and parse SmartRecruiters posting dates once before sorting. All job screening and coverage rules remain unchanged.

## 2.5.97 — Dec 17, 2026
- Faster shared search engine: normal mode checks up to 56 sources concurrently and fast mode up to 72, with the same per-host connection limits.
- Reuse the saved-employer lookup for all job boards, publish employer results in batches, and precompute duplicate-sort priorities. Screening, source coverage and final ranking rules are unchanged.

## 2.5.96 — Dec 17, 2026
- Mac pull-to-search responds to shorter, lighter downward or diagonal gestures in either direction; sideways swipes, accidental flicks and searches started away from the top remain guarded.
- Faster search input on Mac, iPhone and iPad. Start job boards and employers together and increase bounded search concurrency without removing safety checks.
- Mobile search respects the saved speed rather than forcing gentle mode; native pull-to-refresh remains system controlled.

## 2.5.95 — Dec 17, 2026
- Find jobs that say “No degree required” or “Degree not required” when searching with degree:none. Resume matching now ignores waived degrees while checking separate requirements.
- Count only jobs labeled “No degree required” toward Skills First and the no-degree share in market insights. Previously unlocked badges stay earned.

## 2.5.94 — Dec 17, 2026
- Pull down less to search on Mac. The default starts showing feedback sooner and arms after 0.52 seconds of sustained movement once the distance threshold is reached.
- Pull down on the iPhone or iPad Jobs list to repeat a search with saved options. Turn this off in Search options.
- Reuse state eligibility checks across Mac list filters and sorting. Refresh eligibility and search text together when listings or selected states change.
- Select multiple states on iPhone and iPad, search by name or abbreviation, and choose a primary state. Job details now show the posting’s location scope.
- Add regression tests for changes to listings, duplicate job IDs, excluded states and saved state selections.

## 2.5.93 — Dec 17, 2026
- Open Search shortcuts above the job list to pin search text on your device, reuse it later, unpin it or restore your previous query. Other filters stay in place.
- Choose from eight presets for the current results, including new jobs with pay, remote roles at $20/hour or more and jobs closing this week. Presets exclude known expired deadlines.
- See the result count and active search text on iPhone and iPad. Clear search and minimum match together when the filtered list is empty.

## 2.5.92 — Dec 17, 2026
- Score title overlap against the strongest individual role in a newly imported résumé. Older profiles retain their previous matching behavior until reimported.
- Filter results with is:new, has:pay, has:deadline, has:benefits, has:date, has:schedule, has:skills and -is:expired. An unknown deadline cannot confirm availability.
- Search badges by name, group or description and select One away for goals with a single step remaining.
- Narrow plain-text mobile searches using previous results when typing more letters. Skip unnecessary Mac autocomplete scans for structured queries.

## 2.5.91 — Dec 17, 2026
- Separate explicitly preferred experience from minimum requirements in new postings, including durations in months. Keep optional experience out of mandatory match penalties.
- Use maxexp:1y or maxexp:18m for listed experience minimums and maxapply:10 for estimated applications of ten minutes or less. Unknown values do not pass these filters.
- Add six weekly badges that allow breaks. Use Monday through Sunday for weekly milestones and the dashboard.
- Compute weekly and monthly calendar information once per active day across the application tracker.

## 2.5.90 — Dec 17, 2026
- Distinguish required education from preferred degrees using the posting summary and qualification lines.
- Combine quoted alternatives such as title:"customer service"|"member support" with degree:none, degree:preferred or experience:"entry level". Smart quotes work too.
- Earn six new badges for taking notes across application days and following up with distinct employers. Next milestones now show more categories.
- Group Mac badges in one pass. Reuse mobile results when changing sort order or minimum match, with fresh checks for time-based filters.

## 2.5.89 — Dec 17, 2026
- Find fresh postings with posted:24h, upcoming deadlines with closing:7d, or filter by source:Greenhouse and setup:equipment. Positive date filters require a known date.
- Distinguish Google Sheets, Docs and Slides, PowerPoint, pivot tables, VLOOKUP and XLOOKUP. Flag required skills supported only by related experience. Reimport your résumé to refresh extracted skills.
- Add six badges for applying within 48 hours of posting and organizing interviews. Flag future posting dates in competition estimates.
- Prepare work arrangement filters once per query and reuse the mobile results index when saving jobs or editing applications.

## 2.5.88 — Dec 17, 2026
- Filter results with mode:remote minpay:20 or mode:hybrid|office maxpay:35. Pay filters use the estimated hourly rate and skip unknown rates.
- Recognize customer support and contact-centre wording. Give partial credit for inbound phone and chat experience when a role requests customer service.
- Add nine badges for remote, hybrid and in-office applications.
- Check pay and structured filters before loading posting text. Speed up normalization of plain ASCII listings.
- The shared changes also apply to the iPhone and iPad development target.

## 2.5.87 — Dec 17, 2026
- Count clear alternatives such as “Salesforce or HubSpot required” as one qualification. Either tool earns the same credit.
- Search with title:claims|billing, benefit:401k, location:Atlanta, type:part-time and -schedule:weekends. Combine filters to narrow results.
- Add six milestones for early applications and interview notes. Correct quick-application credit for listings with future timestamps.
- Reuse match scores when checking Mac alerts. On iPhone and iPad, filter off the main thread, reuse scores and searchable text, and add a minimum match picker and Next up badges.
- Mobile builds remain in development.

## 2.5.86 — Dec 16, 2026
- Retry damaged job feeds when the XML parser reports an error after returning partial results. This can recover missing listings across Mac, iPhone and iPad.

## 2.5.85 — Dec 16, 2026
- Filter results with title:"customer service" -sales, company:Acme or skill:Excel. Quoted words stay together.
- Reuse normalized résumé terms across postings and recognize common variants such as claims/claim and centre/center.
- Earn six badges for documented follow-ups and scheduled interviews.
- Add a separate iPhone and iPad development target sharing the Mac search engine. Mobile installation and device testing are pending.

## 2.5.84 — Dec 16, 2026
- Estimate occupation-specific experience from dated resume titles and adjacent date-only lines, merging overlapping year ranges.
- Exclude recognized non-work sections from the career-span estimate; distinguish general career span from dated experience in the target occupation.
- Use a reduced experience bonus when dated evidence is incomplete, with an explanatory gap rather than an automatic rejection.
- Keep older resume profiles readable and add roundtrip and occupation-duration regression tests. Reimport to populate new experience estimates; native validation pending.

## 2.5.83 — Dec 16, 2026
- Weight explicitly required skills more heavily than preferred skills in resume match scores.
- Surface missing explicitly required skills separately from other missing keywords, without rejecting jobs or assuming the resume establishes eligibility.
- Keep neutral weights for ambiguous alternatives and mixed qualification statements; handle blank skill entries safely.
- Add regression tests for ranking, ambiguity and missing required skills. Native validation pending.

## 2.5.82 — Dec 16, 2026
- Improve resume profile extraction by excluding known non-work sections and responsibility bullets from occupational title detection.
- Weight meaningful title overlap rather than generic job labels such as representative or specialist.
- Distinguish associate, bachelor, master and doctoral education in new profiles, and flag unclear degree requirements instead of assuming they are met.
- Add regression coverage for resume sections, title relevance and education matching. Existing profiles remain readable; reimport to refresh extracted information. Native validation pending.

## 2.5.81 — Dec 16, 2026
- Improve resume matching with conservative transferable occupational relationships and directional partial credit for specific tools that support broader skills.
- Normalize and deduplicate skill names, flag unstated skills and compare stated experience duration with the resume's estimated career span.
- Recognize additional customer service, order processing, data, analytics and collaboration skills; make profile title-word ordering deterministic.
- Preserve legacy profile format, local resume processing and existing search eligibility and scam checks. Add matching regression tests; native validation pending.

## 2.5.80 — Dec 16, 2026
- Cache accepted and rejected title classifications per search, up to 8192 distinct titles, avoiding repeated regular-expression checks for recurring titles.
- Precompute the latest permitted posting date; avoid sorting state matches or allocating a filtered array to count new jobs.
- Preserve exact title classification, per-search settings isolation and existing eligibility and safety checks.
- Add cache capacity, negative result and settings isolation regression tests. Native benchmarks pending.

## 2.5.79 — Dec 16, 2026
- Compile job-board field paths once per source; use direct JSON traversal for fields without wildcards and avoid duplicate application URL extraction.
- Reuse successful exact-URL application-link resolutions within a scan using a bounded cache; do not cache failures or bypass per-job safety checks.
- Reuse URL request configuration across retries without altering timeout or rate-limit behavior.
- Add regression tests for field mapping and bounded link caching. Native benchmarks pending.

## 2.5.78 — Dec 16, 2026
- Compute application statistics once per reload and reuse them for achievements; publish badge and dashboard changes only when values differ.
- Count achievement groups in one pass and reuse sorted application days and favorite-company sets.
- Preserve successfully loaded company and result snapshots and avoid rewriting unchanged job records at startup while retaining migration, safety and rating checks.
- Add regression coverage for precomputed stats and identical achievement unlocks. Native performance measurements pending.

## 2.5.77 — Dec 16, 2026
- Reuse thread-local ISO 8601 formatters for saved jobs, application records and search history instead of recreating them for every date.
- Parse whole-second timestamps directly while preserving fractional-second and legacy date compatibility.
- Record company/result save snapshots only after successful atomic writes; retry failed saves and serialize restore with ongoing disk writes.
- Add date compatibility, concurrent formatting and failed-save retry tests. Native performance measurements pending.

## 2.5.76 — Dec 16, 2026
- Read scan progress and live-result revision in one locked snapshot; skip unchanged live arrays and progress publications.
- Use actual source-array storage identity for the filtered list cache instead of count and endpoint hashes, preserving correctness when different searches have similar results.
- Reject jobs on inexpensive employment, favorite and requirement filters before computing location scopes or advanced matches.
- Add snapshot regression coverage. Native validation and measured performance pending.

## 2.5.75 — Dec 16, 2026
- Batch CPU-heavy posting evaluation into bounded chunks instead of dispatching one iteration per posting; preserve result order.
- Use verified employer index hints to avoid repeated linear lookups while updating search status; fall back to an ID lookup if the company list changes.
- Precompute ranking keys once per result, shorten board observation lock work, and avoid repeated lowercase conversions and allocations during list filtering.
- Add regression coverage for ordered and optional-valued parallel processing. Native validation and measured speedup pending.

## 2.5.74 — Dec 16, 2026
- Recover explicit overlapping job roles when the first legacy category is not selected, without broad generic-title fallback or new fallback for licensed/specialized occupations.
- Add common contact-center, customer support and records/document-processing title aliases and query terms.
- Normalize titles once in search classification and apply custom inclusion/exclusion rules to normalized titles as well as original text.
- Add regression tests for overlapping roles, excluded titles and aliases. Native validation pending.

## 2.5.73 — Dec 16, 2026
- Reduce pull-to-search sensitivity again: default requires 1050 accumulated scroll units, 750 ms of movement, and eight positive events; Extra firm requires 1400 units, one second and ten events.
- Delay visual feedback, cap individual scroll deltas, and cancel interrupted pulls rather than combining separate motions.
- Preserve selected sensitivity, Off, normal scrolling and manual search controls. Expand gesture regression coverage; native trackpad validation pending.

## 2.5.72 — Dec 16, 2026
- Distribute secondary role keywords across keyword-based job boards for broad category selections, preserving custom keywords, core roles and each source's query budget.
- Keep query ordering stable for narrow searches and deterministic for each board.
- Invalidate search reuse when the primary state changes, even if the selected state set stays the same.
- Add regression tests for diversified coverage and primary-state cache invalidation. Native validation pending.

## 2.5.71 — Dec 16, 2026
- Further reduce pull-to-search sensitivity across all enabled presets. Default now requires 800 precise scroll units, 550 ms and six positive events; Extra firm requires 1100 units, 750 ms and eight events.
- Delay the progress indicator and prevent idle events or momentum from arming a refresh after a quick flick.
- Keep existing selected sensitivity and the Off option; normal scrolling, search button and keyboard shortcut are unchanged.
- Update gesture regression tests; native trackpad validation pending.

## 2.5.70 — Dec 16, 2026
- Add Off, Standard, Deliberate and Extra firm pull-to-search sensitivity settings. Existing installs default to the less-sensitive 2.5.69 behavior.
- Add an option to keep page headers visible while scrolling. Disable in-progress pull gestures when their configuration changes.
- Preserve preferences across updates and add gesture and settings serialization tests. Native UI validation pending.

## 2.5.69 — Dec 16, 2026
- Make pull-to-search less sensitive: increase precise scroll threshold from 320 to 520 and feedback threshold from 64 to 120.
- Require a deliberate gesture of at least 350 ms and four positive scroll events; a quick flick cannot trigger search.
- Cancel gestures that first scroll into the list or cross into another scroll view. Keep the release-to-search indicator and existing mouse/momentum exclusions.
- Expand gesture regression coverage. Native trackpad validation pending.

## 2.5.68 — Dec 16, 2026
- Expand automatic search intervals and daily scheduling to all half-hour times; retain existing custom schedules.
- Show the last search time and expand notification rating thresholds and daily goal reminder hours.
- Apply the same new-job notification count, rating and sound preferences to closed-app and regular searches, including optional no-new-job completion notices.
- Respect Low Power Mode during closed-app scheduled searches and use arrangement-neutral notification wording.
- Add schedule and notification regression tests; native validation pending.

## 2.5.67 — Dec 16, 2026
- Add separate browser and notification/sound preference resets with confirmation.
- Preserve personal application details, answers, alerts, quick topics and typing speeds during full preference reset alongside selected states, trusted companies and API keys.
- Confirm browser history removal, warn about sensitive backup contents and block restoring backups during an active scan.
- Reschedule goal and weekly reminders when relevant settings change.
- Add targeted-reset regression tests. Native validation pending.

## 2.5.66 — Dec 16, 2026
- Add Battery friendly, Balanced and High throughput search performance presets, plus a targeted performance reset.
- Add Compact, Balanced and Detailed job card presets without changing search criteria or theme.
- Improve employment-type layout, include internships, and prevent clearing the final selection from accidentally showing all types.
- Expose additional existing job sorting options in Appearance settings.
- Add regression tests for preset isolation and employment-type selection. Native validation pending.

## 2.5.65 — Dec 16, 2026
- Remember the last explicitly selected settings category and support Return to choose a search result.
- Show configured job-board counts for the selected work modes, filter for missing keys or configured sources, and enable or disable displayed boards in bulk with confirmation.
- Prevent repeated clicks on update and discovery actions in the same settings pane.
- Add source credential readiness regression coverage. Native validation pending.

## 2.5.64 — Dec 16, 2026
- Replace eleven crowded settings tabs with searchable sidebar navigation, category descriptions and accessible selection indicators.
- Add job-board name search, enabled/disabled filters and enabled counts.
- Clarify search speed and no-match caching behavior.
- Preserve multiple selected states when resetting settings. Existing settings storage and all sections remain intact.
- Add settings navigation regression tests; native UI validation pending.

## 2.5.63 — Dec 16, 2026
- Prepare general and local query terms and trusted employer names once per search.
- Stop composing employer queries once their request limit is reached.
- Prioritize employers using stable linear-time partitioning instead of sorting the full company list.
- Add query preparation regression coverage; native validation and measured speedup pending.

## 2.5.62 — Dec 16, 2026
- Move cache maintenance off the main actor at startup so cache cleanup no longer blocks the interface or automatic search scheduling.
- Avoid publishing identical company/result arrays and favorite sets on reload, including empty arrays.
- Consolidate completion reloads into the search-finished callback; avoid redundant full data refreshes from progress notifications.
- Skip dock badge scanning when disabled and update the badge only when its text changes.
- Add cache-pruning regression coverage. Native validation and measured speedup pending.

## 2.5.61 — Dec 16, 2026
- Share a single live/final result buffer, reducing duplicate array allocations and lock acquisitions during search.
- Reuse requisition identity keys during final deduplication and age checks, and reserve result capacity up front.
- Compute cached detail paths once per request; generate compatible SHA-1 names without per-byte formatting; use atomic cache replacement and skip empty cache files.
- Add cache filename regression tests. Native validation and measured speedup pending.

## 2.5.60 — Dec 16, 2026
- Prepare state selections and advanced filter sets once per search instead of repeatedly allocating them for each listing.
- Reject nonmatching employment types before parsing requirements, and reject other advanced-filter misses before building snippets, skills, summaries, degree status and application metadata.
- Skip irrelevant state-name regexes and avoid repeated nationwide eligibility-set construction. Preserve existing scam screening and advanced-filter rejection order.
- Add filter regression tests and state-matching benchmark instrumentation; native validation and measured speedup pending.

## 2.5.59 — Dec 16, 2026
- Use bounded stable top-N ranking for recommendations, daily application plans and fresh jobs instead of sorting thousands of candidates for a few cards.
- Return immediately for completed daily goals; avoid unnecessary ghost and effort checks where possible.
- Index unique company and job-title suggestions per result snapshot, reuse normalized text, and stop matching after four suggestions per group.
- Add ranking equivalence and suggestion-index regression tests, plus native benchmark comparisons. Measured speedup and build validation pending.

## 2.5.58 — Dec 16, 2026
- Compute selected-state eligibility and display scope once per candidate, precompute filter sets, and skip location processing for jobs excluded by rating, pay or category.
- Cache grouped sections and summary counts across view refreshes; defer keyboard navigation flattening until needed and partition favorites in one pass.
- Avoid redundant settings publication, invalidate rating caches after rerating, and include history identity in the list cache key.
- Add state-scope equivalence tests and 3,000-job performance benchmark instrumentation. Native validation and measured speedup pending.

## 2.5.57 — Dec 16, 2026
- Improve bounded search coverage by rotating four secondary occupations per day and varying their employer-search aliases while preserving the core occupation terms.
- Prioritize distinct selected state names ahead of abbreviations for employer queries; keep existing request limits and work-mode checks.
- Prevent search cache collisions from punctuation in custom keywords and exclusions. Add regression coverage; native validation pending.

## 2.5.56 — Dec 16, 2026
- Add local result filters for employer and detected skill text, work arrangement, education, experience, equipment/setup, minimum rating, estimated application effort, known posting dates and recent retrieval.
- Keep filters independent of network searches, with removable chips, reset, and backward-compatible saved settings; add regression coverage.
- Unknown values do not pass explicit positive requirements. Retrieval date does not establish vacancy status. Native validation pending.

## 2.5.55 — Dec 16, 2026
- Expand Filter results with independent local employment type, source, benefits, schedule, date range, application deadline, hourly pay range, saved-only, direct application, entry-level and equipment options.
- Add removable active filter chips and reset controls; maintain independent next-search criteria and backward-compatible saved preferences.
- Apply filters before expensive list transformations and add regression tests. Native validation remains pending.

## 2.5.54 — Dec 16, 2026
- Add a searchable Job types panel beneath the main search controls and reuse it in the filters panel, with all 61 occupations grouped into eight sectors.
- Match category labels and employer-search aliases; support selected-only display, select/clear visible types, sector-level selection, select/clear all and restore defaults.
- Preserve actual search preferences, other filters and selected work arrangements; display the selected category count and add regression tests. Native validation remains pending.

## 2.5.53 — Dec 16, 2026
- Expand advanced search with six employment-type choices, thirteen required benefit choices and ten schedule options, using any selected employment/schedule and all selected benefits.
- Add entry-level/no-experience wording, provided-equipment and remote in-person-attendance filters, plus a minimum hourly pay slider up to $100.
- Apply new optional constraints during fresh and retained-result searches, record exclusion diagnostics, persist preferences and include them in search cache identity. Add regression tests.
- Results depend on available posting text; missing information may exclude legitimate jobs. Native validation remains pending.

## 2.5.52 — Dec 16, 2026
- Remove job-row and sidebar hover effects, cursor hooks and job-detail hover tooltips; click-to-expand details and accessible action labels remain.
- Avoid location-scope recomputation for excluded rows and repeated industry lookups during sorting; reduce pull-indicator redraw frequency.
- Increase pull-to-search activation from 180 to 320 accumulated scroll units and feedback onset from 24 to 64. Update gesture regression tests.
- Prevent duplicate update relaunch requests, remove forced new-instance launching, abort relaunch if the old process has not exited, and declare single-instance behavior in the app bundle.
- Native performance, UI and update-relaunch validation remain pending.

## 2.5.51 — Dec 16, 2026
- Add a Call / contact center quick toggle and a Call center only category shortcut beside the main search controls.
- Expand recognition of explicit call-center and contact-center titles, including alternate spellings, telephone banking and call handling; prioritize those titles when the category is selected.
- Retain the existing category identifier, saved preferences and all other search parameters. Add regression tests; native validation remains pending.

## 2.5.50 — Dec 16, 2026
- Expand occupational categories from 41 to 61, adding 20 optional specialties across technology, business, healthcare, media, infrastructure, public service and recreation.
- Add role recognition, employer search keywords and category icons for each specialty. Preserve earlier selected categories when the more specific category is not enabled.
- Add regression tests for specialty recognition and fallback. Native and live-source validation remain pending.

## 2.5.49 — Dec 16, 2026
- Expand occupational search categories from 23 to 41, including retail, food service, warehouse, manufacturing, trades, facilities, security, driving, hospitality, wellness, caregiving, science, childcare, automotive, public safety, agriculture, libraries and nonprofit outreach.
- Add matching title patterns, employer search keywords and category icons for each new type. New categories are opt-in; preserve existing defaults and legacy-category matching.
- Add regression coverage for all new types. Native validation and live-source coverage remain pending.

## 2.5.48 — Dec 16, 2026
- Add an Advanced search parameters panel beside the search button, with date-range, source selection, salary, seniority, direct-link and full-recheck controls.
- Add optional known-posting-date filtering, required and excluded literal posting phrases, and all/any phrase matching against titles and available descriptions.
- Persist new filters with backward-compatible defaults, invalidate search reuse when they change, and prevent cached snippets from being mistaken for full-description matches. Add regression tests; native validation remains pending.

## 2.5.47 — Dec 16, 2026
- Extend the job-board reader to support nested posting arrays in shared source definitions, preserving individual JSON posting objects across wildcard paths.
- Distinguish malformed collections and invalid array indices from legitimate empty result groups.
- Add regression tests for nested collections and invalid responses. Native and live-source validation remain pending.

## 2.5.46 — Dec 16, 2026
- Improve Workable search pagination with bounded request times, repeated-token detection and deduplication by posting identifier.
- Validate BambooHR, Breezy and Recruitee feed structures and required listing fields; reject stale Recruitee postings before further processing.
- Require readable Workable and BambooHR detail responses before evaluating applications. Native and live-source validation remain pending.

## 2.5.45 — Dec 16, 2026
- Improve iCIMS, Phenom and Radancy employer searches using balanced role and state keywords instead of role-only searches.
- Limit listing requests to a shared 22-second budget with eight-second request limits, continue past transient keyword failures and stop after authorization or rate-limit failures.
- Validate Phenom and Radancy listing response structures and retain completed keyword results. Native and live-source validation remain pending.

## 2.5.44 — Dec 16, 2026
- Validate Paylocity and Rippling feed structure and posting identifiers; avoid treating malformed responses as empty results.
- Filter out stale listings, avoid duplicate Rippling detail requests, and require usable Rippling descriptions before further evaluation.
- Improve Paylocity location formatting for incomplete city or state fields. Native and live-source validation remain pending.

## 2.5.43 — Dec 16, 2026
- Expand UKG employer searches from one page to up to three 100-posting pages, within a bounded request budget.
- Retain earlier results if a later request fails; stop on repeated or short pages, reject malformed response arrays and deduplicate by posting ID.
- Add pagination regression tests. Native and live-source validation remain pending.

## 2.5.42 — Dec 16, 2026
- Improve Oracle and Eightfold employer searches with balanced role and state queries, bounded request times, fallback after transient keyword errors and rate-limit protection.
- Validate listing response arrays and require posting identifiers; preserve single or multiple secondary locations.
- Native compilation and live-source validation remain pending.

## 2.5.41 — Dec 16, 2026
- Validate Greenhouse, Lever and Ashby response arrays to distinguish malformed responses from legitimate empty job feeds.
- Require posting identifiers and application URLs for these sources; recover descriptions from HTML when plain-text descriptions are missing on Lever and Ashby.
- Add description fallback regression tests. Native and live-source validation remain pending.

## 2.5.40 — Dec 16, 2026
- Revisit bounded keyword-based employer searches after one hour instead of six when no matches were returned, including Workday, SmartRecruiters, Oracle, Eightfold and generic careers pages.
- Invalidate negative cache for these sources at the UTC-day boundary so rotated keyword coverage takes effect on the next search.
- Preserve six-hour caching for other readers, manual full rechecks and existing safety filters. Added regression tests; native validation remains pending.

## 2.5.39 — Dec 16, 2026
- Distinguish genuinely empty RSS/Atom feeds from malformed or unrelated XML responses.
- Retain recoverable postings from truncated feeds and flag incomplete coverage so existing temporary-source recovery can be used.
- Add regression tests for empty, malformed and partially recovered feeds. Native and live-source validation remain pending.

## 2.5.38 — Dec 16, 2026
- Rank search results after combining fresh and retained postings, favoring freshly retrieved results over explicitly marked incomplete-source cached copies.
- Use first-seen date when posting date is unavailable and stable listing identifiers for otherwise equal results.
- Add regression tests for deterministic ordering. Native validation remains pending; custom UI sort options are unchanged.

## 2.5.37 — Dec 16, 2026
- Preserve distinct board-only postings with identical employer and title when their listing links differ, rather than collapsing them based on title alone.
- Continue merging copies with the same verified direct application link and ignore known URL tracking parameters. Separate unverified board copies may remain visible.
- Added regression tests for requisition identities. Native validation remains pending.

## 2.5.36 — Dec 16, 2026
- Improve search freshness by applying known direct requisition history to undated listings with changed feed identifiers.
- Avoid duplicate new-job alerts for undated postings already seen under the same direct application identity; do not use generic title-only history to reject separate openings.
- Count older undated results in the age-filter diagnostics and add regression tests. Native validation remains pending.

## 2.5.35 — Dec 16, 2026
- Balance state and role keyword searches by interleaving geographic queries with ordinary job terms and reserving more of the request budget for job categories.
- Prioritize the first role keyword even when all three work arrangements are selected; keep each selected state's name and abbreviation together in the geographic query order.
- Add regression tests for multi-state, multi-arrangement keyword coverage. Native and live-search validation remain pending.

## 2.5.34 — Dec 16, 2026
- **Fairer broad searches.** When more than eight categories are selected, retain the first four categories in display order and rotate the remaining categories daily, improving coverage across repeated limited-budget searches.
- Preserve custom keyword priority, all selected category filters and existing ordering for smaller selections. Added regression tests; native validation remains pending.

## 2.5.33 — Dec 16, 2026
- **Broader job-title recognition.** Normalize unusual hyphens and repeated spaces for matching, without altering the displayed employer title.
- Expand customer support, customer relations, client experience and administrative/records-management aliases and search terms.
- Preserve seniority and internship exclusions across normalized and custom keyword matches. Added regression tests; native validation remains pending.

## 2.5.32 — Dec 16, 2026
- **More accurate cached searches.** Invalidate search reuse when job-board settings, source selections or credential availability change, without storing credentials in the cache key.
- Recheck retained postings against current work arrangement, location, job title, date, pay and enabled source settings, including when a search is stopped.
- Added regression coverage. Staged on a separate branch to avoid superseding the pending stable build; native validation remains pending.

## 2.5.31 — Dec 16, 2026
- **More resilient Workday searches.** Apply a shared 22-second listing budget and an eight-second per-request limit to every keyword and page, reserving time to retrieve the actual posting details.
- Stop further listing requests after authorization or rate-limit errors, retain previously retrieved candidates, and distinguish malformed responses from empty results.
- Require a readable job description before presenting Workday postings, and recognize remote workplace labels from either the listing or detail response.
- Slow employers can still return incomplete results; native compilation and live search validation remain pending.

## 2.5.30 — Dec 16, 2026
- **Deeper SmartRecruiters employer searches.** Follow the documented offset-based posting API for up to three pages per keyword, prioritizing first-page coverage across keywords and stopping on empty or exhausted results.
- Bound listing requests to 22 seconds per employer before fetching posting details; retain completed results and stop on rate limits or authorization failures. Slow employers may return incomplete coverage.
- Added pagination regression tests, including overflow and termination cases. Native compilation and live search validation remain pending.

## 2.5.29 — Dec 16, 2026
- **Improved custom keyword matching.** Recognize punctuation-bearing skills such as C++, C# and .NET and match ordinary phrases across spaces and common hyphens.
- Preserve literal keyword interpretation and whole-word matching, including excluded keywords, rather than treating user-entered text as regular expression syntax.
- Added regression tests for technical skills, punctuation, phrase separators and false positives. Native compilation and live search validation remain pending.

## 2.5.28 — Dec 16, 2026
- **Improved state eligibility parsing.** Recognize explicit hiring state lists written as bullet points or separated by semicolons, slashes, pipes, ampersands and conjunctions.
- Apply the same formatting support to nationwide exclusions. Keep ambiguous prose from becoming an inferred state restriction.
- Added regression tests for formatted allowlists and exclusions. Native compilation and live search validation remain pending.

## 2.5.27 — Dec 16, 2026
- **More transparent search coverage.** Distinguish valid empty JSON job lists from malformed or missing result arrays, preventing temporary API errors from being reported as successful searches with no jobs.
- Partial board searches now report the number of answered requests and, for geographic boards, the number of selected states that returned a response. Existing temporary-outage recovery continues to recognize these failures.
- Added regression coverage for malformed responses, genuine empty arrays and recovery diagnostics. Native compilation and live search validation remain pending.

## 2.5.26 — Dec 16, 2026
- **Resilient job-board searches.** Keep previously retrieved eligible jobs for up to 24 hours when a board temporarily fails or returns incomplete coverage, provided search criteria have not changed.
- Label retained listings as previously retrieved and ask users to confirm availability. Do not recover listings observed in the current scan, known closed or unsafe jobs, or results from sources with access denied or missing credentials.
- Persist the last successful retrieval timestamp without changing existing job IDs. Added regression coverage for bounded recovery and expiry. Native validation remains pending.

## 2.5.25 — Dec 16, 2026
- **More complete employer locations.** Combine primary and additional locations from Lever, Ashby and Workday without losing a single secondary location or repeating the same address.
- Fix a geographic false positive that could exclude New Mexico remote jobs as international listings.
- Add regression coverage for merged employer locations and New Mexico eligibility. Native compilation and live search validation remain pending.

## 2.5.24 — Dec 16, 2026
- **More precise work-arrangement detection.** Recognize explicit daily reporting requirements, unavailable remote work and mixed office/home schedules, even when a job lacks a workplace label.
- Preserve state eligibility checks, and avoid inferring on-site or hybrid status from a city alone or from ambiguous federal telework eligibility.
- Added regression coverage for attendance requirements, hybrid schedules and out-of-state filtering. Native compilation and live search validation remain pending.

## 2.5.23 — Dec 16, 2026
- **Broader keyword coverage.** Himalayas, Remotive and both USAJOBS searches now prioritize selected job categories and custom keywords ahead of their fixed defaults. Preserve existing query formats and safely encode free-text searches.
- Leave category-only boards unchanged and retain shared multi-state targeting, request budgets and credential requirements.
- Added regression coverage for custom search terms and encoded punctuation. Native compilation and live search validation remain pending.

## 2.5.22 — Dec 16, 2026
- **More complete job-board results.** Retain different location variants when boards reuse a posting ID. For matching copies, retain the original ID, prefer a more detailed description and fill missing pay and posting dates.
- Preserve distinct local locations when employer application links are identical, avoiding loss of hybrid and on-site openings across selected states.
- Added regression coverage for duplicate enrichment and local listing identities. Native compilation and live search validation remain pending.

## 2.5.21 — Dec 16, 2026
- **More resilient employer searches.** Workday tries alternative initial queries when an individual keyword request fails. SmartRecruiters preserves successful searches even when another keyword fails, rejects missing posting IDs and prioritizes newer postings.
- Stop initial requests on authentication and rate-limit failures instead of repeatedly retrying the same endpoint. SmartRecruiters requires readable posting details before accepting a listing, retaining eligibility and scam checks.
- Added regression coverage for employer endpoint failure handling. Native compilation and live search validation remain pending.

## 2.5.20 — Dec 16, 2026
- **Fairer multi-state searches.** Prioritize the primary state and rotate other selected states daily for geographic job-board requests and employer keywords, reducing repeated alphabetical bias when time or query budgets limit coverage.
- Fix the Swift compiler errors identified in the 2.5.19 Intel build: a shadowed maximum function in employer queries and an overly complex search summary expression.
- Added regression coverage for rotating state priorities. Keep both native build jobs and existing automatic update compatibility. New build validation remains pending.

## 2.5.19 — Dec 16, 2026
- **Choose multiple states at once.** Select any combination of the 50 states and Washington, D.C., or select all, from one shared state menu. Existing single-state settings migrate automatically.
- Remote eligibility matches any selected state; hybrid and on-site searches share the same selection. Retain eligible locations and update labels for reused results.
- Interleave geographic job-board requests across selected states within existing request budgets. Employer keyword searches, discovery and browser searches use the same selection; coverage is bounded by source and search limits.
- Recover explicit local work locations from job descriptions when structured locations are missing, and compute state eligibility using set intersections.
- Added regression tests for multi-state selection, migration, matching and geographic query planning. Native compilation and live search validation remain pending.

## 2.5.18 — Dec 16, 2026
- **Reusable multi-state remote results.** Persist optional eligible-state metadata from full job listings before shortening the displayed location. Reuse qualifying results when the shared state changes, including explicit allowlists and nationwide exceptions.
- Refresh displayed eligibility labels for the selected state and preserve the existing local state filtering. Older saved records remain readable and keep conservative fallback behavior.
- Added regression coverage for state changes and backward-compatible encoding. Native compilation and live searches remain unverified.

## 2.5.17 — Dec 16, 2026
- **State-aware employer queries.** Supplement Workday and SmartRecruiters searches with the selected state name and postal abbreviation when hybrid or on-site jobs are selected, while retaining ordinary role queries and remote-only behavior.
- **More useful local board queries.** Adzuna and Jooble local searches use role and custom keywords instead of spending limited query slots on generic work arrangements; the existing shared state remains their location filter.
- Capture state and category preferences in each search context and avoid capturing partially initialized context in category selection.
- Added regression tests for state changes, query limits and remote-only searches. Native compilation and live search validation remain pending.

## 2.5.16 — Dec 16, 2026
- **Nationwide remote jobs with state exceptions.** Interpret explicit nationwide exclusion lists in locations and descriptions without reversing eligibility. Do not label these jobs as unrestricted nationwide positions.
- Keep existing location restrictions when descriptions contain broader state allowlists. Recheck cached remote results for explicit exceptions.
- Clarify the shared state picker with postal abbreviations and guidance covering remote eligibility, hybrid and in-office jobs.
- Added regression coverage. Native compilation and live search validation remain pending.

## 2.5.15 — Dec 16, 2026
- **More accurate remote state eligibility.** Recognize explicit eligible-state lists in job descriptions and label qualifying listings with the applicable state scope instead of nationwide.
- Apply the selected search state consistently to title restrictions, location labels, eligibility warnings and cached results.
- Ambiguous state language remains a warning rather than an automatic exclusion. Preserve the shared hybrid/on-site state selector and existing safeguards. Added regression tests; native validation remains pending.

## 2.5.14 — Dec 16, 2026
- **Improved state matching.** Recognize lowercase state codes in structured city/state addresses, US-prefixed region codes, and Washington, D.C. without confusing it with Washington state.
- Recover explicit city/state suffixes in job titles when the location field lacks a state; retain the location field's priority when it already identifies a state. Apply this logic to hybrid and in-office searches and employer discovery.
- Preserve one shared selected state and existing eligibility and scam checks. Added regression tests. Native compilation and live search validation remain pending.

## 2.5.13 — Dec 16, 2026
- **Deeper direct-employer searches.** Workday now considers additional result pages for every full keyword query, not only the first search term. First-page coverage comes first; additional requests are bounded by page, request and elapsed-time budgets.
- Prioritize newer matching Workday postings when fetching job details, with stable ordering for ties.
- Added regression coverage for continuation query selection. Existing work arrangements, shared state and eligibility checks remain unchanged. Native validation and live employer testing remain pending.

## 2.5.12 — Dec 16, 2026
- **More compatible RSS and Atom searches.** Preserve nested job descriptions and namespaced employer fields without overwriting top-level listing metadata. Prefer Atom alternate job links over feed links.
- Recognize common aliases for listing IDs, descriptions, publishing dates, employers and locations. Retain malformed-feed recovery and disable external XML entity resolution.
- Added regression tests covering RSS, Atom, nested descriptions and application links. Native validation remains pending.

## 2.5.11 — Dec 16, 2026
- **Search coverage diagnostics.** Distinguish job boards with no matching jobs from incomplete searches, missing API credentials, timeouts, rate limits and unavailable servers. Show affected board names in the search summary.
- Retain results from successful pages when subsequent queries fail, even if a successful page had no matching listings.
- Keep sensitive request details out of diagnostics. Added regression tests for board error messages. Native validation remains pending.

## 2.5.10 — Dec 16, 2026
- **Requisition-aware search results.** Retain separate direct employer openings with identical job titles, while merging copies that share the same application address and work arrangement. Remove known tracking parameters without dropping requisition identifiers.
- Use the same identity during interrupted-search recovery and retain earlier listing-age metadata. Optional repeat grouping no longer treats numbered job levels as identical.
- Added regression coverage for distinct requisitions, tracked links and partial result merging. Native validation remains pending.

## 2.5.9 — Dec 16, 2026
- **Custom keyword search.** Prioritize explicitly selected keywords in job-board query budgets, trim whitespace, and remove duplicate keywords case-insensitively.
- **Balanced category searches.** Interleave selected categories in display order, giving each category an opportunity before deeper keyword variations.
- Allow custom keyword matches in otherwise unselected categories while preserving excluded terms, internship exclusions and senior-role preferences.
- Added regression tests for query limits, category selection and custom keyword matching. Native validation remains pending.

## 2.5.8 — Dec 16, 2026
- **Six additional direct employer sources.** Add Integrated Specialty Coverages, Foundation Risk Partners, Evry Health, Quanata, SimplyInsured and WithCoverage. Existing installations import missing employers without duplicating or restoring removed entries.
- **Broader keyword coverage.** Search the first page of every unique board query before deeper pages, skip duplicate query/page combinations and stop paging queries that are empty or failed. Keep existing request budgets and rate-limit safeguards.
- Preserve the shared state selection and existing scam and eligibility checks. Added pagination regression tests. Native validation and live app search tests remain pending.

## 2.5.7 — Dec 16, 2026
- **Accurate state eligibility after changing locations.** Hide cached remote listings restricted to another state, and recheck explicit hiring exclusions in cached snippets. Hybrid and in-office results continue to follow one shared state.
- Use the selected search state's snapshot when checking remote locations, employer exclusions and automatic employer discovery. Interrupted searches no longer restore results known to belong to a different state.
- Added regression tests for cached listings and state-specific remote eligibility. Native validation remains pending.

## 2.5.6 — Dec 16, 2026
- **One shared search state.** Choose your state beside the work-arrangement controls; hybrid and in-office roles use the same saved selection. Regional board queries, local results and browser searches follow that setting.
- **Broader browser search.** Add CareerCircle, iHire, National Labor Exchange and CareerOneStop. Include local postings that don't explicitly say on-site in browser searches; confirm the work arrangement before applying.
- Added shared-state regression coverage. Native macOS validation remains pending.

## 2.5.5 — Dec 16, 2026
- **More resilient board searches.** Preserve completed pages when subsequent queries time out. Bound individual requests and stop repeated requests to boards reporting access or rate-limit errors.
- **More reliable keyword requests.** Escape quotes, backslashes and other special characters in JSON search requests without changing their meaning. Reject malformed request bodies instead of submitting empty searches.
- Trim listing links and skip entries with missing employer names before deduplication. Added regression tests for JSON request formatting. Native validation remains pending.

## 2.5.4 — Dec 16, 2026
- **Better automatic employer discovery.** Try a matching direct careers link even when guessing an employer's hiring system did not work. Preserve tenant-specific hiring-system URLs so employers sharing a platform aren't treated as the same company.
- **More public job-site discovery candidates.** Probe CareerOneStop, Team Georgia Careers, WorkSource Georgia and USAJOBS for readable feeds or browser links. These are discovery candidates, not confirmed new automatic feeds.
- Keep explicitly removed employers out of automatic additions, process tied candidates consistently and stop canceled ATS probing. Native validation remains pending.

## 2.5.3 — Dec 16, 2026
- **More regional job-board coverage.** Add state-targeted Adzuna and Jooble searches for hybrid and in-office jobs when their API credentials are configured. Search two pages per job-type query, separately from the nationwide remote queries.
- **Search efficiency.** Stop paging empty results and canceled searches. Skip board entries lacking usable application links; guard invalid feed skip counts.
- Preserve work-arrangement and scam screening. Added regression tests for source selection and credentials; native builds and live authenticated API checks remain pending.

## 2.5.2 — Dec 16, 2026
- **Smarter keyword search.** Find remote roles using work from home, WFH, telecommute or telework; find in-office roles using on-site, in person or office-based wording. Hybrid searches recognize blended and mixed schedules.
- Search also includes eligibility scope, posting notes and source names. Accent, case and whitespace normalization makes pasted search text more reliable.
- **More accurate work arrangements.** Distinguish explicit hybrid/on-site attendance tags and scheduling evidence from titles describing the type of work (such as hybrid cloud support).
- Added regression tests for search normalization, work-arrangement aliases and misleading job titles. Native macOS validation pending.

## 2.5.1 — Dec 16, 2026
- **Safer automatic updates.** Accept only stable versions with official archive URLs and valid SHA-256 checksums. Try matching verified download alternatives when a source fails or delivers damaged data.
- **Repository migration.** Use canonical JobPerch download and release links while retaining both older repository names, the original bundle identity and update archive.
- Clean up temporary downloads after failed installations. Native macOS validation is pending.

## 2.5.0 — Dec 16, 2026
- **WFHbook is now JobPerch.** Existing installations keep their settings, history, applications and update channel. Older app bundles can move to the new name without replacing another installation.
- **Search button follows your choices.** Its label names the selected work arrangements and shows Find All Jobs when all three are selected.
- **Choose where you work.** Select Remote, Hybrid, In-office or any combination on Jobs, then click Find Jobs. Remote stays selected by default. Hybrid and in-office postings must list your state. Check the city before applying.
- **More places to search.** Added 16 employers, 10 browser searches, Jobs Every Hour feeds and state searches for The Muse and USAJOBS. Automatic discovery uses your work arrangements and state.
- **Distinct listings.** Keep openings with the same employer and title separate when work arrangements or office locations differ.

## 2.4.33 — Dec 16, 2026
- **Download recovery.** Explicitly retry failed or canceled downloads when an eligible original GET request is known. Retry starts a new download and requires a fresh save destination; never replay a POST or overwrite an existing file. Response-only downloads without a known GET are not automatically retried.
- **Download details.** Show source host, expected size when supplied, completed file sizes and moved/missing-file indicators. Retry is available in both main and secondary windows.
- **Dialog safety.** Reject overlapping save sheets and cancel late retry callbacks after closure. Retry URLs remain in memory only.
- Native macOS compilation and download testing remain pending.

## 2.4.32 — Dec 16, 2026
- **Organized browsing history.** Group saved pages by visit day, filter by today, last seven days or last 30 days, and display matching counts.
- **History quick actions.** Open a saved page separately, bookmark it, copy its sanitized address or remove it.
- **Targeted privacy controls.** Confirm before removing all history or only displayed entries; leave cookies, bookmarks and job records untouched. Expired history is excluded from the panel.
- Added regression coverage for date grouping, filtering and retention. Native validation remains pending.

## 2.4.31 — Dec 16, 2026
- **Organized browser bookmarks.** Pin important career portals, rename existing bookmarks, filter pinned pages, and see bookmark capacity. Pinned bookmarks appear first in local autocomplete and are protected from ordinary eviction.
- **Bookmark actions.** Copy a saved address or open it separately without replacing the application form.
- Existing bookmark files remain compatible. Add tests for pin persistence and retention. Native validation remains pending.

## 2.4.30 — Dec 16, 2026
- **Page zoom presets.** Ten steps from 50% to 200%, consistent keyboard shortcuts in main and secondary windows, and inherited zoom for newly opened related windows.
- **Reload reliability.** Centralize reload and cache-bypass actions, clear pending initial navigation before retry, and retry a failed destination using GET instead of refreshing an unrelated loaded page.
- Added regression tests for zoom bounds, non-finite values and preset navigation. Native macOS validation remains pending.

## 2.4.29 — Dec 16, 2026
- **Separate page browsing.** Command-click or middle-click an eligible GET link in the main application page to open it separately without replacing the application form. Browser tools can also open the current address separately. Private sessions share only their own temporary website data store with the child.
- **Secondary browser navigation.** Back, forward, stop/retry and copy-address controls; clearer private window titles; confirmation before canceling an active download by closing the window.
- **Safety.** One secondary window per application remains supported. Never replay a POST or copy its request body when opening a separate page. Explicit secondary pages do not receive a script opener.
- Added GET navigation regression tests. Native compilation and real website validation remain pending.

## 2.4.28 — Dec 16, 2026
- **Clearer website errors.** Identify HTTP authentication, access, missing-page, rate-limit and server errors without treating successful HTTP responses as failures. Keep the employer's actual error page visible and avoid recording failed pages as successful history visits.
- **Privacy-conscious diagnostics.** Copy a short report with website host, status, error code and basic session settings, excluding complete URLs, page titles, cookies and forms.
- **Sign-in window recovery.** Retry a failed popup with a fresh GET after confirmation, open externally, or copy diagnostics.
- Added HTTP status and diagnostic summary regression tests. Native macOS validation remains pending.

## 2.4.27 — Dec 16, 2026
- **Website compatibility panel.** Adjust optional tracker rules and site-requested sign-in popup permissions in one place, retry without cache, or open the page in the configured external browser.
- **Scoped popup permission.** Script-requested popups require an explicit opt-in for the exact current HTTPS host and main frame. Permission expires when the host changes or the window closes. Direct user-activated links keep their existing behavior.
- **Tracker rule precision.** Match tracker host boundaries more narrowly rather than accidentally matching text in unrelated URLs.
- Added regression tests for popup permission scope and tracker host boundaries. Native compilation and real-world validation remain pending.

## 2.4.26 — Dec 16, 2026
- **Browser maintainability.** Split the large SwiftUI browser body into independently type-checked toolbar, suggestions, find, status, notices and content sections. This reduces type-checker complexity without intentionally recreating the live web view.
- **Stable autocomplete selection.** Select suggestions by URL identity instead of row position so a changed history list cannot silently switch the selected destination.
- **Keyboard and find fixes.** Close find through the same cleanup path, disable find shortcuts while its panel is closed, and use Command-Shift-L to return keyboard focus to the webpage.
- Native compile and compatibility validation remain pending.

## 2.4.25 — Dec 16, 2026
- **External browser fallback in sign-in windows.** Open an eligible popup destination using the browser selected in Settings, without closing the original application.
- **Email links.** Explicit clicks on supported single-recipient email links can open the system email app after confirmation. Unexpected headers and extra recipients are blocked; nothing is sent automatically.
- **Permission and download safety.** Deny embedded camera/microphone capture and direct users to their external browser for interviews. Check download redirect destinations before allowing them.
- Added regression tests for email links. Native macOS compilation and real-world compatibility remain pending.

## 2.4.24 — Dec 16, 2026
- **Keyboard address suggestions.** Use up/down arrows to highlight local suggestions, Return to open the selection, and Escape to cancel. Selection remains bounded and resets when the query changes.
- **Find-on-page improvements.** Ignore outdated search responses, clear stale results after navigation, show a searching state, and support Command-G / Command-Shift-G while the find bar is open.
- Added regression coverage for suggestion selection boundaries. Native keyboard and browser validation remain pending.

## 2.4.23 — Dec 16, 2026
- **Safer file uploads.** Native file pickers identify the requesting HTTPS frame, reject unsupported origins, and avoid overlapping sheets. Alert and confirmation dialogs also avoid overlapping native sheets.
- **Browser release smoke test.** Exercise remembered and private application window creation, resume, duplicate prevention, independent closing and cleanup on both macOS runners. Capture browser screenshots during validation. Test mode uses temporary website storage and skips initial network navigation; real website behavior still requires manual validation.
- Added regression tests for upload origin validation.

## 2.4.22 — Dec 16, 2026
- **More reliable page recovery.** Track the current WebKit navigation and ignore stale completion/failure callbacks, distinguish cancellation from failure, retain the requested or failed destination, and offer fresh GET retry or external-browser fallback only for page failures.
- **Navigation fixes.** Stop also cancels pending initial navigation while optional protection is preparing. Home always returns to the original application, with confirmation before discarding a loaded page.
- Added regression coverage for choosing an eligible recovery address. macOS build and real-world validation remain pending.

## 2.4.21 — Dec 16, 2026
- **Improved application assistant.** Preserve separate edited drafts while switching questions and reopening the assistant in the same browser window. Clearly identify edited answers, display word and character counts, and confirm before resetting an individual draft.
- **Privacy.** Drafts remain in memory only and are discarded when the browser window closes. Existing saved answers are not overwritten.
- Added regression tests for draft switching, empty edits and isolated reset. Native macOS validation remains pending.

## 2.4.20 — Dec 16, 2026
- **Application checklist.** Six manual application steps, visible progress in the job-details pane, and a toolbar panel accessible with Command-Shift-K. Checking submission does not mark the job applied or submit any form.
- **Personal application notes.** Save up to 2,000 characters of reminders per job. Remembered browser windows share a local checklist store capped at 500 recent jobs; private windows use a separate memory-only store.
- **Privacy and control.** Explicit save and reset actions, no capture of web form fields, and no automatic submission or website scripting.
- Added regression tests for checklist serialization and bounded retention. macOS build and runtime validation remain pending.

## 2.4.19 — Dec 16, 2026
- **Adaptive browser toolbar.** Narrow windows use compact icon labels for secondary application actions and page tools, while the Back to jobs button stays labeled. Full labels return in wider windows. Controls retain tooltips and accessibility labels.
- **More usable address bar.** Prioritize address-field width, clearly outline the active field and use a compact, scrollable suggestion list to avoid crowding the application.
- **Cleaner visual hierarchy.** Separate application actions from website navigation with a subtle toolbar background and divider. Preserve existing shortcuts and browser functionality.
- Native macOS build and layout testing remain pending.

## 2.4.18 — Dec 16, 2026
- **Protect unfinished forms.** Confirm reload, bypass-cache reload and fresh-page retry actions by default when a page is loaded. Change this preference in Settings.
- **Safer window closing.** Warn before closing a browser with an active download or sign-in popup. Optionally confirm closing any unfinished application; normal closing remains quick by default. Window-switcher close actions use the same confirmation.
- **Keyboard control.** Command-Shift-R requests a cache-bypassing reload. Command-R respects reload protection.
- Added regression coverage for navigation protection preference defaults and persistence. Confirmations do not inspect form contents or claim to detect all unsaved fields. Explicit browser-data deletion still closes windows after its own confirmation.

## 2.4.17 — Dec 16, 2026
- **One-click private applications.** Right-click a job and choose Open in private application browser, or open the original job privately from the current browser's privacy menu. This does not change the normal browser preference.
- **Independent sessions.** A job can have one remembered and one private window simultaneously. Each private window uses its own nonpersistent WebKit store; no cookies or form contents are copied from remembered sessions.
- **Window management.** Distinguish private applications in window titles, status bars and the open-applications switcher. Resume on the job card respects the configured default session mode. Closing one window does not close its other-mode counterpart.
- Private browsing does not erase job records or downloaded files, or hide activity from websites. Existing privacy controls and automatic updates remain unchanged.

## 2.4.16 — Dec 16, 2026
- **Download manager.** View the last 20 completed downloads in each application or popup window, reveal files in Finder, cancel the active download and clear the list without deleting files. Dismiss finished download banners independently. Lists remain in memory only, including in private sessions.
- **Keyboard shortcuts.** Command-Shift-D opens downloads; Command-D opens bookmarks in the standard browser layout.
- **Safer filenames.** Limit suggested filenames by UTF-8 byte length and preserve ordinary extensions when shortening long Unicode filenames. Added regression coverage.
- All browser preferences, website sessions, application controls and automatic updates remain intact.

## 2.4.15 — Dec 16, 2026
- **Local address suggestions.** Search bookmarked career portals and recent browsing history as you type in the address bar. Prioritize bookmarks, deduplicate results, and show up to five matches. Command-L opens a blank address field for quick navigation; Escape restores the current address.
- **Privacy-aware navigation.** Private windows show no saved suggestions; disabled history is excluded from suggestions. No search engine requests or remote autocomplete. Revalidate saved URLs and discard expired, duplicate or unsafe history records on startup.
- **Clearer protection status.** Label enabled rules as Protection on instead of implying a request has actually been blocked.
- Added suggestion ordering, filtering and privacy regression tests. macOS build validation remains required.

## 2.4.14 — Dec 16, 2026
- **Manage website data.** Search stored WebKit website records in Settings → Apply & links, select specific records, and remove them without clearing all website data or browsing history. Explicit confirmation warns that live application windows must close before deletion.
- **Session information.** Click the address-bar globe or private-session indicator to see the current website, session mode, tracker protection status and browser settings shortcut.
- **Recovery controls.** Retry a fresh page without automatically replaying a form POST. Existing external-browser fallback remains.
- Website data is managed separately from bookmarks, browsing history, external browsers and job records. Native macOS testing remains required.

## 2.4.13 — Dec 16, 2026
- **Optional lightweight tracker protection.** Native WebKit content rules block selected third-party advertising and analytics requests without blocking entire documents or first-party resources. Off by default to prioritize application compatibility.
- **Browser privacy controls.** Set the default in Settings or toggle protection for the current application from browser tools. A toolbar indicator shows when protection is active. Rule changes do not automatically reload a form, and controls are disabled while a sign-in popup is open.
- **Safe startup and cleanup.** Prepare rules before initial navigation when enabled; compilation errors fall back to normal browsing. Closing a window invalidates pending rule callbacks. No external extension, remote filter list or injected form script.
- Added regression tests for rule scope and settings persistence. Native WebKit rule compilation and hiring-site compatibility require macOS validation.

## 2.4.12 — Dec 16, 2026
- **More compatible sign-in windows.** Site-requested popup opt-in now reaches WebKit's delegate policy. Explicitly opted-in main-frame requests can start with the exact about:blank bootstrap page before navigating to an eligible HTTPS site. Main application windows, nested popups and unsupported final destinations remain blocked.
- **Popup management.** Bring an active sign-in window forward from the toolbar, hide it with Keep open, and restore it with the original application. Close callbacks are matched by identity to avoid stale window references.
- **Window restoration.** Restore the saved browser frame before centering a new window.
- Expanded regression tests for blank bootstrap and disallowed popup destinations. Native macOS compilation and real-world authentication testing are still required.

## 2.4.11 — Dec 16, 2026
- **Separate sign-in and website windows.** Eligible HTTPS popup requests now open in a native child window using WebKit's supplied configuration, preserving the opener and its website session without replacing the original application form.
- **Bounded popup behavior.** One child window per application, no nested popups. Site-requested script popups require per-window opt-in in browser tools and are still subject to WebKit's popup policies. Unsupported destinations, including blank bootstrap windows, remain blocked.
- **Privacy and safety.** Child windows show the website address, do not record history, inherit the parent's session storage, and close with the parent. External browser fallback remains available for incompatible sign-in flows.
- Adds popup policy regression tests. All accumulated browser improvements remain.

## 2.4.10 — Dec 16, 2026
- **Application answer workspace.** Open from the browser toolbar, sidebar or ⌘⇧A, even in focus mode. Search common application questions, select a job-specific draft, review and edit it, and deliberately copy it to the clipboard. Includes an editable cover note and one-click copying of saved personal details.
- **Review before copying.** Drafts are clearly labeled and users are reminded to verify experience, availability and other claims. Incomplete story placeholders are flagged. Edits stay local to the open panel and do not overwrite saved answers or automatically fill or submit forms.
- **Job details.** Display the selected resume name and available employer verification information. Added copy/open original application link actions to browser tools, independently of the current page.
- Existing navigation, history, bookmarks, login sessions, privacy and external browser selection remain intact.

## 2.4.9 — Dec 16, 2026
- **Focus mode.** Hide the job-details pane and secondary browser tools to make more space for long applications. Keep the original live WebKit view, navigation, address, safety warnings, external browser and Back to jobs controls available. Toggle with ⌘⇧F.
- **Resizable job details.** Drag the divider to adjust the pane from 180 to 340 points; double-click to reset. Accessibility adjustment actions are supported.
- **Remember browser window size.** macOS frame autosave restores the browser layout. Choose whether new browsers show job details in Settings.
- **Keyboard navigation.** Command-bracket back/forward and Command-plus/minus/zero page zoom shortcuts complement existing Find, address, reload and close shortcuts.
- Existing browser defaults, privacy, bookmarks and application tracking are retained.

## 2.4.8 — Dec 16, 2026
- **Clearer destination awareness.** Show the original and current hosts when an application redirects to a different host or uses a punycode hostname. These are informational warnings, not a determination of fraud.
- **Safer address entry.** Accept public-looking HTTPS hostnames and reject ambiguous schemes, malformed labels, local domains and confusing backslash/whitespace input.
- **Window navigation list.** Revisit previous or forward pages without searching stored history. The list is in-memory only, including in private sessions.
- **Protect unfinished applications.** Confirm before returning to the original page from a different URL. Replace the misleading lock icon with a session indicator.
- Added address parsing and host-change regression tests. All prior browser settings, external browser selection and automatic updates remain.

## 2.4.7 — Dec 16, 2026
- **Browser bookmarks.** Save, name, search, update and remove up to 200 career portal bookmarks separately from saved jobs. Bookmarks stay on this Mac; private windows cannot access them. Common authentication paths are excluded and query strings/fragments removed.
- **Privacy management.** Clear bookmarks separately in Settings. Expired browsing history is pruned from disk at startup. Clearing website data and history does not erase bookmarks.
- **Recovery.** Open in External Browser uses the failed destination when available, rather than the last successfully loaded page.
- Added bookmark sanitization, deduplication and search regression tests. All previous browser features and settings remain.

## 2.4.6 — Dec 16, 2026
- **Keep open.** Return to the job workspace without destroying a live application page. Back to jobs and ⌘W still close the browser normally.
- **Open applications switcher.** The main sidebar shows the count of live application windows, and the browser toolbar offers a switcher when multiple applications are open. Reopen or close a specific window. Job cards say Resume when an embedded application is already open.
- **Window lifecycle.** Reuse open windows, restore minimized windows and protect replacement windows from delayed close callbacks. Clearing browser data also clears the live window list.
- Live forms remain in memory while their window is kept open; no form fields or credentials are serialized. Closing the window or quitting WFHbook still discards unsaved form state. Existing browser preferences and persistent cookie controls are unchanged.

## 2.4.5 — Dec 16, 2026
- **Native application downloads.** WebKit downloads use a macOS Save dialog, sanitized suggested filenames, cancellation and Show in Finder. Existing files are not overwritten or automatically opened. One download per application window; closing the window cancels active downloads.
- **Better page recovery.** Clearer connection, timeout and certificate failure messages, a Retry action that never automatically replays a form submission, and external-browser fallback wording.
- **Popup protection.** Unsolicited new-window requests no longer replace the current application form. User-clicked HTTPS GET links can continue in the current window; unsupported authentication popups may require an external browser.
- Adds filename sanitization tests. Retains browser defaults, sessions, privacy and application controls.

## 2.4.4 — Dec 16, 2026
- **Open in External Browser.** Replaces the Safari-only action everywhere, including Jobs, Today, Top Picks, Apply Mode and the embedded browser. Uses the external browser preference in Settings → Apply & links.
- Safari remains the initial external browser choice; choose Chrome, Firefox, Edge, Brave, Arc or the macOS default instead. If the chosen browser is unavailable, use the macOS default.
- Apply still opens the in-app browser by default; disabling it routes Apply to the selected external browser. The shortcut bypasses the embedded browser without changing settings. Application tracking and HTTPS checks are retained.

## 2.4.3 — Dec 16, 2026
- **In-app browser by default.** Apply opens the WFHbook browser. Turn it off in Settings → Apply & links to use your preferred external browser. Existing Safari/system-default settings migrate once; explicitly selected other browsers are respected.
- **One-click Safari bypass.** A Safari button on job cards, Top Picks, Today, Apply Mode and in the browser itself opens the application without changing your preference.
- **Easy exit.** A prominent Back to jobs button closes the application window, and ⌘W also closes it. The original job list stays open.
- **Find on page.** Search application pages with ⌘F, previous/next matches, and a no-match indicator. ⌘L focuses the address bar; ⌘R reloads the page.
- Updated default and migration regression tests; preserves history, persistent website sessions and privacy settings. Safari extensions and in-progress form contents do not automatically transfer.

## 2.4.2 — Dec 16, 2026
- **Better browser controls.** Real page loading progress, page title and destination display, zoom from 50% to 200%, copy address and reload without cache. Address field no longer immediately discards typed text when losing focus.
- **Searchable history.** Filter saved pages by domain or URL text and remove individual entries without clearing everything.
- **Application site compatibility.** Native origin-labeled JavaScript alerts and confirmation dialogs support common form validation and confirmation flows. File upload and Safari fallback remain available.
- **Session cleanup.** Closing application windows stops loading and detaches observers/delegates; clearing website data suppresses late history writes.
- Safari remains the default and the application browser stays off by default. Includes pending 2.3.32–2.4.1 improvements.

## 2.4.1 — Dec 16, 2026
- **Remember website sessions.** The optional application browser now shares its own persistent WebKit cookies and site storage across windows and launches. It does not save passwords or share Safari sessions. Turn off Remember website logins and sessions for private new windows.
- **Local history.** Revisit up to 300 recent pages from the toolbar history popover. Query strings, fragments and common authentication paths are omitted; older entries are pruned. Private windows do not record history.
- **Better navigation.** Editable HTTPS address, return-to-job button, native back/forward gestures, page zoom and web-process recovery message.
- **Privacy controls.** Clear history or clear all embedded website data and history (closes application windows and signs out of their sites). Safari remains the default and the embedded browser stays off by default.
- Adds history and settings regression tests. Site login persistence depends on site policies; Safari remains the fallback. Includes pending 2.3.32–2.4.0 improvements.

## 2.4.0 — Dec 16, 2026
- **Safari by default.** Existing system-default browser settings migrate to Safari once; other explicitly chosen browsers remain unchanged. You can still pick any external browser in Settings.
- **Optional application browser (off by default).** Enable in Settings → Apply & links. Apply opens a native WebKit application window with back, forward, reload, visible destination, job details, copy helpers, file upload and manual Mark applied. Ordinary links still use the selected external browser.
- **Privacy and compatibility.** Temporary website storage, no automatic form submission or injection, HTTPS destination checks, and a one-click Open in Safari fallback. Safari extensions, passwords and existing login sessions are not shared; some hiring sites may require Safari.
- Tests cover settings migration, round-trip persistence and navigation restrictions. Includes pending 2.3.32–2.3.50 improvements.

## 2.3.50 — Dec 16, 2026
- **Saved collection dashboard.** Three colorful count cards summarize shortlisted jobs, favorite companies and applied jobs in Saved. An empty shortlist offers a direct Explore jobs action.
- **More expressive job rows.** Subtle leading accents distinguish new, saved and applied jobs; details use a labeled capsule button and hover styling.
- **Polished action feedback.** Floating messages now have a distinctive icon, a rounded panel and spring transitions. Existing Undo actions remain available.
- Refined page icons and active sidebar typography. New motion follows Reduce Motion and existing appearance preferences. Includes pending 2.3.32–2.3.49 improvements.

## 2.3.49 — Dec 16, 2026
- **Quick browse filters.** Colorful toggle chips for new jobs, verified employers, favorites, health insurance and likely ghost jobs sit right above the results; the existing filter popover is unchanged.
- **Apply session makeover.** A modern opportunity card, animated progress, and real counts of applications, saves, skips and hidden jobs make reviewing a list more satisfying. Each new job starts at the top of its card.
- **Session finish.** See the number of reviewed opportunities and new applications, with no extra credit for already-applied jobs. Skipping is a valid decision.
- Refined Top Picks cards and search result counts. New animations respect Reduce Motion. Includes pending 2.3.32–2.3.48 improvements.

## 2.3.48 — Dec 16, 2026
- **Today dashboard refresh.** A larger goal card and four colorful, springy shortcuts open Jobs, Saved, Check a Job and Achievements with real activity counts.
- **Live search redesign.** The search panel now uses a circular discovery indicator and an animated gradient progress bar, with the same actual search progress and Stop button.
- **Trophy room.** The achievements overview has a larger completion counter, clearer progress, and next milestones even before you have started earning a badge. Individual cards show the remaining activity.
- New styling follows the existing app accent, solid-card preferences and Reduce Motion. Includes pending 2.3.32–2.3.47 improvements.

## 2.3.47 — Dec 16, 2026
- **Safari-style pull to search.** On Jobs, start a fresh two-finger downward pull at the very top. A circular indicator fills as you pull; release after it says “Release to search” to start a regular remote job scan.
- **Much less sensitive.** Requires 180 points of deliberate pull, ignores short pulls, mouse-wheel ticks and momentum, and cancels if you reverse below the threshold or make a horizontal gesture. Pulling while a search is running or viewing past results does not start another search.
- Native elastic scrolling remains available even with few jobs. The Find Remote Jobs button and keyboard shortcut remain unchanged. Adds tests for the gesture's threshold, reversal, cancellation and one-time release. Includes pending 2.3.32–2.3.46 improvements.

## 2.3.46 — Dec 16, 2026
- **More room while scrolling.** The large page heading springs out of the way when you deliberately scroll down and returns when you scroll up in the main scrollable content. New pages start with the header visible; toolbar and sidebar remain accessible.
- **Bouncier interactions.** Sidebar icons and achievement cards gently spring on hover; job rows animate detail expansion and hover; bookmark and compare symbols bounce on changes. Native scroll elasticity is used when content overflows.
- Respects macOS Reduce Motion for the added visual animations. Direction thresholds ignore small reversals, horizontal gestures and momentum; wheel and trackpad input are supported. Includes pending 2.3.32–2.3.45 improvements.

## 2.3.45 — Dec 16, 2026
- **Safer application destinations.** Search screening now excludes common URL shorteners, IP-address and local-host destinations, known chat and form links, and link aggregators rather than treating them as employer application sites. Trusted employers do not bypass these checks.
- **Consistent safety warnings.** Check a Job uses the same destination checks and explains why you should look up the vacancy on the employer's own careers page. Automatically discovered companies and retained search results also use the shared checks.
- Tests cover trusted-source bypasses, concealed and local links, and legitimate hiring URLs. Legitimate employers using third-party forms may be excluded. Includes pending 2.3.32–2.3.44 improvements.

## 2.3.44 — Dec 16, 2026
- **Critical fraud screening.** Explicit requests to route business funds through your personal bank account or share gift card redemption codes are now blocked across all sources, including trusted employers and retained search results.
- **Fewer false equipment warnings.** A promise to send a laptop or computer alone no longer triggers the equipment-payment warning; checks and requests for upfront payment still do.
- Adds regression coverage for fraudulent requests, cached results, legitimate equipment and common safety notices. Includes pending 2.3.32–2.3.43 improvements.

## 2.3.43 — Dec 16, 2026
- **Titles and companies stand out.** Job titles are larger and bold, company names have their own prominent line, and location and rating sit underneath. Company badges are larger, with matching typography improvements in Top Picks and Apply mode.
- **More information on hover.** Job cards show fuller summaries and source details. Company names show verification context. Pay, dates, location, application effort and source labels explain their meaning.
- **Know where Apply goes.** The Apply tooltip shows the application URL. Additional hover help explains categories, industry labels and menu actions.
- Includes the pending improvements from 2.3.32–2.3.42.

## 2.3.42 — Dec 16, 2026
- **Broader employer impersonation checks.** Search screening now uses the known-employer list from Check a Job, including call-center and staffing employers. Legal suffixes such as Inc. and LLC are handled consistently.
- **More application paths checked.** Company feeds and sources labeled as employer sites now receive destination checks, closing routes that previously skipped impersonation screening.
- **Automatic companies paused for review.** Automatically discovered entries with unsafe hiring URLs or a known-employer destination mismatch are disabled before searching. The record and explanation remain available so you can correct the link and enable it again. Manually added records are not automatically disabled.
- **Older results checked too.** Partial-search recovery excludes stored employer links that fail the expanded impersonation checks.
- Includes the pending improvements from 2.3.32–2.3.41.

## 2.3.41 — Dec 16, 2026
- **Critical scam checks on every source.** Requests to hand over login codes or pay to release earnings are excluded from company feeds as well as job boards, even for trusted company names.
- **Rejected jobs stay out.** Stopping a search or retrying failed sources no longer restores older copies of jobs rejected as suspicious or closed during that scan. This protection continues beyond the 300-item Left out display limit.
- **Stored-result screening.** Partial searches remove retained results with expired deadlines, closed-posting text, critical scam requests or unsafe application links, recording reasons in Left out.
- **Safer destinations and company discovery.** Missing employer names, non-HTTPS links, hidden credentials and unusual ports are rejected. Resolved application links are checked again, and listings with scam warnings cannot automatically suggest a company.
- Saved jobs, application records and company records remain intact. These checks remove listings from search results.
- Includes the pending improvements from 2.3.32–2.3.40.

## 2.3.40 — Dec 16, 2026
- **24 more achievements.** New routines reward notes and follow-ups, checked offers and saved jobs, favorites, cover notes, interview preparation and broader searches. Flexible activity-day badges allow breaks.
- **Even easier targets.** The badge families eased in 2.3.39 now require one third of their original activity, rounded up. Short List needs 2 saved jobs. Regular Scout needs 5 searches, Dedicated Scout 15 and Master Scout 30.
- **Three badges per category.** Category milestones now need any 3 badges. Earn all category milestones for Hall of Fame.
- Existing earned badges and dates stay intact, and past activity counts toward new awards.
- Includes the pending achievement, search, salary and employer-verification improvements from 2.3.32–2.3.39.

## 2.3.39 — Dec 16, 2026
- **20 new achievements.** Earn awards for early searches, applying on separate days, shortlisting, taking notes, checking offers and interview preparation. Existing activity counts.
- **Easier targets.** Many searching, saving, application, job-type, pay and preparation badges now need roughly half the previous activity, rounded up. Original badge IDs and earned dates stay intact.
- **Reachable category milestones.** Earn any five badges in a category for its milestone, then reach every category milestone for Hall of Fame. Previous completion awards stay earned.
- Includes the pending search, salary and employer-verification improvements from 2.3.32–2.3.38.

## 2.3.38 — Dec 16, 2026
- **Stricter employer verification.** A hiring-platform account or matching website name no longer earns an employer badge by itself. Badges require a matching known employer website and no recorded scam warning. Legitimate companies outside the known list can appear unverified.
- **Clearer application sources.** Source labels describe where a listing was found without claiming that the employer owns the account.
- **Hidden destination warnings.** Check a Job warns about common shortened URLs and unusual application-link ports.
- **More precise results.** A clean text check and plausible pay no longer imply that an offer is authentic. Matching hiring-platform names explicitly say account ownership remains unverified.
- Includes the pending salary, search and scam improvements from 2.3.32–2.3.37.

## 2.3.37 — Dec 16, 2026
- **Stronger employer checks.** A name in a job title, redirect URL or unrelated hiring account no longer counts as an employer match. Check a Job warns about links that disguise the destination with an @ sign.
- **New scam warnings.** WFHbook flags requests to hand over login codes or pay to unlock earnings. These checks stay on for job-board listings even when the company name is on your trusted list.
- **Fewer misleading badges.** A similar website name alone no longer earns a verification badge. Some legitimate employers may appear unverified. Confirm unfamiliar offers through the employer’s own careers page.
- Includes pending salary, search and duplicate-handling improvements from 2.3.32–2.3.36.

## 2.3.36 — Dec 16, 2026
- **Clearer salary ranges.** WFHbook reads $80–100k as $80,000 to $100,000 a year and treats “Max” and “As much as” as pay ceilings when filtering jobs.
- **More accurate annual estimates.** Biweekly pay uses 26 checks a year, twice-monthly pay uses 24, and daily rates use 260 workdays. Hourly rates labeled “hr” stay hourly.
- Includes the pending search improvements from 2.3.32 through 2.3.35, including better state eligibility, duplicate removal, posting dates, search progress and cancellation.

## 2.3.35 — Dec 16, 2026
- **Smoother search progress.** The live results counter no longer moves backward when parallel checks finish out of order.
- **Cleaner interrupted searches.** Stopping or retrying a partial search preserves unique previous results without bringing back duplicates; search summaries also count exclusions outside selected job types.
- **More reliable posting dates.** Reads minutes, hours, weeks and months ago, rejects malformed numeric timestamps and excludes postings dated implausibly far in the future.
- **More accurate state eligibility and search refresh.** Explicit single-state restrictions override a generic US-remote label; upgrading the app or changing trusted employers invalidates the old search cache.
- **Better duplicate handling.** Prefer employer hiring-system listings over job-board copies, and keep eligible results when an older duplicate is discarded.
- **More accurate salary filters.** A maximum-only salary below your minimum is rejected, while an unknown minimum is not treated as guaranteed pay.
- **Batched updates.** If newer app changes arrive while a build is queued, the publisher rejects the stale package; the release-recovery workflow can request a fresh build of the complete batch.
- Includes 2.3.32–2.3.34 improvements: safer salary parsing and answers, responsive search cancellation, stricter hybrid and state eligibility filtering, more informative search summaries, and independent Intel and Apple Silicon build paths with automatic recovery.

## 2.3.34 — Dec 16, 2026
- **Better state eligibility.** Jobs that explicitly say the employer cannot hire in your selected state are now excluded, even when their location is advertised as US-wide. Ordinary mentions of your state and contrasting eligibility statements are not treated as exclusions.
- **Faster release delivery.** Intel and Apple Silicon runners independently build and test a universal app. The first validated build can publish without waiting for the other Mac; publication is serialized to prevent duplicate releases.
- Adds regression tests for state exclusion clauses and includes the preceding search and salary fixes.

## 2.3.33 — Dec 16, 2026
- **More responsive Stop button.** Cancelling a search no longer races its startup; cancelled employer checks avoid recording erroneous failures, and result processing stops sooner.
- **More accurate remote results.** A blank location no longer lets a remote flag override an explicitly hybrid or on-site workplace.
- **Clearer search summaries.** Jobs excluded for being below your minimum pay now appear in the filter counts.
- Includes the salary accuracy and release automation improvements from 2.3.32.

## 2.3.32 — Dec 16, 2026
- **More accurate pay.** A job that advertises only a maximum now says “Up to” rather than implying that amount is guaranteed. Minimum-pay matching and suggested salary answers account for the difference.
- **More reliable searches.** Invalid salary numbers and reversed ranges from external feeds are safely rejected instead of risking a crash or a misleading figure.
- **Automatic releases.** Explicit version updates on main trigger the tested universal Mac release workflow; a single publisher selects a validated build, checks the update package, and avoids overwriting a newer release.

## 2.3.31 — Dec 16, 2026
- **Searches are much faster.** Checking each posting (whether it's open to US residents, scam signs, requirements, state limits, in-person days and more) now takes about a seventh of the time. In a test with 3,000 postings it dropped from about 25 seconds to under 4.
  - Postings from a job board or a big employer are now checked on all of your Mac's processor cores at once, not one at a time. Macs with more cores gain the most.
  - The check for jobs open only outside the US was the slowest step. It now first looks for a place name (Canada, the UK, India…) and skips the rest when there isn't one, which makes it 25 times faster. The state-limit, in-person and requirements checks work the same way now.
  - Each posting gets one scam check instead of two.
- Hiding a job and other clicks feel quicker too: the list updates in about a third of the time it took two versions ago.

## 2.3.30 — Dec 16, 2026
- **Faster all around.** Measured with 3,000 jobs:
  - **Searching for jobs:** reading each posting (scam checks, skills, requirements) takes about 40% less work. The scam check is twice as fast, and finding skills is 3 times faster. Each check now skips postings that don't contain any of its key words, and each posting is converted for the pattern engine once instead of once per check.
  - **Clicking around:** hiding, saving or marking a job updates the list about twice as fast, because work that hasn't changed (industries, typical pay) isn't redone.
  - **Saving:** only the files that changed are written (about 5 times less work), and saving happens without holding up the window.
  - **The search box** is more than twice as fast. Each job's searchable text is prepared once and reused.
  - **The job list** reads your data once per update instead of once per job, and each job's info line is kept until something changes, so scrolling redraws less.
  - Unlocking an achievement no longer pauses the window while it saves.
- Every release now runs a speed test with 3,000 jobs, so slowdowns get caught before they reach you.

## 2.3.29 — Dec 16, 2026
- **What they ask for.** A job's details now show the posting's own list of requirements, like "High school diploma or GED", "1 - 2 years of customer service experience" or "A quiet, dedicated workspace", read from its Requirements, Qualifications or "What you'll need" section. Items that mention a skill on your resume get a green check, with a count of how many match. This fills in as WFHbook finds jobs, so run a search after updating to see it.

## 2.3.28 — Dec 16, 2026
- **Undo.** Hiding a job, removing a job from Saved, or deleting an application from Applied now shows a message with an **Undo** button (or press ⌘Z) for a few seconds. Undo brings everything back, including an application's status, notes and interview details.
- **No more saying it twice.** When you've applied at a company before, the job's info line now says so once, with the other job's title ("Applied here 4 weeks ago (Support Specialist)"), instead of also showing a separate orange line.

## 2.3.27 — Dec 16, 2026
- **Better star ratings.** Stars now come from five things you'd actually ask about a job:
  - **Pay & benefits** (up to 2): listed pay, health insurance and other benefits. Most postings don't list pay, so a missing amount now counts as average, not as zero. Good jobs that leave pay out no longer sink to the bottom.
  - **Employer** (1): one of your companies, the employer's own hiring site, or only a job board.
  - **Real job** (1): scam warning signs, talent pools, and jobs listed 45+ days take points off.
  - **Requirements** (1): no degree, little experience, and working on a Mac count in its favor.
  - **Fits your life** (1): open to your state, hours between 7 AM and 7 PM your time, and a regular job rather than 1099 or temp.
- **See why.** A job's details now show each part as a small bar, with ✓ for what helped and ✗ for what didn't.
- **Always up to date.** Stars are worked out again each time WFHbook opens, so a job that has been listed for weeks loses its shine as it ages.
- Settings › Stars explains the parts, and the sliders are named after them.
- **Big page headings.** Each page now opens with a large title and its colored icon, instead of small grey text in the window's title bar.
- **Fold away job groups.** When jobs are grouped (by job type, industry, company and so on), click a group's heading to fold it. A folded group shows a peek of its companies, and WFHbook remembers which ones you folded. **Collapse all / Expand all** does them all at once.
- **Where each job came from.** Every job now shows its source: "Acme's careers site (Greenhouse)" for jobs straight from an employer, or "Found on Remotive → Acme's site" for board listings WFHbook traced to the employer. Job comparison has a Source row too.
- **Search box:** the hint now reads simply "Search jobs" instead of a sentence that got cut off. As you type, it suggests matching companies and job titles from your list, plus handy searches like "health insurance", "no degree" and "part-time". Typing is quicker too, because the list updates a moment after you stop typing instead of on every key.

## 2.3.26 — Dec 16, 2026
- **Faster searches: the shared list tidies itself.** WFHbook used to keep every company the shared list ever gave it, including ones whose hiring page closed, duplicate copies of the same company (one had 7), and Canadian employers whose "Remote" means remote in Canada. Now, when the daily list arrives, WFHbook removes shared-list companies the list has dropped. It never touches companies you added yourself, or any company you've favorited, saved a job from, or applied to.
- **A better shared list.** The robot that builds it now uses the same location rules as the app (Canadian provinces and cities, "must live in Canada" and so on), so employers that only hire outside the US stay off the list.

## 2.3.25 — Dec 15, 2026
- **Cleaner look, from screenshots of every page.**
  - When several achievements unlock at once, you get one popup ("12 achievements unlocked") instead of a line of them covering the corner of the window for a minute.
  - The Applied list fits a laptop-size window with no sideways scrolling.
  - The "Last two weeks" chart can be folded away to make room for your applications, and the energy check-in now lives only on Today.
  - Jobs with no star rating yet show nothing, instead of six empty stars and a 0.
  - No more stray "·" after Remote and company names.
  - The keyboard shortcuts hint in the job list is now a **Shortcuts** button, instead of a line that got cut off.
  - Job comparison has cleaner rows and a slightly bigger window.
  - The sidebar's "Quick searches · browser" is now called "Search other job sites".

## 2.3.24 — Dec 15, 2026
- **10-key test.** Data entry jobs often ask for a number-pad speed ("8,000 KPH"). The typing test now has a **10-key** mode: key in amounts and account numbers, pressing Enter after each, for one minute. It shows a few lines at a time and counts correct keystrokes per hour, including Enter, the way employers do. Find it in Search → Typing & 10-Key Test.
- **10-key speed on every job.** Once you save your speed, jobs that ask for one say "Your 10-key speed is enough", or "Needs 10,000 KPH 10-key (you: 8,500)". The typing-speed filter and job comparison cover 10-key too.

## 2.3.23 — Dec 15, 2026
- **Compare jobs side by side.** Click the new compare button on a job (next to Save), or right-click → Add to Compare, for 2 or 3 jobs. Then click **Compare** in the bar at the bottom of the window. You'll see pay, resume match, hours in your time, effort to apply, experience, benefits, setup, typing speed, deadlines and how long each has been listed, one row each. The better answer in each row is marked in green, and you can apply or save right from there.

## 2.3.22 — Dec 15, 2026
- **Typing test.** Many data entry and support jobs ask for a typing speed ("45+ WPM"). Take a 1-minute test in WFHbook (Search menu → Typing Test, or from Filters). Letters turn green or red as you type, and the result counts only correct characters, the way employers do. Save it as your speed.
- **Typing speed on every job.** Once your speed is saved, jobs that ask for one show "Your typing speed is enough" in green, or "Needs 60 WPM (you type 45)" in orange. A new filter hides jobs that need faster typing than yours.

## 2.3.21 — Dec 15, 2026
- **Hours in your own time.** When a posting gives its hours with a time zone ("9am–5pm Pacific"), WFHbook shows them in your time too: "12–8 PM your time". Shifts that start before 7 AM or end after 7 PM your time are marked in orange, so a late finish doesn't surprise you after you're hired.
- **Hide hours that don't fit your day.** A new filter, **Hide jobs that start before 7 AM or end after 7 PM my time**, leaves those out of your list. Jobs that don't give their hours stay in.

## 2.3.19 — Dec 15, 2026
- **Application deadlines.** When a posting says when applications close ("Apply by December 20", "Deadline: Jan 5", "Applications close 12/20"), WFHbook picks out the date. Jobs closing within two weeks say so ("Closes in 2 days", in orange when it's 3 days or less), Today lists jobs closing in the next 3 days, and you can sort by **Closing soon**. Deadlines fill in from your next search.

## 2.3.18 — Dec 15, 2026
- **A smarter search box.** The search at the top of Jobs now looks through each job's summary, skills, requirements, schedule and benefits as well as its title, company and pay, so you can type things like "spanish", "401k", "no experience", "weekends" or "Epic". Every word you type has to match, and punctuation doesn't matter ("401k" finds "401(k)").

## 2.3.17 — Dec 15, 2026
- **"Applied here before."** Jobs at companies you've already applied to say when ("Applied here 5 days ago"), and if it looks like the very same job, reposted, it says "Applied to this job 5 days ago" in orange. Clicking Apply on a job you already applied to in the last 30 days gives you a heads-up too. Applying twice to the same role can look careless to a recruiter.
- **Saved jobs don't get forgotten:** Today reminds you about jobs you saved 4 or more days ago and haven't applied to yet, before they close.

## 2.3.16 — Dec 15, 2026
- **Fixed: WFHbook could quit when opening.** Adding the Today page made 10 pages, and the shortcut for a tenth page (⌘10) can't exist, which could stop the app while building its menus. ⌘1–⌘9 now go to the first nine pages.
- **A new safety check before every release:** the build now opens the real app with sample data, visits every page and the main windows, and only publishes the update if nothing crashed or froze.

## 2.3.15 — Dec 15, 2026
- **What's working** (on Applied): your own interview rates by job type, by where you applied (the company's own site or a job board), by resume match, by effort and by how soon you applied after a job was posted, with the best group in each marked. It shows where your time pays off.
- **"No response" status** for applications that went quiet. When applications have had no reply for 30 days, Applied offers to mark them all in one click, so your list stays about the jobs still in play.

## 2.3.14 — Dec 15, 2026
- **A bigger sidebar with big buttons.** It's wider, page names are larger, and each page has its own colored icon tile, like System Settings, with taller rows that are easier to click.
- **What's new.** After each update, WFHbook shows what changed since the version you last used, so new features don't go unnoticed. See it again any time from Help › What's New in WFHbook.

## 2.3.13 — Dec 15, 2026
- **Today**, a new first page for starting your day:
  - a greeting, today's applications against your goal (with a progress ring), this week and your streak
  - the energy check-in
  - **Coming up:** interviews in the next 3 days (with Join and Prepare), offers waiting for your answer, and applications ready for a follow-up
  - **Today's plan:** the jobs picked for you today, with their effort and match, and Start today's plan
  - **New since your last search:** the best 3 new jobs, with Apply, and a link to all new jobs
  - when you last searched, with Search now
- WFHbook now opens to Today (change it in Settings › Appearance › Open the app to).

## 2.3.12 — Dec 15, 2026
A smoother, tidier app:
- **Faster to use.** Top picks and Today's plan used to re-score every job tens of thousands of times whenever anything changed; each job is now scored once and remembered, and so are its resume match and verified-employer check. The job list is grouped once per refresh instead of twice, and reminders are rescheduled a moment after you stop clicking instead of on every click. Saving, marking applied, checking in and scrolling should all feel snappier, especially with a long list.
- **A tidier Jobs bar.** It was eight controls squeezed into one row; now the job count, Low energy, Filters and Apply mode sit on top, with Sort, Group, Resume and the keyboard keys on a second row.
- **A tidier Applied page.** The numbers and the buttons (Your week, Compare offers, Export) each get their own row, and the Status column shows just the status, the one date that matters ("📅 Tue Dec 16, 10:00 AM" or "Answer by Dec 20") and a ⋯ menu with Prepare, interview time, Add to Calendar, thank-you note and offer details.

## 2.3.11 — Dec 15, 2026
Faster searches:
- **Companies with nothing for you are skipped for 6 hours.** A company that had no matching jobs in the last 6 hours isn't checked again until then, which is usually most of them. If you change your job types, dates, state or pay, every company is checked again right away. To check them all every time, turn on Settings › Searching › Re-check every company on every search.
- **More at once:** 40 companies at a time (64 on Fast), and job board listings are traced to the employer 16 at a time instead of 10.
- **Slow sites don't hold things up:** career sites that failed last time go last and get 25 seconds instead of 60, every site gets a little less time to answer, and more connections are allowed to shared hiring systems.

## 2.3.10 — Dec 15, 2026
- **Achievement popups.** Every new achievement now slides in at the top right, game style, with its badge, name and what you did. When several unlock at once they show one after another, each leaving on its own after a few seconds; click one to open Achievements. Completing a whole category or Hall of Fame still gets the big celebration. (Celebrations are switched on for everyone with this update.)
- **Icons for job types and industries:** each of the 23 job types and 12 industries has its own symbol, on job tags, group headings, Filters, alerts, the resume screen and Insights. Jobs also show their industry next to their job type.
- **Click anywhere to close.** Clicking anywhere on an open job, details included, now closes it.

## 2.3.9 — Dec 15, 2026
- **Today's plan.** Top picks has a **Start today's 4** button: your best jobs for today, as many as you have left to reach your daily goal (5 if you don't use a goal), one at a time in Apply mode. They're chosen for resume match, stars, verified employers, low competition and freshness, and likely ghost jobs are left out.
- On a tired day (you checked in tired or drained, or Low-energy mode is on) it picks only quick applications. When you've met today's goal, Top picks says so 🎉.

## 2.3.8 — Dec 15, 2026
- **Midnight black.** A new pure black background, now the standard look (copies using the old default switch over once). It always uses dark mode so text stays light and easy to read. The Deep ocean background is darker too, and you can still pick Deep ocean or Soft tint in Settings › Appearance › Background.

## 2.3.7 — Dec 15, 2026
- **Keyboard shortcuts for the job list:** ↑ and ↓ move between jobs (the selected one is outlined and scrolled into view), Space opens or closes its details, Return applies, S saves it, H hides it (and moves to the next job) and C opens the company's page. Clicking a job selects it too, so you can mix clicking and keys. A reminder of the keys sits under the filter bar.

## 2.3.6 — Dec 15, 2026
- **"Did you apply?"** When you come back to WFHbook after clicking Apply on a job, a banner asks whether you applied, and how long it's been. **Yes, mark applied** tracks it (with the time it took), **Not yet** asks again next time, and **I skipped it** lets it go. No more forgetting to mark jobs applied. (It stays out of the way in Apply mode, and doesn't appear if Settings marks jobs applied as soon as you click Apply.)

## 2.3.5 — Dec 15, 2026
- **Click anywhere on a job to open its details, and click again to close them.** Buttons on the job (Apply, Save, the company name, the … menu) still do their own thing, and clicking inside open details (to read or select text) doesn't close them. Jobs light up softly under the pointer.
- **A bigger Apply button** with an icon, on every job, in Top picks and in Apply mode.

## 2.3.4 — Dec 15, 2026
- **Offers.** An application marked Offer has **Offer details** on Applied: the pay they actually offered (it can differ from the posting), your start date and when they need an answer. You get a reminder the morning before your answer is due.
- **Compare offers** (on Applied once you have one): pay per hour and per year, benefits, employee or contractor, schedule, equipment, resume match, start date and deadline, side by side, with the strongest value in each row in green. It also flags things worth asking about, like a contractor (1099) job costing you more in taxes, a posting that doesn't mention health insurance, or using your own computer.

## 2.3.3 — Dec 14, 2026
- **Job market insights**, from the jobs in your latest search (click Insights under the job count on Jobs, or Search › Job Market Insights…):
  - overall typical pay, and how many jobs come with health insurance, need no degree, or are quick to apply
  - for each job type: how many jobs, typical pay and the usual range, health insurance, no degree, and daytime hours (no nights or weekends). Types that match your resume get a star; click one to see its jobs.
  - the best-paying companies, with yearly pay for full-time work; click one to see its page
- Handy for deciding which kinds of jobs are worth your energy, and for knowing what to say when a job asks for your pay expectations.

## 2.3.2 — Dec 14, 2026
- **Interviews on your calendar.** On Applied, an application marked Interview has **Set interview time**: pick the date, time and length, and paste the meeting link or phone number. **Save and add to Calendar** opens it in the Mac's Calendar app (one click to add), with an alert an hour before. Setting a time also marks the application as Interview.
- **A reminder an hour before** each interview, pointing you to your prep.
- **Next interview** at the top of Applied: who, when ("tomorrow at 10:00 AM"), a Join link button and Prepare.
- **Research a company** from its page (click a company's name on any job): employee reviews on Glassdoor and Indeed, what people say on Reddit, Better Business Bureau complaints, scam reports and the company on LinkedIn.

## 2.3.1 — Dec 14, 2026
- **Answers to the questions every application asks**, ready to paste: Tell us about yourself, Why do you want to work for us?, Describe your relevant experience, Tell us about a time you helped a difficult customer, Your strengths, Why remote?, Your home office setup, When can you start?, Salary expectations and Why are you leaving?
- Copy any of them from a job's … menu › **Copy an answer**, or from Apply mode. Each copy is filled in for that job: the company, the job title, your name, your years and kind of experience (from your resume), your matching skills and the job's schedule.
- **Salary expectations** works out a number: around three-quarters of the way up the posted range (for example "around $21 an hour" for $18–$22), the posted pay when there's no range, or the typical pay for similar jobs when none is posted.
- Make the answers your own in **Settings › Answers**. Start from WFHbook's draft or write your own; the "difficult customer" answer has blanks (___) for your own story.

## 2.3.0 — Dec 14, 2026
Time and energy: job hunting is tiring work, and WFHbook now helps you spend your energy where it counts.
- **Effort per job.** Every job shows how much an application will take before you start: **Quick apply**, **Medium effort** or **Draining**, with the minutes. It counts the length of the hiring site's form, plus skills or typing tests, required cover letters and recorded video interviews (like HireVue), which WFHbook now spots in postings. Details list what goes into it.
- **Low-energy mode.** A Low energy button on the Jobs page shows only quick applications. Perfect for tired days, and still real progress.
- **Time spent applying.** WFHbook times each application from clicking Apply to marking it applied, shows it in a new Time column on Applied (click to correct it), and adds up your week in Your week ("about 3 h 20 min applying, about 14 min each").
- **Energy check-in.** A row of five faces on Applied (and at the end of Apply mode) asks how drained you feel today, from 😄 Fresh to 😩 Drained. On tired days it offers Low-energy mode, and Your week shows your energy day by day with a gentle note when it's been a draining week.

## 2.2.8 — Dec 14, 2026
- **Ghost job warnings.** Some postings stay up for months, or are taken down and reposted again and again, without anyone really being hired. WFHbook now remembers when it first saw each job at each company, even when it's reposted as a new listing, and marks jobs listed 45 days or more with an orange "Listed 60 days". It also spots **talent pool** postings, which collect applications for "future opportunities" rather than a job open today.
- Details explain what it means, Top picks steer away from these jobs, and Filters › Requirements can **hide likely ghost jobs**.
- WFHbook uses the last 60 days it already remembers, so warnings show up from your next search, not six weeks from now.

## 2.2.7 — Dec 14, 2026
- **Your week:** a summary of your last 7 days next to the week before. Open it with the Your week button on Applied, or Search › Your Week…
  - applications (and whether you're up or down), interviews and offers, days you met your goal, your best day, the companies and job types you applied to
  - new jobs your searches found, applications waiting for a follow-up
  - **possible scams filtered**, and which employer names appeared on those listings (like "Amazon (4)"), so you know whose name to be wary of
  - a Copy summary button
- A short "Your week" notification arrives Sunday evenings. Turn it off in Settings, under Daily goal.

## 2.2.6 — Dec 14, 2026
- **Bigger, easier-to-read text.** All text is now a little larger by default (15 pt instead of 13 pt), and the small grey captions grew the most. Settings › Appearance › Text size now really works: Small, Normal, Large and Extra large change every word in WFHbook. (Before, macOS ignored that setting.)
- Getting ready for the move to a new GitHub address (FT7777777/WFHbook): updates and the shared company list are now checked at both the new and the old address, so updates keep arriving whatever happens.

## 2.2.5 — Dec 14, 2026
- **Filter by requirements.** Filters › Requirements can now:
  - **Hide jobs that won't work on a Mac** (on by default, since WFHbook runs on a Mac; turn it off if you also have a Windows PC)
  - show **only jobs with health insurance**
  - **hide night and overnight shifts**
  - **hide jobs that need weekends**
  - **hide independent contractor (1099) jobs**

## 2.2.4 — Dec 14, 2026
- **Requirements & schedule for every job.** WFHbook now reads each full posting during the search and sums it up in a new section of a job's Details:
  - **Experience:** "1+ year of experience (call center)", "No experience needed", "Entry level"
  - **Schedule:** Monday–Friday, day, evening or night shifts, weekends, exact hours ("10 AM–6:30 PM ET") and hours per week
  - **Your setup:** your own computer or equipment provided, wired or high-speed internet and its speed, a quiet workspace, and whether it **won't work on a Mac** or needs a Windows PC
  - **Also needed:** typing speed, languages, background check, drug test, 18 or older, licenses and certifications, independent contractor (1099)
  - **Benefits:** health, dental and vision insurance, 401(k), paid time off, paid training, bonuses, home office stipend, paid weekly, or "No benefits"
- The most important of these show right in the job list, like "Won't work on a Mac", "Your own computer" or "Night shift", with deal-breakers in orange.
- Jobs found from now on get this; jobs already in your list fill in after your next search.

## 2.2.3 — Dec 14, 2026
- **Show only jobs that fit you:** Filters › Resume match hides jobs below 50%, 60%, 70% or 80%.
- **Alerts that know your resume:** any job alert can now ask for a minimum match ("70% or better"). Adding a resume also creates a **Strong matches for me** alert (75%+), so you hear about the jobs that really fit. Change or delete it on the Saved page.
- **Top picks use your match %:** the three picks above your job list now lean toward jobs that fit your resume.

## 2.2.2 — Dec 14, 2026
- **Resume match %.** Add your resume and every job shows how well it matches you, like "87% match". It weighs the kind of work you've done, the skills the job asks for, how close the title is to jobs you've held, whether it needs a degree you don't list, and whether it's a senior role. Hover over the badge, or open Details, to see why.
- **Sort by Best match** to put the jobs that fit you best at the top.
- **Find jobs that fit you:** after you add your resume, WFHbook shows the job types it found in your work history. Tick the ones you want and click Find jobs that fit me, and it adds them to your search and sorts by best match. Open it again any time from the Resume button.
- Already added your resume? Add it once more (Resume › Add it again to see match %) so WFHbook can read your work history. It only kept your skills before.

## 2.2.1 — Dec 14, 2026
- **Completion badges replace the Platinum Trophy.** Each of the 11 categories (Searching, Applying, Big days, Streaks, Timing, Job types, Pay, Top jobs, Interviews & offers, Staying safe, Your setup) now has its own completion badge for earning every badge in it, like Search Master, Application Ace and Safety Scout. Earn all 11 for **Hall of Fame**. They sit together at the top of Achievements, and a finished category is marked Complete.
- **34 new achievements** (over 500 in all) for the newer tools: following up on applications, copying cover notes and thank-you notes, preparing for interviews, finishing Apply mode sessions, checking jobs on Check a Job and catching scams with it, applying on every day of the week, and coming back after a week off.

## 2.2.0 — Dec 14, 2026
- **WFH Scout is now WFHbook.** Same app, new name. It updates and renames itself (in Applications and the Dock), and your companies, applications, saved jobs, resume, settings and achievements all come along. If you set up the morning search, it keeps running.

## 2.1.9 — Dec 14, 2026
- Adding your resume is now easy to find: an **Add your resume** button on the Jobs page, on the welcome card and at the bottom of the sidebar, plus Search › Add Your Resume… (⇧⌘U). Or just **drag your resume file onto the WFH Scout window**. PDF, Word, RTF and text files all work, and it stays on your Mac.
- Once it's in, the button becomes a Resume menu to replace or remove it, and a job's Details show which of its skills you already have. A job without your resume has an "Add your resume" button right there.
- Fixed: choosing a resume (or a company list) in a file window could quietly do nothing on some Macs. It now always reads the file, and says so if a resume has no readable words (like a scanned photo).

## 2.1.8 — Dec 14, 2026
- **Check for scams** on every job (in its … menu, or right-click it). It opens Check a Job already filled in with the job, company and link, and reads the job's whole page, so you can double-check anything that feels off before you apply.
- Check a Job can read a link's page too: paste a link someone sent you and click **Read the link's page too**. WFH Scout downloads just the page's text (nothing is clicked or submitted) and checks the whole posting, not only the message. Click Don't include to leave it out.

## 2.1.7 — Dec 14, 2026
- **Check a Job**, a new page in the sidebar (or Search › Check a Job for Scams…, ⇧⌘K). Got a job offer by text, email, LinkedIn or WhatsApp? Paste it in (plus the company and link, if you have them) and WFH Scout says Likely a scam, Be careful or No warning signs found, with each reason in plain words. Nothing you paste leaves your Mac.
- It knows where 50 big employers really hire (Concentrix, TTEC, Alorica, Foundever, Teleperformance, Robert Half, UnitedHealth, Humana, Amazon and more), so it catches lookalike sites like "concentrix-careers-hiring.com" and emails from addresses that aren't the company's, and gives you a button to find that employer's real jobs.
- It also spots the signs that show up in messages: being contacted out of the blue, moving the chat to WhatsApp or Telegram, pay quoted per day, "1–2 hours a day", and requests to keep it secret.
- Copy a check to send to a friend, report a scam to the FTC in one click, and a short "How to spot a job scam" guide.
- The scam filter on your job list now catches "task" scams (rate apps or products, complete sets of orders, "unlock your commission"), the most reported job scam right now, and anything asking you to deposit money or crypto.

## 2.1.6 — Dec 14, 2026
- More quick links for job sites WFH Scout can't read, 36 in all on More Job Sites: SkipTheDrive, Dynamite Jobs, PowerToFly, JustRemote, Wellfound, Hiring Cafe, Remote.io, GovernmentJobs (state and local government), HigherEdJobs and Health eCareers. Each opens already searched for your keywords and date range. Sites without a search address use a Google search of just that site, which keeps working when sites change.
- Quick links that grow by themselves: job sites WFH Scout comes across while discovering but can't read are added to a new "Job sites WFH Scout found" section on More Job Sites, with a Search all button. Right-click one to remove it.

## 2.1.5 — Dec 14, 2026
Built to keep finding new employers and job boards by itself for years, with no help from GitHub:
- Reads any careers site that publishes standard job data. Most employer careers sites describe each job in a standard format (schema.org JobPosting) so Google can list it. WFH Scout now reads that too, so it can search employers whatever hiring system they use, including systems invented in the future. Companies it couldn't read before are rechecked within a week and switch over by themselves.
- Finds employers from their own careers sites: when a job board listing leads to the employer's own careers site, WFH Scout opens it, works out which hiring system it runs (Workday, iCIMS, UKG, Phenom and the rest), and adds the company so all its remote jobs get searched.
- Recognizes employers on two more hiring systems while discovering (Recruitee and Breezy), and tries shorter versions of company names (confirmed against the company's real name).
- Finds job boards better: it now reads the feed a site advertises on its home page instead of only guessing addresses, and starts from more call center, chat, data entry, insurance and healthcare job sites.
- Never gives up: companies and sites it checked once are checked again after 30 days, since employers start hiring remotely and sites add feeds.
- Cleans up after itself: job boards it found whose feeds have been dead for 6 weeks are dropped, and companies that have failed every check for 2 months are switched off (you can turn them back on). Its memory of what it tried stays small.
- The shared-list robot on GitHub also reads broken feeds now, and recognizes more feeds that name the hiring company.

## 2.1.4 — Dec 14, 2026
- More remote jobs: 3 new job boards, 20 in all. Jobicy's US feeds bring up to 200 jobs per job type (support, admin, healthcare, accounting, insurance), four times what its API gave. Real Work From Anywhere and RemoteYeah are also added.
- Reads broken job feeds: many job sites publish feeds with small mistakes (a stray "&", web-only symbols, unclosed tags) that used to make WFH Scout stop reading partway or skip the site. It now repairs them, or reads them job by job, so you get every listing.
- Fewer "remote" jobs that aren't: listings that say you must live within a set distance of an office, within commuting distance, that are only temporarily remote, or that move on-site after training are now left out.
- A heads-up on jobs that are remote but need some in-person time (on-site training or orientation, occasional office visits): "Some in-person time: check the location before applying."

## 2.1.3 — Dec 14, 2026
- Interview prep: when an application is marked Interview, a **Prepare** button on Applied opens one page to get ready, with practice questions for that kind of job (call center, chat support, data entry, healthcare billing, claims, IT support, sales, banking) plus the classics, a checklist for video and phone interviews from home, buttons to reread the listing and see the company, and your notes, saved with the application.

## 2.1.2 — Dec 14, 2026
- No more accidental repeats: a job from a company you applied to in the last 30 days shows "You applied here 5 days ago (Customer Support Rep)" under the company name, so you can choose your best fit instead of sending them several applications at once.

## 2.1.1 — Dec 14, 2026
- Follow-up emails: on Applied, an application that needs a follow-up has **Copy a follow-up email** in its Follow up menu, a short, polite note with the job, company and the date you applied, signed with your saved details.
- Thank-you notes: applications marked Interview have a **Thank-you note** button that copies a ready-to-send thank-you email for after the interview.
- Work-search log: Export on Applied can now also save a dated work-search log (week, date, employer, position, method, website and result, oldest first), the format most state unemployment offices ask for.

## 2.1.0 — Dec 14, 2026
- Pay compared with similar jobs: a job's details say how its pay compares with the typical pay for that job type in your results (for example, 12% above the typical $18.75/hr).
- Your data is always kept through updates (it lives separately from the app), and now a full backup of your settings, filters, saved and applied jobs, alerts and history is also saved automatically before every update. The last 5 are kept (Settings › Comfort & data › Open automatic backups).
- Back up and restore: save all your data (companies, applications, saved jobs, alerts, settings, history) to one file, and restore it on this or another Mac (Settings › Comfort & data). Before restoring, your current data is kept as a backup in case you change your mind.
- Tidier list: when a company posts the same job many times (for example once per state), it shows as one row with "+12 similar postings". Turn this off in Settings › Appearance.
- Top picks for you: the 3 best jobs right now (new, verified, high stars, lower competition, your favorites and resume skills) in a card above the list, with Apply and Save buttons.
- Saved jobs show whether they're still open, or may have closed because they weren't in your latest search, and whether you've applied.
- A two-week activity chart on Applied: applications per day, with your daily goal marked and goal days in green.
- Resume fit: a job's details show which skills it asks for that your resume covers (green) and which it doesn't mention (orange), so you know what to highlight.
- Copy a cover note: a short, ready-to-edit note for any job (in Details and the … menu), using the job title, company, your matching skills and your saved pitch.
- Companies from the shared list now have a real industry (call centers, healthcare, insurance, banking, education and more), worked out from the jobs they hire for, so industry filters and groups include them.
- 8 more outside job sites for quick searches (Talent.com, Jooble, Careerjet, Jobgether, Remote Rocketship, Himalayas, Working Nomads and RemoteOK), 26 in all.
- Apply mode: go through your job list one job at a time, shown big and clear, with Apply, Mark applied & next, Skip, Save for later and Hide, plus keyboard shortcuts (Return, A, →, S, H). It ends with how many you applied to.
- My details: save your name, email, phone, city, LinkedIn, website and a short pitch once (Settings › My details), then copy any of them into an application form from the job's … menu. They stay on your Mac.
- Daily goal: set how many jobs to apply to each day (5 to start). A ring in the sidebar shows today's progress, and if you're short, a reminder arrives in the evening (you choose the time). New achievements for days you meet your goal and streaks of them. Change it in Settings › Comfort & data.
- Applied page: a status overview (Applied, Interview, Offer, Rejected) you can click to filter, and follow-up reminders. Applications with no reply after a week are flagged Follow up, with "I followed up" or "Remind me later". The sidebar badge on Applied shows how many are waiting for a follow-up.
- Job alerts: save searches (title words, job types, minimum stars and pay, verified employers only) and get told about new matches after every search, even when WFH Scout is in the background. Three starter alerts are included (call center, chat support and data entry, 4+ stars). Manage them on the Saved page, and click Show to see an alert's jobs.
- Company pages: click a company's name on any job to see all its open jobs, whether it's verified, how it hires and when it was last checked, with buttons to favorite it, open its careers site, add it to your companies or never show it again.
- New icon: a bold glass magnifying lens over a house with a warm lit window, on a deep navy-to-emerald background that matches the darker app.
- Darker look: a deep ocean background (dark navy to teal) with dark mode as the default. Switch to light, or to the softer background, in Settings › Appearance.
- Faster: the job list is only rebuilt when your jobs or filters change, not every time something else in the window updates (toasts, search progress), so scrolling and typing stay smooth with long lists.
- Easier to read: each job shows its key facts in one plain line (pay, full or part time, who can apply, degree, time to apply, when it was posted), with just three colored badges underneath (job type, verified employer, competition).
- A welcome card before your first search explains WFH Scout in three steps.
- Simpler sidebar: Jobs, Saved, More Job Sites · My Companies · Applied, Achievements. Add Companies is now a button on My Companies, and past searches are a Past searches button on the Jobs page, each with a Back link.
- The Quick searches list in the sidebar starts folded so the sidebar is shorter, and remembers whether you opened it.
- Quick searches in the sidebar: Remote, Call center, Customer service, Chat support, Data entry, Virtual assistant, Medical billing, Insurance, Bank and Work from home. Each opens LinkedIn, Indeed and the other sites WFH Scout can't read in your browser, already searched for remote jobs, either all at once or one site at a time. Change the topics on More Job Sites.
- Finds more on its own: discovery now runs after every search (at most every 3 hours) instead of once a day, checks twice as many employers and job sites each time, and also recognizes companies hiring through Workable and SmartRecruiters.
- A Discovery panel on My Companies shows what WFH Scout found by itself and when it last looked, with a Look now button.
- Simpler Jobs page: one Find Remote Jobs button (the smaller toolbar one is gone). The toolbar toggles and the separate filter row are replaced by one bar with Sort, Group and a single Filters button, which shows how many filters are on. Every active filter appears as a chip you can click to remove. Filters has two tabs: Narrow this list (instant) and What searches look for.
- While a search runs, the sidebar shows its progress on every page.
- Clearer empty states that say exactly what to do next.
- The shared-list robot on GitHub can search the public web index again (it had been timing out), so it finds many more employers.

## 2.0.6 — Dec 14, 2026
- Know what's real: each job now shows **Verified employer** (it's on the company's own hiring site, or links straight to it; hover to see why) or **Not verified**. A Verified button above the list, and a setting, show only verified employers.
- Look-alike scams are left out: job-board listings using a big brand's name (Amazon, Walmart, CVS, banks and others) that don't go to that brand's own hiring site.
- New scam checks: applications through Google Forms, short links or chat links; interviews by text or chat; equipment-payment setups; too-good-to-be-true pitches.
- Companies are only added automatically when the hiring site really belongs to them (not a staffing agency or look-alike).
- Report as a scam (in each job's … menu) hides the job and never shows that company again.

## 2.0.5 — Dec 14, 2026
- One click for remote jobs on every site WFH Scout can't read: "Remote jobs on all 18 sites" on More Job Sites opens LinkedIn, Indeed, ZipRecruiter, Glassdoor, Google Jobs and the rest in your browser, each already searched for US remote jobs. The same is in a new Other Sites menu on the Jobs page, along with each site on its own. You can also search all sites for your own keywords, or just the top 5.

## 2.0.4 — Dec 14, 2026
- More Job Sites: a new sidebar page that opens LinkedIn, Indeed, ZipRecruiter, Glassdoor, Google Jobs and 13 more in your browser, already searched for your keywords and date range (quick keyword buttons for call center, chat support, data entry and more).
- Finds new companies and job boards on its own, right on your Mac, with no GitHub needed: after searches it checks employers it sees on job boards for real US-remote openings and looks for job feeds on job sites. Turn it off or run it now in Settings › Companies & sources.
- About 30 more achievements: job-site searches, companies and boards found on their own, different hiring systems, weekly streaks, chat and data entry jobs.
- More color: colored sidebar icons, a soft blue-green backdrop behind the glass, colored job-type tags, section headers with counts, and colored stats on Applied.

## 2.0.3 — Dec 14, 2026
- 143 more remote-friendly employers (telehealth and health-tech, remote-first tech companies, online education, AI data work, travel and retail, staffing and virtual-assistant firms, credit bureaus, tax and mortgage companies), for over 1,000 in all.
- 6 more job boards built in (Jobspresso, NoDesk, Remote First Jobs, Authentic Jobs, Himalayas newest jobs and RemoteOK's support jobs), for 17 in all, and the discovery robot now explores about 60 more job sites.
- Estimated competition on every job (Low, Medium or High), with the reasons: how long it's been posted, whether the whole US can apply, degree needed, pay, and where it's listed. Hiring sites don't share applicant counts, so it's clearly labeled as an estimate. Sort by Least competition to find jobs with fewer applicants.
- Your sorting, grouping, filters, list toggles (Only new, Only my companies, Show applied) and filter text are remembered when WFH Scout reopens. Turn that off in Settings › Jobs to start fresh each time, or click Reset view above the job list.
- A big Find Remote Jobs button at the top of Jobs. While it runs, it turns into a "Searching for remote jobs… 45%" panel with a spinner, the company being checked, a live count of jobs found and a Stop button, and the toolbar shows the progress too.
- A Platinum Trophy for earning every other achievement, shown at the top of Achievements with your progress toward it.
- About 40 more achievements: search habits (days searched, morning, late-night and weekend searches), saving jobs, favorite companies, applying to favorites and low-competition jobs.
- Sounds: pick one for finished searches and one for new achievements (or none), with a volume slider and a preview button.
- More notifications: when you earn an achievement in the background, and optionally when a search finishes with no new jobs.
- A brighter celebration with confetti when you earn an achievement, and a special one for the Platinum Trophy.
- Settings live in one place again: WFH Scout › Settings (⌘,). The duplicate Settings page in the sidebar is gone.

## 2.0.2 — Dec 14, 2026
- Easier to navigate and read: the sidebar is grouped (Find jobs, Companies, Your progress, App), every page has a clear title and a line saying what it's for, job titles are larger, and each job has one Apply button, a bookmark and a … menu, with details that wrap instead of being cut off.
- Save jobs to apply to later (bookmark button or right-click) and favorite companies (heart). A new Saved page lists both; favorite companies' jobs show first, and a Favorites button shows only theirs.
- New Chat & email support job type (live chat, email and other non-phone support), switched on for you; more data-entry titles (order entry, data verification, processors, intake and enrollment clerks…) and more search words for data entry and call center jobs.
- Reset achievements (on the Achievements page or in Settings) to start fresh; your applications are kept.
- Only jobs US residents can apply for: jobs limited to Canada (or other countries) are now left out, whether that shows in the location (Toronto, ON or British Columbia), the description ("must reside in Canada") or the pay (CA$, £, €). Ones already in your list are removed.
- New blue-and-green look: new icon, a blue-green "ocean" accent by default, and no more pink.
- 283 more employers: big banks and credit unions (Citi, U.S. Bank, TD, Huntington, M&T, Ally, BECU, Delta Community, Georgia's Own…), mortgage and student-loan servicers, car, home and pet insurers, health plans (Elevance, HCSC, Blue Cross plans, Oscar, Devoted…), life insurance and retirement companies, claims administrators like Sedgwick, and third-party contact centers (Concentrix, TELUS Digital, Datamark, NexRep, Genpact, Everise, ACD Direct, Boldr and more).
- Filter the job list by industry and job type, group it by job type, industry, company or full/part-time, and sort by job type, industry or quickest to apply.
- More titles count as call & contact center jobs (work-from-home and virtual agents, reservations, chat and voice agents), with more search words at every company.
- About 25 new settings: companies to never show, words a title must have, only US-wide jobs, maximum time to apply, hide applied jobs after a few days, call center jobs first, search speed, notification rules and sound, which browser opens Apply, mark applied when you click Apply, start page, light or dark, text size, solid cards, pay per hour or per year, and what each job shows. Plus Reset all settings.
- Colored company initials next to each job (no logos).
- Smoother: settings and sliders save in the background.
- A Settings page in the sidebar (⌘7), with a new Comfort & data tab: keep the Mac awake while searching, skip automatic searches in Low Power Mode, a sound when a search finishes, new-job count on the Dock icon, bring back hidden jobs, open your data folder, clear the cache. ⌘1–⌘7 switch pages.
- More reliable updates: checks two places for new versions, tests the new version before installing it, keeps the previous version as a backup, waits for the old copy to quit before reopening, looks for updates every 6 hours while open, and tells you if an update couldn't install.

## 2.0.1 — Dec 14, 2026
- About 400 achievements in 11 groups (searching, applying, big days, streaks, timing, every job type, pay, top jobs, interviews and offers, staying safe, your setup), with bronze-to-diamond tiers, an "Almost there" row and filters.
- Faster searches: job boards start right away, 32 checks run at once, and companies that had jobs last time are checked first so results appear sooner.
- Smoother while searching: the job list no longer redraws on every progress tick, and saving happens in the background.
- More reliable updates (longer download time, retries) and everything is saved when you quit.

## 2.0.0 — Dec 14, 2026
- Rebuilt from scratch as a native Mac app in Swift, with a new glass design and icon. Your companies, applied jobs, history and settings carry over.
- Grows by itself: a shared list of employers and job boards is updated every 6 hours, and only companies that pass a reputation check (real website at least a year old, several open jobs, no scam signs) are added.
- Jobs found on job boards link straight to the employer's own application page; listings without one are left out.
- More settings: how strict scam checks are, minimum reputation, star weights, minimum stars, hide jobs needing a degree, accent color, compact rows, and turning individual job boards on or off.

## Earlier
Versions 1.x were the original app, written in Go. Version 2.0 replaced it with this native Swift app and carried over all your data.
