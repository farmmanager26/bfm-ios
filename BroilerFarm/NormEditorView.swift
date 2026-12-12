import SwiftUI

// Android: NormProfileEditorDialog (UiKit look: TEAL #00A79D, BORDER #C5D3CF, LINE #DCE5E2).

private enum NEC {
    static let teal = Color(hex: 0x00A79D)
    static let tealDark = Color(hex: 0x0E7C6E)
    static let border = Color(hex: 0xC5D3CF)
    static let line = Color(hex: 0xDCE5E2)
    static let text = Color(hex: 0x1F2937)
    static let muted = Color(hex: 0x7A8A86)
    static let ink = Color(hex: 0x263238)
    static let blueGrey = Color(hex: 0x607D8B)
    static let label = Color(hex: 0x546E7A)
}

private struct NEInput: View {
    @Binding var text: String
    var keyboard: UIKeyboardType = .decimalPad
    var size: CGFloat = 14

    var body: some View {
        TextField("", text: $text)
            .keyboardType(keyboard)
            .font(.system(size: size, weight: .bold))
            .foregroundColor(NEC.text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(NEC.border, lineWidth: 1.2))
    }
}

struct NormEditorView: View {
    @EnvironmentObject private var store: FarmStore
    @Environment(\.dismiss) private var dismiss

    let crossName: String
    let profiles: [NormProfile]
    let canEdit: Bool
    var onSaved: () -> Void = {}

    @State private var model: NormEditorModel?

    var body: some View {
        Group {
            if let model {
                NormEditorBody(model: model, dismiss: { dismiss() }, onSaved: onSaved)
            } else {
                Color.white.ignoresSafeArea()
            }
        }
        .task { await start() }
        .presentationDetents([.large])
    }
}

extension NormEditorView {
    @MainActor
    fileprivate func start() async {
        if model != nil { return }
        let m = NormEditorModel(api: store.api, crossName: crossName, profiles: profiles, canEdit: canEdit)
        model = m
        await m.load()
        if m.failed {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            dismiss()
        }
    }
}

private struct NormEditorBody: View {
    @ObservedObject var model: NormEditorModel
    let dismiss: () -> Void
    let onSaved: () -> Void

    @State private var showCrossPicker = false
    @State private var showPremium = false
    @State private var toast: String?

