# Benchmarks

The `WorkoutTrackerBenchmarks` test bundle checks performance thresholds for analytics, persistence, and app flows.

## Run

```bash
./scripts/run-benchmarks.sh
```

## What is covered

| Area | Benchmark | Fixture | Thresholds |
| --- | --- | --- | --- |
| Analytics | `AnalyticsBenchmarks.testSessionAnalyticsSnapshotLargeHistory` | 500 sessions, 4 blocks per session, 6 sets per block | avg `<= 0.030s`, max `<= 0.040s` |
| Analytics | `AnalyticsBenchmarks.testProgressStorePrepareStateLargeHistory` | same 500-session history | avg `<= 0.005s`, max `<= 0.008s` |
| Persistence | `PersistenceBenchmarks.testPlanRepositorySavePlansLargeLibrary` | 120 plans, 4 templates per plan, 5 blocks per template, 6 targets per block | avg `<= 2.050s`, max `<= 2.250s` |
| Persistence | `PersistenceBenchmarks.testPlanRepositoryLoadPlansLargeLibrary` | same large plan library | avg `<= 2.200s`, max `<= 2.400s` |
| Persistence | `PersistenceBenchmarks.testSessionRepositorySaveActiveDraftLargeSession` | 18-block progression session draft, 6 targets per block | avg `<= 0.035s`, max `<= 0.045s` |
| Persistence | `PersistenceBenchmarks.testSessionRepositoryLoadActiveDraftLargeSession` | same large active draft | avg `<= 0.030s`, max `<= 0.040s` |
| Persistence | `PersistenceBenchmarks.testSessionRepositoryPersistCompletedSessionLargeSession` | completed 18-block progression session | avg `<= 0.035s`, max `<= 0.045s` |
| Persistence | `PersistenceBenchmarks.testSessionRepositoryLoadCompletedSessionsLargeHistory` | 240 completed sessions, 4 blocks per session, 6 sets per block | avg `<= 0.950s`, max `<= 1.050s` |
| App Flow | `AppFlowBenchmarks.testSessionEngineStartSessionLargeTemplate` | 18-block mixed-progression template | avg `<= 0.001s`, max `<= 0.002s` |
| App Flow | `AppFlowBenchmarks.testAppStoreStartSessionAfterStartupHydrationLargeLibrary` | startup-hydrated store with 121 plan summaries and deferred profiles, starting one 18-block template | avg `<= 0.080s`, max `<= 0.100s` |
| App Flow | `AppFlowBenchmarks.testAppStoreFinishActiveSessionLargeProgressionSession` | finish and persist a 12-block progression session | avg `<= 0.080s`, max `<= 0.100s` |
| App Flow | `AppFlowBenchmarks.testAppStorePreloadDeferredTabDataLargeLibraryAndHistory` | startup-hydrated store preloading 500 plan-linked completed sessions while plan summaries remain deferred | avg `<= 2.300s`, max `<= 2.450s` |
| App Flow | `AppFlowBenchmarks.testPersistenceHydrationLoaderLoadStartupSnapshotLargeLibrary` | startup summary snapshot with 121 plans, profile count, and active draft | avg `<= 0.120s`, max `<= 0.150s` |
| App Flow | `AppFlowBenchmarks.testPersistenceHydrationLoaderLoadCompletedSessionHistoryLargeHistory` | lazy history load for 240 completed sessions | avg `<= 0.950s`, max `<= 1.050s` |
| App Flow | `AppFlowBenchmarks.testAppDerivedStateControllerRefreshDerivedStoresLargeLibraryAndHistory` | refresh derived stores for 120 plans and 500 plan-linked sessions | avg `<= 0.035s`, max `<= 0.045s` |
| App Flow | `AppFlowBenchmarks.testSessionStoreMutateAndFlushActiveDraftLargeSession` | 18-block active draft with deferred mutation batch and flush | avg `<= 0.120s`, max `<= 0.150s` |
| App Flow | `AppFlowBenchmarks.testSessionStoreUndoLastMutationsLargeSession` | same large draft after mutation batch, undoing all changes and flushing | avg `<= 0.380s`, max `<= 0.420s` |
| App Flow | `AppFlowBenchmarks.testAppDerivedStateControllerRecordCompletedSessionLargeLibraryAndHistory` | incremental Today and Progress update after finishing one session on top of 120 plans and 500 plan-linked sessions | avg `<= 0.015s`, max `<= 0.020s` |

The thresholds are code-level assertions, not Xcode `.xcbaseline` files. The suite contains six files:

- `WorkoutTrackerBenchmarks/BenchmarkHarness.swift` for warmup, timing, threshold assertions, and benchmark reports
- `WorkoutTrackerBenchmarks/BenchmarkFixtures.swift` for shared synthetic plans, sessions, plan-linked histories, and catalog data
- `WorkoutTrackerBenchmarks/AnalyticsBenchmarks.swift` for derived-state and analytics hot paths
- `WorkoutTrackerBenchmarks/PersistenceBenchmarks.swift` for SwiftData persistence loading hot paths
- `WorkoutTrackerBenchmarks/AppFlowBenchmarks.swift` for startup, derived refresh, and session lifecycle flows
- `WorkoutTrackerBenchmarks/BenchmarkSupport.swift` for ephemeral benchmark-local app store setup

Each benchmark:

- warms up once
- records multiple timed samples
- reports min, average, median, p90, max, RSD, and raw samples
- asserts both average and worst-case sample bounds
- attaches a timing report to the XCTest activity log
- prints a greppable summary into the test log for CI artifacts

`WorkoutTrackerBenchmarks` is a separate scheme from `WorkoutTracker` so benchmark runs execute without coverage instrumentation from the unit test suite.

## Updating thresholds

Update thresholds only when the workload changes or after you confirm a stable performance shift.

Recommended process:

1. Run the benchmark suite several times on the same simulator or device configuration.
2. Compare the new steady-state averages and max samples against the existing bounds.
3. Keep thresholds tight enough to catch regressions and loose enough to tolerate normal simulator variance.
4. Update the relevant file under `WorkoutTrackerBenchmarks/` and this file in the same change.

## Notes

- Simulator timing varies between runs. Thresholds include headroom above local averages.
- The suite checks for regressions in analytics, derived-state preparation, startup hydration, deferred tab warmup, session lifecycle flows, logger mutations and undo, incremental finish updates, and persistence reads and writes.
- GitHub Actions uploads `benchmark-results.log` and `BenchmarkResults.xcresult` so timing data persists beyond the raw console log.
