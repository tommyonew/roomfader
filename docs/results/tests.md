# Test runs behind the numbers in the README

All runs on 2026-12-30, on a Mac mini with macOS 26.6.2 and Xcode 27.3. No radio, no loudspeaker and no real iPhone took part in the tests.

| Command | Result |
| --- | --- |
| `make test` | 332 tests reported, no failure. 329 ran. 3 only draw pictures and are skipped without `make pictures` |
| `make app` | the phone app built, 24 unit tests and 6 interface tests on the simulator "iPhone 17", no failure |
| `make speaker` | the Mac app built, no warning |
| Build for a real iPhone, signed | built, no warning, installed on an iPhone 11 |

The first three are one run of `make verify`: [its lines with results](verify-2026-12-30.txt). An earlier run on the same day was red once: the simulator needed more than five seconds to change from light to dark. Nothing in the apps was changed between the two runs.

The tests run on this Mac and not on GitHub, because GitHub had no free Mac for them.

The six interface tests:

- `test_findConnectAndChangeTheVolume`
- `test_everyControlReachesTheSpeaker`
- `test_dropAndComeBack`
- `test_everyScreenHasAWayBack`
- `test_everyScreenPassesTheAccessibilityAudit`, light and dark
- `test_everyScreenPassesTheAccessibilityAuditWithTheLargestText`

[Screenshots](../screenshots.md) · [The check on a real iPhone](../device-check.md) · [200 timed commands](command-times-1.txt)
