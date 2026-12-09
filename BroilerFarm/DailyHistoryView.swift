import SwiftUI
import Charts

// MARK: - Daily history screen (Android: DailyHistoryActivity + DailyHistoryFiltersDialogFragment)

private enum HV {
    static let text = Color(hex: 0x1F2937)
    static let muted = Color(hex: 0x7A8A86)
    static let teal = Color(hex: 0x00A79D)
    static let tealDark = Color(hex: 0x0E7C6E)
    static let tealSoft = Color(hex: 0xE9F8F5)
    static let border = Color(hex: 0xC5D3CF)
    static let line = Color(hex: 0xDCE5E2)
    static let chipText = Color(hex: 0x4B5A57)
    static let chipLine = Color(hex: 0xD2DDDA)
    static let soft = Color(hex: 0xF0F4F3)
    static let softText = Color(hex: 0x5B6B67)
    static let blueGreen = Color(hex: 0x2EC4B6)
    static let grey = Color(hex: 0x5F5F5F)
}

private extension View {
    func hCard(radius: CGFloat = 12) -> some View {
        self
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color.white))
            .shadow(color: Color.black.opacity(0.12), radius: 3, x: 0, y: 1)
    }
}

/// Simple wrapping layout for chips.
private struct HFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? CGFloat.infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowH: CGFloat = 0
        var width: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > maxW {
                y += rowH + spacing
                x = 0
                rowH = 0
            }
            x += s.width + spacing
            rowH = max(rowH, s.height)
            width = max(width, x - spacing)
        }
        return CGSize(width: width, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX && x + s.width > bounds.maxX {
                y += rowH + spacing
                x = bounds.minX
                rowH = 0
            }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: s.width, height: s.height))
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
    }
}

// MARK: - Tooltip bubble (Android: view_hist_marker)

private struct HTipView: View {
    let tip: HTip

    private var line2Color: Color {
        switch tip.level {
        case 2: return Color(hex: 0xFF8A80)
        case 1: return Color(hex: 0xFFD166)
        default: return Color(hex: 0xA7F3D0)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(tip.title).font(.system(size: 12, weight: .bold)).foregroundColor(.white)
            Text(tip.line1).font(.system(size: 11)).foregroundColor(Color(hex: 0xCFD8DC))
            if let l2 = tip.line2, !l2.isEmpty {
                Text(l2).font(.system(size: 11, weight: .bold)).foregroundColor(line2Color)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(hex: 0x263238)))
        .fixedSize()
    }
}

// MARK: - Chart (Android: CombinedChart + HistoryChartRenderer)

private struct HChartBox: View {
    let content: HChartBody
    @State private var selX: Double?

    var body: some View {
        GeometryReader { g in
            chartView(width: g.size.width)
        }
        .frame(height: 300)
    }

    @ViewBuilder
    private func chartView(width: CGFloat) -> some View {
        switch content {
        case .empty:
            EmptyView()
        case .band(let d):
            bandChart(d)
        case .mortality(let d):
            mortalityChart(d, width)
        case .sold(let d):
            soldChart(d, width)
        case .compare(let d):
            compareChart(d)
        }
    }

    // MARK: axes

    private func ticks(_ xMin: Double, _ xMax: Double) -> [Double] {
        let first = (xMin + 0.5).rounded()
        let last = (xMax - 0.5).rounded()
        let count = max(1, Int(last - first) + 1)
        let step = max(1, Int((Double(count) / 7.0).rounded(.up)))
        var out: [Double] = []
        var v = first
        while v <= last {
            out.append(v)
            v += Double(step)
        }
        return out
    }

    private func xAxis(_ values: [Double]) -> some AxisContent {
        AxisMarks(values: values) { v in
            AxisValueLabel {
                if let d = v.as(Double.self) {
                    Text(String(Int(d.rounded()))).font(.system(size: 10)).foregroundStyle(HC.axis)
                }
            }
        }
    }

    private func yAxis(grid: Bool, values: [Double]? = nil) -> some AxisContent {
        AxisMarks(position: .leading, values: values ?? []) { v in
            AxisGridLine().foregroundStyle(grid ? HC.grid : Color.clear)
            AxisValueLabel {
                if let d = v.as(Double.self) {
                    Text(HF.num(d)).font(.system(size: 10)).foregroundStyle(HC.axis)
                }
            }
        }
    }

    private func autoYAxis(grid: Bool) -> some AxisContent {
        AxisMarks(position: .leading) { v in
            AxisGridLine().foregroundStyle(grid ? HC.grid : Color.clear)
            AxisValueLabel {
                if let d = v.as(Double.self) {
                    Text(HF.num(d)).font(.system(size: 10)).foregroundStyle(HC.axis)
                }
            }
        }
    }

    private func intTicks(_ top: Double) -> [Double] {
        let step = max(1.0, (top / 5.0).rounded(.up))
        var out: [Double] = []
        var v = 0.0
        while v <= top {
            out.append(v)
            v += step
        }
        return out
    }

    // MARK: band chart (one indicator with a norm band)

