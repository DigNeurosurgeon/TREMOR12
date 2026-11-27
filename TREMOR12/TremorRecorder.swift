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
    private let store = OSAllocatedUnfairLock(initialState: [TremorSample]())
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
        let store = self.store
        manager.deviceMotionUpdateInterval = 1.0 / 100.0
        manager.startDeviceMotionUpdates(to: queue) { motion, _ in
            guard let motion else { return }
            let sample = TremorSample(
                roll: motion.attitude.roll, yaw: motion.attitude.yaw, pitch: motion.attitude.pitch,
                rotX: motion.rotationRate.x, rotY: motion.rotationRate.y, rotZ: motion.rotationRate.z,
                accX: motion.userAcceleration.x, accY: motion.userAcceleration.y, accZ: motion.userAcceleration.z,
                gravX: motion.gravity.x, gravY: motion.gravity.y, gravZ: motion.gravity.z,
                timestamp2001ms: (offset + motion.timestamp) * 1000)
            store.withLock { $0.append(sample) }
        }
        isRecording = true
        UIApplication.shared.isIdleTimerDisabled = true   // a locked screen would stop the recording
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.refreshCount()
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }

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
