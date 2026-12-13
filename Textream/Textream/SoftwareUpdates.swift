import SwiftUI
import Sparkle
import Combine

@MainActor
final class SoftwareUpdates: NSObject, ObservableObject, SPUUpdaterDelegate {
    static let shared = SoftwareUpdates()
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil
    )
    private var updater: SPUUpdater { controller.updater }
    @Published private(set) var canCheck = false
    @Published private(set) var checks = false
    @Published private(set) var installs = false
    @Published private(set) var lastCheck: Date?

    func start() {
        controller.startUpdater()
        updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheck)
        updater.publisher(for: \.automaticallyChecksForUpdates).assign(to: &$checks)
        updater.publisher(for: \.automaticallyDownloadsUpdates).assign(to: &$installs)
        updater.publisher(for: \.lastUpdateCheckDate).assign(to: &$lastCheck)
    }

    func setChecks(_ enabled: Bool) { updater.automaticallyChecksForUpdates = enabled }
    func setInstalls(_ enabled: Bool) { updater.automaticallyDownloadsUpdates = enabled }
    func check() { controller.checkForUpdates(nil) }

    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        if TextreamService.shared.overlayController.isShowing {
            throw NSError(domain: "TextreamGaze.Updates", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Stop the prompter before checking for updates."
            ])
        }
    }
}

struct CheckForUpdatesButton: View {
    @ObservedObject private var updates = SoftwareUpdates.shared

    var body: some View {
        Button("Check for Updates…", action: updates.check)
            .disabled(!updates.canCheck)
    }
}

struct UpdateSettingsView: View {
    @ObservedObject private var updates = SoftwareUpdates.shared
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    var body: some View {
        Form {
            Section {
                LabeledContent("Textream Gaze", value: "Version " + version)
                if let date = updates.lastCheck {
                    LabeledContent("Last checked", value: date.formatted(date: .abbreviated, time: .shortened))
                }
                Link("Release notes", destination: URL(string: "https://github.com/Aniket-pd/textream-gaze/releases")!)
            }
            Section {
                Toggle("Check for updates automatically", isOn: Binding(
                    get: { updates.checks }, set: updates.setChecks
                ))
                Toggle("Download and install on quit", isOn: Binding(
                    get: { updates.checks && updates.installs }, set: updates.setInstalls
                ))
                .disabled(!updates.checks)
            } footer: {
                Text("While the app is open, Sparkle checks GitHub for signed updates about once a day. To check manually, choose Textream Gaze → Check for Updates…")
            }
            Section {
                Text("For updates to work, drag Textream Gaze into Applications and open it from there.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
