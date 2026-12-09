import UIKit

// MARK: - Palette (Android: ReportPdfGenerator colours)

enum RPal {
    static func rgb(_ r: Int, _ g: Int, _ b: Int) -> UIColor {
        UIColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
    }

    static let teal = rgb(55, 185, 170)
    static let tealLight = rgb(226, 248, 245)
    static let dark = rgb(35, 35, 40)
    static let gray = rgb(105, 105, 112)
    static let lightGray = rgb(245, 245, 247)
    static let border = rgb(220, 220, 225)
    static let red = rgb(190, 45, 45)
    static let warningBg = rgb(255, 243, 205)
    static let dangerBg = rgb(255, 220, 220)
    static let okBg = rgb(226, 244, 234)
    static let headerBg = rgb(226, 238, 237)
    static let statusGreen = rgb(46, 158, 107)
    static let statusAmber = rgb(224, 154, 0)
    static let statusRed = rgb(200, 55, 55)
    static let statusGray = rgb(160, 160, 166)
    static let blue = rgb(80, 130, 210)
}

enum RInd { case ok, warn, bad, na, info }

struct PCell {
    var text: String
    var bold = false
    var color: UIColor = RPal.dark
    var bg: UIColor? = nil
    var align: NSTextAlignment = .left
    var indent: CGFloat = 0
    var dot: RInd? = nil

    init(_ text: String) { self.text = text }
}

struct PStyle {
    var font: CGFloat = 9
    var padL: CGFloat = 2
    var padR: CGFloat = 2
    var padT: CGFloat = 2
    var padB: CGFloat = 2
    var mult: CGFloat = 1
    var middle = false
    var blank = "-"

    static let key: PStyle = {
        var s = PStyle()
        s.font = 9.5
        s.padL = 6
        s.padR = 6
        s.padT = 2.5
        s.padB = 2.5
        s.mult = 1.1
        s.middle = true
        s.blank = " "
        return s
    }()
}

// MARK: - Page writer (A4, margins 32 / 36 / 32 / 36 like the Android report)

final class PDFWriter {
    static let pageW: CGFloat = 595
    static let pageH: CGFloat = 842
    static let mTop: CGFloat = 32
    static let mSide: CGFloat = 36
    static let mBottom: CGFloat = 32
    static let contentW: CGFloat = 523

    let ctx: UIGraphicsPDFRendererContext
    let total: Int?
    var y: CGFloat = PDFWriter.mTop
    var pageNo = 0

    init(ctx: UIGraphicsPDFRendererContext, total: Int?) {
        self.ctx = ctx
        self.total = total
        newPage()
    }

    var cg: CGContext { ctx.cgContext }
    var limit: CGFloat { PDFWriter.pageH - PDFWriter.mBottom }
    var x0: CGFloat { PDFWriter.mSide }

    func newPage() {
        ctx.beginPage()
        pageNo += 1
        y = PDFWriter.mTop
        if let total {
            let font = UIFont.systemFont(ofSize: 9)
            let label = "\(pageNo) / \(total)"
            textAt(label, x: PDFWriter.pageW / 2, baseline: PDFWriter.pageH - 18 + font.descender,
                   font: font, color: RPal.gray, align: .center)
        }
    }

    /// Starts a new page when `h` does not fit (never when the page is still empty).
    func ensure(_ h: CGFloat) {
        if y + h > limit && y > PDFWriter.mTop + 0.5 { newPage() }
    }

    // MARK: drawing primitives

    func fill(_ r: CGRect, _ c: UIColor) {
        cg.setFillColor(c.cgColor)
        cg.fill(r)
    }

    func strokeRect(_ r: CGRect, _ c: UIColor, _ lw: CGFloat) {
        cg.setStrokeColor(c.cgColor)
        cg.setLineWidth(lw)
        cg.stroke(r)
    }

    func line(_ a: CGPoint, _ b: CGPoint, _ c: UIColor, _ lw: CGFloat) {
        cg.setStrokeColor(c.cgColor)
        cg.setLineWidth(lw)
        cg.move(to: a)
        cg.addLine(to: b)
        cg.strokePath()
    }

