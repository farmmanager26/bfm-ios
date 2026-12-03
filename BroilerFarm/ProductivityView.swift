import SwiftUI

struct WeightNormList: Decodable {
    let items: [WeightNorm]

    enum CodingKeys: String, CodingKey { case norms, weightNorms, items }

    init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer(), let list = try? single.decode([WeightNorm].self) {
            items = list
            return
        }
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let a = (try? c.decodeIfPresent([WeightNorm].self, forKey: .norms)) ?? nil
        let b = (try? c.decodeIfPresent([WeightNorm].self, forKey: .weightNorms)) ?? nil
        let d = (try? c.decodeIfPresent([WeightNorm].self, forKey: .items)) ?? nil
        items = a ?? b ?? d ?? []
    }
}

struct ProductivityRow: Identifiable {
    let title: String
    let fact: Double
    let norm: Double?
    let digits: Int
    /// For mortality, lower than norm is good; for the others being close to the norm is good.
    let lowerIsBetter: Bool

    var id: String { title }
}

struct ProductivityView: View {
    @EnvironmentObject private var store: FarmStore
    @StateObject private var weightNorms = Loader<WeightNormList>("/api/weight-norms")
    @State private var chosen: String?

    private var flocks: [Flock] {
        let all = store.flocks.filter { !$0.deleted }
        return all.filter(isActive) + all.filter { !isActive($0) }
    }

    private var current: Flock? {
        if let chosen, let match = flocks.first(where: { $0.id == chosen }) { return match }
        return flocks.first
    }

    var body: some View {
        ScreenFrame(title: L.t("t_productivity"), refresh: {
            await store.load()
            await weightNorms.load(store.api)
        }) {
            StateNote(loading: store.loading, error: store.error, empty: false) {
                Task { await store.load() }
            }

            if let flock = current {
                chips
                table(for: flock)
            } else if !store.loading {
                Text(L.t("p_no_flock")).foregroundStyle(Theme.muted).padding(.top, 20)
            }
        }
        .task { await weightNorms.load(store.api) }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(flocks) { flock in
                    let on = flock.id == current?.id
                    Button {
                        chosen = flock.id
                    } label: {
                        Text("\(L.t("house_l")) \(flock.house) · \(flock.flockNo)")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(on ? Color.white : Theme.ink)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(on ? Theme.teal : Color.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func rows(for flock: Flock, _ stats: FlockStats) -> [ProductivityRow] {
        let birds = Double(max(stats.birdsNow, 1))
        let weightNorm = weightNorms.value?.items
            .first(where: { $0.crossName.lowercased() == flock.cross.lowercased() && $0.day == stats.day })?
            .weightGrams
        let fallbackWeightNorm = store.norm("weight", cross: flock.cross, day: stats.day)

        return [
            ProductivityRow(title: L.t("p_weight"), fact: stats.avgWeight, norm: weightNorm ?? fallbackWeightNorm, digits: 0, lowerIsBetter: false),
            ProductivityRow(title: L.t("p_feed"), fact: stats.feed * 1000 / birds, norm: store.norm("feed", cross: flock.cross, day: stats.day), digits: 0, lowerIsBetter: false),
            ProductivityRow(title: L.t("p_water"), fact: stats.water * 1000 / birds, norm: store.norm("water", cross: flock.cross, day: stats.day), digits: 0, lowerIsBetter: false),
            ProductivityRow(title: L.t("p_mort"), fact: stats.mortalityPct, norm: store.norm("mortality", cross: flock.cross, day: stats.day), digits: 2, lowerIsBetter: true),
            ProductivityRow(title: L.t("p_ratio"), fact: stats.ratio, norm: store.norm("waterFeed", cross: flock.cross, day: stats.day), digits: 2, lowerIsBetter: false)
        ]
    }

    private func table(for flock: Flock) -> some View {
        let stats = store.stats(for: flock)
        let list = rows(for: flock, stats)

        return VStack(spacing: 12) {
            SummaryBanner(
                title: "\(L.t("house_l")) \(flock.house) · \(L.t("flock_l")) \(flock.flockNo)",
                subtitle: "\(flock.cross) · \(L.t("days")): \(stats.day)"
            )

            VStack(spacing: 0) {
                header
                ForEach(list) { row in
                    Divider()
                    line(row)
                }
            }
            .padding(14)
            .card()
        }
    }

    private var header: some View {
        HStack {
            Text("").frame(maxWidth: .infinity, alignment: .leading)
            Text(L.t("fact")).frame(width: 64, alignment: .trailing)
            Text(L.t("norm")).frame(width: 64, alignment: .trailing)
            Text(L.t("diff")).frame(width: 64, alignment: .trailing)
        }
        .font(.caption.weight(.heavy))
        .foregroundStyle(Theme.muted)
        .padding(.bottom, 8)
    }

    private func line(_ row: ProductivityRow) -> some View {
        let hasFact = row.fact > 0
        let diff: Double? = {
            guard hasFact, let norm = row.norm, norm > 0 else { return nil }
            return (row.fact - norm) / norm * 100
        }()

        return HStack {
            Text(row.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(hasFact ? formatNumber(row.fact, digits: row.digits) : "-")
                .font(.subheadline.weight(.bold))
                .frame(width: 64, alignment: .trailing)
            Text(row.norm.map { formatNumber($0, digits: row.digits) } ?? "-")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .frame(width: 64, alignment: .trailing)
            Text(diff.map { diffText($0) } ?? "-")
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(diff.map { tone($0, row.lowerIsBetter) } ?? Theme.muted)
                .frame(width: 64, alignment: .trailing)
        }
        .padding(.vertical, 10)
    }

    private func diffText(_ value: Double) -> String {
        let sign = value > 0 ? "+" : ""
        return "\(sign)\(formatNumber(value, digits: 0))%"
    }

    private func tone(_ diff: Double, _ lowerIsBetter: Bool) -> Color {
        if lowerIsBetter { return diff <= 0 ? Theme.green : Theme.red }
        return abs(diff) <= 5 ? Theme.green : Theme.amber
    }
}
