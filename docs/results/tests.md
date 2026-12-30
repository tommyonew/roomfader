# Test runs behind the numbers in the README

All runs on 2026-12-30, on a Mac mini with macOS 26.6.2 and Xcode 27.3. No radio, no loudspeaker and no real iPhone took part.

| Command | Version | Result |
| --- | --- | --- |
| `make test` | with the drum tests of S04 | 332 tests reported, no failure. 329 ran. 3 only draw pictures and are skipped without `make pictures` |
| `make app` | the merge of S09 | 24 unit tests and 6 interface tests on the simulator "iPhone 17", no failure |
| `make speaker` | with the first README | built without a warning, from a new clone |

The six interface tests:

- `test_findConnectAndChangeTheVolume`
- `test_everyControlReachesTheSpeaker`
- `test_dropAndComeBack`
- `test_everyScreenHasAWayBack`
- `test_everyScreenPassesTheAccessibilityAudit`, light and dark
- `test_everyScreenPassesTheAccessibilityAuditWithTheLargestText`
