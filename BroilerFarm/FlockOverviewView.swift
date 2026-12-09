import SwiftUI

// Android: FlockOverviewActivity + activity_flock_overview.xml + item_flock_fleet*.xml

private enum FOC {
    static let teal = Color(hex: 0x00A79D)
    static let tealText = Color(hex: 0x00796B)
    static let green = Color(hex: 0x4CAF50)
    static let red = Color(hex: 0xF44336)
    static let soft = Color(hex: 0xEEF9F7)
    static let ink = Color(hex: 0x1F2937)
    static let sub = Color(hex: 0x6B7280)
    static let muted = Color(hex: 0x7A8A86)
    static let line = Color(hex: 0xDCE5E2)
    static let tile = Color(hex: 0xE5E7EB)
}

// MARK: - small layouts

private struct FOWeightKey: LayoutValueKey { static let defaultValue: CGFloat = 1 }

/// Horizontal row with Android-like layout_weight.
private struct FOWeighted: Layout {
    var spacing: CGFloat = 6

    private func widths(_ total: CGFloat, _ subviews: Subviews) -> [CGFloat] {
        let weights = subviews.map { $0[FOWeightKey.self] }
        let sum = weights.reduce(0, +)
        let avail = total - spacing * CGFloat(max(0, subviews.count - 1))
        return weights.map { sum > 0 ? avail * $0 / sum : 0 }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let total = proposal.width ?? 320
        let w = widths(total, subviews)
        var h: CGFloat = 0
        for (i, s) in subviews.enumerated() {
            h = max(h, s.sizeThatFits(ProposedViewSize(width: w[i], height: nil)).height)
        }
        return CGSize(width: total, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let w = widths(bounds.width, subviews)
        var x = bounds.minX
        for (i, s) in subviews.enumerated() {
            s.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                    proposal: ProposedViewSize(width: w[i], height: bounds.height))
            x += w[i] + spacing
        }
    }
}

/// Wrapping row of chips (Android: ChipGroup).
private struct FOFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? 320
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxW {
                x = 0
                y += rowH + spacing
                rowH = 0
            }
            x += size.width + spacing
            rowH = max(rowH, size.height)
        }
        return CGSize(width: maxW, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowH + spacing
                rowH = 0
            }
            s.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowH = max(rowH, size.height)
        }
    }
}

private struct FODropdown: View {
    let label: String
    let value: String
    let options: [String]
    let onPick: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.trimmingCharacters(in: .whitespaces))
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(FOC.ink)
                .lineLimit(1)
            Menu {
                ForEach(options, id: \.self) { o in
                    Button(o) { onPick(o) }
                }
            } label: {
                HStack {
                    Text(value.isEmpty ? "-" : value)
                        .font(.system(size: 15))
                        .foregroundColor(value.isEmpty ? Color(hex: 0x9AA5A1) : FOC.ink)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    AIcon(name: "ic_chevron_down", size: 18)
                }
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(MC.stroke, lineWidth: 1))
            }
        }
    }
}

private extension View {
    func foCard(radius: CGFloat = 14) -> some View {
        self
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color.white))
            .shadow(color: Color.black.opacity(0.12), radius: 3, x: 0, y: 1)
    }
}

// MARK: - screen

struct FlockOverviewView: View {
    @EnvironmentObject private var store: FarmStore
    @EnvironmentObject private var auth: AuthService
    @Environment(\.dismiss) private var dismiss

    @State private var data = FOData()
    @State private var loaded = false
    @State private var house: String?
    @State private var flockNo: Int?
    @State private var showTotals = false
    @State private var fleetFinished = false
    @State private var infoExpanded = false
    @State private var showHelp = false
    @State private var showPremium = false
    @State private var pdfBusy = false
    @State private var pdfURL: URL?
    @State private var showPdf = false
    @State private var showHistory = false
    @State private var toastMessage: String?

    private var isPremium: Bool {
        guard let w = store.workspace else { return false }
        return w.plan.uppercased().contains("PREMIUM")
    }