    private func bandChart(_ d: HBandData) -> some View {
        var picked: HBandPt? = nil
        if let s = selX {
            picked = d.pts.min(by: { abs(Double($0.p.day) - s) < abs(Double($1.p.day) - s) })
        }
        return Chart {
            if d.fillBand {
                ForEach(d.pts) { pt in
                    AreaMark(x: .value("day", Double(pt.p.day)),
                             yStart: .value("lo", pt.p.lo ?? 0),
                             yEnd: .value("hi", pt.p.hi ?? 0),
                             series: .value("s", "band"))
                        .foregroundStyle(HC.band)
                }
            }
            if d.hasTarget {
                ForEach(d.pts.filter { $0.p.target != nil }) { pt in
                    LineMark(x: .value("day", Double(pt.p.day)),
                             y: .value("target", pt.p.target ?? 0),
                             series: .value("s", "target"))
                        .foregroundStyle(HC.ok)
                        .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [8, 6]))
                }
            }
            ForEach(d.pts) { pt in
                LineMark(x: .value("day", Double(pt.p.day)),
                         y: .value("value", pt.p.value),
                         series: .value("s", "fact"))
                    .foregroundStyle(HC.teal)
                    .lineStyle(StrokeStyle(lineWidth: 2.2))
            }
            ForEach(d.pts) { pt in
                PointMark(x: .value("day", Double(pt.p.day)), y: .value("value", pt.p.value))
                    .foregroundStyle(HC.level(pt.p.level()))
                    .symbolSize(70)
            }
            if let p = picked {
                RuleMark(x: .value("day", Double(p.p.day)))
                    .foregroundStyle(HC.gray)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [6, 4]))
                    .annotation(position: .overlay, alignment: .top, spacing: 0,
                                overflowResolution: AnnotationOverflowResolution(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        HTipView(tip: p.tip)
                    }
            }
        }
        .chartXScale(domain: d.xMin...d.xMax)
        .chartYScale(domain: d.yMin...d.yMax)
        .chartXAxis { xAxis(ticks(d.xMin, d.xMax)) }
        .chartYAxis { autoYAxis(grid: !d.fillBand) }
        .chartXSelection(value: $selX)
    }

    // MARK: losses

    private func barWidth(_ width: CGFloat, _ xMin: Double, _ xMax: Double) -> CGFloat {
        let span = max(1.0, xMax - xMin)
        return max(2, (width - 44) / CGFloat(span) * 0.65)
    }

    private func mortalityChart(_ d: HMortData, _ width: CGFloat) -> some View {
        let bw = barWidth(width, d.xMin, d.xMax)
        var picked: HMortBar? = nil
        if let s = selX {
            picked = d.bars.min(by: { abs(Double($0.day) - s) < abs(Double($1.day) - s) })
        }
        return Chart {
            ForEach(d.bars) { b in
                BarMark(x: .value("day", Double(b.day)),
                        yStart: .value("from", 0.0),
                        yEnd: .value("dead", Double(b.dead)),
                        width: .fixed(bw))
                    .foregroundStyle(b.over ? HC.deadOver : HC.dead)
                BarMark(x: .value("day", Double(b.day)),
                        yStart: .value("from", Double(b.dead)),
                        yEnd: .value("culled", Double(b.dead + b.culled)),
                        width: .fixed(bw))
                    .foregroundStyle(b.over ? HC.culledOver : HC.culled)
            }
            ForEach(d.bars) { b in
                LineMark(x: .value("day", Double(b.day)),
                         y: .value("limit", b.limitCount),
                         series: .value("s", "limit"))
                    .interpolationMethod(.stepCenter)
                    .foregroundStyle(HC.warn)
                    .lineStyle(StrokeStyle(lineWidth: 1.8, dash: [8, 5]))
            }
            if let p = picked {
                RuleMark(x: .value("day", Double(p.day)))
                    .foregroundStyle(HC.gray)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [6, 4]))
                    .annotation(position: .overlay, alignment: .top, spacing: 0,
                                overflowResolution: AnnotationOverflowResolution(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        HTipView(tip: p.tip)
                    }
            }
        }
        .chartXScale(domain: d.xMin...d.xMax)
        .chartYScale(domain: 0...d.yMax)
        .chartXAxis { xAxis(ticks(d.xMin, d.xMax)) }
        .chartYAxis { yAxis(grid: true, values: intTicks(d.yMax)) }
        .chartXSelection(value: $selX)
    }

    private func soldChart(_ d: HSoldData, _ width: CGFloat) -> some View {
        let bw = barWidth(width, d.xMin, d.xMax)
        var picked: HSoldBar? = nil
        if let s = selX {
            picked = d.bars.min(by: { abs(Double($0.day) - s) < abs(Double($1.day) - s) })
        }
        return Chart {
            ForEach(d.bars) { b in
                BarMark(x: .value("day", Double(b.day)),
                        yStart: .value("from", 0.0),
                        yEnd: .value("sold", Double(b.count)),
                        width: .fixed(bw))
                    .foregroundStyle(HC.ok)
            }
            if let p = picked {
                RuleMark(x: .value("day", Double(p.day)))
                    .foregroundStyle(HC.gray)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [6, 4]))
                    .annotation(position: .overlay, alignment: .top, spacing: 0,
                                overflowResolution: AnnotationOverflowResolution(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        HTipView(tip: p.tip)
                    }
            }
        }
        .chartXScale(domain: d.xMin...d.xMax)
        .chartYScale(domain: 0...d.yMax)
        .chartXAxis { xAxis(ticks(d.xMin, d.xMax)) }
        .chartYAxis { autoYAxis(grid: true) }
        .chartXSelection(value: $selX)
    }

    // MARK: compare (two indicators, two axes)

    private func compareChart(_ d: HCmpData) -> some View {
        let left = d.series.first(where: { $0.slot == 0 })
        let right = d.series.first(where: { $0.slot == 1 })
        var pickedTip: HTip? = nil
        var pickedDay: Double? = nil
        if let s = selX {
            var best = Double.greatestFiniteMagnitude
            for series in d.series {
                for p in series.points {
                    let dist = abs(Double(p.day) - s)
                    if dist < best {
                        best = dist
                        pickedTip = p.tip
                        pickedDay = Double(p.day)
                    }
                }
            }
        }
        let tickValues: [Double] = [0, 0.25, 0.5, 0.75, 1]
        return Chart {
            ForEach(d.series) { s in
                ForEach(s.points.filter { $0.norm != nil }) { p in
                    LineMark(x: .value("day", Double(p.day)),
                             y: .value("norm", s.scaled(p.norm ?? 0)),
                             series: .value("s", "n" + String(s.id)))
                        .foregroundStyle(s.color.opacity(0.6))
                        .lineStyle(StrokeStyle(lineWidth: 1.2, dash: [8, 6]))
                }
                ForEach(s.points) { p in
                    LineMark(x: .value("day", Double(p.day)),
                             y: .value("value", s.scaled(p.value)),
                             series: .value("s", "v" + String(s.id)))
                        .foregroundStyle(s.color)
                        .lineStyle(StrokeStyle(lineWidth: 2.2))
                }
                ForEach(s.points) { p in
                    PointMark(x: .value("day", Double(p.day)), y: .value("value", s.scaled(p.value)))
                        .foregroundStyle(s.color)
                        .symbolSize(50)
                }
            }
            if let day = pickedDay, let tip = pickedTip {
                RuleMark(x: .value("day", day))
                    .foregroundStyle(HC.gray)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [6, 4]))
                    .annotation(position: .overlay, alignment: .top, spacing: 0,
                                overflowResolution: AnnotationOverflowResolution(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        HTipView(tip: tip)
                    }
            }
        }
        .chartXScale(domain: d.xMin...d.xMax)
        .chartYScale(domain: 0.0...1.0)
        .chartXAxis { xAxis(ticks(d.xMin, d.xMax)) }
        .chartYAxis {
            AxisMarks(position: .leading, values: left == nil ? [] : tickValues) { v in
                AxisGridLine().foregroundStyle(HC.grid)
                AxisValueLabel {
                    if let t = v.as(Double.self), let s = left {
                        Text(HF.num(s.real(t))).font(.system(size: 10)).foregroundStyle(HC.teal)
                    }
                }
            }
            AxisMarks(position: .trailing, values: right == nil ? [] : tickValues) { v in
                AxisValueLabel {
                    if let t = v.as(Double.self), let s = right {
                        Text(HF.num(s.real(t))).font(.system(size: 10)).foregroundStyle(HC.orange)
                    }
                }
            }
        }
        .chartXSelection(value: $selX)
    }
}

