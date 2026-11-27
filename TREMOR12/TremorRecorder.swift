//  TremorRecorder.swift
//  TREMOR12

import CoreMotion
import Observation
import os
import UIKit

@MainActor @Observable
final class TremorRecorder {
    private(set) var isRecording = false
    private(set) var sampleCount = 0
    private(set) var unavailable = false
    /// Set when a recording was stopped because no sample arrived for `noDataTimeout` seconds.
    private(set) var noData = false

    let store = TremorRecorder.makeStore()
    private let manager: CMMotionManager
    /// Private serial queue (CoreMotion cancels everything in the queue it is given when the updates stop).
    private let queue: OperationQueue = {
        let q = OperationQueue()
        q.name = "TREMOR12.motion"
        q.maxConcurrentOperationCount = 1
        q.qualityOfService = .userInitiated
        return q
    }()
    private var refreshTask: Task<Void, Never>?
    private var offset: Double?              // seconds since 2001 minus seconds since boot; computed once per recording set
    var refreshInterval: Duration = .milliseconds(500)
    var noDataTimeout: TimeInterval = 2.0

    init(manager: CMMotionManager = CMMotionManager()) {
        self.manager = manager
        Self.removeLeftoverExports()
    }

    func start() {
        guard !isRecording else { return }
        guard manager.isDeviceMotionAvailable else { unavailable = true; return }
        unavailable = false
        noData = false
        // CMDeviceMotion.timestamp counts seconds since boot; convert to seconds since 2001 as in earlier versions.
        // Computed once, so "Continue measurements" after a clock correction does not shift the second segment.
        if offset == nil { offset = Date().timeIntervalSinceReferenceDate - ProcessInfo.processInfo.systemUptime }
        manager.deviceMotionUpdateInterval = 1.0 / 100.0
        manager.startDeviceMotionUpdates(to: queue, withHandler: Self.makeHandler(store: store, offset: offset ?? 0))
        isRecording = true
        UIApplication.shared.isIdleTimerDisabled = true   // an auto-lock would stop the recording
        let timeout = noDataTimeout
        refreshTask = Task { [weak self] in
            var lastCount = -1
            var lastChange = ContinuousClock.now
            while !Task.isCancelled {
                guard let self else { return }
                self.refreshCount()
                if self.sampleCount != lastCount {
                    lastCount = self.sampleCount; lastChange = .now
                } else if ContinuousClock.now - lastChange > .seconds(timeout) {
                    self.stop(); self.noData = true      // sensor delivers nothing: do not look like a running recording
                    return
                }
                try? await Task.sleep(for: self.refreshInterval)
            }
        }
    }

    /// The handler runs on `queue`, not on the main actor. It must be created in a NONISOLATED context: a closure written
    /// inside this @MainActor class is inferred @MainActor and Swift 6 traps (dispatch_assert_queue) when CoreMotion calls it
    /// on the background queue. This crashed build 20261127.1207 on every Record tap on a device; the simulator delivers no
    /// motion data, so only a test that runs `start()` with a fake manager (see the tests) can catch it.
    nonisolated static func makeHandler(store: OSAllocatedUnfairLock<[TremorSample]>, offset: Double) -> CMDeviceMotionHandler {
        return { motion, _ in
            guard let motion else { return }
            let sample = TremorSample(motion: motion, offset: offset)
            store.withLock { $0.append(sample) }
        }
    }

    nonisolated static func makeStore() -> OSAllocatedUnfairLock<[TremorSample]> { OSAllocatedUnfairLock(initialState: []) }

    func stop() {
        guard isRecording else { return }
        manager.stopDeviceMotionUpdates()
        refreshTask?.cancel(); refreshTask = nil
        isRecording = false
        UIApplication.shared.isIdleTimerDisabled = false
        refreshCount()
        // Samples already queued when the updates stopped arrive a moment later.
        Task { [weak self] in try? await Task.sleep(for: .milliseconds(150)); self?.refreshCount() }
    }

    func deleteAll() {
        store.withLock { $0.removeAll(keepingCapacity: false) }
        offset = nil
        refreshCount()
    }

    func acknowledgeNoData() { noData = false }

    var hasSamples: Bool { sampleCount > 0 }

    /// Writes all samples to a CSV file in the temporary directory and returns its URL (name with seconds, so two exports
    /// in the same minute never overwrite each other).
    func makeCSVFile(now: Date = Date()) throws -> URL {
        let samples = store.withLock { $0 }
        var text = TremorSample.csvHeader
        text.reserveCapacity(samples.count * 220)
        for s in samples { text += s.csvRow }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy_MM_dd_HHmmss"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("TREMOR12_samples_\(f.string(from: now)).csv")
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// Deletes an export file after the share sheet closed.
    nonisolated static func removeExport(_ url: URL) { try? FileManager.default.removeItem(at: url) }

    /// Deletes export files left over from earlier runs (they contain recordings).
    nonisolated static func removeLeftoverExports() {
        let dir = FileManager.default.temporaryDirectory
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        for f in files where f.lastPathComponent.hasPrefix("TREMOR12_samples_") && f.pathExtension == "csv" {
            try? FileManager.default.removeItem(at: f)
        }
    }

    private func refreshCount() { sampleCount = store.withLock { $0.count } }
}
