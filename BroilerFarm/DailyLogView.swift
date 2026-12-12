import SwiftUI

// Android: DailyLogActivity + activity_daily_log.xml
private enum DLC {
    static let teal = Color(hex: 0x1FA99A)
    static let deep = Color(hex: 0x0B5F55)
    static let text = Color(hex: 0x1F2937)
    static let sub = Color(hex: 0x6B7280)
    static let strong = Color(hex: 0x374151)
    static let fieldStroke = Color(hex: 0xD1D5DB)
    static let pill = Color(hex: 0xF3F5F4)
    static let pillStroke = Color(hex: 0xE1E6E4)
    static let cardStroke = Color(hex: 0xE5EBEA)
    static let stepper = Color(hex: 0xE3F6F3)
    static let addFill = Color(hex: 0xE3F6F3)
    static let addStroke = Color(hex: 0xBFE8E2)
    static let line = Color(hex: 0xDDE7E5)
    static let ok = Color(hex: 0xDDF3E4)
    static let part = Color(hex: 0xFFE9B8)
    static let miss = Color(hex: 0xFAD4D0)
    static let none = Color(hex: 0xEEF1F1)
    static let save = Color(hex: 0x0E7C6E)
    static let dot = Color(hex: 0x16A34A)
}

/// Keyboard focus targets of the daily log (number pads have no Return key, so "Next" lives in the keyboard toolbar).
enum DLFocus: Hashable { case used, weight, feed, water, dead, culled, temp, humidity, co2 }

extension DLListKind: Identifiable {
    var id: Int { self == .diagnosis ? 0 : 1 }
}

struct DailyLogView: View {
    @EnvironmentObject private var store: FarmStore
    /// The house tapped in the main menu (nil = the last used house).
    var house: String? = nil

    init(house: String? = nil) {
        self.house = house
    }

    var body: some View {
        DailyLogScreen(store: store, house: house)
    }
}