    func dot(_ status: RInd, center: CGPoint) {
        let color: UIColor
        switch status {
        case .ok: color = RPal.statusGreen
        case .warn: color = RPal.statusAmber
        case .bad: color = RPal.statusRed
        default: color = RPal.statusGray
        }
        if status == .na {
            cg.setStrokeColor(color.cgColor)
            cg.setLineWidth(1.15)
            let r: CGFloat = 3.9
            cg.strokeEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        } else {
            cg.setFillColor(color.cgColor)
            let r: CGFloat = 4.35
            cg.fillEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        }
    }

    // MARK: text

    static func attrs(_ font: UIFont, _ color: UIColor, _ align: NSTextAlignment, _ mult: CGFloat) -> [NSAttributedString.Key: Any] {
        let p = NSMutableParagraphStyle()
        p.alignment = align
        p.lineBreakMode = .byWordWrapping
        if mult != 1 { p.lineHeightMultiple = mult }
        return [.font: font, .foregroundColor: color, .paragraphStyle: p]
    }

    func textHeight(_ s: String, font: UIFont, width: CGFloat, mult: CGFloat = 1) -> CGFloat {
        if width <= 1 { return 0 }
        let r = (s as NSString).boundingRect(
            with: CGSize(width: width, height: CGFloat.greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: PDFWriter.attrs(font, RPal.dark, .left, mult), context: nil)
        return ceil(r.height)
    }

    static func textWidth(_ s: String, font: UIFont) -> CGFloat {
        (s as NSString).size(withAttributes: [.font: font]).width
    }

    func drawText(_ s: String, rect: CGRect, font: UIFont, color: UIColor,
                  align: NSTextAlignment = .left, mult: CGFloat = 1) {
        (s as NSString).draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading],
                             attributes: PDFWriter.attrs(font, color, align, mult), context: nil)
    }

    /// Single line positioned by its baseline (used by the charts, like Canvas.drawText).
    func textAt(_ s: String, x: CGFloat, baseline: CGFloat, font: UIFont, color: UIColor, align: NSTextAlignment) {
        let width = PDFWriter.textWidth(s, font: font)
        var px = x
        if align == .center { px -= width / 2 }
        if align == .right { px -= width }
        (s as NSString).draw(at: CGPoint(x: px, y: baseline - font.ascender),
                             withAttributes: [.font: font, .foregroundColor: color])
    }

    // MARK: blocks

    func paragraph(_ s: String, font: UIFont, color: UIColor, marginTop: CGFloat = 0, marginBottom: CGFloat = 0) {
        let h = textHeight(s, font: font, width: PDFWriter.contentW)
        ensure(marginTop + h)
        y += marginTop
        drawText(s, rect: CGRect(x: x0, y: y, width: PDFWriter.contentW, height: h), font: font, color: color)
        y += h + marginBottom
    }

    /// Teal bar with white 13pt bold text.
    func section(_ title: String) {
        let font = UIFont.systemFont(ofSize: 13, weight: .bold)
        let inner = PDFWriter.contentW - 12
        let h = textHeight(title, font: font, width: inner) + 12
        ensure(10 + h + 6 + 40)
        y += 10
        fill(CGRect(x: x0, y: y, width: PDFWriter.contentW, height: h), RPal.teal)
        drawText(title, rect: CGRect(x: x0 + 6, y: y + 6, width: inner, height: h - 12), font: font, color: .white)
        y += h + 6
    }

    func subsection(_ title: String) {
        let font = UIFont.systemFont(ofSize: 11, weight: .bold)
        let h = textHeight(title, font: font, width: PDFWriter.contentW)
        ensure(8 + h + 4 + 40)
        y += 8
        drawText(title, rect: CGRect(x: x0, y: y, width: PDFWriter.contentW, height: h), font: font, color: RPal.dark)
        y += h + 4
    }

    func empty(_ text: String) {
        let font = UIFont.systemFont(ofSize: 11)
        let inner = PDFWriter.contentW - 16
        let h = textHeight(text, font: font, width: inner) + 16
        ensure(h)
        fill(CGRect(x: x0, y: y, width: PDFWriter.contentW, height: h), RPal.lightGray)
        drawText(text, rect: CGRect(x: x0 + 8, y: y + 8, width: inner, height: h - 16), font: font, color: RPal.gray)
        y += h
    }

    // MARK: table

    private func rowHeight(_ row: [PCell], widths: [CGFloat], style: PStyle) -> CGFloat {
        var best: CGFloat = 0
        for (i, cell) in row.enumerated() where i < widths.count {
            let h: CGFloat
            if cell.dot != nil {
                h = 11 + 4
            } else {
                let font = UIFont.systemFont(ofSize: style.font, weight: cell.bold ? .bold : .regular)
                let text = cell.text.trimmingCharacters(in: .whitespaces).isEmpty ? style.blank : cell.text
                let inner = widths[i] - style.padL - style.padR - cell.indent
                h = textHeight(text, font: font, width: inner, mult: style.mult) + style.padT + style.padB
            }
            best = max(best, h)
        }
        return best
    }

    /// Table with a repeating header row; rows are never split across pages.
    func table(widths: [CGFloat], headers: [String], rows: [[PCell]], style: PStyle = PStyle(), marginBottom: CGFloat = 8) {
        let hFont = UIFont.systemFont(ofSize: 9, weight: .bold)
        let hPad: CGFloat = 4
        var headerH: CGFloat = 0
        for (i, h) in headers.enumerated() where i < widths.count {
            headerH = max(headerH, textHeight(h, font: hFont, width: widths[i] - 2 * hPad) + 2 * hPad)
        }

        func drawHeader() {
            var x = x0
            for (i, h) in headers.enumerated() where i < widths.count {
                let r = CGRect(x: x, y: y, width: widths[i], height: headerH)
                fill(r, RPal.headerBg)
                strokeRect(r, RPal.border, 0.5)
                line(CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.maxX, y: r.maxY), RPal.teal, 1.4)
                drawText(h, rect: CGRect(x: x + hPad, y: y + hPad, width: widths[i] - 2 * hPad, height: headerH - 2 * hPad),
                         font: hFont, color: RPal.dark)
                x += widths[i]
            }
            y += headerH
        }

        func drawRow(_ row: [PCell], _ h: CGFloat) {
            var x = x0
            for (i, cell) in row.enumerated() where i < widths.count {
                let r = CGRect(x: x, y: y, width: widths[i], height: h)
                if let bg = cell.bg { fill(r, bg) }
                strokeRect(r, RPal.border, 0.5)
                if let status = cell.dot {
                    if status != .info {
                        dot(status, center: CGPoint(x: r.midX, y: r.midY))
                    }
                } else {
                    let font = UIFont.systemFont(ofSize: style.font, weight: cell.bold ? .bold : .regular)
                    let text = cell.text.trimmingCharacters(in: .whitespaces).isEmpty ? style.blank : cell.text
                    let left = x + style.padL + cell.indent
                    let inner = widths[i] - style.padL - style.padR - cell.indent
                    let th = textHeight(text, font: font, width: inner, mult: style.mult)
                    let top = style.middle ? y + (h - th) / 2 : y + style.padT
                    drawText(text, rect: CGRect(x: left, y: top, width: inner, height: th),
                             font: font, color: cell.color, align: cell.align, mult: style.mult)
                }
                x += widths[i]
            }
            y += h
        }

        let firstH = rows.first.map { rowHeight($0, widths: widths, style: style) } ?? 0
        ensure(headerH + firstH)
        drawHeader()
        for row in rows {
            let h = rowHeight(row, widths: widths, style: style)
            if y + h > limit {
                newPage()
                drawHeader()
            }
            drawRow(row, h)
        }
        y += marginBottom
    }
}