    private var flockSelected: Bool { house != nil && flockNo != nil }

    private var selectedFlock: Flock? {
        guard let h = house, let n = flockNo else { return nil }
        return data.prod.flock(house: h, flockNo: n)
    }

    private var selectionKey: String { (house ?? "") + "#" + String(flockNo ?? -1) }

    // MARK: loading

    @MainActor
    private func reload() async {
        data = await FOData.load(store.api)
        loaded = true
        if let h = house {
            if data.flockNumbers(house: h).isEmpty {
                house = nil
                flockNo = nil
            } else if let n = flockNo, data.prod.flock(house: h, flockNo: n) == nil {
                flockNo = nil
            }
        }
        applyInfoDefault()
    }

    /// A finished flock opens with the flock data expanded (Android: applyFinishedOverviewMode).
    private func applyInfoDefault() {
        if let f = selectedFlock { infoExpanded = !FO.isActive(f.status) } else { infoExpanded = false }
    }

    private func pickHouse(_ h: String) {
        house = h
        flockNo = nil
        infoExpanded = false
    }

    private func pickFlock(_ n: Int) {
        flockNo = n
        applyInfoDefault()
    }

    private func resetSelection() {
        house = nil
        flockNo = nil
        infoExpanded = false
    }

    private func openFromFleet(_ item: FOFleetItem) {
        house = item.house
        flockNo = item.flockNo
        applyInfoDefault()
    }

    private func pdfTapped() {
        if !flockSelected || pdfBusy { return }
        if !isPremium {
            showPremium = true
        } else {
            Task { await createPdf() }
        }
    }

    /// Android: ReportPdfGenerator.generate + toast pdf_created + chooser (here: preview with a share button).
    @MainActor
    private func createPdf() async {
        guard let flock = selectedFlock else { return }
        pdfBusy = true
        let input = await ReportData.load(store.api, flock: flock, farmName: ProfileStore.farmName(uid: auth.session?.uid ?? "", fallback: store.workspace?.name ?? ""))
        let url = ReportPdfGenerator.generate(input)
        pdfBusy = false
        if let url {
            pdfURL = url
            showPdf = true
        } else {
            toastMessage = AL.f("error_with_message", "pdf")
        }
    }

    // MARK: body

