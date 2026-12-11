#if os(macOS)
    import SwiftUI

    // MARK: - NotificationsSettingsSection

    /// The Mac Settings switches for notifications. Both start off; turning one on is when macOS is asked for
    /// permission, and turning off event reminders drops the ones already scheduled.
    struct NotificationsSettingsSection: View {
        @State private var config = AppConfiguration.shared

        var body: some View {
            Section {
                Toggle("Family arrivals", isOn: binding(.arrivals))
                    .accessibilityInfo("Family arrivals", hint: "Notify when a family member arrives somewhere")
                Toggle("Event reminders", isOn: binding(.events))
                    .accessibilityInfo("Event reminders", hint: "Notify 15 minutes before a calendar event")
            } header: {
                Text("Notifications")
            } footer: {
                Text(
                    "Event reminders arrive 15 minutes before an event starts. Sonas asks for permission the "
                        + "first time you turn one on. If you said no before, allow notifications for Sonas "
                        + "in System Settings."
                )
            }
        }

        private func binding(_ kind: NotificationKind) -> Binding<Bool> {
            Binding(
                get: { NotificationPreferences.isEnabled(kind, in: config) },
                set: { enabled in Task { await set(kind, enabled: enabled) } }
            )
        }

        private func set(_ kind: NotificationKind, enabled: Bool) async {
            await NotificationPreferences.set(
                kind,
                enabled: enabled,
                in: config,
                authorize: MacNotificationService.shared.requestAuthorization
            )
            if kind == .events, !enabled {
                await MacNotificationService.shared.cancelCalendarReminders()
            }
        }
    }
#endif
