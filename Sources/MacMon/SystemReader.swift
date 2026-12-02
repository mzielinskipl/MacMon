import Darwin
import Foundation

/// Cumulative CPU ticks since boot (32-bit counters that wrap, so deltas use wrapping math).
struct CPUTicks {
    var user: UInt32
    var system: UInt32
    var idle: UInt32
    var nice: UInt32
}

struct MemoryInfo {
    var total: UInt64
    var app: UInt64
    var wired: UInt64
    var compressed: UInt64
    var swapUsed: UInt64

    /// Matches Activity Monitor's "Memory Used" (App + Wired + Compressed).
    var used: UInt64 { app + wired + compressed }
    var fraction: Double { total == 0 ? 0 : Double(used) / Double(total) }
}

struct DiskInfo {
    var total: Int64
    var available: Int64

    var used: Int64 { max(0, total - available) }
    var fraction: Double { total == 0 ? 0 : Double(used) / Double(total) }
}

enum SystemReader {
    private static let host = mach_host_self()

    static func cpuTicks() -> CPUTicks? {
        var info = host_cpu_load_info_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        // Order: CPU_STATE_USER, CPU_STATE_SYSTEM, CPU_STATE_IDLE, CPU_STATE_NICE
        let t = info.cpu_ticks
        return CPUTicks(user: t.0, system: t.1, idle: t.2, nice: t.3)
    }

    /// Fraction (0...1) of total CPU capacity spent in user and system time between two readings.
    static func usage(from a: CPUTicks, to b: CPUTicks) -> (user: Double, system: Double) {
        let user = Double((b.user &- a.user) &+ (b.nice &- a.nice))
        let system = Double(b.system &- a.system)
        let idle = Double(b.idle &- a.idle)
        let total = user + system + idle
        guard total > 0 else { return (0, 0) }
        return (user / total, system / total)
    }

    static func memory() -> MemoryInfo? {
        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        var pageSize: vm_size_t = 0
        host_page_size(host, &pageSize)
        let page = UInt64(pageSize)

        let internalBytes = UInt64(stats.internal_page_count)
        let purgeable = UInt64(stats.purgeable_count)
        let app = internalBytes > purgeable ? internalBytes - purgeable : 0

        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.size
        let swapUsed = sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0 ? swap.xsu_used : 0

        return MemoryInfo(
            total: ProcessInfo.processInfo.physicalMemory,
            app: app * page,
            wired: UInt64(stats.wire_count) * page,
            compressed: UInt64(stats.compressor_page_count) * page,
            swapUsed: swapUsed)
    }

    /// Startup volume capacity, using the same "available" figure Finder shows (includes purgeable space).
    static func disk() -> DiskInfo? {
        let url = URL(fileURLWithPath: "/")
        guard let values = try? url.resourceValues(forKeys: [
            .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey,
        ]),
            let total = values.volumeTotalCapacity,
            let available = values.volumeAvailableCapacityForImportantUsage
        else { return nil }
        return DiskInfo(total: Int64(total), available: available)
    }
}