// MARK: - Table (Android: pinned header and totals, rows scroll)

private struct HHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct HTableView: View {
    let data: HTableData
    let availableWidth: CGFloat
    let height: CGFloat

    @State private var rowsHeight: CGFloat = 0

    private let headerH: CGFloat = 44
    private let rowH: CGFloat = 34

    var body: some View {
        let widths = HTable.widths(data, available: availableWidth)
        let total = widths.reduce(0, +)
        let footerH: CGFloat = data.footer == nil ? 0 : rowH
        let room = max(0, height - headerH - footerH - 6)
        // Short tables: the totals row sits right under the rows. Long tables: rows scroll, totals stay at the bottom.
        let bodyH = rowsHeight > 0 ? min(rowsHeight, room) : room
        ScrollView(.horizontal, showsIndicators: true) {
            VStack(spacing: 0) {
                headerRow(widths)
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(spacing: 0) {
                        ForEach(data.rows) { row in
                            rowView(row, widths)
                        }
                    }
                    .background(
                        GeometryReader { g in
                            Color.clear.preference(key: HHeightKey.self, value: g.size.height)
                        }
                    )
                }
                .frame(height: bodyH)
                footerRow(widths)
            }
            .frame(width: total, alignment: .top)
            .onPreferenceChange(HHeightKey.self) { rowsHeight = $0 }
        }
        .frame(height: height, alignment: .top)
        .clipped()
    }

    private func headerRow(_ widths: [CGFloat]) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(data.titles.enumerated()), id: \.offset) { index, title in
                Text(title)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(HV.tealDark)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 3)
                    .padding(.vertical, 4)
                    .frame(width: widths[index], height: headerH)
                    .background(Color(hex: 0xE6F3F1))
                    .overlay(Rectangle().stroke(Color(hex: 0xCFEAEA), lineWidth: 0.5))
            }
        }
    }

    private func rowView(_ row: HRow, _ widths: [CGFloat]) -> some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(row.cells.enumerated()), id: \.offset) { index, cell in
                Text(cell.text)
                    .font(.system(size: 13, weight: cell.bold ? .bold : .regular))
                    .foregroundColor(cell.fg)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 3)
                    .padding(.vertical, 8)
                    .frame(width: widths[index])
                    .frame(minHeight: rowH, maxHeight: .infinity)
                    .background(cell.bg)
                    .overlay(Rectangle().stroke(Color(hex: 0xE5EEEE), lineWidth: 0.5))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func footerRow(_ widths: [CGFloat]) -> some View {
        if let footer = data.footer {
            HStack(spacing: 0) {
                ForEach(Array(footer.enumerated()), id: \.offset) { index, text in
                    Text(text)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(HV.tealDark)
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 3)
                        .frame(width: widths[index], height: rowH)
                        .background(Color(hex: 0xE6F3F1))
                        .overlay(Rectangle().stroke(Color(hex: 0x9ED8D2), lineWidth: 0.5))
                }
            }
        }
    }
}