    var body: some View {
        VStack(spacing: 0) {
            header
            if model.loading {
                Spacer()
                ProgressView()
                Spacer()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        content
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 16)
                }
                .scrollDismissesKeyboard(.interactively)
            .keyboardLiftScroll()
            }
            Divider().background(Color(hex: 0xE3EAE8))
            bottomBar
        }
        .background(Color.white)
        .keyboardOKToolbar()
        .toast($toast)
        .onChange(of: model.message) { _, value in
            if let value {
                toast = value
                model.message = nil
            }
        }
        .confirmationDialog(AL.t("norm_hub_cross_label"), isPresented: $showCrossPicker, titleVisibility: .visible) {
            ForEach(model.available.indices, id: \.self) { i in
                let p = model.available[i]
                let tag = AL.t(p.editable ? "norm_hub_tag_custom" : "norm_hub_tag_standard")
                Button(p.crossName + " \u{00B7} " + tag) { model.requestCross(p) }
            }
            Button(AL.t("cancel"), role: .cancel) {}
        }
        .alert(AL.t("norm_hub_discard_title"), isPresented: $model.showDiscard) {
            Button(AL.t("norm_hub_discard"), role: .destructive) { model.discardAndOpenPending() }
            Button(AL.t("cancel"), role: .cancel) { model.pendingCross = nil }
        } message: {
            Text(AL.t("norm_hub_discard_message"))
        }
        .alert(AL.t("premium_title"), isPresented: $showPremium) {
            Button(AL.t("ok"), role: .cancel) {}
        } message: {
            Text(AL.t("premium_feature_message"))
        }
    }

    // MARK: header and bottom bar

    private var header: some View {
        HStack {
            Text(AL.t("manage_norms"))
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(NEC.text)
            Spacer()
            Button(action: dismiss) {
                Text("\u{2715}")
                    .font(.system(size: 13))
                    .foregroundColor(Color(hex: 0x6B7A77))
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color(hex: 0xF0F4F3)))
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, 14)
        .padding(.top, 16)
        .padding(.bottom, 10)
    }

    private var bottomBar: some View {
        HStack(spacing: 8) {
            Button(action: dismiss) {
                Text(AL.t("cancel"))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Color(hex: 0x5B6B67))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0xF0F4F3)))
            }
            .layoutPriority(1)

            Button(action: saveTapped) {
                Text(model.saving ? AL.t("norm_profile_saving") : AL.t(model.canEdit ? "save" : "upgrade"))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(NEC.teal))
                    .opacity(model.saving ? 0.5 : 1)
            }
            .disabled(model.saving || model.loading)
            .layoutPriority(2)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    private func saveTapped() {
        if !model.canEdit { showPremium = true; return }
        Task {
            if await model.save() != nil {
                onSaved()
                try? await Task.sleep(nanoseconds: 600_000_000)
                dismiss()
            }
        }
    }

    // MARK: content

    @ViewBuilder
    private var content: some View {
        crossField
        badgeRow
        if !model.canEdit { viewOnlyBanner }
        Text(AL.t(model.isRange ? "norm_hub_range_info" : "norm_hub_precise_info"))
            .font(.system(size: 12))
            .foregroundColor(NEC.blueGrey)
            .padding(.vertical, 8)
        metricRow
        if model.isRange {
            marginBlock.padding(.top, 12)
            rangeList.padding(.top, 12)
        } else {
            toleranceBlock.padding(.top, 12)
            pointList.padding(.top, 12)
        }
        if model.canEdit {
            addButton
            if model.base?.editable == true && model.standard != nil {
                Button(action: { model.resetToStandard() }) {
                    Text(AL.t("norm_hub_reset_standard"))
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundColor(Color(hex: 0x78909C))
                        .frame(maxWidth: .infinity)
                        .padding(.top, 10)
                        .padding(.bottom, 8)
                }
            }
        }
    }

    private var crossField: some View {
        Button(action: { showCrossPicker = true }) {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text(AL.t("norm_hub_cross_label"))
                        .font(.system(size: 10.5))
                        .foregroundColor(NEC.muted)
                    Text(model.base?.crossName ?? "")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(NEC.text)
                }
                Spacer()
                Text("\u{25BE}")
                    .font(.system(size: 14))
                    .foregroundColor(NEC.teal)
            }
            .padding(.horizontal, 12)
            .padding(.top, 7)
            .padding(.bottom, 8)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(NEC.border, lineWidth: 1.3))
        }
    }

    private var badgeRow: some View {
        let custom = model.base?.editable ?? false
        return HStack(spacing: 8) {
            Text("\u{25CF} " + AL.t(custom ? "norm_hub_badge_custom" : "norm_hub_badge_standard"))
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(custom ? NEC.tealDark : Color(hex: 0x12803A))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(custom ? Color(hex: 0xE3F5F2) : Color(hex: 0xE4F6EA)))
            if !custom {
                Text(AL.t("norm_hub_badge_hint"))
                    .font(.system(size: 11))
                    .foregroundColor(NEC.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 8)
        .padding(.bottom, 2)
    }

    private var viewOnlyBanner: some View {
        Text(AL.t("norm_hub_view_only"))
            .font(.system(size: 12.5, weight: .bold))
            .foregroundColor(Color(hex: 0xB45309))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(hex: 0xFFF7E0)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color(hex: 0xF3D98A), lineWidth: 1))
            .padding(.top, 8)
    }

    private var metricRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(NormEd.metrics, id: \.self) { m in
                    let selected = m == model.metric
                    Button(action: { model.select(m) }) {
                        Text(NormEd.icon(m) + NormEd.title(m))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(selected ? .white : Color(hex: 0x4B5A57))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 10)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(selected ? NEC.teal : Color.white))
                            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(selected ? Color.clear : Color(hex: 0xD2DDDA), lineWidth: 1))
                    }
                }
            }
        }
    }

    private var addButton: some View {
        Button(action: { model.addPoint() }) {
            Text(AL.t(model.isRange ? "norm_hub_range_add" : "norm_checkpoint_add"))
                .font(.system(size: 13.5, weight: .bold))
                .foregroundColor(NEC.tealDark)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color(hex: 0x35C7BC), style: StrokeStyle(lineWidth: 1.4, dash: [5, 4])))
        }
        .padding(.top, 4)
    }

    // MARK: tolerance (weight, feed, water, FCR, mortality)

    private func percentCell(_ label: String, _ value: Binding<String>, dot: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Circle().fill(dot).frame(width: 7, height: 7)
                Text(label)
                    .font(.system(size: 10.5))
                    .foregroundColor(Color(hex: 0x6B7A77))
                    .lineLimit(1)
            }
            TextField("", text: value)
                .keyboardType(.decimalPad)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(NEC.text)
                .padding(.vertical, 2)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(NEC.border, lineWidth: 1.2))
    }

    private var toleranceBlock: some View {
        let amber = Color(hex: 0xF59E0B)
        let red = Color(hex: 0xDC2626)
        return VStack(alignment: .leading, spacing: 0) {
            Text(AL.t("norm_global_tolerance_title"))
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(NEC.ink)
            Text(AL.t("norm_global_tolerance_info"))
                .font(.system(size: 11.5))
                .foregroundColor(NEC.blueGrey)
                .padding(.top, 3)
                .padding(.bottom, 8)
            if model.upperOnly {
                HStack(spacing: 7) {
                    percentCell(AL.t("norm_global_mortality_warning_pct"), $model.tol.wMax, dot: amber)
                    percentCell(AL.t("norm_global_mortality_critical_pct"), $model.tol.cMax, dot: red)
                }
                Text(AL.t(model.metric == "fcr" ? "norm_global_fcr_note" : "norm_global_mortality_day0_note"))
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: 0x78909C))
                    .padding(.top, 8)
            } else {
                HStack(spacing: 7) {
                    percentCell(AL.t("norm_global_warning_min_pct"), $model.tol.wMin, dot: amber)
                    percentCell(AL.t("norm_global_warning_max_pct"), $model.tol.wMax, dot: amber)
                }
                HStack(spacing: 7) {
                    percentCell(AL.t("norm_global_critical_min_pct"), $model.tol.cMin, dot: red)
                    percentCell(AL.t("norm_global_critical_max_pct"), $model.tol.cMax, dot: red)
                }
                .padding(.top, 7)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 11)
        .padding(.bottom, 12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0xF4F9F8)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xCFE6E2), lineWidth: 1))
        .disabled(!model.canEdit)
    }

    // MARK: exact curves

    private func caption(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .bold))
            .foregroundColor(Color(hex: 0x7A8A86))
    }

    @ViewBuilder
    private var pointList: some View {
        VStack(spacing: 0) {
            if !model.pointRows.isEmpty {
                HStack(spacing: 0) {
                    caption(AL.t("day")).frame(width: 62, alignment: .leading)
                    caption(AL.t("norm_checkpoint_target")).frame(maxWidth: .infinity, alignment: .leading)
                    caption(AL.t("norm_hub_col_standard")).frame(width: 62)
                    Spacer().frame(width: 34)
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 4)
            }
            ForEach($model.pointRows) { $row in
                pointRow($row)
            }
            if model.pointRows.isEmpty { emptyPoints }
        }
        .disabled(!model.canEdit)
    }

    private func pointRow(_ row: Binding<EdPointRow>) -> some View {
        let std = model.standardTarget(day: row.wrappedValue.day)
        return HStack(spacing: 0) {
            NEInput(text: row.day, keyboard: .numberPad)
                .frame(width: 56)
            NEInput(text: row.target, keyboard: .numbersAndPunctuation)
                .padding(.horizontal, 6)
            Text(std)
                .font(.system(size: 11.5))
                .foregroundColor(Color(hex: 0x6B7A77))
                .frame(width: 56)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(hex: 0xF0F4F3)))
                .opacity(std.isEmpty ? 0 : 1)
            if model.canEdit {
                Button(action: { model.deletePointRow(row.wrappedValue.id) }) {
                    Text("\u{2715}")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(Color(hex: 0xC62828))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color(hex: 0xFDECEA)))
                }
                .padding(.leading, 8)
            } else {
                Spacer().frame(width: 34)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(NEC.line, lineWidth: 1))
        .padding(.bottom, 6)
    }

    private var emptyPoints: some View {
        Text(AL.t("norm_profile_no_points"))
            .font(.system(size: 13))
            .foregroundColor(Color(hex: 0x78909C))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
    }

    // MARK: ranges

    private var marginBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(AL.t("norm_hub_margin_title"))
                .font(.system(size: 14.5, weight: .bold))
                .foregroundColor(NEC.ink)
            Text(AL.f("norm_hub_margin_value", NormEd.unit(model.metric)))
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(NEC.label)
                .padding(.top, 8)
                .padding(.bottom, 2)
            NEInput(text: $model.margin, keyboard: .decimalPad)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(hex: 0xF4F9F8)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color(hex: 0xCFE6E2), lineWidth: 1))
        .disabled(!model.canEdit)
    }

    @ViewBuilder
    private var rangeList: some View {
        VStack(spacing: 0) {
            ForEach($model.rangeRows) { $row in
                rangeBlock($row)
            }
            if model.rangeRows.isEmpty { emptyPoints }
        }
        .disabled(!model.canEdit)
    }

    private func labelled(_ label: String, _ field: some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(NEC.label)
                .padding(.top, 8)
                .padding(.bottom, 2)
            field
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rangeBlock(_ row: Binding<EdRangeRow>) -> some View {
        let unit = NormEd.unit(model.metric)
        let std = model.standardRange(day: row.wrappedValue.from)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(AL.t("norm_range_days_title"))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(NEC.ink)
                Spacer()
                if model.canEdit {
                    Button(action: { model.deleteRangeRow(row.wrappedValue.id) }) {
                        Text(AL.t("delete"))
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundColor(Color(hex: 0xC62828))
                            .padding(.leading, 10)
                            .padding(.vertical, 6)
                    }
                }
            }
            HStack(spacing: 12) {
                labelled(AL.t("norm_from_day_inclusive"), NEInput(text: row.from, keyboard: .numberPad))
                labelled(AL.t("norm_to_day_inclusive"), NEInput(text: row.to, keyboard: .numberPad))
            }
            HStack(spacing: 12) {
                labelled(AL.f("norm_hub_min_value", unit), NEInput(text: row.min, keyboard: .numbersAndPunctuation))
                labelled(AL.f("norm_hub_max_value", unit), NEInput(text: row.max, keyboard: .numbersAndPunctuation))
            }
            if !std.isEmpty {
                Text(AL.f("norm_hub_standard_value", std))
                    .font(.system(size: 11.5))
                    .foregroundColor(Color(hex: 0x78909C))
                    .padding(.top, 8)
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(NEC.line, lineWidth: 1))
        .padding(.bottom, 10)
    }
}
