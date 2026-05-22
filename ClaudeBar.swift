import SwiftUI

// MARK: - Data Model

struct CcusageResponse: Decodable {
    let blocks: [UsageBlock]
}

struct UsageBlock: Decodable {
    let startTime: String
    let endTime: String
    let costUSD: Double
    let totalTokens: Int
    let isActive: Bool
    let burnRate: BurnRate?
    let projection: Projection?

    struct BurnRate: Decodable {
        let costPerHour: Double
        let tokensPerMinute: Double
    }
    struct Projection: Decodable {
        let remainingMinutes: Int
        let totalCost: Double
    }
}

extension UsageBlock {
    var start: Date { parseISO(startTime) ?? Date() }
    var end: Date { parseISO(endTime) ?? Date() }
    var ratio: Double {
        let total = end.timeIntervalSince(start)
        guard total > 0 else { return 0 }
        let elapsed = Date().timeIntervalSince(start)
        return max(0, min(1, elapsed / total))
    }
    var elapsedMinutes: Int {
        max(0, Int(Date().timeIntervalSince(start) / 60))
    }
}

private func parseISO(_ s: String) -> Date? {
    let f1 = ISO8601DateFormatter()
    f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let d = f1.date(from: s) { return d }
    let f2 = ISO8601DateFormatter()
    f2.formatOptions = [.withInternetDateTime]
    return f2.date(from: s)
}

// MARK: - Fetch

func fetchCcusageJSON() throws -> Data {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/zsh")
    process.arguments = ["-c", "npx -y ccusage@latest blocks --active --json"]

    var env = ProcessInfo.processInfo.environment
    let extra = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
    env["PATH"] = env["PATH"].map { "\(extra):\($0)" } ?? extra
    process.environment = env

    let outPipe = Pipe()
    process.standardOutput = outPipe
    process.standardError = Pipe()
    try process.run()
    process.waitUntilExit()
    return outPipe.fileHandleForReading.readDataToEndOfFile()
}

// MARK: - Store

@MainActor
final class UsageStore: ObservableObject {
    @Published var block: UsageBlock?
    @Published var errorMessage: String?
    @Published var isLoading = false
    @Published var lastUpdated: Date?

    private var timer: Timer?

    init() {
        Task { await refresh() }
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
    }

