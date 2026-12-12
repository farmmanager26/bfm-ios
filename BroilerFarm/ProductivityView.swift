import SwiftUI
import Charts

/// Android: ProductivityActivity + activity_productivity.xml (overview, trends, compare, goal).

// MARK: - Small shared pieces

private enum PC {
    static let ink = Color(hex: 0x1F2937)
    static let sub = Color(hex: 0x6B7280)
    static let teal = Color(hex: 0x1FA99A)
    static let deep = Color(hex: 0x0B5F55)
    static let head = Color(hex: 0x0E7C6E)
    static let stroke = Color(hex: 0xE5EBEA)
    static let line = Color(hex: 0xEEF1F1)

    static func levelText(_ l: ProdLevel) -> Color {
        switch l {
        case .good: return Color(hex: 0x2E7D32)
        case .warn: return Color(hex: 0xB45309)
        case .bad: return Color(hex: 0xC62828)
        case .neutral: return Color(hex: 0x9CA3AF)
        }
    }

    static func levelFill(_ l: ProdLevel) -> Color {
        switch l {
        case .good: return Color(hex: 0xF2FAF4)
        case .warn: return Color(hex: 0xFFF9EA)
        case .bad: return Color(hex: 0xFDF0EE)
        case .neutral: return Color.clear
        }
    }
}

/// Children share the width by weights (like a LinearLayout with layout_weight).
private struct WeightedRow: Layout {
    let weights: [CGFloat]

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        let total = weights.reduce(0, +)
        var height: CGFloat = 0
        for (i, sub) in subviews.enumerated() {
            let w = width * weights[min(i, weights.count - 1)] / total
            height = max(height, sub.sizeThatFits(ProposedViewSize(width: w, height: nil)).height)
        }
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let total = weights.reduce(0, +)
        var x = bounds.minX
        for (i, sub) in subviews.enumerated() {
            let w = bounds.width * weights[min(i, weights.count - 1)] / total
            sub.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                      proposal: ProposedViewSize(width: w, height: bounds.height))
            x += w
        }
    }
}

private struct ProdBar: View {
    let progress: Double
    let secondary: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0xE3ECEA))
                RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0xB6DDD8))
                    .frame(width: geo.size.width * CGFloat(min(1, max(0, secondary))))
                RoundedRectangle(cornerRadius: 4).fill(Color(hex: 0x1FA99A))
                    .frame(width: geo.size.width * CGFloat(min(1, max(0, progress))))
            }
        }
        .frame(height: 8)
    }
}

// MARK: - Chart

struct ProdTip {
    let title: String
    let values: String
    let hint: String
    let color: Color
}

struct ProdXY: Identifiable {
    let id: Int
    let x: Double
    let y: Double
    let tip: ProdTip?
}

struct ProdLine: Identifiable {
    let id: String
    let name: String
    let color: Color
    let dash: [CGFloat]
    let width: CGFloat
    let points: Bool
    let right: Bool
    let pts: [ProdXY]
}

private struct ProdLineChart: View {
    let lines: [ProdLine]
    let xDomain: ClosedRange<Double>
    let height: CGFloat
    @Binding var selectedX: Double?

    private func span(_ right: Bool) -> (lo: Double, hi: Double)? {
        let values = lines.filter { $0.right == right }.flatMap { $0.pts.map { $0.y } }
        guard let mn = values.min(), let mx = values.max() else { return nil }
        let pad = (mx - mn) > 0 ? (mx - mn) * 0.08 : max(abs(mx) * 0.05, 1)
        // Weight, feed, water, FCR... are never negative: do not let the padding push the axis below zero.
        let lo = mn >= 0 ? max(0, mn - pad) : mn - pad
        return (lo, mx + pad)
    }

    private var left: (lo: Double, hi: Double) { span(false) ?? (0, 1) }
    private var rightSpan: (lo: Double, hi: Double)? { span(true) }

    private func mapped(_ line: ProdLine, _ y: Double) -> Double {
        let l = left
        if line.right, let r = rightSpan, r.hi > r.lo {
            return l.lo + (y - r.lo) * (l.hi - l.lo) / (r.hi - r.lo)
        }
        return y
    }

    private func unmapped(_ v: Double) -> Double {
        let l = left
        guard let r = rightSpan, l.hi > l.lo else { return v }
        return r.lo + (v - l.lo) * (r.hi - r.lo) / (l.hi - l.lo)
    }

    private func axisText(_ v: Double) -> String {
        let a = abs(v)
        if a >= 100 { return ProdCalc.fmt(v, 0) }
        if a >= 10 { return ProdCalc.fmt(v, 1) }
        return ProdCalc.fmt(v, 2)
    }

    private var snapped: ProdXY? {
        guard let sx = selectedX else { return nil }
        var best: ProdXY?
        var bestDist = Double.greatestFiniteMagnitude
        for line in lines {
            for p in line.pts where p.tip != nil {
                let d = abs(p.x - sx)
                if d < bestDist {
                    bestDist = d
                    best = p
                }
            }
        }
        return best
    }

    @ViewBuilder
    private var chartBody: some View {
        let l = left
        let base = Chart {
            ForEach(lines) { line in
                ForEach(line.pts) { p in
                    LineMark(x: .value("x", p.x), y: .value("y", mapped(line, p.y)), series: .value("s", line.id))
                        .foregroundStyle(line.color)
                        .lineStyle(StrokeStyle(lineWidth: line.width, dash: line.dash))
                    if line.points {
                        PointMark(x: .value("x", p.x), y: .value("y", mapped(line, p.y)))
                            .foregroundStyle(line.color)
                            .symbolSize(34)
                    }
                }
            }
            if let s = snapped {
                RuleMark(x: .value("x", s.x))
                    .foregroundStyle(Color(hex: 0x9CA3AF))
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
        }
        .chartXScale(domain: xDomain)
        .chartYScale(domain: l.lo...l.hi)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 6)) { _ in
                AxisGridLine()
                AxisTick()
                AxisValueLabel()
            }
        }
        .chartXSelection(value: $selectedX)

        if rightSpan != nil {
            base.chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 5))
                AxisMarks(position: .trailing, values: .automatic(desiredCount: 5)) { value in
                    AxisTick()
                    AxisValueLabel {
                        if let v = value.as(Double.self) {
                            Text(axisText(unmapped(v)))
                        }
                    }
                }
            }
        } else {
            base.chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 5))
            }
        }
    }

    private var legendItems: [ProdLine] { lines.filter { !$0.name.isEmpty } }

    var body: some View {
        VStack(spacing: 8) {
            chartBody
                .frame(height: height)
                .overlay(alignment: .top) {
                    if let tip = snapped?.tip {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tip.title).font(.system(size: 12, weight: .bold)).foregroundColor(.white)
                            Text(tip.values).font(.system(size: 12)).foregroundColor(.white)
                            Text(tip.hint).font(.system(size: 12, weight: .bold)).foregroundColor(tip.color)
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x1F2937).opacity(0.94)))
                        .padding(.top, 4)
                        .allowsHitTesting(false)
                    }
                }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), alignment: .leading)], alignment: .leading, spacing: 4) {
                ForEach(legendItems) { line in
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 1).fill(line.color).frame(width: 16, height: 3)
                        Text(line.name).font(.system(size: 11)).foregroundColor(PC.sub).lineLimit(2)
                    }
                }
            }
        }
    }
}

