import SwiftUI
import UIKit

/// Android: NotificationSettingsActivity + activity_notification_settings_new.xml.
struct NotificationSettingsView: View {
    @EnvironmentObject private var store: FarmStore
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var enabled = NotifPrefs.enabled
    @State private var treatment = NotifPrefs.treatment
    @State private var feed = NotifPrefs.feed
    @State private var slaughter = NotifPrefs.slaughter
    @State private var feedText = String(NotifPrefs.feedThresholdKg)
    @State private var dayText = String(NotifPrefs.slaughterDay)
    @State private var beforeText = String(NotifPrefs.slaughterBeforeDays)
    @State private var toastMessage: String?

    // MARK: switch logic (Android: setupSwitchLogic)

    private var masterBinding: Binding<Bool> {
        Binding(get: { enabled }, set: { value in
            enabled = value
            treatment = value
            feed = value
            slaughter = value
        })
    }

    private var treatmentBinding: Binding<Bool> {
        Binding(get: { treatment }, set: { value in
            treatment = value
            childChanged(value)
        })
    }

    private var feedBinding: Binding<Bool> {
        Binding(get: { feed }, set: { value in
            feed = value
            childChanged(value)
        })
    }

    private var slaughterBinding: Binding<Bool> {
        Binding(get: { slaughter }, set: { value in
            slaughter = value
            childChanged(value)
        })
    }

    private func childChanged(_ on: Bool) {
        enabled = on ? true : (treatment || feed || slaughter)
    }

    // MARK: body

    var body: some View {
        ZStack {
            AT.screenBg.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 0) {
                    STopBar(title: AL.t("notification")) { dismiss() }

                    masterCard.padding(.top, 6)

                    SSectionLabel(text: AL.t("notif_section_reminders"), top: 16)
                    SGroup {
                        switchRow(emoji: "\u{1F48A}", title: AL.t("settings_treatment_reminders"), binding: treatmentBinding)
                        SDivider(leading: 12)
                        switchRow(emoji: "\u{1F33E}", title: AL.t("settings_feed_reminders"), binding: feedBinding)
                        SDivider(leading: 12)
                        switchRow(emoji: "\u{1F69A}", title: AL.t("settings_sale_reminders"), binding: slaughterBinding)
                    }

                    SSectionLabel(text: AL.t("notif_section_params"), top: 16)
                    SGroup {
                        paramRow(emoji: "\u{2696}", title: AL.t("notif_feed_threshold"), sub: AL.t("notif_feed_threshold_sub"),
                                 text: $feedText, unit: AL.t("unit_kg"))
                        SDivider(leading: 12)
                        paramRow(emoji: "\u{1F4C5}", title: AL.t("notif_sale_day"), sub: AL.t("notif_sale_day_sub"),
                                 text: $dayText, unit: AL.t("notif_unit_day"))
                        SDivider(leading: 12)
                        paramRow(emoji: "\u{23F0}", title: AL.t("notif_remind_before"), sub: AL.t("notif_remind_before_sub"),
                                 text: $beforeText, unit: AL.t("notif_unit_days"))
                    }

                    Button(action: save) {
                        Text(AL.t("save"))
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(SC.tealButton))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 20)

                    Button(action: sendTest) {
                        Text(AL.t("notif_test_button"))
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(SC.tealButton)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(SC.tealButton, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 10)
                }
                .padding(.horizontal, 12)
                .padding(.top, 24)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .toast($toastMessage)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(AL.t("ok")) {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            }
        }
    }

    // MARK: pieces

    private var masterCard: some View {
        HStack(spacing: 0) {
            Text("\u{1F514}")
                .font(.system(size: 18))
                .frame(width: 40, height: 40)
                .background(Circle().fill(Color.white.opacity(0.22)))

            VStack(alignment: .leading, spacing: 1) {
                Text(AL.t("notif_master_title"))
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                Text(AL.t("notif_master_sub"))
                    .font(.system(size: 12))
                    .foregroundColor(Color.white.opacity(0.9))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 12)

            Toggle("", isOn: masterBinding)
                .labelsHidden()
                .tint(Color.white.opacity(0.4))
                .padding(.leading, 8)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(LinearGradient(colors: [SC.tealText, SC.tealLight], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
    }

    private func switchRow(emoji: String, title: String, binding: Binding<Bool>) -> some View {
        HStack(spacing: 0) {
            SIconBox(emoji: emoji)
            Text(title)
                .font(.system(size: 15))
                .foregroundColor(SC.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 11)
            Toggle("", isOn: binding)
                .labelsHidden()
                .tint(AT.teal)
                .padding(.leading, 8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(minHeight: 54)
    }

    private func paramRow(emoji: String, title: String, sub: String, text: Binding<String>, unit: String) -> some View {
        HStack(spacing: 0) {
            SIconBox(emoji: emoji)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 15))
                    .foregroundColor(SC.ink)
                Text(sub)
                    .font(.system(size: 11))
                    .foregroundColor(SC.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 11)

            TextField("", text: text)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .font(.system(size: 16))
                .foregroundColor(SC.ink)
                .padding(.leading, 8)
                .padding(.trailing, 10)
                .frame(width: 76, height: 42)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(SC.fieldStroke, lineWidth: 1))
                .padding(.leading, 8)

            Text(unit)
                .font(.system(size: 12))
                .foregroundColor(SC.muted)
                .padding(.leading, 5)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(minHeight: 54)
    }

    /// Android: btnTestNotification. A notification a few seconds from now, to see that they work.
    private func sendTest() {
        Task {
            if await Reminders.requestPermission() {
                await Reminders.sendTest()
                toastMessage = AL.t("notif_test_sent")
            } else {
                toastMessage = AL.t("notif_blocked_in_system")
            }
        }
    }

    // MARK: save (Android: saveValues)

    private func save() {
        guard let threshold = Int(feedText.trimmingCharacters(in: .whitespaces)), threshold >= 0 else {
            toastMessage = AL.t("invalid_feed_threshold")
            return
        }
        guard let day = Int(dayText.trimmingCharacters(in: .whitespaces)), day > 0 else {
            toastMessage = AL.t("invalid_slaughter_day")
            return
        }
        guard let before = Int(beforeText.trimmingCharacters(in: .whitespaces)), before >= 0 else {
            toastMessage = AL.t("invalid_reminder_period")
            return
        }

        NotifPrefs.enabled = enabled
        NotifPrefs.treatment = treatment
        NotifPrefs.feed = feed
        NotifPrefs.slaughter = slaughter
        NotifPrefs.feedThresholdKg = threshold
        NotifPrefs.slaughterDay = day
        NotifPrefs.slaughterBeforeDays = before

        // The toast is shown by the main screen after this one closes.
        app.notice = AL.t("notification_settings_saved")
        let api = store.api
        let wantsReminders = enabled
        Task {
            if wantsReminders {
                if await Reminders.requestPermission() {
                    await Reminders.refresh(api: api, force: true)
                } else {
                    app.notice = AL.t("notification_permission_denied")
                }
            } else {
                Reminders.cancelAll()
            }
        }
        dismiss()
    }
}
