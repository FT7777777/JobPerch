# Apple release evidence

Before promoting a candidate, use the exact source SHA from its validation branch. Export the latest **jobs** response for each of the standard Swift app and JobPerch mobile workflow runs from the project's GitHub Actions API, and give the two JSON files to the read-only check:

```sh
swift swift/scripts/check-apple-validation.swift SOURCE_SHA mac-jobs.json mobile-jobs.json
```

The script checks that both required architecture jobs in each file are unique, belong to one workflow run for the same source, actually had a runner, and passed the required steps. A cancelled or missing Apple Silicon job cannot be treated as a pass. Any missing iPhone/iPad device-family check or Mac packaged app check also blocks an evidence pass.

Fetch jobs only from the intended repository and matching standard workflows. The script cannot authenticate local JSON, inspect binaries, or verify a native device test. Review the runner logs for the expected architecture, target and unpacked package checks. A successful output neither promotes source nor creates a release. Releases still require a separate check that main, the release tag, the downloadable package and the update feed agree.

Run the offline fixture checks with `swift swift/scripts/check-apple-validation.swift --self-test`. Linux CI also runs the command-line check against a reduced, immutable example from the 2.5.161 validation attempt: both Intel jobs passed, while both Apple Silicon jobs were canceled before any runner was assigned. The example is test data, not a live release decision.

## Window smoke test on a Mac

Use the exact packaged app in an isolated test location and a separately authorized Mac session. The `--ui-test` argument opens test windows with fictional data. It is distinct from the noninteractive package `--self-test` and from `--auto-search`, which is a real background scan. Do not combine the three flags; the app rejects conflicting modes before opening a data store. A package self-test does not replace the window launch check.