    func refresh() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let data = try await Task.detached(priority: .background) {
                try fetchCcusageJSON()
            }.value
            let response = try JSONDecoder().decode(CcusageResponse.self, from: data)
            self.block = response.blocks.first(where: { $0.isActive }) ?? response.blocks.first
            self.errorMessage = nil
            self.lastUpdated = Date()
        } catch {
            self.errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Helpers

func formatDuration(_ minutes: Int) -> String {
    let h = minutes / 60
    let m = minutes % 60
    return "\(h)h \(m)m"
}

func renderGaugeText(_ ratio: Double, width: Int = 10) -> String {
    let filled = Int((ratio * Double(width)).rounded())
    return String(repeating: "▰", count: filled) + String(repeating: "▱", count: max(0, width - filled))
}

private let hhmm: DateFormatter = {
    let f = DateFormatter()
    f.dateFormat = "HH:mm"
    return f
}()

private func timeAgo(_ date: Date) -> String {
    let s = max(0, Int(Date().timeIntervalSince(date)))
    return s < 60 ? "\(s)s ago" : "\(s/60)m ago"
}

// MARK: - Settings

enum MenubarDisplay: String, CaseIterable, Identifiable {
    case both, gauge, percent, icon
    var id: String { rawValue }
    var label: String {
        switch self {
        case .both: return "그래프 + %"
        case .gauge: return "그래프만"
        case .percent: return "% 만"
        case .icon: return "아이콘만"
        }
    }
}

// MARK: - App

@main
struct ClaudeBarApp: App {
    @StateObject private var store = UsageStore()
    @AppStorage("menubarDisplay") private var displayRaw = MenubarDisplay.both.rawValue
    @AppStorage("showRemaining") private var showRemaining = true

    var body: some Scene {
        MenuBarExtra {
            UsageCardView().environmentObject(store)
        } label: {
            menuLabel
        }
        .menuBarExtraStyle(.window)
    }

    private var display: MenubarDisplay {
        MenubarDisplay(rawValue: displayRaw) ?? .both
    }

    @ViewBuilder
    private var menuLabel: some View {
        if let b = store.block {
            let remaining = b.projection?.remainingMinutes ?? 0
            let suffix = (showRemaining && display != .icon) ? " / \(formatDuration(remaining))" : ""
            switch display {
            case .both:    Text("\(renderGaugeText(b.ratio)) \(Int(b.ratio * 100))%\(suffix)")
            case .gauge:   Text("\(renderGaugeText(b.ratio))\(suffix)")
            case .percent: Text("\(Int(b.ratio * 100))%\(suffix)")
            case .icon:    Image(systemName: "sparkles")
            }
        } else {
            switch display {
            case .icon: Image(systemName: "sparkles")
            default:    Text("▱▱▱▱▱▱▱▱▱▱")
            }
        }
    }
}

// MARK: - Views

struct UsageCardView: View {
    @EnvironmentObject var store: UsageStore
    @AppStorage("menubarDisplay") private var displayRaw = MenubarDisplay.both.rawValue
    @AppStorage("showRemaining") private var showRemaining = true

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
            Divider()
            footer
        }
        .frame(width: 340)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .symbolRenderingMode(.palette)
                .foregroundStyle(
                    LinearGradient(
                        colors: [.pink, .purple],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Text("ClaudeBar-mini")
                .font(.system(.headline, design: .rounded).weight(.bold))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.primary, .secondary],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            Spacer()
            if store.isLoading {
                ProgressView().scaleEffect(0.55).frame(width: 16, height: 16)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var content: some View {
        if let b = store.block {
            blockView(b)
        } else if let err = store.errorMessage {
            errorView(err)
        } else {
            ProgressView().padding(32)
        }
    }

    private func blockView(_ b: UsageBlock) -> some View {
        VStack(spacing: 12) {
            progressCard(b)
            HStack(spacing: 10) {
                MetricCard(
                    label: "Cost",
                    value: String(format: "$%.2f", b.costUSD),
                    sub: b.projection.map { "→ $\(String(format: "%.2f", $0.totalCost))" } ?? "",
                    icon: "dollarsign.circle.fill",
                    accent: .yellow
                )
                MetricCard(
                    label: "Tokens",
                    value: String(format: "%.2fM", Double(b.totalTokens) / 1_000_000),
                    sub: "",
                    icon: "cube.fill",
                    accent: .blue
                )
            }
            HStack(spacing: 10) {
                MetricCard(
                    label: "Burn",
                    value: String(format: "$%.2f/h", b.burnRate?.costPerHour ?? 0),
                    sub: "\(Int(b.burnRate?.tokensPerMinute ?? 0).formatted()) tok/min",
                    icon: "flame.fill",
                    accent: .orange
                )
                MetricCard(
                    label: "Ends at",
                    value: hhmm.string(from: b.end),
                    sub: "",
                    icon: "clock.fill",
                    accent: .purple
                )
            }
        }
        .padding(16)
    }

    private func progressCard(_ b: UsageBlock) -> some View {
        let accent: Color = b.ratio < 0.7 ? .green : b.ratio < 0.9 ? .orange : .red
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "hourglass")
                    .font(.caption)
                    .foregroundStyle(accent)
                Text("5h Block")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                Spacer()
                Text("\(Int(b.ratio * 100))%")
                    .font(.system(.largeTitle, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(
                        LinearGradient(
                            colors: [accent, accent.opacity(0.6)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
            GaugeBar(ratio: b.ratio)
            HStack {
                Text("\(formatDuration(b.elapsedMinutes)) elapsed")
                    .font(.caption2).foregroundStyle(.secondary)
                Spacer()
                if let remaining = b.projection?.remainingMinutes {
                    Text("\(formatDuration(remaining)) left")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .padding(14)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 14)
                    .fill(
                        LinearGradient(
                            colors: [accent.opacity(0.22), accent.opacity(0.04)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(accent.opacity(0.35), lineWidth: 1)
        )
    }

    private func errorView(_ msg: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title2)
                .foregroundStyle(.orange)
            Text("ccusage 호출 실패").font(.caption)
            Text(msg)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(20)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if let updated = store.lastUpdated {
                Text("Updated \(timeAgo(updated))")
                    .font(.caption2).foregroundStyle(.tertiary)
            }
            Spacer()
            Button {
                Task { await store.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .help("Refresh")

            Menu {
                Picker("메뉴바 표시", selection: $displayRaw) {
                    ForEach(MenubarDisplay.allCases) { d in
                        Text(d.label).tag(d.rawValue)
                    }
                }
                .pickerStyle(.inline)
                Divider()
                Toggle("남은 시간 표시", isOn: $showRemaining)
            } label: {
                Image(systemName: "gearshape")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Image(systemName: "power")
            }
            .buttonStyle(.borderless)
            .help("Quit")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

struct GaugeBar: View {
    let ratio: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 5).fill(.quaternary)
                RoundedRectangle(cornerRadius: 5)
                    .fill(
                        LinearGradient(
                            colors: gradient,
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: max(0, geo.size.width * ratio))
            }
        }
        .frame(height: 10)
    }

    private var gradient: [Color] {
        if ratio < 0.7 { return [.green, .mint] }
        if ratio < 0.9 { return [.yellow, .orange] }
        return [.orange, .red]
    }
}

struct MetricCard: View {
    let label: String
    let value: String
    let sub: String
    let icon: String
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption)
                    .foregroundStyle(accent)
                Text(label)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
            }
            Text(value)
                .font(.system(.body, design: .rounded).weight(.bold))
                .monospacedDigit()
                .foregroundStyle(accent)
            Text(sub.isEmpty ? " " : sub)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 12)
                    .fill(
                        LinearGradient(
                            colors: [accent.opacity(0.25), accent.opacity(0.05)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(accent.opacity(0.4), lineWidth: 1)
        )
    }
}
