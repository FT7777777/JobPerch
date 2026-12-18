# Local Apple Silicon build evidence — 2026-12-18

This report describes source commit `4e646726dfa79a0d28d01c580085bd4e16de4d2c` (2.5.161), not subsequent changes on the development branch that carries this report.

An arm64 Mac with Xcode 27.3 (27C47) built temporary, isolated copies. Nothing was installed or signed for distribution.

| Check | Result |
| --- | --- |
| Swift package tests | Passed, 432 tests, zero failures. |
| macOS Release package | Passed: DMG and ZIP built; unpacked ZIP verified with an ad-hoc signature and both x86_64 and arm64 slices. The packaged self-test passed. |
| iPhone/iPad simulator compilation | Passed on arm64. Both device families and seed resources were present. |
| Unsigned iPhone/iPad device compilation | Passed. Both device families and seed resources were present. |
| macOS interactive window smoke, simulator launch, physical-device use | Not run in this local session. |
| TestFlight/App Store signing or distribution | Not done. |

The previous architecture command form returned an argument error on this Xcode version; inspecting the packaged executable with `lipo -archs` independently verified both slices. The tooling fix lives on the development branch, not in the tested source revision.

Matching GitHub Intel evidence: [Mac](https://github.com/FT7777777/JobPerch/actions/runs/50384190075), [iPhone/iPad simulator](https://github.com/FT7777777/JobPerch/actions/runs/50384190067). This report isn't release or distribution approval; no local binaries were uploaded.
