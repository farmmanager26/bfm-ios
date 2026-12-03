import SwiftUI

struct FlockOverviewView: View {
    @EnvironmentObject private var store: FarmStore

    @State private var showFinished = false
    @State private var expanded: String?

    var body: some View {
        let all = store.flocks.map { store.stats(for: $0) }
        let active = all.filter { $0.active }
        let finished = all.filter { !$0.active }
        let shown = showFinished ? finished : active

        ScrollView {
            VStack(spacing: 12) {
                tabs(active: active.count, finished: finished.count)
                banner(active: active, finished: finished)

                if let error = store.error {
                    errorBox(error)
                }

                if shown.isEmpty && !store.loading {
                    Text(showFinished ? L.t("empty_finished") : L.t("empty_active"))
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 20)
                }

                ForEach(shown) { entry in
                    FlockCard(
                        stats: entry,
                        open: expanded == entry.id,
                        onToggle: { expanded = expanded == entry.id ? nil : entry.id }
                    )
                }

                Text(L.t("tap_hint"))
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .refreshable { await store.load() }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(L.t("t_flocks"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func tabs(active: Int, finished: Int) -> some View {
        HStack(spacing: 10) {
            tab(title: "\(L.t("active")) · \(active)", on: !showFinished) { showFinished = false }
            tab(title: "\(L.t("finished")) · \(finished)", on: showFinished) { showFinished = true }
        }
    }

    private func tab(title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .foregroundStyle(on ? Theme.tealDeep : Theme.muted)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(on ? Color(hex: 0xE8F6F4) : Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(on ? Theme.teal : Theme.line, lineWidth: 1.5)
                )
        }
        .buttonStyle(.plain)
    }

    private func banner(active: [FlockStats], finished: [FlockStats]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if showFinished {
                Text(L.f("banner_finished", finished.count))
                    .font(.headline)
            } else {
                let birds = active.reduce(0) { $0 + $1.birdsNow }
                Text(L.f("banner_active", active.count, formatInt(birds)))
                    .font(.headline)
                Text(L.f(
                    "banner_sub",
                    active.filter { $0.noLogToday }.count,
                    active.filter { $0.mortalityAbove }.count
                ))
                .font(.subheadline)
                .opacity(0.9)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.tealDeep)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func errorBox(_ text: String) -> some View {
        VStack(spacing: 8) {
            Text(text)
                .font(.footnote)
                .foregroundStyle(Theme.red)
            Button(L.t("retry")) {
                Task { await store.load() }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(Theme.redSoft)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct FlockCard: View {
    let stats: FlockStats
    let open: Bool
    let onToggle: () -> Void

    private var stripeColor: Color {
        if !stats.active { return Color(hex: 0x94A3A6) }
        return (stats.mortalityAbove || stats.noLogToday) ? Theme.red : Theme.green
    }

    private var stageName: String {
        if stats.day <= 10 { return L.t("stage_start") }
        if stats.day <= 28 { return L.t("stage_growth") }
        return L.t("stage_finish")
    }

    private var progress: Double {
        guard stats.initial > 0 else { return 0 }
        return min(1, max(0, Double(stats.birdsNow) / Double(stats.initial)))
    }

    var body: some View {
        HStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 3)
                .fill(stripeColor)
                .frame(width: 5)
                .padding(.vertical, 14)

            Button(action: onToggle) {
                content
            }
            .buttonStyle(.plain)
        }
        .card()
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L.f("card_title", stats.flock.house, stats.flock.flockNo))
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(Theme.ink)
                Spacer()
                chip(
                    stats.active ? L.t("in_production") : L.t("status_finished"),
                    fg: stats.active ? Color(hex: 0x15803D) : Theme.muted,
                    bg: stats.active ? Theme.greenSoft : Color(hex: 0xE7EEF0)
                )
            }

            if stats.active {
                Text(L.f("day_stage", stats.day, stageName))
                    .foregroundStyle(Theme.muted)

                HStack(alignment: .firstTextBaseline) {
                    Text(L.f("birds_today", formatInt(stats.birdsNow)))
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Text(L.f("of_initial", formatInt(stats.initial)))
                        .foregroundStyle(Theme.muted)
                }

                ProgressBar(value: progress)
            }

            HStack(spacing: 8) {
                metric(L.t("m_mort"), "\(formatNumber(stats.mortalityPct, digits: 2)) %", bad: stats.mortalityAbove)
                if stats.active {
                    metric(L.t("m_water"), "\(formatInt(Int(stats.water))) L")
                } else {
                    metric(L.t("avg_weight"), stats.avgWeight > 0 ? "\(formatInt(Int(stats.avgWeight))) g" : "-")
                }
                metric(L.t("m_feed"), "\(formatInt(Int(stats.feed))) kg")
                metric(L.t("m_ratio"), stats.ratio > 0 ? formatNumber(stats.ratio, digits: 2) : "-")
            }

            if stats.active && (stats.mortalityAbove || stats.noLogToday) {
                HStack(spacing: 8) {
                    if stats.mortalityAbove {
                        chip(L.t("chip_mort"), fg: Color(hex: 0xB91C1C), bg: Theme.redSoft)
                    }
                    if stats.noLogToday {
                        chip(L.t("chip_nolog"), fg: Color(hex: 0x92400E), bg: Theme.amberSoft)
                    }
                }
            }

            HStack {
                Text(lastUpdateText)
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                Spacer()
                Image(systemName: open ? "chevron.up" : "chevron.down")
                    .foregroundStyle(Theme.muted)
            }

            if open {
                details
            }
        }
        .padding(.leading, 14)
        .padding([.top, .trailing, .bottom], 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var lastUpdateText: String {
        guard let log = stats.lastLog else { return L.t("no_records") }
        let period = log.isEvening ? L.t("evening") : L.t("morning")
        return L.f("last_update", period, Days.shortDayYear(log.date))
    }

    private var details: some View {
        let delivery = Days.parseDelivery(stats.flock.deliveryDate)
        return VStack(spacing: 0) {
            detail(L.t("start_date"), delivery.map { Days.shortDayYear($0) } ?? "-")
            detail(L.t("initial_chicks"), formatInt(stats.initial))
            detail(L.t("cross"), stats.flock.cross.isEmpty ? "-" : stats.flock.cross)
            detail(L.t("supplier"), stats.flock.supplier.isEmpty ? "-" : stats.flock.supplier)
        }
        .padding(.top, 4)
    }

    private func detail(_ title: String, _ value: String) -> some View {
        VStack(spacing: 0) {
            Divider()
            HStack {
                Text(title).foregroundStyle(Theme.muted)
                Spacer()
                Text(value).fontWeight(.bold).foregroundStyle(Theme.ink)
            }
            .padding(.vertical, 8)
        }
    }

    private func metric(_ title: String, _ value: String, bad: Bool = false) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.muted)
            Text(value)
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(bad ? Color(hex: 0xE11D48) : Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }

    private func chip(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.footnote.weight(.heavy))
            .foregroundStyle(fg)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(bg)
            .clipShape(Capsule())
    }
}

struct ProgressBar: View {
    let value: Double

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(hex: 0xE3EBEC))
                Capsule()
                    .fill(Theme.green)
                    .frame(width: proxy.size.width * value)
            }
        }
        .frame(height: 9)
    }
}