struct DailyLogScreen: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var vm: DailyLogVM

    @State private var showDatePicker = false
    @State private var showHelp = false
    @State private var goStorage = false
    @State private var pickerKind: DLListKind?
    @State private var addKind: DLListKind?
    @State private var showAdd = false
    @State private var addText = ""
    @State private var dontAsk = false
    @FocusState private var focus: DLFocus?

    init(store: FarmStore, house: String? = nil) {
        _vm = StateObject(wrappedValue: DailyLogVM(store: store, startHouse: house))
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    CalendarBanner()
                    weekStrip
                    legend
                    houseAndTime
                    flockPill
                    banner
                    if vm.isBeforePlacement {
                        beforePlacementNote
                    } else {
                        showFullToggle
                        tabs
                    }
                    if vm.climateShown || vm.isBeforePlacement { climatePanel } else { mainPanel }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                // room under the last fields, so that every field can be lifted above the keyboard
                .padding(.bottom, focus == nil ? 16 : 260)
            }
            .scrollDismissesKeyboard(.interactively)
            // The field being typed in is lifted to the middle of the free area above the keyboard.
            .onChange(of: focus) { _, new in
                guard let new else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(new, anchor: .center) }
                }
            }
            }
            // While typing, the Save button is hidden: it would take the space of the fields (it returns with the keyboard closed).
            if focus == nil { bottomBar }
        }
        .animation(.easeOut(duration: 0.2), value: focus == nil)
        .background(AT.screenBg.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .overlay { confirmOverlay }
        .toast($vm.toast)
        .task { await vm.start() }
        .sheet(isPresented: $showDatePicker) { datePickerSheet }
        .sheet(isPresented: $showHelp) { helpSheet }
        .sheet(item: $pickerKind) { kind in
            DLPickerSheet(vm: vm, kind: kind) {
                pickerKind = nil
                addKind = kind
                addText = ""
                showAdd = true
            }
        }
        .alert(addKind == .culling ? AL.t("add_culling_reason_dialog") : AL.t("add_diagnosis_dialog"), isPresented: $showAdd) {
            TextField(addKind == .culling ? AL.t("enter_culling_reason") : AL.t("enter_diagnosis_name"), text: $addText)
            Button(AL.t("add_action")) {
                let kind = addKind ?? .diagnosis
                let value = addText
                Task { await vm.addItem(value, kind) }
            }
            Button(AL.t("cancel"), role: .cancel) {}
        }
        .alert(AL.t("feed_dialog_title"), isPresented: Binding(
            get: { vm.feedDialog != nil },
            set: { if !$0 { vm.feedDialog = nil } }
        )) {
            Button(AL.t("feed_dialog_register")) { goStorage = true }
            Button(AL.t("cancel"), role: .cancel) {}
        } message: {
            Text((vm.feedDialog ?? "") + "\n\n" + AL.t("feed_dialog_hint"))
        }
        .navigationDestination(isPresented: $goStorage) { StorageRegistrationView(initialHouse: vm.house, startWithFeed: true) }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(focusIsLast ? AL.t("ok") : PX.t("p16_next")) { focusNext() }
                    .font(.system(size: 16, weight: .bold))
            }
        }
        // Auto-advance while typing numbers (Android: DailyLogActivity text watchers).
        .onChange(of: vm.temp) { old, new in climateAutoAdvance(.temp, old, new) }
        .onChange(of: vm.humidity) { old, new in climateAutoAdvance(.humidity, old, new) }
        .onChange(of: vm.co2) { old, new in climateAutoAdvance(.co2, old, new) }
    }

    // MARK: focus order and auto-advance

    private var focusOrder: [DLFocus] {
        if vm.isBeforePlacement || vm.climateShown { return [.temp, .humidity, .co2] }
        var list: [DLFocus] = []
        if !vm.isCompact {
            if vm.cardTreatment != nil { list.append(.used) }
            list += [.weight, .feed, .water]
        }
        list += [.dead, .culled]
        return list
    }

    private var focusIsLast: Bool {
        guard let cur = focus, let i = focusOrder.firstIndex(of: cur) else { return true }
        let last = i + 1 >= focusOrder.count
        return last && !(cur == .culled && !vm.climateShown && !vm.isBeforePlacement)
    }

    private func focusNext() {
        let order = focusOrder
        guard let cur = focus, let i = order.firstIndex(of: cur) else { focus = nil; return }
        if i + 1 < order.count {
            focus = order[i + 1]
        } else if cur == .culled && !vm.climateShown && !vm.isBeforePlacement {
            // Android: after the last field of the main tab the climate tab opens on temperature.
            vm.climateShown = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { focus = .temp }
        } else {
            focus = nil
        }
    }

    private func matches(_ pattern: String, _ text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    /// Android rules: temperature "25" -> adds the decimal separator, "25.3" -> humidity;
    /// humidity with two digits -> CO2; CO2 with four digits -> keyboard closes (and the entry is reviewed).
    private func climateAutoAdvance(_ field: DLFocus, _ old: String, _ new: String) {
        guard focus == field, new.count > old.count else { return }
        switch field {
        case .temp:
            if matches("^[1-4][0-9]$", new) {
                vm.temp = new + (Locale.current.decimalSeparator ?? ".")
            } else if matches("^[0-9]{2}[.,][0-9]$", new) {
                focus = .humidity
            }
        case .humidity:
            if matches("^[0-9]{2}$", new) && new != "10" { focus = .co2 }
        case .co2:
            if matches("^[0-9]{4}$", new) {
                focus = nil
                if vm.confirmEnabled {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { Task { await vm.save() } }
                }
            }
        default:
            break
        }
    }

    private func focusId(_ field: DLField) -> DLFocus {
        switch field {
        case .weight: return .weight
        case .feed: return .feed
        case .water: return .water
        case .dead: return .dead
        case .culled: return .culled
        case .temp: return .temp
        case .humidity: return .humidity
        case .co2: return .co2
        case .silo: return .feed
        }
    }

    @ViewBuilder
    private var beforePlacementNote: some View {
        Text(PX.t("p16_dl_before_placement"))
            .font(.system(size: 12, weight: .bold))
            .foregroundColor(Color(hex: 0x8A5A00))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0xFFF4D6)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xF3D58A), lineWidth: 1))
            .padding(.top, 10)
    }

    // MARK: top bar

    private var topBar: some View {
        HStack(spacing: 0) {
            Button { dismiss() } label: {
                AIcon(name: "ic_back", size: 28).frame(width: 48, height: 48)
            }
            Spacer(minLength: 0)
            Button { showDatePicker = true } label: {
                HStack(spacing: 8) {
                    AIcon(name: "ic_calendar", size: 20)
                    Text(vm.datePillText)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(DLC.deep)
                    AIcon(name: "ic_chevron_down", size: 18)
                }
                .padding(.leading, 14)
                .padding(.trailing, 12)
                .frame(height: 40)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(DLC.pill))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(DLC.pillStroke, lineWidth: 1))
            }
            Spacer(minLength: 0)
            Button { showHelp = true } label: {
                AIcon(name: "ic_question", size: 38).frame(width: 48, height: 48)
            }
        }
        .padding(.horizontal, 6)
    }

    // MARK: week strip

    private func stepperButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(symbol)
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(AT.tealText)
                .frame(width: 34, height: 52)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(DLC.stepper))
        }
        .opacity(enabled ? 1 : 0.3)
    }

    private func dayFill(_ state: DLDayState) -> Color {
        switch state {
        case .ok: return DLC.ok
        case .part: return DLC.part
        case .miss: return DLC.miss
        case .none: return DLC.none
        }
    }

    private func dayCell(_ day: Date) -> some View {
        let selected = DLDay.start(day) == DLDay.start(vm.date)
        let name = DLDay.format(day, "EE")
        let shown = name.prefix(1).uppercased() + name.dropFirst()
        return VStack(spacing: 0) {
            Text(DLDay.format(day, "d"))
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(DLC.strong)
            Text(shown)
                .font(.system(size: 10))
                .foregroundColor(DLC.sub)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 52)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(dayFill(vm.dayState(day))))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(AT.tealText, lineWidth: selected ? 2 : 0)
        )
        .padding(.horizontal, 2)
        .contentShape(Rectangle())
        .onTapGesture { vm.select(day: day) }
    }

    private var weekStrip: some View {
        HStack(spacing: 0) {
            stepperButton("‹", enabled: true) { vm.weekPrev() }
                .padding(.trailing, 4)
            HStack(spacing: 0) {
                ForEach(vm.weekDays, id: \.self) { day in
                    dayCell(day)
                }
            }
            stepperButton("›", enabled: vm.canGoNextWeek) { vm.weekNext() }
                .padding(.leading, 4)
        }
    }

    private func legendItem(_ color: Color, _ key: String, leading: CGFloat) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10)
            Text(AL.t(key)).font(.system(size: 10)).foregroundColor(DLC.sub)
        }
        .padding(.leading, leading)
    }

    private var legend: some View {
        HStack(spacing: 0) {
            legendItem(DLC.ok, "dl_legend_ok", leading: 0)
            legendItem(DLC.part, "dl_legend_part", leading: 12)
            legendItem(DLC.miss, "dl_legend_miss", leading: 12)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }

    // MARK: house + shift

    private var houseField: some View {
        Menu {
            ForEach(vm.houses, id: \.self) { h in
                Button(h) { vm.select(house: h) }
            }
        } label: {
            HStack {
                Text(vm.house)
                    .font(.system(size: 15))
                    .foregroundColor(DLC.text)
                Spacer(minLength: 4)
                AIcon(name: "ic_chevron_down", size: 18)
            }
            .padding(.horizontal, 12)
            .frame(height: 48)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(DLC.fieldStroke, lineWidth: 1))
        }
    }

    private func shiftSegment(_ key: String, _ value: String) -> some View {
        let on = vm.timeOfDay == value
        return Text(AL.t(key))
            .font(.system(size: 14, weight: .bold))
            .foregroundColor(on ? .white : DLC.sub)
            .lineLimit(1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(on ? DLC.teal : Color.clear))
            .contentShape(Rectangle())
            .onTapGesture { vm.select(time: value) }
    }

    private var houseAndTime: some View {
        GeometryReader { geo in
            let usable = geo.size.width - 8
            HStack(alignment: .bottom, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(AL.t("house")).font(.system(size: 12)).foregroundColor(DLC.sub)
                    houseField
                }
                .frame(width: usable * 0.8 / 2.2)
                HStack(spacing: 0) {
                    shiftSegment("morning", "morning")
                    shiftSegment("evening", "evening")
                }
                .padding(3)
                .frame(height: 48)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(hex: 0xE5E7EB)))
                .frame(width: usable * 1.4 / 2.2)
            }
        }
        .frame(height: 72)
        .padding(.top, 10)
    }

    // MARK: flock pill / banners / tabs

    private var flockPill: some View {
        HStack(spacing: 0) {
            Circle().fill(DLC.dot).frame(width: 8, height: 8).padding(.trailing, 8)
            if let flock = vm.flock {
                Text(AL.f("top_flock_number", flock.flockNo)).font(.system(size: 13, weight: .bold)).foregroundColor(DLC.strong)
                Text(AL.f("top_day_number", vm.topDay)).font(.system(size: 13, weight: .bold)).foregroundColor(DLC.strong).padding(.leading, 14)
                Text(AL.f("top_birds_count", vm.liveBirds)).font(.system(size: 13, weight: .bold)).foregroundColor(DLC.strong).padding(.leading, 14)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(DLC.pill))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(DLC.pillStroke, lineWidth: 1))
        .padding(.top, 10)
    }

    @ViewBuilder
    private var banner: some View {
        if let text = vm.bannerText {
            Text(text)
                .font(.system(size: 12))
                .foregroundColor(DLC.deep)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(DLC.addFill))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(DLC.addStroke, lineWidth: 1))
                .padding(.top, 10)
        }
    }

    @ViewBuilder
    private var showFullToggle: some View {
        if vm.isEvening {
            Button { vm.eveningExpanded.toggle() } label: {
                Text(AL.t(vm.eveningExpanded ? "dl_hide_full" : "dl_show_full"))
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(DLC.deep)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(DLC.addFill))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(DLC.addStroke, lineWidth: 1))
            }
            .padding(.top, 10)
        }
    }

    private func tab(_ title: String, icon: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                AIcon(name: icon, size: 22)
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(on ? .white : DLC.sub)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(on ? DLC.teal : Color.white))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(on ? DLC.teal : DLC.fieldStroke, lineWidth: 1))
        }
    }

    private var tabs: some View {
        HStack(spacing: 8) {
            tab(AL.t("dl_tab_main"), icon: "ic_chicken", on: !vm.climateShown) { vm.climateShown = false }
            tab(AL.t("dl_tab_climate") + (vm.climateFilled ? " ✓" : ""), icon: "ic_temp", on: vm.climateShown) { vm.climateShown = true }
        }
        .padding(.top, 12)
    }

    // MARK: building blocks

    private func sectionHeader(_ icon: String, _ key: String) -> some View {
        HStack(spacing: 0) {
            AIcon(name: icon, size: 20).padding(.trailing, 8)
            Text(AL.t(key))
                .font(.system(size: 12, weight: .bold))
                .tracking(0.7)
                .foregroundColor(DLC.deep)
            Rectangle().fill(DLC.line).frame(height: 1).padding(.leading, 10)
        }
        .padding(.top, 14)
    }

    private func cardBackground() -> some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.white)
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(DLC.cardStroke, lineWidth: 1))
    }

    private func errorLine(_ field: DLField) -> some View {
        Group {
            if let message = vm.errors[field] {
                Text(message)
                    .font(.system(size: 11))
                    .foregroundColor(AT.error)
                    .padding(.leading, 4)
                    .padding(.top, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func devLabel(_ dev: DLDev?, width: CGFloat? = 40) -> some View {
        Text(dev?.text ?? "")
            .font(.system(size: 12, weight: .bold))
            .foregroundColor(dev?.color ?? DLC.sub)
            .frame(width: width)
    }

    private func hintLabel(_ text: String?) -> some View {
        Group {
            if let text, !text.isEmpty {
                Text(text).font(.system(size: 11)).foregroundColor(AT.tealText)
            }
        }
    }

    /// One metric row: icon, title + norm hint, input, deviation.
    private func metricRow(icon: String, title: String, hint: String?, text: Binding<String>, field: DLField,
                           keyboard: UIKeyboardType = .decimalPad, dev: DLDev?, onLeave: (() -> Void)? = nil) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                AIcon(name: icon, size: 26).padding(.trailing, 10)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.system(size: 14, weight: .bold)).foregroundColor(DLC.text)
                    hintLabel(hint)
                }
                Spacer(minLength: 4)
                DLInput(text: text, keyboard: keyboard, hasError: vm.errors[field] != nil, onLeave: onLeave,
                        focus: $focus, id: focusId(field))
                    .frame(width: 92, height: 44)
                devLabel(dev)
            }
            .padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 8)
            .frame(minHeight: 62)
            .background(cardBackground())
            errorLine(field)
        }
        .padding(.top, 8)
        .onChange(of: text.wrappedValue) { _, _ in
            if vm.errors[field] != nil { vm.errors[field] = nil }
        }
    }

    private func stepperKey(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(symbol)
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(AT.tealText)
                .frame(width: 38, height: 44)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(DLC.stepper))
        }
    }

    private func countRow(icon: String, title: String, hint: String?, text: Binding<String>, field: DLField,
                          path: ReferenceWritableKeyPath<DailyLogVM, String>, dev: DLDev?, showDev: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                AIcon(name: icon, size: 26).padding(.trailing, 10)
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.system(size: 14, weight: .bold)).foregroundColor(DLC.text)
                    hintLabel(hint)
                }
                Spacer(minLength: 4)
                stepperKey("−") { vm.bump(path, by: -1) }
                DLInput(text: text, keyboard: .numberPad, hasError: vm.errors[field] != nil, onLeave: nil,
                        focus: $focus, id: focusId(field))
                    .frame(width: 54, height: 44)
                    .padding(.horizontal, 8)
                stepperKey("+") { vm.bump(path, by: 1) }
                if showDev { devLabel(dev) } else { Color.clear.frame(width: 8, height: 1) }
            }
            .padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 8)
            .frame(minHeight: 62)
            .background(cardBackground())
            errorLine(field)
        }
        .padding(.top, 8)
        .onChange(of: text.wrappedValue) { _, _ in
            if vm.errors[field] != nil { vm.errors[field] = nil }
        }
    }

    // MARK: chips

    private func chip(_ label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 13, weight: .bold))
                .lineLimit(1)
                .foregroundColor(selected ? .white : DLC.deep)
                .padding(.horizontal, 14)
                .frame(minHeight: 38)
                .background(RoundedRectangle(cornerRadius: selected ? 16 : 10, style: .continuous).fill(selected ? DLC.teal : DLC.stepper))
        }
    }

    private func chipRow(_ kind: DLListKind, label: String) -> some View {
        let selected = (kind == .diagnosis ? vm.diagnosis : vm.reason).trimmingCharacters(in: .whitespaces)
        return VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 11)).foregroundColor(DLC.sub)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(vm.chips(kind), id: \.self) { name in
                        chip(name, selected: !selected.isEmpty && name.lowercased() == selected.lowercased()) {
                            vm.toggleChip(name, kind)
                        }
                    }
                    chip(AL.t("dl_chip_more"), selected: false) { pickerKind = kind }
                }
            }
        }
        .padding(.leading, 6)
        .padding(.top, 6)
    }

    // MARK: main panel

    private var treatmentCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                AIcon(name: "ic_med", size: 20)
                Text(AL.t("active_treatment"))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(Color(hex: 0x27B6A5))
            }
            .frame(maxWidth: .infinity)

            HStack {
                Text(vm.cardTreatment?.medicineName ?? "-")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(Color(hex: 0x4D4D4D))
                Spacer(minLength: 8)
                Text(vm.treatmentStatus)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(AT.grey)
            }
            .padding(.top, 8)

            HStack(spacing: 0) {
                Text(AL.t("actual_used"))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Color(hex: 0x4D4D4D))
                Spacer(minLength: 4)
                DLInput(text: $vm.actualUsed, keyboard: .decimalPad, hasError: false, onLeave: nil, focus: $focus, id: .used)
                    .frame(width: 92, height: 44)
                Text(vm.cardTreatment?.usedUnit ?? "")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(AT.grey)
                    .frame(width: 40, alignment: .leading)
                    .padding(.leading, 8)
            }
            .padding(.top, 10)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0xF8FFFD))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xBDEFE8), lineWidth: 1))
        )
        .padding(.top, 12)
    }

    private var siloMenu: some View {
        Menu {
            ForEach(vm.silos, id: \.self) { s in
                Button(s) { vm.pickSilo(s) }
            }
        } label: {
            HStack(spacing: 4) {
                Text(vm.silo).font(.system(size: 15)).foregroundColor(DLC.text)
                AIcon(name: "ic_chevron_down", size: 18)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(vm.errors[.silo] != nil ? AT.error : DLC.fieldStroke, lineWidth: vm.errors[.silo] != nil ? 2 : 1))
        }
    }

    private var feedCard: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                AIcon(name: "ic_chicken_eat", size: 26).padding(.trailing, 10).padding(.top, 2)
                VStack(spacing: 0) {
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(AL.t("feed_kg")).font(.system(size: 14, weight: .bold)).foregroundColor(DLC.text)
                            DLInput(text: $vm.feed, keyboard: .decimalPad, hasError: vm.errors[.feed] != nil, onLeave: nil,
                                    focus: $focus, id: .feed)
                                .frame(height: 44)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(AL.t("silo_no")).font(.system(size: 14, weight: .bold)).foregroundColor(DLC.text)
                            siloMenu
                        }
                    }
                    HStack(spacing: 6) {
                        hintLabel(vm.hintFeed).frame(maxWidth: .infinity, alignment: .leading)
                        devLabel(vm.devFeed, width: nil)
                    }
                    .padding(.top, 4)
                }
            }
            .padding(.leading, 12).padding(.trailing, 10).padding(.vertical, 8)
            .background(cardBackground())
            errorLine(.feed)
            errorLine(.silo)
        }
        .padding(.top, 8)
        .onChange(of: vm.feed) { _, _ in
            if vm.errors[.feed] != nil { vm.errors[.feed] = nil }
        }
    }

    private var mainPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !vm.isCompact {
                if vm.cardTreatment != nil { treatmentCard }
                sectionHeader("ic_productivity", "dl_sec_feed")
                metricRow(icon: "ic_scale", title: AL.t("weight_g"), hint: vm.hintWeight, text: $vm.weight,
                          field: .weight, dev: vm.devWeight)
                feedCard
                metricRow(icon: "ic_water", title: AL.t("water_l"), hint: vm.hintWater, text: $vm.water,
                          field: .water, dev: vm.devWater)
            }

            sectionHeader("ic_chicken", "dl_sec_birds")
            countRow(icon: "ic_dead", title: AL.t("dead"), hint: vm.hintDead, text: $vm.dead, field: .dead,
                     path: \.dead, dev: vm.devDead, showDev: true)
            if (DLNum.parseInt(vm.dead) ?? 0) > 0 || !vm.diagnosis.isEmpty {
                chipRow(.diagnosis, label: AL.t("dl_diag_label"))
            }
            countRow(icon: "ic_culled", title: AL.t("culled"), hint: nil, text: $vm.culled, field: .culled,
                     path: \.culled, dev: nil, showDev: false)
            if (DLNum.parseInt(vm.culled) ?? 0) > 0 || !vm.reason.isEmpty {
                chipRow(.culling, label: AL.t("dl_reason_label"))
            }
        }
    }

    // MARK: climate panel

    private var climatePanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            sectionHeader("ic_temp", "dl_sec_climate")
            Text(AL.t("dl_climate_hint"))
                .font(.system(size: 12))
                .foregroundColor(DLC.sub)
                .padding(.top, 6)
            metricRow(icon: "ic_temp", title: AL.t("house_temp"), hint: vm.hintTemp, text: $vm.temp, field: .temp,
                      dev: vm.devTemp, onLeave: { vm.checkClimate() })
            metricRow(icon: "ic_humidity", title: AL.t("humidity_percent"), hint: vm.hintHumidity, text: $vm.humidity,
                      field: .humidity, dev: vm.devHumidity, onLeave: { vm.checkClimate() })
            metricRow(icon: "ic_co2", title: AL.t("co2_ppm"), hint: vm.hintCo2, text: $vm.co2, field: .co2,
                      dev: vm.devCo2, onLeave: { vm.checkClimate() })
        }
    }

    // MARK: bottom bar

    private var bottomBar: some View {
        Button { Task { await vm.save() } } label: {
            ZStack {
                if vm.busy {
                    ProgressView().tint(.white)
                } else {
                    Text(AL.t(vm.existing == nil ? "save" : "dl_save_changes"))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(DLC.save))
        }
        .disabled(vm.busy)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(AT.screenBg)
    }

    // MARK: sheets / dialogs

    private var datePickerSheet: some View {
        VStack {
            DatePicker("", selection: Binding(
                get: { vm.date },
                set: { value in
                    vm.select(day: value)
                    showDatePicker = false
                }
            ), in: ...Date(), displayedComponents: .date)
                .datePickerStyle(.graphical)
                .tint(DLC.teal)
                .padding()
            Spacer(minLength: 0)
        }
        .presentationDetents([.medium])
    }

    private var helpSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(AL.t("daily_log_help_title").trimmingCharacters(in: .whitespacesAndNewlines))
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(DLC.text)
            ScrollView {
                Text(AL.t("daily_log_help_text").trimmingCharacters(in: .whitespacesAndNewlines))
                    .font(.system(size: 14))
                    .foregroundColor(DLC.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Toggle(AL.t("dl_help_confirm_toggle"), isOn: Binding(
                get: { vm.confirmEnabled },
                set: { vm.confirmEnabled = $0 }
            ))
            .tint(DLC.teal)
            Button { showHelp = false } label: {
                Text(AL.t("ok"))
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(DLC.save))
            }
        }
        .padding(20)
        .background(Color.white.ignoresSafeArea())
        .presentationBackground(Color.white)
        .presentationDetents([.large])
    }

    @ViewBuilder
    private var confirmOverlay: some View {
        if vm.showConfirm {
            ZStack {
                Color.black.opacity(0.4).ignoresSafeArea()
                VStack(alignment: .leading, spacing: 0) {
                    Text(AL.t("dl_confirm_title"))
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(DLC.text)
                    Text(AL.f("dl_confirm_msg", vm.confirmContext))
                        .font(.system(size: 13))
                        .foregroundColor(DLC.sub)
                        .padding(.top, 8)
                    ScrollView {
                        VStack(spacing: 6) {
                            ForEach(vm.confirmLines) { line in
                                HStack(alignment: .top) {
                                    Text(line.label).font(.system(size: 13)).foregroundColor(DLC.sub)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Text(line.value).font(.system(size: 14, weight: .bold))
                                        .foregroundColor(line.warn ? AT.amber : DLC.text)
                                        .multilineTextAlignment(.trailing)
                                        .frame(maxWidth: .infinity, alignment: .trailing)
                                }
                            }
                        }
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(DLC.pill))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(DLC.pillStroke, lineWidth: 1))
                    }
                    .frame(maxHeight: 330)
                    .padding(.top, 10)

                    Button { dontAsk.toggle() } label: {
                        HStack(spacing: 6) {
                            AIcon(name: dontAsk ? "ic_checkbox_checked" : "ic_checkbox_unchecked", size: 20)
                            Text(AL.t("dl_confirm_dont_ask")).font(.system(size: 12)).foregroundColor(DLC.sub)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.top, 8)

                    HStack(spacing: 8) {
                        Spacer()
                        Button { vm.answerConfirm(save: false, dontAsk: false) } label: {
                            Text(AL.t("dl_confirm_change")).font(.system(size: 15, weight: .bold)).foregroundColor(AT.tealText)
                                .padding(.horizontal, 14).padding(.vertical, 10)
                        }
                        Button { vm.answerConfirm(save: true, dontAsk: dontAsk) } label: {
                            Text(AL.t("dl_confirm_save")).font(.system(size: 15, weight: .bold)).foregroundColor(AT.tealText)
                                .padding(.horizontal, 14).padding(.vertical, 10)
                        }
                    }
                    .padding(.top, 8)
                }
                .padding(20)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white))
                .padding(.horizontal, 24)
            }
        }
    }
}

