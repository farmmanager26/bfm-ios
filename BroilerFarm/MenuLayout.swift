import SwiftUI

struct MenuTileInfo: Identifiable {
    let key: String
    let title: String
    let icon: String
    var id: String { key }
}

/// The user's own main menu: which tiles are shown and in which order (kept on this device).
final class MenuLayoutStore: ObservableObject {
    static let defaultOrder = [
        "disinfection", "medicine", "dailyLog",
        "flocks", "productivity", "sales",
        "houseRegistration", "registration", "storage"
    ]
    private static let orderKey = "bfm.menu.order.v1"
    private static let hiddenKey = "bfm.menu.hidden.v1"

    @Published private(set) var order: [String]
    @Published private(set) var hidden: Set<String>

    init() {
        let defaults = UserDefaults.standard
        let saved = (defaults.string(forKey: MenuLayoutStore.orderKey) ?? "")
            .split(separator: ",").map(String.init)
        var merged = saved.filter { MenuLayoutStore.defaultOrder.contains($0) }
        for key in MenuLayoutStore.defaultOrder where !merged.contains(key) { merged.append(key) }
        order = merged
        hidden = Set((defaults.string(forKey: MenuLayoutStore.hiddenKey) ?? "")
            .split(separator: ",").map(String.init))
    }

    /// Nothing was changed: the menu keeps its three sections.
    var isDefault: Bool { order == MenuLayoutStore.defaultOrder && hidden.isEmpty }

    func isVisible(_ key: String) -> Bool { !hidden.contains(key) }

    func setVisible(_ key: String, _ on: Bool) {
        if on { hidden.remove(key) } else { hidden.insert(key) }
        save()
    }

    func move(from source: IndexSet, to destination: Int) {
        order.move(fromOffsets: source, toOffset: destination)
        save()
    }

    func reset() {
        order = MenuLayoutStore.defaultOrder
        hidden = []
        save()
    }

    private func save() {
        let defaults = UserDefaults.standard
        defaults.set(order.joined(separator: ","), forKey: MenuLayoutStore.orderKey)
        defaults.set(hidden.sorted().joined(separator: ","), forKey: MenuLayoutStore.hiddenKey)
    }
}

/// Switch tiles on / off and drag them into the wanted order.
struct MenuEditorSheet: View {
    @ObservedObject var layout: MenuLayoutStore
    let tiles: [MenuTileInfo]
    @Environment(\.dismiss) private var dismiss

    private var ordered: [MenuTileInfo] {
        layout.order.compactMap { key in tiles.first { $0.key == key } }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(PZ.t("p19_menu_customize_hint"))
                        .font(.system(size: 13))
                        .foregroundColor(AT.hint)
                        .listRowBackground(Color.clear)
                }
                Section {
                    ForEach(ordered) { tile in
                        HStack(spacing: 12) {
                            AIcon(name: tile.icon, size: 22)
                                .frame(width: 38, height: 38)
                                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(AT.iconBg))
                            Text(tile.title)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(AT.text)
                                .lineLimit(2)
                            Spacer(minLength: 8)
                            Toggle("", isOn: Binding(
                                get: { layout.isVisible(tile.key) },
                                set: { layout.setVisible(tile.key, $0) }
                            ))
                            .labelsHidden()
                            .tint(AT.tealButton)
                        }
                        .padding(.vertical, 2)
                    }
                    .onMove { layout.move(from: $0, to: $1) }
                }
                Section {
                    Button(PZ.t("p19_menu_reset")) { layout.reset() }
                        .foregroundColor(AT.red)
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle(PZ.t("p19_menu_customize_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(PZ.t("p19_done")) { dismiss() }
                        .font(.system(size: 16, weight: .bold))
                }
            }
        }
    }
}