// MARK: - Charts (drawn as vectors in design pixels, then scaled like the Android bitmaps)

struct RChartLayer {
    var values: [Double?]
    var color: UIColor
    var dashed: Bool
    var connectAcrossGaps: Bool
    var dotRadius: CGFloat
    var labelOffset: CGFloat
    var labelTop: CGFloat
}

struct RChartScale {
    var minimum: Double
    var maximum: Double
    var step: Double
}

enum RChart {
    static func scale(_ values: [Double]) -> RChartScale {
        if values.isEmpty { return RChartScale(minimum: 0, maximum: 1, step: 0.25) }
        let smallest = values.min() ?? 0
        let largest = values.max() ?? 1
        let zoom = smallest > 0 && largest - smallest < largest * 0.4
        let span: Double
        if zoom {
            span = max(largest - smallest, largest * 0.12, 0.0001)
        } else {
            span = largest > 0 ? largest : 1
        }
        let rawStep = span / 4.0
        let magnitude = pow(10.0, floor(log10(rawStep)))
        let fraction = rawStep / magnitude
        let factor: Double
        if fraction <= 1.0 { factor = 1.0 }
        else if fraction <= 2.0 { factor = 2.0 }
        else if fraction <= 2.5 { factor = 2.5 }
        else if fraction <= 5.0 { factor = 5.0 }
        else { factor = 10.0 }
        let step = factor * magnitude
        let minimum: Double = zoom ? floor((smallest - span * 0.18) / step) * step : 0.0
        let maximum = max(minimum + step * 4, ceil((largest + span * 0.1) / step) * step)
        return RChartScale(minimum: max(minimum, 0), maximum: maximum, step: step)
    }

