# JobPerch for iPhone and iPad

Open JobPerch.xcodeproj in Xcode 16 or later. Select JobPerch and an iOS 17+ simulator. Run with Command-R. For a physical device, select your signing team and a unique bundle identifier in Signing & Capabilities. The bundle ID is provisional.

The universal target uses tabs at compact widths and a sidebar at regular widths. It links the local ScoutCore package used by the Mac app. The mobile build check compiles for the simulator and checks both device families and packaged resources. Mac releases and mobile distribution are independent.

## Device checks before distribution

- On iPhone, select two states, change the primary state, and choose job types and work arrangements. Run a foreground search, stop it, and repeat. Check network failure messages and results.
- On iPad, rotate and resize the window. Open a job, save it and check the application link in the system browser.
- Paste a sample résumé, sort by match, and try title:"customer service" -sales and skill:Excel.
- Mark a job applied, add notes, mark a follow-up and set an interview. Verify badges and saved data after relaunch.
- Confirm removal of an application and removal of the profile. Check Dynamic Type and VoiceOver.

This development build has device-local storage, multi-state job searches, and foreground scans. It does not sync, schedule background searches, or include the Mac embedded browser or updater. Device testing, a distribution icon check, signing and TestFlight distribution are pending.