// MARK: - Goal dialog

private struct ProdGoalSheet: View {
    let weightCurve: [Int?]
    let fcrCurve: [DayNorm?]
    let onSave: (ProdGoal) -> Void
    let onReset: () -> Void
    let onCancel: () -> Void

    @State private var dayText: String
    @State private var weightText: String
    @State private var fcrText: String
    @State private var fcrManual: Bool
    @State private var autoDay: String?
    @State private var autoWeight: String?
    @State private var autoFcr: String?
    @State private var invalid = false

    init(goal: ProdOvGoal, weightCurve: [Int?], fcrCurve: [DayNorm?],
         onSave: @escaping (ProdGoal) -> Void, onReset: @escaping () -> Void, onCancel: @escaping () -> Void) {
        self.weightCurve = weightCurve
        self.fcrCurve = fcrCurve
        self.onSave = onSave
        self.onReset = onReset
        self.onCancel = onCancel

        let norm = ProdGoalSheet.fcrNorm(fcrCurve, goal.targetDay)
        var manual = false
        if goal.isCustom, let g = goal.fcrGoal {
            if let n = norm { manual = abs(n - g) > 0.005 } else { manual = true }
        }
        _dayText = State(initialValue: String(goal.targetDay))
        _weightText = State(initialValue: String(goal.weightGoal))
        _fcrText = State(initialValue: goal.fcrGoal.map { ProdCalc.fmt($0, 2) } ?? "")
        _fcrManual = State(initialValue: manual)
    }

    private static func fcrNorm(_ curve: [DayNorm?], _ day: Int) -> Double? {
        ProdCalc.positive(ProdCalc.normAt(curve, day)?.targetValue)
    }

    private func fcrString(_ day: Int) -> String {
        ProdGoalSheet.fcrNorm(fcrCurve, day).map { ProdCalc.fmt($0, 2) } ?? ""
    }

    private func setWeight(_ s: String) {
        if weightText != s {
            autoWeight = s
            weightText = s
        }
    }

    private func setDay(_ s: String) {
        if dayText != s {
            autoDay = s
            dayText = s
        }
    }

    private func setFcr(_ s: String) {
        if fcrText != s {
            autoFcr = s
            fcrText = s
        }
    }

    private func field(_ label: String, _ text: Binding<String>, decimal: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 12)).foregroundColor(MC.sub)
            TextField("", text: text)
                .keyboardType(decimal ? .decimalPad : .numberPad)
                .font(.system(size: 16))
                .foregroundColor(.black)
                .padding(.horizontal, 12)
                .frame(height: 46)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(MC.stroke, lineWidth: 1))
        }
    }

    private func save() {
        let day = Int(dayText.trimmingCharacters(in: .whitespaces))
        let weight = Int(weightText.trimmingCharacters(in: .whitespaces))
        let raw = fcrText.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        let fcr: Double? = raw.isEmpty ? nil : Double(raw)

        var valid = false
        if let day, let weight, day >= 1, day <= ProdCalc.maxDay, weight >= 50, weight <= 8000 {
            if raw.isEmpty {
                valid = true
            } else if let fcr, fcr >= 0.5, fcr <= 5.0 {
                valid = true
            }
        }
        if !valid {
            invalid = true
            return
        }
        onSave(ProdGoal(day: day ?? 0, weightG: weight ?? 0, fcr: fcr))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(AL.t("prod_goal_dlg_title"))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(PC.ink)
                Text(AL.t("prod_goal_dlg_hint"))
                    .font(.system(size: 12))
                    .foregroundColor(PC.sub)

                field(AL.t("prod_goal_day"), $dayText, decimal: false)
                field(AL.t("prod_goal_weight_lbl"), $weightText, decimal: false)
                field(AL.t("prod_goal_fcr_lbl"), $fcrText, decimal: true)

                Text(AL.t("prod_goal_local"))
                    .font(.system(size: 11))
                    .foregroundColor(PC.sub)

                if invalid {
                    Text(AL.t("prod_goal_invalid"))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(AT.error)
                }

                HStack(spacing: 10) {
                    Button(action: onCancel) {
                        Text(AL.t("cancel")).font(.system(size: 14, weight: .bold)).foregroundColor(MC.sub)
                            .frame(maxWidth: .infinity).frame(height: 44)
                            .background(Capsule().fill(Color.white))
                            .overlay(Capsule().stroke(MC.stroke, lineWidth: 1))
                    }
                    Button(action: onReset) {
                        Text(AL.t("prod_goal_reset")).font(.system(size: 14, weight: .bold)).foregroundColor(AT.amber)
                            .frame(maxWidth: .infinity).frame(height: 44)
                            .background(Capsule().fill(Color.white))
                            .overlay(Capsule().stroke(MC.stroke, lineWidth: 1))
                    }
                    Button(action: save) {
                        Text(AL.t("prod_goal_save")).font(.system(size: 14, weight: .bold)).foregroundColor(.white)
                            .frame(maxWidth: .infinity).frame(height: 44)
                            .background(Capsule().fill(MC.save))
                    }
                }
                .padding(.top, 4)
            }
            .padding(20)
        }
        .background(AT.screenBg.ignoresSafeArea())
        .keyboardOKToolbar()
        .onChange(of: dayText) { _, new in
            if let auto = autoDay, auto == new {
                autoDay = nil
                return
            }
            guard let day = Int(new.trimmingCharacters(in: .whitespaces)), day >= 1, day <= ProdCalc.maxDay else { return }
            if day < weightCurve.count, let w = weightCurve[day] { setWeight(String(w)) }
            if !fcrManual { setFcr(fcrString(day)) }
        }
        .onChange(of: weightText) { _, new in
            if let auto = autoWeight, auto == new {
                autoWeight = nil
                return
            }
            guard let w = Int(new.trimmingCharacters(in: .whitespaces)),
                  let day = ProdCalc.dayForWeight(weightCurve, w) else { return }
            setDay(String(day))
            if !fcrManual { setFcr(fcrString(day)) }
        }
        .onChange(of: fcrText) { _, new in
            if let auto = autoFcr, auto == new {
                autoFcr = nil
                return
            }
            fcrManual = true
        }
    }
}