    static func short(_ value: Double) -> String {
        let nf = NumberFormatter()
        nf.numberStyle = .decimal
        nf.locale = Locale(identifier: AL.code)
        nf.minimumFractionDigits = 0
        nf.maximumFractionDigits = 4
        nf.usesGroupingSeparator = false
        return nf.string(from: NSNumber(value: value)) ?? String(value)
    }

    /// One or two series on a 1080 px wide canvas, placed at (x, y) and scaled to `widthPt`.
    /// Returns the height used in points. Android: createLineChartImage / createDoubleLineChartImage.
    @discardableResult
    static func draw(_ w: PDFWriter, x: CGFloat, y: CGFloat, widthPt: CGFloat, designH: CGFloat,
                     title: String, labels: [String], days: [Int],
                     layers: [RChartLayer], legend: [(String, UIColor)], topPx: CGFloat, bottomGap: CGFloat) -> CGFloat {
        let designW: CGFloat = 1080
        let k = widthPt / designW
        let heightPt = designH * k
        let cg = w.cg

        cg.saveGState()
        cg.translateBy(x: x, y: y)
        cg.scaleBy(x: k, y: k)
        cg.setFillColor(UIColor.white.cgColor)
        cg.fill(CGRect(x: 0, y: 0, width: designW, height: designH))

        let titleFont = UIFont.systemFont(ofSize: 34, weight: .bold)
        let small = UIFont.systemFont(ofSize: 23)
        let legendFont = UIFont.systemFont(ofSize: 24)
        let ink = RPal.rgb(35, 35, 40)
        let smallInk = RPal.rgb(80, 80, 85)
        let grid = RPal.rgb(225, 225, 230)
        let axis = RPal.rgb(120, 120, 125)
        let labelBg = RPal.rgb(245, 245, 247)

        w.textAt(title, x: 40, baseline: 45, font: titleFont, color: ink, align: .left)

        // The legend sits on the title row, right-aligned.
        if legend.count == 2 {
            var legendX = designW - 40 - PDFWriter.textWidth(legend[1].0, font: legendFont)
            w.textAt(legend[1].0, x: legendX, baseline: 44, font: legendFont, color: RPal.rgb(60, 60, 65), align: .left)
            cg.setFillColor(legend[1].1.cgColor)
            cg.fillEllipse(in: CGRect(x: legendX - 18 - 8, y: 37 - 8, width: 16, height: 16))
            legendX -= 18 + 8 + 36 + PDFWriter.textWidth(legend[0].0, font: legendFont)
            w.textAt(legend[0].0, x: legendX, baseline: 44, font: legendFont, color: RPal.rgb(60, 60, 65), align: .left)
            cg.setFillColor(legend[0].1.cgColor)
            cg.fillEllipse(in: CGRect(x: legendX - 18 - 8, y: 37 - 8, width: 16, height: 16))
        }

        let left: CGFloat = 95
        let top = topPx
        let right = designW - 55
        let bottom = designH - bottomGap

        var clean: [[Double?]] = []
        for layer in layers {
            clean.append(layer.values.map { v -> Double? in
                if let v, v.isFinite { return v }
                return nil
            })
        }
        var count = days.count
        for c in clean { count = min(count, c.count) }
        var allValues: [Double] = []
        for c in clean { for v in c { if let v { allValues.append(v) } } }

        if count == 0 || allValues.isEmpty {
            w.textAt(AL.t("no_records"), x: 100, baseline: designH * 0.6, font: titleFont, color: ink, align: .left)
            cg.restoreGState()
            return heightPt
        }

        let sc = scale(allValues)
        let tickCount = max(1, Int((sc.maximum - sc.minimum) / sc.step + 1e-9))
        for i in 0...tickCount {
            let ratio = CGFloat(i) / CGFloat(tickCount)
            let yy = bottom - ratio * (bottom - top)
            let value = sc.minimum + Double(i) * sc.step
            cg.setStrokeColor(grid.cgColor)
            cg.setLineWidth(1.5)
            cg.move(to: CGPoint(x: left, y: yy))
            cg.addLine(to: CGPoint(x: right, y: yy))
            cg.strokePath()
            w.textAt(short(value), x: 18, baseline: yy + 6, font: small, color: smallInk, align: .left)
        }

        cg.setStrokeColor(axis.cgColor)
        cg.setLineWidth(2.5)
        cg.move(to: CGPoint(x: left, y: top))
        cg.addLine(to: CGPoint(x: left, y: bottom))
        cg.addLine(to: CGPoint(x: right, y: bottom))
        cg.strokePath()

        let shownDays = Array(days.prefix(count))
        let firstDay = shownDays.min() ?? 0
        let daySpan = (shownDays.max() ?? firstDay) - firstDay

        func xFor(_ index: Int) -> CGFloat {
            if daySpan > 0 { return left + (right - left) * CGFloat(days[index] - firstDay) / CGFloat(daySpan) }
            return (left + right) / 2
        }
        func yFor(_ value: Double) -> CGFloat {
            bottom - CGFloat((value - sc.minimum) / (sc.maximum - sc.minimum)) * (bottom - top)
        }

        for (li, layer) in layers.enumerated() {
            let values = clean[li]
            cg.setStrokeColor(layer.color.cgColor)
            cg.setLineWidth(5)
            if layer.dashed { cg.setLineDash(phase: 0, lengths: [12, 8]) }
            if count > 1 {
                for i in 1..<count {
                    guard let previous = values[i - 1], let current = values[i] else { continue }
                    if layer.connectAcrossGaps || days[i] - days[i - 1] <= 1 {
                        cg.move(to: CGPoint(x: xFor(i - 1), y: yFor(previous)))
                        cg.addLine(to: CGPoint(x: xFor(i), y: yFor(current)))
                        cg.strokePath()
                    }
                }
            }
            cg.setLineDash(phase: 0, lengths: [])

            var lastIndex = -1
            for i in 0..<count where values[i] != nil { lastIndex = i }
            for i in 0..<count {
                guard let value = values[i] else { continue }
                let px = xFor(i)
                let py = yFor(value)
                cg.setFillColor(layer.color.cgColor)
                let r = layer.dotRadius
                cg.fillEllipse(in: CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2))
                if i == lastIndex {
                    let label = short(value)
                    let tw = PDFWriter.textWidth(label, font: small)
                    let lx = min(max(px - tw / 2, left), right - tw)
                    let rect = CGRect(x: lx - 5, y: py + layer.labelOffset + layer.labelTop,
                                      width: tw + 10, height: -layer.labelTop + 4)
                    let path = UIBezierPath(roundedRect: rect, cornerRadius: 6)
                    cg.setFillColor(labelBg.cgColor)
                    cg.addPath(path.cgPath)
                    cg.fillPath()
                    w.textAt(label, x: lx, baseline: py + layer.labelOffset, font: small, color: smallInk, align: .left)
                }
            }
        }