// MARK: - Filters

private struct HChip: View {
    let text: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: 12.5, weight: selected ? .bold : .regular))
                .foregroundColor(selected ? HV.tealDark : HV.chipText)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(selected ? HV.tealSoft : Color.white)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(selected ? HV.teal : HV.chipLine, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

private struct HSectionCaption: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10.5, weight: .bold))
            .tracking(0.5)
            .foregroundColor(HV.tealDark)
            .padding(.top, 14)
            .padding(.bottom, 5)
            .padding(.leading, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct HCloseButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text("\u{2715}")
                .font(.system(size: 13))
                .foregroundColor(Color(hex: 0x6B7A77))
                .frame(width: 28, height: 28)
                .background(Circle().fill(HV.soft))
        }
        .buttonStyle(.plain)
    }
}

private struct HDialogButton: View {
    let text: String
    let primary: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(primary ? .white : HV.softText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(primary ? HV.teal : HV.soft))
        }
        .buttonStyle(.plain)
    }
}

/// A rounded select field: a small caption, the chosen value and a chevron.
private struct HSelectBox: View {
    let caption: String
    let hint: String
    let value: String
    let items: [String]
    let onPick: (String) -> Void

    var body: some View {
        Menu {
            ForEach(items, id: \.self) { item in
                Button(item) { onPick(item) }
            }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(caption).font(.system(size: 10.5)).foregroundColor(HV.muted)
                HStack(spacing: 4) {
                    Text(value.isEmpty ? hint : value)
                        .font(.system(size: 15, weight: value.isEmpty ? .regular : .bold))
                        .foregroundColor(value.isEmpty ? Color(hex: 0x9AA8A5) : HV.text)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text("\u{25BE}").font(.system(size: 13)).foregroundColor(HV.teal)
                }
            }
            .padding(.leading, 11)
            .padding(.trailing, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(HV.border, lineWidth: 1.3))
        }
        .disabled(items.isEmpty)
    }
}

private enum HPeriod { case all, d7, d30, custom }

private enum HPeriodMath {
    /// The last `days` days up to and including today.
    static func preset(_ days: Int) -> (from: Int, to: Int) {
        let today = FO.todayStart()
        let start = ProdCalc.addDays(today, -(days - 1))
        return (from: start, to: HF.endOfDay(today))
    }

    static func sameDay(_ a: Int, _ b: Int) -> Bool {
        FO.dayStart(a) == FO.dayStart(b)
    }

    static func detect(_ from: Int?, _ to: Int?) -> HPeriod {
        guard let from, let to else { return .all }
        let week = preset(7)
        if sameDay(from, week.from) && sameDay(to, week.to) { return .d7 }
        let month = preset(30)
        if sameDay(from, month.from) && sameDay(to, month.to) { return .d30 }
        return .custom
    }
}

private struct HRangeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var from: Date
    @State private var to: Date
    let onPick: (Int, Int) -> Void

    init(initialFrom: Int?, initialTo: Int?, onPick: @escaping (Int, Int) -> Void) {
        let now = Date()
        _from = State(initialValue: initialFrom.map { ProdCalc.date($0) } ?? now)
        _to = State(initialValue: initialTo.map { ProdCalc.date($0) } ?? now)
        self.onPick = onPick
    }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text(AL.t("filt_period_custom"))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(HV.text)
                Spacer()
                HCloseButton { dismiss() }
            }
            DatePicker(AL.t("date_from"), selection: $from, displayedComponents: .date)
                .font(.system(size: 15))
            DatePicker(AL.t("date_to"), selection: $to, displayedComponents: .date)
                .font(.system(size: 15))
            HStack(spacing: 8) {
                HDialogButton(text: AL.t("cancel"), primary: false) { dismiss() }
                HDialogButton(text: AL.t("ok"), primary: true) {
                    onPick(DLDay.millis(from), HF.endOfDay(DLDay.millis(to)))
                    dismiss()
                }
            }
            .padding(.top, 6)
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Color.white.ignoresSafeArea())
        .presentationDetents([.height(300)])
    }
}

