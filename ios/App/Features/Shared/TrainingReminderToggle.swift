import DesignSystem
import SwiftUI

/// "Remind me on training days", where a plan has just been made and in Settings. The system's question comes only after
/// the touch; a refusal turns the switch back and says where it can be allowed.
struct TrainingReminderToggle: View {
    /// Settings also asks for the time; elsewhere the line only names it.
    var picksTime = false
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @Environment(\.openURL) private var openURL
    @AppStorage(TrainingReminder.enabledKey, store: .device) private var enabled = false
    @AppStorage(TrainingReminder.hourKey, store: .device) private var hour = TrainingReminder.defaultHour
    @AppStorage(TrainingReminder.minuteKey, store: .device) private var minute = 0
    @State private var isDenied = false

    var body: some View {
        Group {
            Toggle(isOn: Binding(get: { enabled }, set: { set($0) })) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("reminder.training.toggle").foregroundStyle(DSColor.textPrimary)
                    if !picksTime {
                        Text("reminder.training.when \(time.formatted(.dateTime.hour().minute().locale(locale)))")
                            .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                    }
                }
            }
            .tint(DSColor.accentFill)
            .accessibilityIdentifier("training-reminder")
            if picksTime, enabled {
                DatePicker("reminder.training.time", selection: Binding(get: { time }, set: { setTime($0) }), displayedComponents: .hourAndMinute)
                    .accessibilityIdentifier("training-reminder-time")
            }
            if isDenied {
                Button {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                } label: {
                    Text("reminder.training.denied").font(DSFont.footnote).foregroundStyle(DSColor.accent)
                        .frame(maxWidth: .infinity, minHeight: HitTarget.minimum, alignment: .leading)
                        .multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("training-reminder-denied")
            }
        }
        // Allowed once and taken back in the system settings: the switch would promise what cannot come.
        .task(id: container.cameToFront) {
            guard enabled else { return }
            isDenied = await UserNotificationService().authorizationStatus() == .denied
        }
        .dsAnimation(DSMotion.move, value: enabled)
        .dsAnimation(DSMotion.move, value: isDenied)
    }

    private var time: Date { Calendar.current.date(from: DateComponents(hour: hour, minute: minute)) ?? .now }

    private func setTime(_ value: Date) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: value)
        hour = parts.hour ?? TrainingReminder.defaultHour
        minute = parts.minute ?? 0
        Task { await container.rescheduleTrainingReminders() }
    }

    private func set(_ isOn: Bool) {
        enabled = isOn
        isDenied = false
        Task {
            if isOn, await !UserNotificationService().requestAuthorization() {
                enabled = false
                isDenied = true
            }
            await container.rescheduleTrainingReminders()
        }
    }
}