        let dayWord = AL.t("report_norm_day")
        let firstLabel = "\(dayWord) \(days[0]) \u{00B7} \(String((labels.first ?? "").prefix(5)))"
        w.textAt(firstLabel, x: left, baseline: bottom + 36, font: small, color: smallInk, align: .left)
        if count > 1 {
            let lastLabel = "\(dayWord) \(days[count - 1]) \u{00B7} \(String((labels.count >= count ? labels[count - 1] : "").prefix(5)))"
            w.textAt(lastLabel, x: right, baseline: bottom + 36, font: small, color: smallInk, align: .right)
        }

        cg.restoreGState()
        return heightPt
    }

    /// Donut with the share of every reason (Android: createPieChartImage), drawn into a square of `side` points.
    static func pie(_ w: PDFWriter, x: CGFloat, y: CGFloat, side: CGFloat, items: [(percent: Double, color: UIColor)]) {
        let size: CGFloat = 520
        let k = side / size
        let cg = w.cg
        cg.saveGState()
        cg.translateBy(x: x, y: y)
        cg.scaleBy(x: k, y: k)

        let center = CGPoint(x: size / 2, y: size / 2)
        let outer = (size - 90) / 2
        let labelFont = UIFont.systemFont(ofSize: 24, weight: .bold)
        let centerFont = UIFont.systemFont(ofSize: 22, weight: .bold)

        var start = -Double.pi / 2
        for item in items {
            let sweep = item.percent * 3.6 * Double.pi / 180
            let path = UIBezierPath()
            path.move(to: center)
            path.addArc(withCenter: center, radius: outer, startAngle: CGFloat(start), endAngle: CGFloat(start + sweep), clockwise: true)
            path.close()
            cg.setFillColor(item.color.cgColor)
            cg.addPath(path.cgPath)
            cg.fillPath()

            let middle = start + sweep / 2
            let radius = (outer + 90) / 2
            if item.percent >= 6.0 {
                let lx = center.x + CGFloat(cos(middle)) * radius
                let ly = center.y + CGFloat(sin(middle)) * radius
                w.textAt(Rpt.fmt(item.percent) + "%", x: lx, baseline: ly + 8, font: labelFont, color: .white, align: .center)
            }
            start += sweep
        }

        cg.setStrokeColor(UIColor.white.cgColor)
        cg.setLineWidth(5)
        cg.strokeEllipse(in: CGRect(x: center.x - outer, y: center.y - outer, width: outer * 2, height: outer * 2))
        cg.setFillColor(UIColor.white.cgColor)
        cg.fillEllipse(in: CGRect(x: center.x - 90, y: center.y - 90, width: 180, height: 180))
        w.textAt("100%", x: center.x, baseline: center.y + 8, font: centerFont, color: RPal.rgb(35, 35, 40), align: .center)

        cg.restoreGState()
    }
}

