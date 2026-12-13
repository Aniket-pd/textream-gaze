import SwiftUI

func openNotices() {
    if let file = Bundle.main.url(forResource: "Privacy-and-Licenses", withExtension: "txt") {
        NSWorkspace.shared.open(file)
    }
}

private enum ReadingSetup: String, CaseIterable, Identifiable {
    case classic = "Classic", gaze = "Follow Gaze", voice = "Word Tracking"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .classic: "text.alignleft"
        case .gaze: "eye"
        case .voice: "waveform"
        }
    }
    var detail: String {
        switch self {
        case .classic: "Scroll at a steady pace. No camera or microphone."
        case .gaze: "Move the script with your eyes. Camera only, processed on this Mac."
        case .voice: "Highlight words as you speak. Uses your microphone and speech recognition."
        }
    }
    var nextStep: String {
        switch self {
        case .classic: "Read the script at the top of the screen. Adjust the speed in Quick Controls."
        case .gaze: "Choose Start Calibration, allow camera access and follow each dot. Choose “Use Fixed Overlay” to skip the camera."
        case .voice: "Allow microphone and speech access. Apple Speech may send audio to Apple. Choose a local model in Settings for offline recognition."
        }
    }
}

struct QuickStartView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selection = ReadingSetup.classic
    let canStart: Bool
    let onStart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Label("Textream Gaze", systemImage: "eye.fill")
                .font(.headline).foregroundStyle(.orange)
            Text("How would you like to read?").font(.title.bold())
            Text("Choose a starting setup. Use the two rows beside Play to combine gaze and voice later.").foregroundStyle(.secondary)
            ForEach(ReadingSetup.allCases) { setup in
                Button {
                    selection = setup
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: setup.symbol).font(.title2).frame(width: 28)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(setup.rawValue).bold()
                            Text(setup.detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                        Image(systemName: setup == selection ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(setup == selection ? Color.accentColor : Color.secondary)
                    }
                    .padding(12).background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12))
                    .overlay { RoundedRectangle(cornerRadius: 12).stroke(selection == setup ? Color.accentColor : .clear) }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == setup ? .isSelected : [])
            }
            Text(selection.nextStep).fixedSize(horizontal: false, vertical: true).frame(minHeight: 48, alignment: .topLeading)
            Text("Esc stops playback. Paste your script in the editor and press ⌘ Return to start again. Reopen this guide from Help.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Divider()
            HStack {
                Button("Privacy & Licenses") { openNotices() }.buttonStyle(.link)
                Spacer()
                Button("Skip") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(canStart ? "Start reading" : "Open editor") {
                    let settings = NotchSettings.shared
                    settings.overlayMode = selection == .gaze ? .gaze : .pinned
                    settings.listeningMode = selection == .voice ? .wordTracking : .classic
                    if canStart { onStart() }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
            }
        }
        .padding(26).frame(width: 506)
    }
}
