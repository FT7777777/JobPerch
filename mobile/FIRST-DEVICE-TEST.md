# First iPhone or iPad test

This is a small first-pass test with fictional data, not release approval. You can use a free [Xcode Personal Team](https://developer.apple.com/help/account/basics/about-your-developer-account) first. TestFlight and the App Store are separate. A simulator pass or unsigned GitHub build is not a real-device pass.

## Prepare a disposable install

1. Note the source commit and use a clean checkout of it. Open **mobile/JobPerch.xcodeproj** on the Mac version of Xcode that supports the device’s OS. Select the **JobPerch** scheme and your own iPhone or iPad as the run destination.
2. In **Signing & Capabilities**, select your own Personal Team and leave automatic signing on. If necessary, use a disposable unique bundle identifier in your local checkout only, distinct from an existing JobPerch installation. Use the same test identifier for all restart or reinstall checks. Do not commit account details or change the distribution identifier from this test.
3. Follow Xcode’s pairing and Developer Mode prompts on your device. Run with **⌘R**, then make sure JobPerch opens when launched from its home-screen icon. In **Settings → Updates**, write down the installed app version and, if shown, **Mobile build** (Apple bundle version and build number). They may legitimately differ. Also note the source commit, phone/tablet model and OS separately.

## Three things to check before paying for distribution

| Check | Expected result |
| --- | --- |
| **Search** | Run a foreground search with two states selected and switch one work-arrangement option. The final count and filters stay readable at normal and large text sizes. If sources fail, record the message rather than treating unavailable results as a search pass. |
| **Apply without submitting** | From one public listing or fictional HTTPS test fixture, open **Apply**, return to the listing, and repeat with the optional in-app browser. Do not sign in, enter personal information, or submit any form. Note whether the correct page opens, whether Back/Done returns, and whether a failed page offers an understandable next step. |
| **Restart and persistence** | Save a disposable listing or search, pin a query and set a start page. Quit and relaunch from the home screen. Confirm the same saved search, pin and setting remain and the app lands on the selected page. Repeat on iPad if it is included in the intended build. |

Record each result as **pass**, **fail** or **not run**, with the first reproducible failure and no real personal data. For the wider device suite, see [Device checks before distribution](README.md#device-checks-before-distribution). Clear the disposable install only when the test is complete; never reset an existing personal installation to run this checklist.
