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

    private let manager = CMMotionManager()
    let store = TremorRecorder.makeStore()
    private let queue: OperationQueue = {
        let q = OperationQueue()
        q.name = "TREMOR12.motion"
        q.maxConcurrentOperationCount = 1
        return q
    }()
    private var refreshTask: Task<Void, Never>?

    func start() {
        guard !isRecording else { return }
        guard manager.isDeviceMotionAvailable else { unavailable = true; return }
        unavailable = false
        // CMDeviceMotion.timestamp counts seconds since boot; convert to seconds since 2001 as in earlier versions.
        let offset = Date().timeIntervalSinceReferenceDate - ProcessInfo.processInfo.systemUptime
        manager.deviceMotionUpdateInterval = 1.0 / 100.0
        manager.startDeviceMotionUpdates(to: queue, withHandler: Self.makeHandler(store: store, offset: offset))
        isRecording = true
        UIApplication.shared.isIdleTimerDisabled = true   // a locked screen would stop the recording
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.refreshCount()
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    /// The handler runs on `queue`, not on the main actor. It must be created in a NONISOLATED context: a closure written
    /// inside this @MainActor class would inherit main-actor isolation and Swift 6 traps when CoreMotion calls it on the
    /// background queue (crash on the first sample; the simulator delivers no motion data, so tests did not show it).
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
    }

    func deleteAll() {
        store.withLock { $0.removeAll(keepingCapacity: false) }
        refreshCount()
    }

    var hasSamples: Bool { sampleCount > 0 }

    /// Writes all samples to a CSV file in the temporary directory and returns its URL.
    func makeCSVFile(now: Date = Date()) throws -> URL {
        let samples = store.withLock { $0 }
        var text = TremorSample.csvHeader
        text.reserveCapacity(samples.count * 220)
        for s in samples { text += s.csvRow }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy_MM_dd_HHmm"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("TREMOR12_samples_\(f.string(from: now)).csv")
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private func refreshCount() { sampleCount = store.withLock { $0.count } }
}