/// Column picker: quick sets as buttons, columns as toggle chips grouped by topic.
private struct HColumnsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var working: Set<HCol>
    let onOK: (Set<HCol>) -> Void

    init(initial: Set<HCol>, onOK: @escaping (Set<HCol>) -> Void) {
        _working = State(initialValue: initial)
        self.onOK = onOK
    }

    private struct Group: Identifiable {
        let id: String
        let cols: [HCol]
    }

    private var groups: [Group] {
        [
            Group(id: "columns_group_general", cols: [.date, .day, .me]),
            Group(id: "columns_group_birds", cols: [.chicks, .dead, .culled, .sold, .mortality]),
            Group(id: "columns_group_resources", cols: [.water, .feed]),
            Group(id: "columns_group_climate", cols: [.avgTemp, .avgHumidity, .avgCo2]),
            Group(id: "columns_group_other", cols: [.diagnosis, .medicineName, .medicineUsed])
        ]
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(AL.t("table_columns"))
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(HV.text)
                    Text(HF.f("filt_columns_count", working.count, HCol.allCases.count))
                        .font(.system(size: 12))
                        .foregroundColor(HV.muted)
                }
                Spacer()
                HCloseButton { dismiss() }
            }

            HStack(spacing: 6) {
                HChip(text: AL.t("columns_preset_basic"), selected: false) { working = HCol.defaults }
                HChip(text: AL.t("columns_preset_climate"), selected: false) { working = HCol.climatePreset }
                HChip(text: AL.t("all"), selected: false) { working = Set(HCol.allCases) }
                Spacer(minLength: 0)
            }
            .padding(.top, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(groups) { group in
                        HSectionCaption(text: AL.t(group.id))
                        HFlow(spacing: 6) {
                            ForEach(group.cols, id: \.self) { column in
                                let on = working.contains(column)
                                HChip(text: (on ? "\u{2713} " : "") + HF.title(column), selected: on) {
                                    if on { working.remove(column) } else { working.insert(column) }
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 8) {
                HDialogButton(text: AL.t("cancel"), primary: false) { dismiss() }
                    .frame(maxWidth: .infinity)
                HDialogButton(text: AL.t("ok"), primary: true) {
                    // Keep the table columns in a stable order regardless of tick order.
                    onOK(working.isEmpty ? HCol.defaults : working)
                    dismiss()
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.top, 14)
        }
        .padding(16)
        .background(Color.white.ignoresSafeArea())
        .presentationDetents([.large])
    }
}

private struct HFiltersSheet: View {
    @Environment(\.dismiss) private var dismiss

    let houses: [String]
    let flocksFor: (String) -> [Int]
    let onApply: (HFilter) -> Void

    @State private var house: String
    @State private var flock: Int?
    @State private var flockItems: [Int]
    @State private var shift: HShift
    @State private var from: Int?
    @State private var to: Int?
    @State private var columns: Set<HCol>
    @State private var showColumns = false
    @State private var showRange = false

    init(initial: HFilter, houses: [String], flocksFor: @escaping (String) -> [Int], onApply: @escaping (HFilter) -> Void) {
        self.houses = houses
        self.flocksFor = flocksFor
        self.onApply = onApply
        _house = State(initialValue: initial.house)
        _flock = State(initialValue: initial.flockNo)
        _flockItems = State(initialValue: initial.house.isEmpty ? [] : flocksFor(initial.house))
        _shift = State(initialValue: initial.shift)
        _from = State(initialValue: initial.from)
        _to = State(initialValue: initial.to)
        _columns = State(initialValue: initial.columns)
    }

    private var period: HPeriod { HPeriodMath.detect(from, to) }

    private var customLabel: String {
        if period == .custom, let f = from, let t = to {
            return HF.f("date_range", ProdCalc.dmy(f), ProdCalc.dmy(t))
        }
        return AL.t("filt_period_custom")
    }

    private func setPreset(_ days: Int) {
        let r = HPeriodMath.preset(days)
        from = r.from
        to = r.to
    }

    private func reset() {
        house = ""
        flock = nil
        flockItems = []
        shift = .all
        from = nil
        to = nil
        columns = HCol.defaults
    }

    private func shiftSegment(_ value: HShift, _ label: String) -> some View {
        let on = shift == value
        return Button(action: { shift = value }) {
            Text(label)
                .font(.system(size: 13, weight: on ? .bold : .regular))
                .foregroundColor(on ? HV.tealDark : HV.softText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(on ? Color.white : Color.clear)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(on ? HV.line : Color.clear, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(AL.t("filters_daily_history"))
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(HV.text)
                    Spacer()
                    HCloseButton { dismiss() }
                }

                HStack(spacing: 8) {
                    HSelectBox(caption: AL.t("house_no").trimmingCharacters(in: .whitespacesAndNewlines),
                               hint: AL.t("select_house"),
                               value: house,
                               items: houses) { picked in
                        house = picked
                        flock = nil
                        flockItems = flocksFor(picked)
                    }
                    HSelectBox(caption: AL.t("flock_no").trimmingCharacters(in: .whitespacesAndNewlines),
                               hint: AL.t("select_flock"),
                               value: flock.map { String($0) } ?? "",
                               items: flockItems.map { String($0) }) { picked in
                        flock = Int(picked)
                    }
                }
                .padding(.top, 14)

                HSectionCaption(text: AL.t("shift"))
                HStack(spacing: 0) {
                    shiftSegment(.all, AL.t("all"))
                    shiftSegment(.morning, AL.t("morning"))
                    shiftSegment(.evening, AL.t("evening"))
                }
                .padding(3)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0xEEF3F2)))

                HSectionCaption(text: AL.t("date"))
                HFlow(spacing: 6) {
                    HChip(text: AL.t("filt_period_all"), selected: period == .all) {
                        from = nil
                        to = nil
                    }
                    HChip(text: AL.t("filt_period_7"), selected: period == .d7) { setPreset(7) }
                    HChip(text: AL.t("filt_period_30"), selected: period == .d30) { setPreset(30) }
                    HChip(text: customLabel, selected: period == .custom) { showRange = true }
                }

                HSectionCaption(text: AL.t("table"))
                Button(action: { showColumns = true }) {
                    HStack(spacing: 10) {
                        Text("\u{25A6}")
                            .font(.system(size: 15))
                            .foregroundColor(HV.tealDark)
                            .frame(width: 34, height: 34)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(hex: 0xE3F5F2)))
                        VStack(alignment: .leading, spacing: 0) {
                            Text(AL.t("table_columns"))
                                .font(.system(size: 14.5))
                                .foregroundColor(HV.text)
                            Text(HF.f("filt_columns_count", columns.count, HCol.allCases.count))
                                .font(.system(size: 12))
                                .foregroundColor(HV.muted)
                        }
                        Spacer(minLength: 0)
                        Text("\u{203A}").font(.system(size: 20)).foregroundColor(Color(hex: 0x9FB0AB))
                    }
                    .padding(.leading, 10)
                    .padding(.trailing, 12)
                    .padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(HV.line, lineWidth: 1))
                }
                .buttonStyle(.plain)

                HStack(spacing: 8) {
                    HDialogButton(text: AL.t("reset"), primary: false) { reset() }
                        .frame(width: 110)
                    HDialogButton(text: AL.t("apply"), primary: true) {
                        onApply(HFilter(house: house.trimmingCharacters(in: .whitespaces), flockNo: flock,
                                        shift: shift, from: from, to: to, columns: columns))
                        dismiss()
                    }
                    .frame(maxWidth: .infinity)
                    .layoutPriority(1)
                }
                .padding(.top, 18)
            }
            .padding(16)
        }
        .background(Color.white.ignoresSafeArea())
        .presentationDetents([.large])
        .sheet(isPresented: $showColumns) {
            HColumnsSheet(initial: columns) { columns = $0 }
        }
        .sheet(isPresented: $showRange) {
            HRangeSheet(initialFrom: from, initialTo: to) { f, t in
                from = f
                to = t
            }
        }
    }
}