// MARK: - Screen

private struct ProdScreen {
    let flock: Flock
    let rows: [ProdRow]
    let alert: ProdAlert?
    let overview: ProdOverview
    let series: [ProdChartMetric: [ProdChartPoint]]
}

struct ProductivityView: View {
    @EnvironmentObject private var store: FarmStore
    @EnvironmentObject private var auth: AuthService
    @Environment(\.dismiss) private var dismiss

    @State private var bundle = ProdBundle()
    @State private var selHouse: String?
    @State private var selFlockNo: Int?
    @State private var screen: ProdScreen?

    @State private var tab = 0
    @State private var cmpMode = 0
    @State private var prevFlockNo: Int?
    @State private var metrics: [ProdChartMetric] = [.weight]
    @State private var period = 15
    @State private var selectedX: Double?
    @State private var cmpSelectedX: Double?

    @State private var showHelp = false
    @State private var showWeightAlert = false
    @State private var infoRow: ProdOvRow?
    @State private var showFinished = false
    @State private var showGoal = false
    @State private var showPremium = false
    @State private var showEditor = false
    @State private var toastMessage: String?

    private var uid: String { auth.session?.uid ?? "" }

    // MARK: flock lists (Android: activeCards / finishedCards)

    private var activeCards: [Flock] {
        bundle.latestFlocks
            .filter { ProdCalc.isInProduction($0.status) }
            .sorted { a, b in
                let x = Int(a.house) ?? Int.max
                let y = Int(b.house) ?? Int.max
                if x != y { return x < y }
                if a.house != b.house { return a.house < b.house }
                return a.flockNo > b.flockNo
            }
    }

    private var finishedCards: [Flock] {
        bundle.latestFlocks
            .filter { !ProdCalc.isInProduction($0.status) }
            .sorted { ProdCalc.parseMillis($0.deliveryDate) > ProdCalc.parseMillis($1.deliveryDate) }
    }

    private var shownCards: [Flock] {
        var list: [Flock] = []
        if let f = finishedCards.first(where: { isSelected($0) }) { list.append(f) }
        list.append(contentsOf: activeCards)
        return list
    }

    private func isSelected(_ f: Flock) -> Bool {
        guard let h = selHouse, let n = selFlockNo else { return false }
        return sameHouse(f.house, h) && f.flockNo == n
    }

    private var canUseCustomNorms: Bool {
        guard let w = store.workspace else { return false }
        return w.plan.uppercased().contains("PREMIUM")
    }

    // MARK: loading

    private func reload() async {
        bundle = await ProdBundle.load(store.api)
        var valid = false
        if let h = selHouse, let n = selFlockNo, bundle.flock(house: h, flockNo: n) != nil { valid = true }
        if !valid {
            let first = activeCards.first ?? finishedCards.first
            selHouse = first?.house
            selFlockNo = first?.flockNo
        }
        rebuild()
        startGoalSync()
    }

    private func rebuild() {
        guard let h = selHouse, let n = selFlockNo, let flock = bundle.flock(house: h, flockNo: n) else {
            screen = nil
            return
        }
        let ctx = bundle.ctx(flock)
        let rows = ProdCalc.buildRows(ctx, cross: flock.cross)
        let alert: ProdAlert? = rows.last.map { ProdCalc.weightAlert($0, rows: rows) }
        let stored = ProdGoalStore.get(uid, flock)
        let overview = ProdCalc.overview(ctx, rows: rows, cross: flock.cross,
                                         severity: alert?.severity, storedGoal: stored)
        let series = ProdCalc.chartSeries(ctx, rows: rows, cross: flock.cross)
        screen = ProdScreen(flock: flock, rows: rows, alert: alert, overview: overview, series: series)
        selectedX = nil
    }

    /// The goal is shared with the server and the website; the screen refreshes when the sync is done.
    private func startGoalSync() {
        guard let flock = screen?.flock else { return }
        let key = flock.syncId
        Task {
            await ProdGoalSync.syncQuietly(store.api, uid: uid, flock: flock)
            if screen?.flock.syncId == key { rebuild() }
        }
    }

    private func select(_ f: Flock) {
        selHouse = f.house
        selFlockNo = f.flockNo
        rebuild()
        startGoalSync()
    }

    // MARK: body

    var body: some View {
        VStack(spacing: 0) {
            MedTopBar(title: AL.t("productivity"), onBack: { dismiss() }, onHelp: { showHelp = true })

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    carousel
                    tabsRow
                    startDateCard
                    switch tab {
                    case 0: overviewTab
                    case 1: dynamicsTab
                    default: compareTab
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
            .refreshable { await reload() }
        }
        .background(AT.screenBg.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toast($toastMessage)
        .keyboardOKToolbar()
        .task { await reload() }
        .overlay { prodDialog }
        .sheet(isPresented: $showGoal) { goalSheet }
        .sheet(isPresented: $showEditor) {
            NormEditorView(crossName: screen?.flock.cross ?? "", profiles: bundle.profiles,
                           canEdit: canUseCustomNorms, onSaved: { Task { await reload() } })
        }
    }

    // MARK: notices (one card design for help, weight alert, info, premium and the finished-flocks list)

    private func closeDialogs() {
        showHelp = false
        showWeightAlert = false
        infoRow = nil
        showPremium = false
        showFinished = false
    }

    private var activeNotice: (badge: String, danger: Bool, title: String, message: String)? {
        let trim = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines) }
        if showHelp {
            return ("\u{2139}\u{FE0F}", false, trim(AL.t("weight_overview_help_title")), trim(AL.t("weight_overview_help_text")))
        }
        if showWeightAlert, let a = screen?.alert {
            switch a.severity {
            case .normal: return ("\u{2705}", false, a.title, a.message)
            case .smallLag, .lagging: return ("\u{26A0}\u{FE0F}", false, a.title, a.message)
            case .critical: return ("\u{26D4}", true, a.title, a.message)
            }
        }
        if infoRow != nil { return ("\u{2139}\u{FE0F}", false, infoTitle, infoMessage) }
        if showPremium {
            return ("\u{2B50}", false, AL.t("premium_title"), AL.t("premium_feature_message"))
        }
        return nil
    }

