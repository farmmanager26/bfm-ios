import SwiftUI

/// Loads one endpoint and keeps the result (generic helper for the simple list screens).
@MainActor
final class Loader<T: Decodable>: ObservableObject {
    @Published var value: T?
    @Published var loading = false
    @Published var error: String?

    private let path: String

    init(_ path: String) {
        self.path = path
    }

    func load(_ api: ApiClient) async {
        loading = true
        error = nil
        do {
            let result: T = try await api.get(path)
            value = result
        } catch {
            self.error = error.localizedDescription
        }
        loading = false
    }
}

struct Pair: Identifiable {
    let key: String
    let value: String
    var id: String { key }
}

/// Standard scrolling screen with the Android-like background and pull to refresh.
struct ScreenFrame<Content: View>: View {
    let title: String
    let refresh: () async -> Void
    let content: Content

    init(title: String, refresh: @escaping () async -> Void, @ViewBuilder content: () -> Content) {
        self.title = title
        self.refresh = refresh
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                content
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .refreshable { await refresh() }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct StateNote: View {
    let loading: Bool
    let error: String?
    let empty: Bool
    let retry: () -> Void

    var body: some View {
        if let error {
            VStack(spacing: 8) {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(Theme.red)
                Button(L.t("retry"), action: retry)
            }
            .padding(12)
            .frame(maxWidth: .infinity)
            .background(Theme.redSoft)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else if loading && empty {
            ProgressView(L.t("loading"))
                .padding(.top, 24)
        } else if empty {
            Text(L.t("no_data"))
                .foregroundStyle(Theme.muted)
                .padding(.top, 24)
        }
    }
}

struct ViewOnlyNote: View {
    var body: some View {
        Text(L.t("view_only"))
            .font(.footnote)
            .foregroundStyle(Theme.muted)
            .multilineTextAlignment(.center)
            .padding(.top, 4)
    }
}

/// Card with a title, an optional badge and key / value rows.
struct RecordCard: View {
    let title: String
    let subtitle: String
    let badge: String?
    let accent: Color
    let rows: [Pair]

    init(title: String, subtitle: String = "", badge: String? = nil, accent: Color = Theme.teal, rows: [Pair]) {
        self.title = title
        self.subtitle = subtitle
        self.badge = badge
        self.accent = accent
        self.rows = rows
    }

    var body: some View {
        HStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 3)
                .fill(accent)
                .frame(width: 5)
                .padding(.vertical, 14)

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    if let badge {
                        Text(badge)
                            .font(.footnote.weight(.heavy))
                            .foregroundStyle(Theme.tealDeep)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Theme.tealSoft)
                            .clipShape(Capsule())
                    }
                }

                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(Theme.muted)
                }

                ForEach(rows.filter { !$0.value.isEmpty && $0.value != "-" }) { row in
                    Divider()
                    HStack(alignment: .firstTextBaseline) {
                        Text(row.key)
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                        Spacer()
                        Text(row.value)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Theme.ink)
                            .multilineTextAlignment(.trailing)
                    }
                }
            }
            .padding(14)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

/// Two- or three-way capsule switcher (like the tabs in the Android screens).
struct TabSwitch: View {
    let titles: [String]
    @Binding var selection: Int

    var body: some View {
        HStack(spacing: 10) {
            ForEach(titles.indices, id: \.self) { index in
                Button {
                    selection = index
                } label: {
                    Text(titles[index])
                        .font(.headline)
                        .foregroundStyle(selection == index ? Color.white : Theme.muted)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(selection == index ? Theme.teal : Color.white)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(selection == index ? Theme.teal : Theme.line, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct SummaryBanner: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.headline)
            if !subtitle.isEmpty {
                Text(subtitle).font(.subheadline).opacity(0.9)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.tealDeep)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

func houseFlock(_ house: String, _ flockNo: Int) -> String {
    flockNo > 0 ? "\(L.t("house_l")) \(house) · \(L.t("flock_l")) \(flockNo)" : "\(L.t("house_l")) \(house)"
}

func number(_ value: Double, _ digits: Int = 0) -> String {
    value == 0 ? "" : formatNumber(value, digits: digits)
}

func amount(_ value: Double, _ unit: String, _ digits: Int = 0) -> String {
    value == 0 ? "" : "\(formatNumber(value, digits: digits)) \(unit)"
}