// MARK: - Compare dialog

private struct HCompareSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: [HMetric]
    let onShow: ([HMetric]) -> Void

    init(initial: [HMetric], onShow: @escaping ([HMetric]) -> Void) {
        _chosen = State(initialValue: initial)
        self.onShow = onShow
    }

    private func tap(_ m: HMetric) {
        if chosen.contains(m) {
            if chosen.count > 1 { chosen.removeAll(where: { $0 == m }) }
        } else {
            if chosen.count >= 2 { chosen.removeFirst() }
            chosen.append(m)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(AL.t("hist_compare_title"))
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(HV.text)
            Text(AL.t("hist_compare_hint"))
                .font(.system(size: 13))
                .foregroundColor(HV.softText)
                .padding(.top, 6)
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(HMetric.allCases, id: \.self) { m in
                        let on = chosen.contains(m)
                        Button(action: { tap(m) }) {
                            Text((on ? "\u{2713}  " : "") + m.label)
                                .font(.system(size: 15))
                                .foregroundColor(on ? HV.tealDark : HV.text)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 11)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(on ? Color(hex: 0xE9F8F5) : Color.white))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(on ? Color(hex: 0x00A79D) : Color(hex: 0xDCE5E2), lineWidth: on ? 2 : 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 8)
            }
            HStack(spacing: 8) {
                HDialogButton(text: AL.t("cancel"), primary: false) { dismiss() }
                HDialogButton(text: AL.t("hist_compare_show"), primary: true) {
                    onShow(chosen)
                    dismiss()
                }
            }
            .padding(.top, 12)
        }
        .padding(16)
        .background(Color.white.ignoresSafeArea())
        .presentationDetents([.large])
    }
}

// MARK: - Screen

struct DailyHistoryView: View {
    @EnvironmentObject private var store: FarmStore
    @Environment(\.dismiss) private var dismiss

    @State private var bundle = ProdBundle()
    @State private var filter: HFilter
    @State private var chartMode = false
    @State private var selected: [HMetric] = [.temp]
    @State private var model = HModel()
    @State private var chartVersion = 0
    @State private var showFilters = false
    @State private var showHelp = false
    @State private var showEditor = false
    @State private var showCompare = false
    @State private var toastMessage: String?

    init(house: String, flockNo: Int?) {
        _filter = State(initialValue: HFilter(house: house, flockNo: flockNo))
    }

    private var isPremium: Bool {
        guard let w = store.workspace else { return false }
        return w.plan.uppercased().contains("PREMIUM")
    }

    private var overview: FOData { FOData(prod: bundle) }

    private func rebuild() {
        model = HModelBuilder.build(bundle: bundle, filter: filter, selected: selected)
        chartVersion += 1
    }

    @MainActor
    private func load() async {
        bundle = await ProdBundle.load(store.api)
        rebuild()
    }

    private func flockList(_ house: String) -> [Int] {
        overview.flockNumbers(house: house).sorted(by: >)
    }

    private func pick(_ metric: HMetric) {
        selected = [metric]
    }

    // MARK: body