    @ViewBuilder
    private var prodDialog: some View {
        if showFinished {
            SDialogLayer(onDismiss: { showFinished = false }) {
                SDialogCard(badge: "\u{1F4C1}", title: AL.t("prod_finished_title"),
                            negative: AL.t("cancel"), onNegative: { showFinished = false }) {
                    VStack(spacing: 8) {
                        ForEach(Array(finishedCards.enumerated()), id: \.offset) { _, f in
                            SOptionRow(icon: "\u{1F4CB}",
                                       label: AL.f("prod_finished_item", f.house, f.flockNo, f.deliveryDate)) {
                                showFinished = false
                                select(f)
                            }
                        }
                    }
                    .padding(.top, 12)
                }
            }
        } else if let n = activeNotice {
            SDialogLayer(onDismiss: { closeDialogs() }) {
                SDialogCard(badge: n.badge, danger: n.danger, title: n.title, message: n.message,
                            positive: AL.t("ok"), onPositive: { closeDialogs() }) { EmptyView() }
            }
        }
    }

    // MARK: carousel

    private var carousel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(shownCards.enumerated()), id: \.offset) { _, f in
                    flockCard(f)
                }
                if !finishedCards.isEmpty { finishedChip }
            }
        }
    }

    private func flockCard(_ f: Flock) -> some View {
        let selected = isSelected(f)
        let active = ProdCalc.isInProduction(f.status)
        return Button { select(f) } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Circle().fill(active ? Color(hex: 0x16A34A) : Color(hex: 0x9CA3AF)).frame(width: 8, height: 8)
                    Text(AL.f("prod_card_house", f.house))
                        .font(.system(size: 14, weight: .bold)).foregroundColor(PC.ink).lineLimit(1)
                }
                Text(AL.f("prod_card_flock", f.flockNo, f.cross))
                    .font(.system(size: 12)).foregroundColor(PC.sub).lineLimit(1).padding(.top, 2)
                Text(active
                     ? AL.f("prod_card_dates", ProdCalc.shortDate(f.deliveryDate), ProdCalc.cycleDay(f.deliveryDate))
                     : AL.f("prod_card_dates_finished", ProdCalc.shortDate(f.deliveryDate)))
                    .font(.system(size: 12)).foregroundColor(PC.sub).lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(minWidth: 112, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(selected ? Color(hex: 0xEAF7F4) : Color.white))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(selected ? PC.head : PC.stroke, lineWidth: selected ? 1.5 : 1))
        }
        .buttonStyle(.plain)
    }

    private var finishedChip: some View {
        Button { showFinished = true } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(AL.t("prod_finished_chip"))
                    .font(.system(size: 14, weight: .bold)).foregroundColor(PC.ink).lineLimit(1)
                Text(AL.f("prod_finished_count", finishedCards.count))
                    .font(.system(size: 12)).foregroundColor(PC.sub).lineLimit(1).padding(.top, 2)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(minWidth: 112, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0xF3F6F6)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(PC.stroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // MARK: tabs

    private func tabLabel(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(on ? .white : PC.sub)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(on ? PC.teal : Color.white))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(on ? PC.teal : Color(hex: 0xD1D5DB), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var tabsRow: some View {
        HStack(spacing: 8) {
            tabLabel(AL.t("prod_tab_overview"), on: tab == 0) { tab = 0 }
            tabLabel(AL.t("prod_tab_dynamics"), on: tab == 1) { tab = 1 }
            tabLabel(AL.t("prod_tab_compare"), on: tab == 2) { tab = 2 }
            Button {
                if !canUseCustomNorms {
                    showPremium = true
                } else if screen == nil {
                    toastMessage = AL.t("norm_profile_select_flock")
                } else {
                    showEditor = true
                }
            } label: {
                AIcon(name: "ic_settings", size: 26)
                    .frame(width: 44, height: 44)
                    .opacity(canUseCustomNorms ? 1 : 0.45)
            }
        }
        .padding(.top, 10)
    }

    @ViewBuilder
    private var startDateCard: some View {
        if let s = screen, !ProdCalc.isInProduction(s.flock.status) {
            HStack(spacing: 6) {
                Text(AL.t("start_date")).font(.system(size: 12)).foregroundColor(Color(hex: 0x666666))
                Text(s.flock.deliveryDate).font(.system(size: 12, weight: .bold)).foregroundColor(Color(hex: 0x333333))
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(PC.stroke, lineWidth: 1))
            .padding(.top, 6)
        }
    }

    // MARK: overview tab

    private func metricName(_ m: ProdMetric) -> String {
        switch m {
        case .weight: return AL.t("prod_m_weight")
        case .gain: return AL.t("prod_m_gain")
        case .fcr: return AL.t("prod_m_fcr")
        case .mortality: return AL.t("prod_m_mortality")
        case .feed: return AL.t("prod_m_feed")
        case .water: return AL.t("prod_m_water")
        case .waterFeed: return AL.t("prod_m_waterfeed")
        case .density: return AL.t("prod_m_density")
        case .pef: return AL.t("prod_m_pef")
        }
    }

    private func infoKeys(_ m: ProdMetric) -> (String, String, String)? {
        switch m {
        case .gain: return ("prod_x_gain_t", "prod_x_gain_d", "prod_x_gain_f")
        case .fcr: return ("prod_x_fcr_t", "prod_x_fcr_d", "prod_x_fcr_f")
        case .mortality: return ("prod_x_mort_t", "prod_x_mort_d", "prod_x_mort_f")
        case .feed: return ("prod_x_feed_t", "prod_x_feed_d", "prod_x_feed_f")
        case .water: return ("prod_x_water_t", "prod_x_water_d", "prod_x_water_f")
        case .waterFeed: return ("prod_x_wf_t", "prod_x_wf_d", "prod_x_wf_f")
        case .density: return ("prod_x_dens_t", "prod_x_dens_d", "prod_x_dens_f")
        case .pef: return ("prod_x_pef_t", "prod_x_pef_d", "prod_x_pef_f")
        case .weight: return nil
        }
    }

    private var infoTitle: String {
        guard let row = infoRow, let keys = infoKeys(row.metric) else { return "" }
        return AL.t(keys.0)
    }

    private var infoMessage: String {
        guard let row = infoRow, let keys = infoKeys(row.metric) else { return "" }
        var normLine = AL.t("prod_x_no_norm")
        if let n = row.normToday, row.dataDay >= 0 { normLine = AL.f("prod_x_norm_today", row.dataDay, n) }
        return AL.t(keys.1) + "\n\n" + AL.t(keys.2) + "\n\n" + normLine
    }

    @ViewBuilder
    private var overviewTab: some View {
        if bundle.loaded && bundle.latestFlocks.isEmpty {
            Text(AL.t("prod_no_flocks"))
                .font(.system(size: 14))
                .foregroundColor(PC.sub)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(24)
        } else if let s = screen {
            VStack(alignment: .leading, spacing: 0) {
                if let goal = s.overview.goal { goalCard(goal) }
                overviewTable(s)
                if let f = s.overview.forecast {
                    Text(AL.f("prod_forecast_line", f.forecastAfter7Days, f.normAfter7Days.map { String($0) } ?? "-"))
                        .font(.system(size: 12))
                        .foregroundColor(PC.sub)
                        .padding(.top, 8)
                        .padding(.horizontal, 4)
                }
            }
            .padding(.top, 10)
        }
    }

    private func goalCard(_ g: ProdOvGoal) -> some View {
        var progress = 0.0
        var secondary = 0.0
        if g.weightNow > 0 && g.weightGoal > 0 {
            progress = Double(min(1000, max(0, g.weightNow * 1000 / g.weightGoal))) / 1000.0
            secondary = Double(min(1000, max(0, g.weightNormNow * 1000 / g.weightGoal))) / 1000.0
        }

        var note = ""
        if g.weightNow > 0 { note = AL.f("prod_goal_norm_now", g.weightNormNow) }
        if let fDay = g.forecastDay, let fDate = g.forecastDate, let delta = g.deltaDays {
            var deltaText = AL.t("prod_goal_delta_ontime")
            if delta > 0 { deltaText = AL.f("prod_goal_delta_late", delta) }
            if delta < 0 { deltaText = AL.f("prod_goal_delta_early", -delta) }
            let fc = AL.f("prod_goal_forecast", fDay, fDate, deltaText)
            note += (note.isEmpty ? "" : "\n") + fc + (g.approximate ? " (" + AL.t("prod_goal_approx") + ")" : "")
        } else if g.weightNow > 0 {
            note += "\n" + AL.t("prod_goal_forecast_unknown")
        }

        var fcrProgress = 0.0
        var showFcr = false
        if let goalFcr = g.fcrGoal, let fcrNow = g.fcrNow, goalFcr > 0 {
            showFcr = true
            fcrProgress = Double(min(1000, max(0, Int((fcrNow / goalFcr) * 1000.0)))) / 1000.0
        }

        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(AL.f("prod_goal_title", g.targetDay, g.targetDate))
                    .font(.system(size: 13, weight: .bold)).foregroundColor(PC.deep)
                Spacer()
                Button { showGoal = true } label: {
                    Text(AL.t("prod_goal_edit"))
                        .font(.system(size: 13, weight: .bold)).foregroundColor(PC.head).padding(4)
                }
            }

            HStack {
                Text(AL.t("prod_goal_weight")).font(.system(size: 12)).foregroundColor(Color(hex: 0x374151))
                Spacer()
                Text(g.weightNow > 0
                     ? AL.f("prod_goal_weight_nums", g.weightNow, g.weightGoal)
                     : AL.f("prod_goal_weight_only", g.weightGoal))
                    .font(.system(size: 13, weight: .bold)).foregroundColor(PC.ink)
            }
            .padding(.top, 8)

            ProdBar(progress: progress, secondary: secondary).padding(.top, 4)

            if !note.isEmpty {
                Text(note).font(.system(size: 12)).foregroundColor(PC.sub).padding(.top, 4)
            }

            if showFcr, let goalFcr = g.fcrGoal, let fcrNow = g.fcrNow {
                HStack {
                    Text(AL.t("prod_m_fcr")).font(.system(size: 12)).foregroundColor(Color(hex: 0x374151))
                    Spacer()
                    Text(AL.f("prod_goal_fcr_nums", ProdCalc.fmt(fcrNow, 2), ProdCalc.fmt(goalFcr, 2)))
                        .font(.system(size: 13, weight: .bold)).foregroundColor(PC.ink)
                }
                .padding(.top, 10)
                ProdBar(progress: fcrProgress, secondary: 0).padding(.top, 4)
                if let n = g.fcrNormNow {
                    Text(AL.f("prod_goal_fcr_norm_now", ProdCalc.fmt(n, 2)))
                        .font(.system(size: 12)).foregroundColor(PC.sub).padding(.top, 4)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(PC.stroke, lineWidth: 1))
        .padding(.bottom, 10)
    }

    private let ovWeights: [CGFloat] = [1.8, 0.85, 0.85, 1.2, 0.95]

    private func headCell(_ text: String, leading: Bool = false) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .foregroundColor(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.leading, leading ? 8 : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: leading ? .leading : .center)
    }

    private func overviewTable(_ s: ProdScreen) -> some View {
        VStack(spacing: 0) {
            WeightedRow(weights: ovWeights) {
                headCell(AL.t("prod_col_metric"), leading: true)
                headCell(AL.t("fact"))
                headCell(AL.t("norm"))
                headCell(AL.t("prod_col_diff"))
                headCell(AL.t("prod_col_date"))
            }
            .frame(height: 34)
            .background(UnevenRoundedRectangle(topLeadingRadius: 12, topTrailingRadius: 12).fill(PC.head))

            ForEach(s.overview.rows) { row in
                Button {
                    if row.metric == .weight {
                        if s.alert != nil { showWeightAlert = true }
                    } else {
                        infoRow = row
                    }
                } label: {
                    VStack(spacing: 0) {
                        Rectangle().fill(PC.line).frame(height: 1)
                        ovRow(row)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(PC.stroke, lineWidth: 1))
    }

    private func ovRow(_ row: ProdOvRow) -> some View {
        VStack(spacing: 0) {
            ovRowCells(row)
            if let note = row.note {
                Text(note)
                    .font(.system(size: 11))
                    .foregroundColor(PC.sub)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 6)
            }
        }
    }

    private func ovRowCells(_ row: ProdOvRow) -> some View {
        WeightedRow(weights: ovWeights) {
            HStack(spacing: 4) {
                Text(metricName(row.metric)).font(.system(size: 12)).foregroundColor(PC.ink)
                if row.metric != .weight {
                    AIcon(name: "ic_question", size: 13, tint: PC.head)
                }
            }
            .padding(.leading, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

            Text(row.fact).font(.system(size: 13)).foregroundColor(PC.ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(row.norm).font(.system(size: 13)).foregroundColor(PC.sub)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Text(row.diff).font(.system(size: 12, weight: .bold)).foregroundColor(PC.levelText(row.level))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(PC.levelFill(row.level))
            Text(row.dataDay >= 0 ? AL.f("prod_data_on", row.dataDate, row.dataDay) : "-")
                .font(.system(size: 10)).foregroundColor(PC.sub)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    // MARK: goal dialog

    @ViewBuilder
    private var goalSheet: some View {
        if let s = screen, let goal = s.overview.goal {
            let norms = ProdNorms(profiles: bundle.profiles, cross: s.flock.cross)
            ProdGoalSheet(
                goal: goal,
                weightCurve: norms.weightCurve(ProdCalc.maxDay),
                fcrCurve: norms.curve("fcr", ProdCalc.maxDay),
                onSave: { value in
                    ProdGoalStore.save(uid, s.flock, value)
                    showGoal = false
                    rebuild()
                    startGoalSync()
                },
                onReset: {
                    ProdGoalStore.clear(uid, s.flock)
                    showGoal = false
                    rebuild()
                    startGoalSync()
                },
                onCancel: { showGoal = false }
            )
            .presentationDetents([.large])
        }
    }

    // MARK: dynamics tab

    private func chartLabel(_ m: ProdChartMetric) -> String {
        switch m {
        case .weight: return AL.t("prod_m_weight")
        case .gain: return AL.t("prod_m_gain")
        case .fcr: return AL.t("prod_m_fcr")
        case .mortality: return AL.t("prod_m_mortality")
        case .feed: return AL.t("prod_c_feed")
        case .water: return AL.t("prod_c_water")
        case .waterFeed: return AL.t("prod_m_waterfeed")
        }
    }

    private func formatValue(_ m: ProdChartMetric, _ v: Double) -> String {
        switch m {
        case .weight, .gain, .feed, .water: return ProdCalc.fmt(v, 0)
        case .mortality: return ProdCalc.fmt(v, 1)
        case .fcr, .waterFeed: return ProdCalc.fmt(v, 2)
        }
    }

    private func buildTip(_ m: ProdChartMetric, _ p: ProdChartPoint) -> ProdTip {
        let title = AL.f("prod_tip_title", p.day, p.date)
        let factText = formatValue(m, p.fact)
        guard let norm = p.norm, norm > 0 else {
            return ProdTip(title: title, values: AL.f("prod_tip_values_nonorm", factText),
                           hint: AL.t("prod_tip_no_norm"), color: Color(hex: 0xD1D5DB))
        }
        let pct = (p.fact - norm) * 100.0 / norm
        var dev = abs(pct)
        if m == .weight || m == .gain { dev = -pct }
        if m == .fcr || m == .mortality { dev = pct }
        let good = m == .waterFeed ? 10.0 : 5.0
        let warn = m == .waterFeed ? 20.0 : 10.0
        var color = Color(hex: 0xFF8A80)
        if dev <= good { color = Color(hex: 0xA5D6A7) } else if dev <= warn { color = Color(hex: 0xFFD54F) }
        let sign = pct > 0 ? "+" : (pct < 0 ? "\u{2212}" : "")
        let pctText = sign + ProdCalc.fmt(abs(pct), 1)
        var word = AL.t("prod_tip_below")
        if dev <= good { word = AL.t("prod_tip_ok") } else if pct > 0 { word = AL.t("prod_tip_above") }
        return ProdTip(title: title,
                       values: AL.f("prod_tip_values", factText, formatValue(m, norm)),
                       hint: AL.f("prod_tip_diff", pctText, word), color: color)
    }

    private func chip(_ text: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(on ? .white : PC.sub)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(on ? PC.teal : Color.white))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(on ? PC.teal : Color(hex: 0xD1D5DB), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func toggleMetric(_ m: ProdChartMetric) {
        metrics = [m]   // one indicator at a time
        selectedX = nil
    }

    private func chartData(_ s: ProdScreen) -> (lines: [ProdLine], domain: ClosedRange<Double>)? {
        let all = metrics.flatMap { s.series[$0] ?? [] }
        guard let lastDay = all.map({ $0.day }).max() else { return nil }
        let fromDay = period > 0 ? max(0, lastDay - period + 1) : 0   // no negative days before placement
        let colors: [UInt32] = [0x00A79D, 0xE67E22]
        var lines: [ProdLine] = []

        for (idx, metric) in metrics.enumerated() {
            let pts = (s.series[metric] ?? []).filter { $0.day >= fromDay }
            if pts.isEmpty { continue }
            let color = Color(hex: colors[min(idx, 1)])
            let right = idx > 0
            let label = chartLabel(metric)

            var factPts: [ProdXY] = []
            for (i, p) in pts.enumerated() {
                factPts.append(ProdXY(id: i, x: Double(p.day), y: p.fact, tip: buildTip(metric, p)))
            }
            lines.append(ProdLine(id: "f\(idx)", name: AL.f("prod_legend_fact", label), color: color,
                                  dash: [], width: 2.5, points: true, right: right, pts: factPts))

            var normPts: [ProdXY] = []
            for (i, p) in pts.enumerated() {
                if let n = p.norm, n > 0 { normPts.append(ProdXY(id: i, x: Double(p.day), y: n, tip: nil)) }
            }
            if !normPts.isEmpty {
                lines.append(ProdLine(id: "n\(idx)", name: AL.f("prod_legend_norm", label),
                                      color: idx == 0 ? Color(hex: 0x888888) : Color(hex: 0xC9A27A),
                                      dash: [10, 6], width: 1.8, points: false, right: right, pts: normPts))
            }

            if metrics.count == 1 {
                var hi: [ProdXY] = []
                var lo: [ProdXY] = []
                for (i, p) in pts.enumerated() {
                    if let v = p.warnMax { hi.append(ProdXY(id: i, x: Double(p.day), y: v, tip: nil)) }
                    if let v = p.warnMin { lo.append(ProdXY(id: i, x: Double(p.day), y: v, tip: nil)) }
                }
                if !hi.isEmpty {
                    lines.append(ProdLine(id: "h\(idx)", name: AL.t("prod_legend_band"), color: Color(hex: 0x9CCFCB),
                                          dash: [3, 4], width: 1.2, points: false, right: right, pts: hi))
                }
                if !lo.isEmpty {
                    lines.append(ProdLine(id: "l\(idx)", name: "", color: Color(hex: 0x9CCFCB),
                                          dash: [3, 4], width: 1.2, points: false, right: right, pts: lo))
                }
            }
        }
        if lines.isEmpty { return nil }
        let lo = Double(max(0, fromDay))
        var hi = Double(max(lastDay, 0))
        if hi <= lo { hi = lo + 1 }
        return (lines, lo...hi)
    }

    @ViewBuilder
    private var dynamicsTab: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ProdChartMetric.allCases, id: \.self) { m in
                        chip(chartLabel(m), on: metrics.contains(m)) { toggleMetric(m) }
                    }
                }
            }
            Text(AL.t("prod_chart_pick_hint"))
                .font(.system(size: 12)).foregroundColor(PC.sub).padding(.top, 6)

            HStack(spacing: 6) {
                chip(AL.t("chart_days_7"), on: period == 7) { period = 7; selectedX = nil }
                chip(AL.t("chart_days_15"), on: period == 15) { period = 15; selectedX = nil }
                chip(AL.t("chart_days_30"), on: period == 30) { period = 30; selectedX = nil }
                chip(AL.t("chart_days_all"), on: period == -1) { period = -1; selectedX = nil }
            }
            .padding(.top, 8)

            VStack(alignment: .leading, spacing: 6) {
                if let s = screen, let data = chartData(s) {
                    ProdLineChart(lines: data.lines, xDomain: data.domain, height: 320, selectedX: $selectedX)
                } else {
                    Text(AL.t("prod_chart_empty"))
                        .font(.system(size: 14)).foregroundColor(PC.sub)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 60)
                }
                Text(AL.t("prod_chart_tap_hint")).font(.system(size: 12)).foregroundColor(PC.sub)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(PC.stroke, lineWidth: 1))
            .padding(.top, 10)
        }
        .padding(.top, 10)
    }

    // MARK: compare tab

    private func numText(_ v: Double?, _ decimals: Int) -> String {
        guard let v else { return "\u{2014}" }
        return ProdCalc.fmt(v, decimals)
    }

    private func cmpLevel(_ diffPct: Double?, _ higherBetter: Bool?) -> ProdLevel {
        guard let diffPct, let higherBetter else { return .neutral }
        let improvement = higherBetter ? diffPct : -diffPct
        if improvement >= 0 { return .good }
        if improvement >= -3 { return .warn }
        return .bad
    }

    @ViewBuilder
    private var compareTab: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                tabLabel(AL.t("prod_cmp_prev"), on: cmpMode == 0) { cmpMode = 0 }
                tabLabel(AL.t("prod_cmp_now"), on: cmpMode == 1) { cmpMode = 1 }
            }
            .padding(.top, 10)

            if cmpMode == 0 { comparePrev } else { compareNow }
        }
    }

    private var allCards: [Flock] { activeCards + finishedCards }

    private func cmpHead(_ text: String, leading: Bool = false) -> some View {
        headCell(text, leading: leading)
    }

    @ViewBuilder
    private var comparePrev: some View {
        let all = allCards
        let current = all.first(where: { isSelected($0) })
        if let current {
            let currentStart = ProdCalc.parseMillis(current.deliveryDate)
            let prev = all
                .filter { sameHouse($0.house, current.house) && $0.flockNo != current.flockNo
                    && ProdCalc.parseMillis($0.deliveryDate) < currentStart }
                .sorted { ProdCalc.parseMillis($0.deliveryDate) > ProdCalc.parseMillis($1.deliveryDate) }
            if prev.isEmpty {
                Text(AL.t("prod_cmp_no_prev"))
                    .font(.system(size: 14)).foregroundColor(PC.sub)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity).padding(24)
            } else {
                let chosen = prev.first(where: { $0.flockNo == prevFlockNo }) ?? prev[0]
                VStack(alignment: .leading, spacing: 0) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(prev.enumerated()), id: \.offset) { _, p in
                                chip(AL.f("prod_cmp_prev_chip", p.flockNo, ProdCalc.shortDate(p.deliveryDate)),
                                     on: p.flockNo == chosen.flockNo) { prevFlockNo = p.flockNo }
                            }
                        }
                    }
                    .padding(.top, 10)
                    compareBody(current: current, old: chosen)
                }
            }
        }
    }

    private func compareBody(current: Flock, old: Flock) -> some View {
        let now = ProdCalc.snapshot(bundle.ctx(current), atDay: nil)
        let was = ProdCalc.snapshot(bundle.ctx(old), atDay: now.day)
        let weights: [CGFloat] = [1.7, 1, 1, 1.2]

        func row(_ name: String, _ nowV: Double?, _ wasV: Double?, _ decimals: Int,
                 _ asPercent: Bool, _ higherBetter: Bool?) -> some View {
            var diffText = "\u{2014}"
            var level = ProdLevel.neutral
            if let nowV, let wasV {
                var pct: Double?
                if wasV != 0 { pct = (nowV - wasV) * 100.0 / wasV }
                if asPercent {
                    diffText = pct.map { ProdCalc.signed($0, 0) + " %" } ?? "\u{2014}"
                } else {
                    diffText = ProdCalc.signed(nowV - wasV, decimals)
                }
                level = cmpLevel(pct, higherBetter)
            }
            return VStack(spacing: 0) {
                Rectangle().fill(PC.line).frame(height: 1)
                WeightedRow(weights: weights) {
                    Text(name).font(.system(size: 12)).foregroundColor(PC.ink)
                        .padding(.leading, 8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    Text(numText(nowV, decimals)).font(.system(size: 13)).foregroundColor(PC.ink)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Text(numText(wasV, decimals)).font(.system(size: 13)).foregroundColor(PC.sub)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Text(diffText).font(.system(size: 12, weight: .bold)).foregroundColor(PC.levelText(level))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(PC.levelFill(level))
                }
                .frame(minHeight: 40)
            }
        }

        return VStack(alignment: .leading, spacing: 0) {
            Text(AL.f("prod_cmp_title_prev", now.house, now.day, was.flockNo))
                .font(.system(size: 13, weight: .bold)).foregroundColor(PC.deep)
                .padding(.top, 12).padding(.bottom, 6)

            VStack(spacing: 0) {
                WeightedRow(weights: weights) {
                    cmpHead(AL.t("prod_col_metric"), leading: true)
                    cmpHead(AL.t("prod_cmp_col_now"))
                    cmpHead(AL.t("prod_cmp_col_was"))
                    cmpHead(AL.t("prod_col_diff"))
                }
                .frame(height: 32)
                .background(UnevenRoundedRectangle(topLeadingRadius: 12, topTrailingRadius: 12).fill(PC.head))

                row(AL.t("prod_m_weight"), now.weight.map { Double($0) }, was.weight.map { Double($0) }, 0, true, true)
                row(AL.t("prod_m_fcr"), now.fcr, was.fcr, 2, false, false)
                row(AL.t("prod_m_mortality"), now.mortality, was.mortality, 1, false, false)
                row(AL.t("prod_m_feed"), now.feedKg, was.feedKg, 2, true, nil)
                row(AL.t("prod_m_pef"), now.pef, was.pef, 0, false, true)
            }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(PC.stroke, lineWidth: 1))

            VStack(alignment: .leading, spacing: 8) {
                Text(AL.t("prod_cmp_chart_title"))
                    .font(.system(size: 13, weight: .bold)).foregroundColor(PC.ink)
                compareChart(now: now, was: was)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(PC.stroke, lineWidth: 1))
            .padding(.top, 10)
        }
    }

    private func compareLine(_ id: String, _ name: String, _ rows: [ProdRow], _ color: UInt32, dashed: Bool,
                             _ value: (ProdRow) -> Int) -> ProdLine? {
        var pts: [ProdXY] = []
        for (i, r) in rows.enumerated() where value(r) > 0 {
            pts.append(ProdXY(id: i, x: Double(r.day), y: Double(value(r)), tip: nil))
        }
        if pts.isEmpty { return nil }
        return ProdLine(id: id, name: name, color: Color(hex: color), dash: dashed ? [10, 6] : [],
                        width: dashed ? 1.8 : 2.5, points: !dashed, right: false, pts: pts)
    }

    private func compareLines(now: ProdCompareSnap, was: ProdCompareSnap) -> [ProdLine] {
        var lines: [ProdLine] = []
        if let l = compareLine("now", AL.t("prod_cmp_legend_now"), now.rows, 0x00A79D, dashed: false, { $0.factWeight }) {
            lines.append(l)
        }
        if let l = compareLine("was", AL.f("prod_cmp_legend_prev", was.flockNo), was.rows, 0x6B7280, dashed: false, { $0.factWeight }) {
            lines.append(l)
        }
        if let l = compareLine("norm", AL.t("prod_cmp_legend_norm"), now.rows, 0xB0B7BF, dashed: true, { $0.normWeight }) {
            lines.append(l)
        }
        return lines
    }

    @ViewBuilder
    private func compareChart(now: ProdCompareSnap, was: ProdCompareSnap) -> some View {
        let lines = compareLines(now: now, was: was)
        let days = lines.flatMap { $0.pts.map { $0.x } }
        if let lo = days.min(), let hi = days.max(), !lines.isEmpty {
            ProdLineChart(lines: lines, xDomain: lo...(hi > lo ? hi : lo + 1), height: 240, selectedX: $cmpSelectedX)
        }
    }

    @ViewBuilder
    private var compareNow: some View {
        let snaps: [ProdCompareSnap] = activeCards.map { ProdCalc.snapshot(bundle.ctx($0), atDay: nil) }
        if activeCards.isEmpty {
            Text(AL.t("prod_cmp_no_active"))
                .font(.system(size: 14)).foregroundColor(PC.sub)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).padding(24)
        } else {
            let sorted = snaps.sorted { (devPct($0) ?? -Double.infinity) > (devPct($1) ?? -Double.infinity) }
            VStack(alignment: .leading, spacing: 6) {
                WeightedRow(weights: [1.9, 0.9, 0.8, 0.8, 0.8]) {
                    Text(AL.t("prod_cmp_rank_house")).font(.system(size: 11)).foregroundColor(PC.sub)
                        .padding(.leading, 30)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(AL.t("prod_cmp_rank_weight")).font(.system(size: 11)).foregroundColor(PC.sub)
                        .frame(maxWidth: .infinity)
                    Text(AL.t("prod_m_fcr")).font(.system(size: 11)).foregroundColor(PC.sub)
                        .frame(maxWidth: .infinity)
                    Text(AL.t("prod_cmp_rank_mort")).font(.system(size: 11)).foregroundColor(PC.sub)
                        .frame(maxWidth: .infinity)
                    Text(AL.t("prod_m_pef")).font(.system(size: 11)).foregroundColor(PC.sub)
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 10)
                .padding(.top, 12)

                ForEach(Array(sorted.enumerated()), id: \.offset) { index, s in
                    rankRow(index, s)
                }

                Text(AL.t("prod_cmp_rank_hint"))
                    .font(.system(size: 12)).foregroundColor(PC.sub).padding(.top, 4).padding(.horizontal, 4)
            }
        }
    }

    private func devPct(_ s: ProdCompareSnap) -> Double? {
        guard let w = s.weight, let n = s.weightNorm, n > 0 else { return nil }
        return Double(w - n) * 100.0 / Double(n)
    }

    private func rankRow(_ index: Int, _ s: ProdCompareSnap) -> some View {
        let dev = devPct(s)
        var devColor = Color(hex: 0x9CA3AF)
        if let dev {
            if dev >= -5 { devColor = Color(hex: 0x2E7D32) } else if dev >= -10 { devColor = Color(hex: 0xB45309) } else { devColor = Color(hex: 0xC62828) }
        }
        return Button {
            if let f = bundle.flock(house: s.house, flockNo: s.flockNo) {
                select(f)
                tab = 0
            }
        } label: {
            HStack(spacing: 0) {
                Text(String(index + 1))
                    .font(.system(size: 11, weight: .bold)).foregroundColor(PC.deep)
                    .frame(width: 22, height: 22)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: 0xE3F6F3)))
                    .padding(.trailing, 8)
                WeightedRow(weights: [1.6, 0.9, 0.8, 0.8, 0.8]) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(AL.f("prod_cmp_rank_name", s.house, s.flockNo))
                            .font(.system(size: 13, weight: .bold)).foregroundColor(PC.ink).lineLimit(1)
                        Text(AL.f("prod_cmp_rank_day", s.day))
                            .font(.system(size: 11)).foregroundColor(PC.sub)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(dev.map { ProdCalc.signed($0, 0) + " %" } ?? "\u{2014}")
                        .font(.system(size: 13, weight: .bold)).foregroundColor(devColor)
                        .frame(maxWidth: .infinity)
                    Text(numText(s.fcr, 2)).font(.system(size: 13)).foregroundColor(PC.ink)
                        .frame(maxWidth: .infinity)
                    Text(s.mortality.map { ProdCalc.fmt($0, 1) + " %" } ?? "\u{2014}")
                        .font(.system(size: 13)).foregroundColor(PC.ink)
                        .frame(maxWidth: .infinity)
                    Text(numText(s.pef, 0)).font(.system(size: 13)).foregroundColor(PC.ink)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(PC.stroke, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