// MARK: - Number and date formatting used by the report

enum Rpt {
    /// Whole numbers without decimals, otherwise two (Android: fmt).
    static func fmt(_ value: Double) -> String {
        if !value.isFinite { return "\u{2014}" }
        if value.truncatingRemainder(dividingBy: 1) == 0 && abs(value) < 1e15 { return String(Int(value)) }
        return String(format: "%.2f", locale: Locale(identifier: AL.code), value)
    }

    static func fmtOrDash(_ value: Double?) -> String {
        guard let value, value.isFinite else { return "\u{2014}" }
        return fmt(value)
    }

    static func one(_ value: Double) -> String {
        String(format: "%.1f", locale: Locale(identifier: AL.code), value)
    }

    /// Java Math.round: halves go up.
    static func round0(_ value: Double) -> Int { Int(floor(value + 0.5)) }

    static func fmt0(_ value: Double) -> String { String(round0(value)) }

    static func date(_ millis: Int) -> String {
        DLDay.format(ProdCalc.date(millis), "dd.MM.yyyy")
    }

    static func measurement(_ value: Double) -> String {
        (value > 0 && value.isFinite) ? fmt(value) : "\u{2014}"
    }

    static func measurementUnit(_ value: Double, _ unit: String) -> String {
        (value > 0 && value.isFinite) ? fmt(value) + unit : "\u{2014}"
    }

    static func clean(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "-" : t
    }
}
