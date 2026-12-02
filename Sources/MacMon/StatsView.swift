import Charts
import SwiftUI

enum Fmt {
    static func pct(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }

    /// Memory in binary GB, like Activity Monitor.
    static func mem(_ bytes: UInt64) -> String {
        String(format: "%.1f GB", Double(bytes) / 1_073_741_824)
    }

    /// Disk in decimal GB/TB, like Finder.
    static func disk(_ bytes: Int64) -> String {
        let gb = Double(bytes) / 1e9
        return gb >= 1000 ? String(format: "%.2f TB", gb / 1000) : String(format: "%.0f GB", gb)
    }
}

enum Palette {
    static let user = Color.blue
    static let system = Color.red
    static let app = Color.blue
    static let wired = Color.orange
    static let compressed = Color.purple

    static func load(_ f: Double) -> Color { f < 0.6 ? .green : f < 0.85 ? .yellow : .red }
}

struct StatsView: View {
    let monitor: Monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            cpuSection
            memorySection
            diskSection
        }
    }

    private var cpuSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Header(title: "CPU", icon: "cpu", value: Fmt.pct(monitor.cpuNow?.total ?? 0))
            CPUChart(samples: monitor.cpu)
                .frame(height: 56)
            HStack(spacing: 10) {
                LegendItem(color: Palette.user, label: "User", value: Fmt.pct(monitor.cpuNow?.user ?? 0))
                LegendItem(color: Palette.system, label: "System", value: Fmt.pct(monitor.cpuNow?.system ?? 0))
            }
        }
    }

    @ViewBuilder private var memorySection: some View {
        if let m = monitor.memory {
            VStack(alignment: .leading, spacing: 6) {
                Header(title: "Memory", icon: "memorychip",
                       value: "\(Fmt.mem(m.used)) / \(Fmt.mem(m.total))")
                SegmentBar(total: Double(m.total), segments: [
                    .init(value: Double(m.app), color: Palette.app),
                    .init(value: Double(m.wired), color: Palette.wired),
                    .init(value: Double(m.compressed), color: Palette.compressed),
                ])
                HStack(spacing: 8) {
                    LegendItem(color: Palette.app, label: "App", value: Fmt.mem(m.app))
                    LegendItem(color: Palette.wired, label: "Wired", value: Fmt.mem(m.wired))
                    LegendItem(color: Palette.compressed, label: "Comp.", value: Fmt.mem(m.compressed))
                }
                if m.swapUsed > 0 {
                    Text("Swap used: \(Fmt.mem(m.swapUsed))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder private var diskSection: some View {
        if let d = monitor.disk {
            VStack(alignment: .leading, spacing: 6) {
                Header(title: "Disk", icon: "internaldrive",
                       value: "\(Fmt.disk(d.used)) / \(Fmt.disk(d.total))")
                SegmentBar(total: Double(d.total), segments: [
                    .init(value: Double(d.used), color: Palette.load(d.fraction)),
                ])
                Text("\(Fmt.disk(d.available)) available")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct Header: View {
    let title: String
    let icon: String
    let value: String

    var body: some View {
        HStack {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
            Spacer()
            Text(value)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }
}

private struct LegendItem: View {
    let color: Color
    let label: String
    let value: String

    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text("\(label) \(value)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .fixedSize()
    }
}

struct CPUChart: View {
    let samples: [CPUSample]

    var body: some View {
        let offset = Monitor.capacity - samples.count
        Chart {
            ForEach(Array(samples.enumerated()), id: \.element.id) { index, s in
                AreaMark(x: .value("Time", offset + index), y: .value("CPU", s.system * 100),
                         stacking: .standard)
                    .foregroundStyle(by: .value("Kind", "System"))
                AreaMark(x: .value("Time", offset + index), y: .value("CPU", s.user * 100),
                         stacking: .standard)
                    .foregroundStyle(by: .value("Kind", "User"))
            }
        }
        .chartForegroundStyleScale([
            "User": Palette.user.opacity(0.75),
            "System": Palette.system.opacity(0.8),
        ])
        .chartLegend(.hidden)
        .chartXScale(domain: 0...(Monitor.capacity - 1))
        .chartYScale(domain: 0...100)
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing, values: [0, 50, 100]) { _ in
                AxisGridLine().foregroundStyle(.secondary.opacity(0.3))
            }
        }
        .padding(4)
        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
    }
}

struct SegmentBar: View {
    struct Segment {
        let value: Double
        let color: Color
    }

    let total: Double
    let segments: [Segment]

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                ForEach(segments.indices, id: \.self) { i in
                    Rectangle()
                        .fill(segments[i].color)
                        .frame(width: max(0, geo.size.width * segments[i].value / max(total, 1)))
                }
                Spacer(minLength: 0)
            }
            .background(Color.primary.opacity(0.12))
            .clipShape(Capsule())
        }
        .frame(height: 8)
    }
}
