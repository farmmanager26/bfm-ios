import SwiftUI

struct DailyLogView: View {
    @EnvironmentObject private var store: FarmStore

    @State private var selected = Days.start(Date())
    @State private var house: String?

    private var houseNames: [String] {
        var seen: [String] = []
        for flock in store.activeFlocks where !seen.contains(where: { sameHouse($0, flock.house) }) {
            seen.append(flock.house)
        }
        return seen.sorted()
    }

    private var currentHouse: String? {
        house ?? houseNames.first
    }

    var body: some View {
        ScreenFrame(title: L.t("t_daily"), refresh: { await store.load() }) {
            if houseNames.count > 1 {
                houseChips
            }

            dateBar
            weekStrip

            StateNote(loading: store.loading, error: store.error, empty: false) {
                Task { await store.load() }
            }

            if let name = currentHouse {
                let day = logs(for: name)
                entryCard(L.t("morning"), day.first(where: { $0.isMorning }))
                entryCard(L.t("evening"), day.first(where: { $0.isEvening }))
            } else if !store.loading {
                Text(L.t("p_no_flock")).foregroundStyle(Theme.muted)
            }

            ViewOnlyNote()
        }
    }

    // MARK: helpers

    private func logs(for name: String) -> [DailyLog] {
        store.logs.filter { sameHouse($0.houseNumber, name) && Days.start($0.date) == selected }
    }

    private func status(_ day: Date) -> Int {
        guard let name = currentHouse else { return 0 }
        let list = store.logs.filter { sameHouse($0.houseNumber, name) && Days.start($0.date) == day }
        let count = (list.contains(where: { $0.isMorning }) ? 1 : 0) + (list.contains(where: { $0.isEvening }) ? 1 : 0)
        return count
    }

    private var houseChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(houseNames, id: \.self) { name in
                    let on = name == currentHouse
                    Button {
                        house = name
                    } label: {
                        Text("\(L.t("house_l")) \(name)")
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

    private var dateBar: some View {
        HStack {
            Button {
                selected = Days.calendar.date(byAdding: .day, value: -1, to: selected) ?? selected
            } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }

            Spacer()

            Button {
                selected = Days.start(Date())
            } label: {
                Text(Days.shortDayYear(selected))
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(Theme.ink)
            }

            Spacer()

            Button {
                selected = Days.calendar.date(byAdding: .day, value: 1, to: selected) ?? selected
            } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }
        }
        .foregroundStyle(Theme.tealDeep)
        .padding(.horizontal, 8)
        .card()
    }

    private var weekStrip: some View {
        let days: [Date] = (-3...3).compactMap { Days.calendar.date(byAdding: .day, value: $0, to: selected) }
        let today = Days.start(Date())

        return HStack(spacing: 6) {
            ForEach(days, id: \.self) { day in
                let state = status(day)
                let future = day > today
                let on = day == selected

                Button {
                    selected = day
                } label: {
                    VStack(spacing: 4) {
                        Text(Days.shortDay(day))
                            .font(.caption.weight(.bold))
                        Circle()
                            .fill(dot(state, future))
                            .frame(width: 10, height: 10)
                    }
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(on ? Theme.tealSoft : Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(on ? Theme.teal : Theme.line, lineWidth: 1.5)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func dot(_ state: Int, _ future: Bool) -> Color {
        if state >= 2 { return Theme.green }
        if state == 1 { return Theme.amber }
        return future ? Theme.line : Theme.red
    }

    @ViewBuilder
    private func entryCard(_ title: String, _ log: DailyLog?) -> some View {
        if let log {
            RecordCard(
                title: title,
                badge: L.t("entered"),
                rows: [
                    Pair(key: L.t("weight"), value: amount(log.weightG, "g")),
                    Pair(key: L.t("p_water").components(separatedBy: ",").first ?? "Water", value: amount(log.waterL, "L", 1)),
                    Pair(key: L.t("p_feed").components(separatedBy: ",").first ?? "Feed", value: amount(log.feedKg, "kg", 1)),
                    Pair(key: L.t("dead"), value: log.deadBirds > 0 ? "\(log.deadBirds)" : "0"),
                    Pair(key: L.t("culled"), value: log.culledBirds > 0 ? "\(log.culledBirds)" : "0"),
                    Pair(key: L.t("temp"), value: amount(log.houseTempC, "°C", 1))
                ]
            )
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline.weight(.heavy)).foregroundStyle(Theme.ink)
                Text(String(format: L.t("missing_entry"), title.lowercased()))
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }
}