    var body: some View {
        VStack(spacing: 0) {
            topBar
            statusRow
            houseFlockRow
            if let s = model.summary { summaryCard(s) }
            modeBar
            if chartMode { chartPanel } else { tablePanel }
        }
        .background(AT.screenBg.ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toast($toastMessage)
        .task { await load() }
        .onChange(of: filter) { _, _ in rebuild() }
        .onChange(of: selected) { _, _ in rebuild() }
        .sheet(isPresented: $showFilters) {
            HFiltersSheet(initial: filter, houses: overview.houses, flocksFor: { flockList($0) }) { filter = $0 }
        }
        .sheet(isPresented: $showCompare) {
            HCompareSheet(initial: selected) { picked in
                selected = HMetric.allCases.filter { picked.contains($0) }
            }
        }
        .sheet(isPresented: $showEditor) {
            NormEditorView(crossName: model.flock?.cross ?? "", profiles: bundle.profiles, canEdit: isPremium) {
                Task { await load() }
            }
        }
        .alert(AL.t("daily_history_help_title").trimmingCharacters(in: .whitespacesAndNewlines), isPresented: $showHelp) {
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(AL.t("daily_history_help_text").trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    // MARK: header

    private var topBar: some View {
        HStack(spacing: 0) {
            Button(action: { dismiss() }) {
                AIcon(name: "ic_back", size: 28).frame(width: 48, height: 48)
            }
            Text(AL.t("view_daily_history").trimmingCharacters(in: .whitespacesAndNewlines))
                .font(.system(size: 26, weight: .bold))
                .foregroundColor(HV.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity)
            Button(action: { showHelp = true }) {
                AIcon(name: "ic_question", size: 38).frame(width: 48, height: 48)
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    private var statusParts: (dot: Color, text: String, color: Color) {
        switch model.status {
        case .finished:
            return (Color(hex: 0x9B1846), AL.t("status_finished").trimmingCharacters(in: .whitespacesAndNewlines), Color(hex: 0xC62828))
        case .inProduction:
            return (Color(hex: 0x4CAF50), AL.t("in_production").trimmingCharacters(in: .whitespacesAndNewlines), Color(hex: 0x2E7D32))
        case .unknown:
            return (Color(hex: 0xAAAAAA), AL.t("not_selected_yet").trimmingCharacters(in: .whitespacesAndNewlines), Color(hex: 0x5F6368))
        }
    }

    private func outlineChip<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0xF9F9F9)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0x31C8C3), lineWidth: 1))
    }

    private var statusRow: some View {
        let s = statusParts
        return HStack(spacing: 8) {
            outlineChip {
                HStack(spacing: 8) {
                    Circle().fill(s.dot).frame(width: 10, height: 10).padding(.leading, 6)
                    Text(s.text)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(s.color)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: 48, maxHeight: 48, alignment: .leading)
            }
            Button(action: { showFilters = true }) {
                outlineChip {
                    Text(AL.t("filters").trimmingCharacters(in: .whitespacesAndNewlines))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(Color(hex: 0x3A3A3A))
                        .padding(.horizontal, 16)
                        .frame(minWidth: 110, minHeight: 48, maxHeight: 48)
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 6)
        .padding(.bottom, 10)
    }

    private var houseFlockRow: some View {
        HStack {
            Text(filter.house.isEmpty ? AL.t("house_dash_value") : HF.f("house_value", filter.house))
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(Color(hex: 0x3B3B3B))
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(filter.flockNo == nil ? AL.t("flock_dash_value") : HF.f("flock_value", filter.flockNo ?? 0))
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(Color(hex: 0x3B3B3B))
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    // MARK: summary of a finished flock

    private func summaryLine(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 8) {
            AIcon(name: icon, size: 20)
            Text(text)
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(Color(hex: 0x333333))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private func summaryCard(_ s: HSummary) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                AIcon(name: "ic_total", size: 22)
                    .frame(width: 44, height: 44)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0xEEF9F7)))
                Text(s.title)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(Color(hex: 0x222222))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Rectangle().fill(Color.black.opacity(0.08)).frame(height: 1).padding(.top, 14).padding(.bottom, 12)
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 10) {
                    summaryLine("ic_dead", s.dead)
                    summaryLine("ic_culled", s.culled)
                    summaryLine("ic_mortality", s.mortality)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Rectangle().fill(Color.black.opacity(0.08)).frame(width: 1).padding(.horizontal, 12)
                VStack(alignment: .leading, spacing: 10) {
                    summaryLine("ic_feed", s.feed)
                    summaryLine("ic_water", s.water)
                    summaryLine("ic_scale", s.fcr)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0xF2F2F2)))
        .shadow(color: Color.black.opacity(0.12), radius: 2, x: 0, y: 1)
        .padding(.horizontal, 6)
        .padding(.bottom, 12)
    }

    // MARK: mode bar

    private func modeButton(_ icon: String, _ title: String, tint: Color, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                AIcon(name: icon, size: 18, tint: tint)
                Text(title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(tint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 58, maxHeight: 58)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(active ? Color(hex: 0xEEF9F7) : Color.white))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(active ? Color(hex: 0x35C7BC) : Color(hex: 0xD8D8D8), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var modeBar: some View {
        HStack(spacing: 6) {
            modeButton("ic_table", AL.t("mode_table"), tint: HV.grey, active: !chartMode) { chartMode = false }
            modeButton("ic_chart", AL.t("mode_chart"), tint: HV.blueGreen, active: chartMode) { chartMode = true }
            modeButton("ic_target", AL.t("norms"), tint: HV.grey, active: false) { showEditor = true }
        }
        .padding(.horizontal, 6)
        .padding(.bottom, 12)
    }

    // MARK: table

    private var tablePanel: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(AL.t("table_swipe_hint"))
                .font(.system(size: 12))
                .foregroundColor(Color(hex: 0x5F6368))
                .padding(.horizontal, 6)
            GeometryReader { g in
                HTableView(data: model.table, availableWidth: g.size.width - 24, height: g.size.height)
            }
        }
        .padding(.horizontal, 6)
        .padding(.bottom, 6)
        .frame(maxHeight: .infinity)
    }

    // MARK: chart

    private func seriesChip(_ m: HMetric) -> some View {
        let on = selected.contains(m)
        return Button(action: { pick(m) }) {
            HStack(spacing: 6) {
                AIcon(name: m.icon, size: 22)
                Text(m.label)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(on ? HV.tealDark : HV.grey)
                    .lineLimit(1)
            }
            .padding(.leading, 10)
            .padding(.trailing, 14)
            .frame(height: 40)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(on ? Color(hex: 0xEEF9F7) : Color.white))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(on ? Color(hex: 0x35C7BC) : Color(hex: 0xD8D8D8), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func pillView(_ p: HPill) -> some View {
        let colors: (bg: Color, fg: Color)
        switch p.level {
        case 2: colors = (Color(hex: 0xFDECEA), Color(hex: 0xC62828))
        case 1: colors = (Color(hex: 0xFFF3D1), Color(hex: 0x8A6A10))
        default: colors = (Color(hex: 0xE4F6EA), Color(hex: 0x12803A))
        }
        return Text(p.text)
            .font(.system(size: 11, weight: .bold))
            .foregroundColor(colors.fg)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(colors.bg))
    }

    private func legendItem(_ item: HLegendItem) -> some View {
        HStack(spacing: 5) {
            if item.kind == 2 {
                RoundedRectangle(cornerRadius: 2).fill(item.color).frame(width: 14, height: 3)
            } else if item.kind == 0 {
                Circle().fill(item.color).frame(width: 9, height: 9)
            } else {
                RoundedRectangle(cornerRadius: 2).fill(item.color).frame(width: 9, height: 9)
            }
            Text(item.text).font(.system(size: 11)).foregroundColor(HV.softText).lineLimit(1)
        }
    }

    private func tileView(_ t: HTile) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(t.label).font(.system(size: 11)).foregroundColor(HV.muted).lineLimit(2)
            Text(t.value).font(.system(size: 15, weight: .bold)).foregroundColor(HV.text).lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0xF4F7F6)))
    }

    private func chartHeader(_ h: HHeader) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(h.title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(HV.text)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(action: { showCompare = true }) {
                    Text(AL.t("hist_compare"))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(HV.tealDark)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(hex: 0xE3F5F2)))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(HV.teal, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                if let big = h.big {
                    Text(big)
                        .font(.system(size: h.bigSize, weight: .bold))
                        .foregroundColor(HV.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Text(h.sub)
                    .font(.system(size: 12))
                    .foregroundColor(HV.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let pill = h.pill { pillView(pill) }
            }
        }
        .padding(.top, 14)
    }

    private func alertCard(_ text: String, level: HAlertLevel, good: Bool) -> some View {
        let colors: (bg: Color, bar: Color)
        if good { colors = (Color(hex: 0xEAF7EF), Color(hex: 0x16A34A)) }
        else if level == .danger { colors = (Color(hex: 0xFDF0EE), Color(hex: 0xD32F2F)) }
        else if level == .warning { colors = (Color(hex: 0xFFF8E5), Color(hex: 0xE6A100)) }
        else { colors = (Color(hex: 0xEEF3F5), Color(hex: 0x7A8A86)) }
        return HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(colors.bar).frame(width: 4).frame(maxHeight: .infinity)
            Text(text)
                .font(.system(size: 13.5))
                .foregroundColor(HV.text)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(colors.bg))
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(HMetric.allCases, id: \.self) { m in seriesChip(m) }
                }
            }

            if model.chart.hasData {
                chartHeader(model.chart.header)
                HChartBox(content: model.chart.body)
                    .id(chartVersion)
                    .padding(.top, 8)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(model.chart.header.legend) { item in legendItem(item) }
                    }
                }
                .padding(.top, 6)
                if !model.chart.header.tiles.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(Array(model.chart.header.tiles.enumerated()), id: \.offset) { _, t in tileView(t) }
                    }
                    .padding(.top, 10)
                }
            } else if case .empty(let text) = model.chart.body, !text.isEmpty {
                Text(text)
                    .font(.system(size: 14))
                    .foregroundColor(HV.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
            }

            Text(AL.t("alerts_title"))
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(Color(hex: 0x333333))
                .padding(.top, 12)
            VStack(spacing: 8) {
                if model.alerts.isEmpty {
                    alertCard(AL.t("alerts_empty"), level: .info, good: true)
                } else {
                    ForEach(Array(model.alerts.prefix(8))) { a in
                        alertCard(a.message, level: a.level, good: false)
                    }
                }
            }
            .padding(.top, 8)
        }
        .padding(12)
        .hCard()
    }

    private var chartPanel: some View {
        ScrollView {
            chartCard
                .padding(.horizontal, 6)
                .padding(.bottom, 20)
        }
    }
}
