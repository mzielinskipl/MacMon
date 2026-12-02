import Foundation
import Observation

struct CPUSample: Identifiable {
    let id: Int
    let user: Double
    let system: Double
    var total: Double { user + system }
}

/// Samples CPU and memory every second, disk every 10 seconds.
@MainActor @Observable
final class Monitor {
    static let capacity = 60

    private(set) var cpu: [CPUSample] = []
    private(set) var memory: MemoryInfo?
    /// Memory used as a fraction of total, one entry per second, oldest first.
    private(set) var memoryUsed: [Double] = []
    private(set) var disk: DiskInfo?

    var cpuNow: CPUSample? { cpu.last }

    @ObservationIgnored private var lastTicks: CPUTicks?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var seq = 0

    func start() {
        guard timer == nil else { return }
        lastTicks = SystemReader.cpuTicks()
        readMemory()
        disk = SystemReader.disk()

        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.2
        // .common keeps sampling while a menu is open.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        seq += 1
        if let now = SystemReader.cpuTicks() {
            if let last = lastTicks {
                let u = SystemReader.usage(from: last, to: now)
                cpu.append(CPUSample(id: seq, user: u.user, system: u.system))
                if cpu.count > Self.capacity { cpu.removeFirst(cpu.count - Self.capacity) }
            }
            lastTicks = now
        }
        readMemory()
        if seq % 10 == 0 { disk = SystemReader.disk() }
    }

    private func readMemory() {
        memory = SystemReader.memory()
        guard let memory else { return }
        memoryUsed.append(memory.fraction)
        if memoryUsed.count > Self.capacity { memoryUsed.removeFirst(memoryUsed.count - Self.capacity) }
    }
}
