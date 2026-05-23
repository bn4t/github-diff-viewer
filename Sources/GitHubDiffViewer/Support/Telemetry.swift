import Foundation
import OSLog
import os

// Lightweight, debug-only performance telemetry for diagnosing scroll lag.
//
// Everything here is gated behind the DIFF_PERF env var so it adds no overhead
// in normal runs. Stream it with:
//   DIFF_PERF=1 ./script/build_and_run.sh --telemetry
// which filters log output to subsystem == com.diffviewer.GitHubDiffViewer.

enum Telem {
    static let enabled = ProcessInfo.processInfo.environment["DIFF_PERF"] == "1"

    static let subsystem = Bundle.main.bundleIdentifier ?? "com.diffviewer.GitHubDiffViewer"
    static let prep = Logger(subsystem: subsystem, category: "DiffPrep")
    static let hang = Logger(subsystem: subsystem, category: "MainHang")

    struct Work {
        var calls = 0
        var nanos: UInt64 = 0
    }

    // Time spent ON THE MAIN THREAD, bucketed by source, since the last
    // hang-monitor tick. Whatever lands during a frame is what shows up as a
    // stall — bucketing tells us which code to blame. Off-main work is ignored.
    static let mainWork = OSAllocatedUnfairLock(initialState: [String: Work]())

    static func recordMain(_ bucket: String, nanos: UInt64) {
        mainWork.withLock {
            var work = $0[bucket] ?? Work()
            work.calls += 1
            work.nanos += nanos
            $0[bucket] = work
        }
    }

    // Counts one occurrence on the main thread (0 duration). For tallying how
    // many times a SwiftUI body evaluates, where the cost is SwiftUI's, not ours.
    @discardableResult
    static func tick(_ bucket: String) -> Int {
        if enabled, Thread.isMainThread { recordMain(bucket, nanos: 0) }
        return 0
    }

    // Measures a closure and, if it ran on the main thread, attributes its
    // duration to `bucket`. Returns the closure's value.
    @discardableResult
    static func measureMain<T>(_ bucket: String, _ body: () -> T) -> T {
        guard enabled, Thread.isMainThread else { return body() }
        let start = DispatchTime.now().uptimeNanoseconds
        defer { recordMain(bucket, nanos: DispatchTime.now().uptimeNanoseconds - start) }
        return body()
    }

    // Cumulative snapshot — NOT reset. Callers diff successive snapshots to get
    // per-interval deltas, so work is never discarded between reads.
    static func snapshotMain() -> [String: Work] {
        mainWork.withLock { $0 }
    }
}

func - (lhs: [String: Telem.Work], rhs: [String: Telem.Work]) -> [String: Telem.Work] {
    var result: [String: Telem.Work] = [:]
    for (bucket, work) in lhs {
        let before = rhs[bucket] ?? Telem.Work()
        let calls = work.calls - before.calls
        let nanos = work.nanos - before.nanos
        if calls > 0 || nanos > 0 {
            result[bucket] = Telem.Work(calls: calls, nanos: nanos)
        }
    }
    return result
}

extension Dictionary where Key == String, Value == Telem.Work {
    var summary: String {
        sorted { $0.value.nanos > $1.value.nanos }
            .map { String(format: "%@=%d×/%.1fms", $0.key, $0.value.calls, Double($0.value.nanos) / 1_000_000) }
            .joined(separator: " ")
    }
    var totalMs: Double { Double(values.reduce(0) { $0 + $1.nanos }) / 1_000_000 }
}

// Detects main-thread stalls by scheduling a timer on the main run loop in
// .common mode (so it keeps firing during scroll tracking, unlike .default).
// When the actual gap between fires exceeds `thresholdMs`, the main thread was
// blocked for that long — a visible hitch. We log the stall together with the
// bucketed main-thread work that accrued during it, which ties the lag to its
// cause. A stall with all buckets near zero points at the framework (layout /
// view-tree realization), not our own code.
@MainActor
final class MainThreadHangMonitor {
    static let shared = MainThreadHangMonitor()

    private var timer: Timer?
    private var lastFire = DispatchTime.now()
    private var lastSnapshot: [String: Telem.Work] = [:]
    private var summaryStart = DispatchTime.now()
    private var summaryBaseline: [String: Telem.Work] = [:]
    private var stallsSinceSummary = 0
    private let tickInterval: TimeInterval = 0.016 // ~60fps
    private let thresholdMs: Double = 50           // report stalls longer than this
    private let summaryIntervalMs: Double = 1000   // periodic cumulative dump

    func start() {
        guard Telem.enabled, timer == nil else { return }
        Telem.hang.info("MainThreadHangMonitor started (threshold \(self.thresholdMs, format: .fixed(precision: 0))ms)")
        lastFire = DispatchTime.now()
        summaryStart = lastFire
        let timer = Timer(timeInterval: tickInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        let now = DispatchTime.now()
        let gapMs = Double(now.uptimeNanoseconds - lastFire.uptimeNanoseconds) / 1_000_000
        lastFire = now

        let snapshot = Telem.snapshotMain()

        if gapMs > thresholdMs {
            stallsSinceSummary += 1
            let delta = snapshot - lastSnapshot
            let unaccountedMs = max(0, gapMs - delta.totalMs)
            Telem.hang.info(
                "STALL \(gapMs, format: .fixed(precision: 1))ms | \(delta.isEmpty ? "no app work" : delta.summary, privacy: .public) | unaccounted(framework)=\(unaccountedMs, format: .fixed(precision: 1))ms"
            )
        }
        lastSnapshot = snapshot

        // Periodic cumulative dump: captures ALL main-thread work over the
        // window, even when spread across sub-threshold ticks that never
        // individually register as a stall.
        let sinceSummaryMs = Double(now.uptimeNanoseconds - summaryStart.uptimeNanoseconds) / 1_000_000
        if sinceSummaryMs >= summaryIntervalMs {
            let windowWork = snapshot - summaryBaseline
            if !windowWork.isEmpty || stallsSinceSummary > 0 {
                Telem.hang.info(
                    "SUMMARY \(sinceSummaryMs, format: .fixed(precision: 0))ms window | stalls=\(self.stallsSinceSummary) | main-thread work: \(windowWork.isEmpty ? "none" : windowWork.summary, privacy: .public)"
                )
            }
            summaryStart = now
            summaryBaseline = snapshot
            stallsSinceSummary = 0
        }
    }
}