    var body: some View {
        VStack(spacing: 0) {
            MedTopBar(title: AL.t("flock_overview"), onBack: { dismiss() }, onHelp: { showHelp = true })

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    selectors
                    if house != nil || flockNo != nil { allReset }
                    if let flock = selectedFlock, flockSelected {
                        detailView(FODetail.build(flock, data))
                    } else {
                        fleetView
                    }
                }
                .padding(.horizontal, 6)
                .padding(.bottom, 24)
            }
            .refreshable { await reload() }
        }
        .background(AT.screenBg.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toast($toastMessage)
        .onAppear { Task { await reload() } }
        .navigationDestination(isPresented: $showHistory) {
            DailyHistoryView(house: house ?? "", flockNo: flockNo)
        }
        .alert(AL.t("flock_overview_help_title").trimmingCharacters(in: .whitespacesAndNewlines), isPresented: $showHelp) {
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(AL.t("flock_ov_help_text").trimmingCharacters(in: .whitespacesAndNewlines))
        }
        .alert(AL.t("premium_title"), isPresented: $showPremium) {
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(AL.t("premium_feature_message"))
        }
        .fullScreenCover(isPresented: $showPdf) {
            if let url = pdfURL {
                PdfPreviewView(url: url) { showPdf = false }
            }
        }
        .overlay {
            if pdfBusy {
                ZStack {
                    Color.black.opacity(0.25).ignoresSafeArea()
                    ProgressView()
                        .progressViewStyle(.circular)
                        .scaleEffect(1.4)
                        .padding(24)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color.white))
                }
            }
        }
    }

    // MARK: selectors

    private var selectors: some View {
        HStack(alignment: .bottom, spacing: 10) {
            FODropdown(label: AL.t("house_no"), value: house ?? "", options: data.houses) { pickHouse($0) }
                .frame(maxWidth: .infinity)
            FODropdown(label: AL.t("flock_no"), value: flockNo.map { String($0) } ?? "",
                       options: house.map { h in data.flockNumbers(house: h).map { String($0) } } ?? []) { raw in
                if let n = Int(raw) { pickFlock(n) }
            }
            .frame(maxWidth: .infinity)
            Button(action: pdfTapped) {
                AIcon(name: "ic_pdf", size: 24, tint: .white)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(Color(hex: 0x009688)))
                    .overlay(Circle().stroke(Color.white.opacity(0.5), lineWidth: 3.5))
            }
            .opacity(flockSelected ? 1 : 0.45)
        }
        .padding(.horizontal, 6)
        .padding(.bottom, 2)
    }

    private var allReset: some View {
        Button(action: resetSelection) {
            Text(AL.t("flock_ov_all_reset"))
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(FOC.tealText)
                .padding(6)
        }
        .padding(.leading, 10)
        .padding(.top, 2)
    }

    // MARK: fleet (nothing selected)

    private var fleetItems: [FOFleetItem] { FOFleet.items(data, house: house) }

    private var fleetView: some View {
        let items = fleetItems
        let active = FOFleet.activeSorted(items)
        let finished = FOFleet.finishedSorted(items)
        let list = fleetFinished ? finished : active
        return VStack(alignment: .leading, spacing: 0) {
            if !loaded {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
            } else if items.isEmpty {
                fleetEmptyForNoFlocks
            } else {
                fleetTabs(active.count, finished.count)
                if list.isEmpty {
                    fleetEmptyForList
                } else {
                    fleetSummary(list)
                    VStack(spacing: 0) {
                        ForEach(list) { item in fleetCard(item) }
                    }
                    .padding(.top, 8)
                    Text(AL.t("flock_ov_hint"))
                        .font(.system(size: 12))
                        .foregroundColor(FOC.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 2)
                        .padding(.bottom, 12)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
    }

    private func fleetTabs(_ activeCount: Int, _ finishedCount: Int) -> some View {
        HStack(spacing: 8) {
            fleetTab(AL.f("flock_ov_tab_active", activeCount), selected: !fleetFinished, finished: false) {
                fleetFinished = false
            }
            fleetTab(AL.f("flock_ov_tab_finished", finishedCount), selected: fleetFinished, finished: true) {
                fleetFinished = true
            }
        }
    }

    private func fleetTab(_ title: String, selected: Bool, finished: Bool, action: @escaping () -> Void) -> some View {
        let fill: Color = selected ? (finished ? Color(hex: 0xF1F2F3) : Color(hex: 0xE8F6F3)) : Color.white
        let stroke: Color = selected ? (finished ? Color(hex: 0x8A94A0) : Color(hex: 0x00A79D)) : Color(hex: 0xDCE5E2)
        let text: Color = selected ? (finished ? Color(hex: 0x374151) : FOC.tealText) : FOC.sub
        return Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(text)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(fill))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(stroke, lineWidth: 1))
        }
    }

    private func summaryText(_ list: [FOFleetItem]) -> (title: String, sub: String) {
        if fleetFinished {
            let avgMort = list.map { $0.mortalityPct }.reduce(0, +) / Double(list.count)
            let ratios = list.compactMap { $0.ratio }
            let sub: String
            if !ratios.isEmpty {
                sub = FO.f("flock_ov_sum_fin_sub_ratio", ProdCalc.fmt(avgMort, 2),
                           ProdCalc.fmt(ratios.reduce(0, +) / Double(ratios.count), 2))
            } else {
                sub = FO.f("flock_ov_sum_fin_sub", ProdCalc.fmt(avgMort, 2))
            }
            return (FO.f("flock_ov_sum_fin", list.count), sub)
        }
        let birds = list.reduce(0) { $0 + $1.alive }
        let noLog = list.filter { $0.noLogToday }.count
        let withdrawal = list.filter { $0.withdrawalUntil != nil }.count
        let mort = list.filter { FO.isOut($0.mortalityStatus) }.count
        var parts: [String] = []
        if noLog > 0 { parts.append(FO.f("flock_ov_att_nolog", noLog)) }
        if withdrawal > 0 { parts.append(FO.f("flock_ov_att_withdrawal", withdrawal)) }
        if mort > 0 { parts.append(FO.f("flock_ov_att_mort", mort)) }
        let sub = parts.isEmpty ? AL.t("flock_ov_att_none") : parts.joined(separator: " \u{00B7} ")
        return (FO.f("flock_ov_sum_active", list.count, FO.grouped(birds)), sub)
    }

    private func fleetSummary(_ list: [FOFleetItem]) -> some View {
        let s = summaryText(list)
        return VStack(alignment: .leading, spacing: 2) {
            Text(s.title)
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(.white)
            Text(s.sub)
                .font(.system(size: 12))
                .foregroundColor(fleetFinished ? Color(hex: 0xE5E7EB) : Color(hex: 0xDDF3EF))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(fleetFinished ? Color(hex: 0x59636E) : Color(hex: 0x0E7C6E)))
        .padding(.top, 8)
    }

    // MARK: fleet empty states

    private func emptyCard(_ title: String, _ text: String, button: AnyView?) -> some View {
        VStack(spacing: 0) {
            AIcon(name: "ic_chicken_eat", size: 72)
            Text(title)
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(FOC.ink)
                .multilineTextAlignment(.center)
                .padding(.top, 6)
            Text(text)
                .font(.system(size: 13))
                .foregroundColor(Color(hex: 0x4A5A56))
                .multilineTextAlignment(.center)
                .padding(.top, 6)
            if let button { button.padding(.top, 12) }
        }
        .frame(maxWidth: .infinity)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0xE8F6F3)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xBFE3DC), lineWidth: 1))
        .padding(.vertical, 8)
    }

    private func linkButton(_ title: String, _ route: Route) -> AnyView {
        AnyView(
            NavigationLink(value: route) {
                Text(title)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(AT.tealButton))
            }
        )
    }

    private var fleetEmptyForNoFlocks: some View {
        Group {
            if let h = house, !h.isEmpty {
                emptyCard(AL.t("flock_ov_e4_title"), AL.t("flock_ov_e4_body"), button: nil)
            } else if data.prod.houses.isEmpty {
                emptyCard(AL.t("flock_ov_e0_title"), AL.t("flock_ov_e0_body"),
                          button: linkButton(AL.t("flock_ov_e0_btn"), .houseRegistration))
            } else {
                emptyCard(AL.t("flock_ov_e0_title"), AL.t("flock_ov_e1_body"),
                          button: linkButton(AL.t("flock_ov_e1_btn"), .registration))
            }
        }
    }

    private var fleetEmptyForList: some View {
        Group {
            if let h = house, !h.isEmpty {
                emptyCard(AL.t("flock_ov_e4_title"), AL.t("flock_ov_e4_body"), button: nil)
            } else if fleetFinished {
                emptyCard(AL.t("flock_ov_e3_title"), AL.t("flock_ov_e3_body"), button: nil)
            } else {
                emptyCard(AL.t("flock_ov_e2_title"), AL.t("flock_ov_e2_body"),
                          button: linkButton(AL.t("flock_ov_e2_btn"), .registration))
            }
        }
    }

    // MARK: fleet card

    private func metricBox(_ label: String, _ value: String, color: Color = FOC.ink) -> some View {
        VStack(spacing: 0) {
            Text(label).font(.system(size: 10)).foregroundColor(FOC.muted).lineLimit(1)
            Text(value).font(.system(size: 13, weight: .bold)).foregroundColor(color).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color(hex: 0xE1EAE7), lineWidth: 1))
    }

    private func mortColor(_ s: NormStatus) -> Color {
        switch s {
        case .critical: return FOC.red
        case .warning: return Color(hex: 0xD97706)
        default: return FOC.ink
        }
    }

    private func chip(_ text: String, bg: Color, fg: Color) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .foregroundColor(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(bg))
    }

    private func fleetCard(_ item: FOFleetItem) -> some View {
        let mortText = FO.f("flock_ov_v_pct", FO.num(item.mortalityPct, 2))
        let ratioText = FO.num(item.ratio, 2)
        let sub: String = {
            if item.active { return FO.f("day_value_int", item.day) + " \u{00B7} " + item.stageText }
            if item.startMillis > 0, let end = item.endMillis {
                return FO.f("flock_ov_period", ProdCalc.dmy(item.startMillis), ProdCalc.dmy(end), item.day)
            }
            if item.startMillis > 0 { return FO.f("flock_ov_period_open", ProdCalc.dmy(item.startMillis), item.day) }
            return ""
        }()
        return Button(action: { openFromFleet(item) }) {
            HStack(spacing: 0) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(item.active ? Color(hex: 0x16A34A) : Color(hex: 0x9AA3AD))
                    .frame(width: 4)
                    .padding(.vertical, 10)
                    .padding(.leading, 6)
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(FO.f("flock_ov_card_title", item.house, item.flockNo))
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(FOC.ink)
                        Spacer(minLength: 8)
                        if item.active {
                            pill(AL.t("in_production"), fg: Color(hex: 0x15803D), bg: Color(hex: 0xDCF5E4))
                        } else {
                            pill(AL.t("status_finished"), fg: Color(hex: 0xB91C1C), bg: Color(hex: 0xFDE8E8))
                        }
                    }
                    Text(sub)
                        .font(.system(size: 12))
                        .foregroundColor(FOC.sub)
                        .padding(.top, 2)
                    if item.active { fleetBirds(item) }
                    fleetMetrics(item, mortText, ratioText)
                    if item.active { fleetAlerts(item) }
                    Text(item.active ? item.lastLogText : AL.t("flock_ov_summary_cycle"))
                        .font(.system(size: 11))
                        .foregroundColor(FOC.muted)
                        .padding(.top, 6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
            }
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(item.active ? Color.white : Color(hex: 0xFAFAFA)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(item.active ? FOC.line : Color(hex: 0xD5D9DD), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .padding(.bottom, 8)
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .foregroundColor(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(bg))
    }

    private func fleetBirds(_ item: FOFleetItem) -> some View {
        let p = item.initial > 0 ? Double(min(100, max(0, item.alive * 100 / item.initial))) / 100 : 0
        return VStack(spacing: 4) {
            HStack {
                Text(FO.f("actual_birds_value", item.alive))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(FOC.ink)
                Spacer()
                Text(FO.f("flock_ov_initial", item.initial))
                    .font(.system(size: 12))
                    .foregroundColor(FOC.muted)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0xE6EEEB))
                    RoundedRectangle(cornerRadius: 5).fill(Color(hex: 0x16A34A)).frame(width: geo.size.width * p)
                }
            }
            .frame(height: 8)
        }
        .padding(.top, 8)
    }

    private func fleetMetrics(_ item: FOFleetItem, _ mortText: String, _ ratioText: String) -> some View {
        let water = item.waterL == nil ? "\u{2014}" : FO.f("flock_ov_v_l", FO.num(item.waterL, 0))
        let feed = item.feedKg == nil ? "\u{2014}" : FO.f("flock_ov_v_kg", FO.num(item.feedKg, 0))
        let avgW = item.avgWeightKg == nil ? "\u{2014}" : FO.f("flock_ov_v_kg", FO.num(item.avgWeightKg, 2))
        return HStack(spacing: 4) {
            if item.active {
                metricBox(AL.t("flock_ov_m_mort"), mortText, color: mortColor(item.mortalityStatus))
                metricBox(AL.t("flock_ov_m_water"), water)
                metricBox(AL.t("flock_ov_m_feed"), feed)
                metricBox(AL.t("flock_ov_m_ratio"), ratioText)
            } else {
                metricBox(AL.t("flock_ov_m_sold"), FO.grouped(item.sold))
                metricBox(AL.t("flock_ov_m_mort"), mortText, color: mortColor(item.mortalityStatus))
                metricBox(AL.t("flock_ov_m_ratio"), ratioText)
                metricBox(AL.t("flock_ov_m_avgw"), avgW)
            }
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private func fleetAlerts(_ item: FOFleetItem) -> some View {
        let showAny = item.withdrawalUntil != nil || FO.isOut(item.mortalityStatus) || item.noLogToday
        if showAny {
            FOFlow(spacing: 6) {
                if let until = item.withdrawalUntil {
                    chip(FO.f("flock_ov_chip_withdrawal", ProdCalc.dmy(until)), bg: Color(hex: 0xFEF3C7), fg: Color(hex: 0xB45309))
                }
                if FO.isOut(item.mortalityStatus) {
                    chip(AL.t("flock_ov_chip_mort"), bg: Color(hex: 0xFDE2E2), fg: Color(hex: 0xB91C1C))
                }
                if item.noLogToday {
                    chip(AL.t("flock_ov_chip_nolog"), bg: Color(hex: 0xFDE2E2), fg: Color(hex: 0xB91C1C))
                }
            }
            .padding(.top, 6)
        }
    }

    // MARK: detail (flock selected)

    private func detailView(_ d: FODetail) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            statusCard(d)
            infoHeader
            if infoExpanded { infoCard(d) }
            noticeBlock(d)
            if d.inProduction { overviewTabs }
            if !d.inProduction || showTotals {
                summaryCard(d)
            } else {
                latestCard(d)
            }
            Button(action: { showHistory = true }) {
                Text(AL.t("view_daily_history_button"))
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(AT.tealButton))
            }
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
    }

    private func statusCard(_ d: FODetail) -> some View {
        let color = d.inProduction ? FOC.green : FOC.red
        var birds = AttributedString(d.birdsText)
        if let r = birds.range(of: d.birdsNumber) { birds[r].foregroundColor = FOC.green }
        return VStack(alignment: .leading, spacing: 6) {
            FOWeighted(spacing: 6) {
                HStack(spacing: 6) {
                    Circle().fill(color).frame(width: 10, height: 10)
                    Text(AL.t(d.inProduction ? "in_production" : "status_finished"))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(color)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0xE8F8EC)))
                .layoutValue(key: FOWeightKey.self, value: 1.5)

                chipText(d.dayText).layoutValue(key: FOWeightKey.self, value: 0.8)
                chipText(d.stageText).layoutValue(key: FOWeightKey.self, value: 1)
            }
            HStack(spacing: 8) {
                AIcon(name: "ic_total", size: 26)
                Text(birds)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(d.initialText)
                    .font(.system(size: 13))
                    .foregroundColor(FOC.sub)
            }
            .padding(.top, 0)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(hex: 0xD1D5DB))
                    Capsule().fill(FOC.green).frame(width: geo.size.width * d.progress)
                }
            }
            .frame(height: 6)
        }
        .padding(8)
        .foCard(radius: 20)
    }

    private func chipText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .bold))
            .foregroundColor(.black)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(FOC.soft))
    }

    private var infoHeader: some View {
        Button(action: { withAnimation(.easeInOut(duration: 0.2)) { infoExpanded.toggle() } }) {
            HStack(spacing: 10) {
                AIcon(name: "ic_flock_overview", size: 18)
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(FOC.soft))
                Text(AL.t("flock_data"))
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity, alignment: .leading)
                AIcon(name: "ic_chevron_down", size: 16)
                    .rotationEffect(.degrees(infoExpanded ? 180 : 0))
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(FOC.soft))
            }
            .padding(8)
            .foCard()
        }
        .buttonStyle(.plain)
    }

    private func infoCard(_ d: FODetail) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach([d.startDate, d.finishDate, d.initialChicks, d.cross, d.supplier, d.customer], id: \.self) { line in
                Text(line).font(.system(size: 14)).foregroundColor(.black)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .foCard()
    }

    @ViewBuilder
    private func noticeBlock(_ d: FODetail) -> some View {
        if d.attention != nil || d.treatment != nil {
            VStack(alignment: .leading, spacing: 6) {
                if let a = d.attention {
                    Text(a)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(Color(hex: 0xB91C1C))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0xFDEEEE)))
                }
                if let t = d.treatment {
                    Text(t)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(Color(hex: 0x92400E))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0xFFF7E8)))
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private var overviewTabs: some View {
        HStack(spacing: 6) {
            tabButton(AL.t("overview_tab_today"), selected: !showTotals) { showTotals = false }
            tabButton(AL.t("overview_tab_total"), selected: showTotals) { showTotals = true }
        }
        .frame(height: 44)
        .padding(.horizontal, 4)
        .padding(.top, 2)
    }

    private func tabButton(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(selected ? .black : Color(hex: 0x5F5F5F))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(selected ? Color(hex: 0xEEF9F7) : Color.white))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(selected ? Color(hex: 0x35C7BC) : Color(hex: 0xD8D8D8), lineWidth: 1))
        }
    }

    // MARK: tiles

    private func tile(_ icon: String, _ text: String, norm: String? = nil, color: Color = .black) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                AIcon(name: icon, size: 26)
                Text(text)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(color)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let norm {
                Text(norm)
                    .font(.system(size: 11))
                    .foregroundColor(FOC.sub)
                    .padding(.top, 4)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(FOC.tile, lineWidth: 1))
        .padding(3)
    }

    private func climateTile(_ icon: String, _ title: String, _ v: FOVal, _ norm: String) -> some View {
        HStack(spacing: 4) {
            AIcon(name: icon, size: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 12)).foregroundColor(Color(hex: 0x666666)).lineLimit(1)
                Text(v.text).font(.system(size: 13, weight: .bold)).foregroundColor(v.color)
                Text(norm).font(.system(size: 10)).foregroundColor(FOC.sub)
            }
            Spacer(minLength: 0)
        }
        .padding(6)
        .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(FOC.soft))
    }

    private func latestCard(_ d: FODetail) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                AIcon(name: "ic_update", size: 26)
                Text(d.lastUpdate)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let s = d.stale {
                    Text(s)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: 0x92400E))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0xFFF7E8)))
                }
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 6)

            HStack(spacing: 0) {
                tile("ic_water", d.water, norm: d.waterNorm)
                tile("ic_dead", d.dead)
            }
            HStack(spacing: 0) {
                tile("ic_feed", d.feed, norm: d.feedNorm)
                tile("ic_culled", d.culled)
            }
            HStack(spacing: 0) {
                tile("ic_scale", d.ratio)
                tile("ic_sold", d.sold)
            }

            Text(AL.t("parameters_of_microclimate"))
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(.black)
                .padding(.top, 12)
                .padding(.horizontal, 4)

            HStack(spacing: 4) {
                climateTile("ic_temp", AL.t("temp_dash").trimmingCharacters(in: .whitespaces), d.temp, d.tempNorm)
                climateTile("ic_humidity", AL.t("humidity_dash").trimmingCharacters(in: .whitespaces), d.humidity, d.humidityNorm)
                climateTile("ic_co2", "CO\u{2082}", d.co2, d.co2Norm)
            }
            .padding(.top, 6)
        }
        .padding(8)
        .foCard()
    }

    private func summaryCard(_ d: FODetail) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                AIcon(name: "ic_total", size: 26)
                Text(d.summaryTitle)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 6)

            HStack(spacing: 0) {
                tile("ic_feed", d.totalFeed)
                tile("ic_dead", d.totalDead)
            }
            HStack(spacing: 0) {
                tile("ic_water", d.totalWater)
                tile("ic_culled", d.totalCulled)
            }
            HStack(spacing: 0) {
                tile("ic_scale", d.totalRatio)
                tile("ic_sold", d.totalSold)
            }
            HStack(spacing: 0) {
                tile("ic_mortality", d.mortality.text, norm: d.mortalityNorm, color: d.mortality.color)
                Spacer().frame(maxWidth: .infinity)
            }
        }
        .padding(8)
        .foCard()
    }
}