/// Android: MedFieldStyle EditText (44dp, radius 12, stroke #D1D5DB, focused 2dp teal, error 2dp red).
struct DLInput: View {
    @Binding var text: String
    var keyboard: UIKeyboardType
    var hasError: Bool
    var onLeave: (() -> Void)?
    var focus: FocusState<DLFocus?>.Binding
    var id: DLFocus

    private var focused: Bool { focus.wrappedValue == id }

    var body: some View {
        TextField("", text: $text)
            .keyboardType(keyboard)
            .multilineTextAlignment(.center)
            .font(.system(size: 15))
            .foregroundColor(Color(hex: 0x1F2937))
            .focused(focus, equals: id)
            .id(id)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(hasError ? AT.error : (focused ? Color(hex: 0x1FA99A) : Color(hex: 0xD1D5DB)),
                            lineWidth: (hasError || focused) ? 2 : 1)
            )
            .onChange(of: focus.wrappedValue) { old, new in
                if old == id, new != id { onLeave?() }
            }
    }
}

/// "More" dialog: all values, most used first, with add / delete (Android: showSelectionDialog).
struct DLPickerSheet: View {
    @ObservedObject var vm: DailyLogVM
    let kind: DLListKind
    let onAdd: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Button {
                    onAdd()
                } label: {
                    Text(AL.t("dl_add_new")).font(.system(size: 16, weight: .bold)).foregroundColor(AT.tealText)
                }
                ForEach(vm.ranked(kind), id: \.self) { name in
                    Button {
                        vm.choose(name, kind)
                        dismiss()
                    } label: {
                        HStack {
                            Text(name).foregroundColor(Color(hex: 0x1F2937))
                            Spacer()
                            if name.lowercased() == (kind == .diagnosis ? vm.diagnosis : vm.reason).lowercased() {
                                Image(systemName: "checkmark").foregroundColor(AT.tealText)
                            }
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        if !vm.isDefaultItem(name, kind) {
                            Button(role: .destructive) {
                                Task { await vm.deleteItem(name, kind) }
                            } label: {
                                Text(AL.t("delete_button"))
                            }
                        }
                    }
                }
            }
            .navigationTitle(kind == .diagnosis ? AL.t("select_diagnosis_dialog") : AL.t("select_culling_reason_dialog"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(AL.t("cancel")) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
