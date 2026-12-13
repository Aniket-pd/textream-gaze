import SwiftUI

// Layout and reading behavior are independent. Every control, including the
// keyboard menu, goes through the same transition while a script is playing.
extension ListeningMode {
    static let displayOrder: [Self] = [.classic, .silencePaused, .wordTracking]
    var shortName: String {
        switch self {
        case .classic: "Classic"
        case .silencePaused: "Voice Pause"
        case .wordTracking: "Word Tracking"
        }
    }
    var hint: String {
        switch self {
        case .classic: "Scroll at a steady pace without the microphone."
        case .silencePaused: "The microphone detects speech. Scrolling pauses when you stop talking."
        case .wordTracking: "Highlight each word as you speak using the microphone and speech recognition."
        }
    }
}

extension OverlayMode {
    var shortName: String {
        switch self {
        case .pinned: "Pinned"
        case .floating: "Floating"
        case .gaze: "Follow Gaze"
        case .fullscreen: "Full Screen"
        }
    }
}

@MainActor
enum PrompterModes {
    static var reading: Binding<ListeningMode> {
        Binding(get: { NotchSettings.shared.listeningMode }, set: {
            TextreamService.shared.overlayController.changeReading(to: $0)
        })
    }
    static var placement: Binding<OverlayMode> {
        Binding(get: { NotchSettings.shared.overlayMode }, set: {
            TextreamService.shared.overlayController.changePlacement(to: $0)
        })
    }
}

struct ModeSelectors: View {
    var showsHelp = false
    private let settings = NotchSettings.shared

    var body: some View {
        VStack(alignment: .leading, spacing: showsHelp ? 6 : 9) {
            row("Scrolling") { reading }
                .disabled(TextreamService.shared.directorIsReading)
            if showsHelp {
                hint(settings.listeningMode.hint).padding(.bottom, 5)
            }
            row("Position") { placement }
            if showsHelp {
                hint(settings.overlayMode.description)
            }
        }
    }

    private func row(_ title: LocalizedStringKey, @ViewBuilder picker: () -> some View) -> some View {
        HStack(spacing: 8) {
            Text(title).foregroundStyle(.secondary).frame(width: 60, alignment: .leading)
            ViewThatFits(in: .horizontal) {
                picker().pickerStyle(.segmented).frame(minWidth: 390, alignment: .leading)
                picker().pickerStyle(.menu)
            }
        }
    }

    private func hint(_ message: String) -> some View {
        Text(message).font(.callout).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var reading: some View {
        Picker("Scrolling", selection: PrompterModes.reading) {
            ForEach(ListeningMode.displayOrder) { mode in
                Text(mode.shortName).tag(mode).help(mode.hint)
            }
        }
        .labelsHidden()
    }

    private var placement: some View {
        Picker("Position", selection: PrompterModes.placement) {
            ForEach(OverlayMode.allCases) { mode in
                Text(mode.shortName).tag(mode).help(mode.description)
            }
        }
        .labelsHidden()
    }
}

struct ReadingAdjustments: View {
    @Bindable var settings: NotchSettings
    private func valueLabel(_ title: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).monospacedDigit().foregroundStyle(.secondary)
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            if settings.listeningMode != .wordTracking {
                VStack(spacing: 4) {
                    valueLabel("Scroll speed", settings.paceLabel)
                    Slider(value: $settings.wordsPerMinute, in: NotchSettings.paceRange, step: NotchSettings.paceStep) {
                        Text("Scroll speed")
                    } minimumValueLabel: {
                        Image(systemName: "tortoise")
                    } maximumValueLabel: {
                        Image(systemName: "hare")
                    }
                    .labelsHidden()
                    .accessibilityValue("\(Int(settings.wordsPerMinute)) words per minute")
                }
            } else {
                LabeledContent("Speech language") {
                    Text(Locale.current.localizedString(forIdentifier: settings.speechLocale) ?? settings.speechLocale)
                        .foregroundStyle(.secondary)
                }
            }
            HStack {
                Text("Text size")
                Spacer()
                Picker("Text size", selection: $settings.fontSizePreset) {
                    ForEach(FontSizePreset.allCases) { size in
                        Text("\(Int(size.pointSize)) pt").tag(size)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
            }
            VStack(spacing: 4) {
                valueLabel("Opacity", settings.prompterOpacity.formatted(.percent))
                Slider(value: Binding(get: { settings.prompterOpacity }, set: {
                    TextreamService.shared.overlayController.setPrompterOpacity($0)
                }), in: NotchSettings.prompterOpacityRange, step: NotchSettings.prompterOpacityStep) {
                    Text("Prompter opacity")
                }
                .labelsHidden()
                .accessibilityValue(settings.prompterOpacity.formatted(.percent))
            }
            Toggle("Show elapsed time", isOn: $settings.showElapsedTime)
                .toggleStyle(.switch).controlSize(.small).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct ControlsButton: View {
    var live = false
    var diameter: CGFloat = 24
    @State private var presented = false
    private let settings = NotchSettings.shared

    private var presentation: Binding<Bool> {
        guard live else { return $presented }
        @Bindable var playback = TextreamService.shared.overlayController.overlayContent
        return $playback.controlsPresented
    }

    var body: some View {
        Button {
            presentation.wrappedValue.toggle()
        } label: {
            if live {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: diameter * 0.48, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: diameter, height: diameter)
                    .background(.white.opacity(0.15), in: .circle)
            } else {
                Label("Quick Controls", systemImage: "slider.horizontal.3")
                    .labelStyle(.iconOnly)
                    .frame(width: 30, height: 30)
            }
        }
        .accessibilityLabel("Quick Controls")
        .help("Adjust pace, text size and opacity")
        .popover(isPresented: presentation) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Quick Controls").font(.headline)
                    Spacer()
                    Button("Done") { presentation.wrappedValue = false }.keyboardShortcut(.defaultAction)
                }
                if live {
                    ModeSelectors()
                    Divider()
                }
                ReadingAdjustments(settings: settings)
                if live {
                    Text(settings.listeningMode == .wordTracking
                        ? "Space pauses or resumes listening."
                        : "Space pauses or resumes. ↑ and ↓ adjust the pace by 10 wpm.")
                        .font(.callout).foregroundStyle(.secondary)
                } else {
                    Divider()
                    Button("All Settings…") {
                        presented = false
                        NotificationCenter.default.post(name: .openSettings, object: nil)
                    }
                    .buttonStyle(.link)
                }
            }
            .buttonStyle(.automatic)
            .controlSize(.regular)
            .padding(18).frame(width: live ? 506 : 334)
        }
    }
}

struct PagePace: View {
    let text: String
    @State private var count = 0
    private let settings = NotchSettings.shared

    private var summary: String {
        let words = count == 1 ? "1 word" : "\(count) words"
        guard count > 0, settings.listeningMode != .wordTracking else { return words }
        let seconds = Int(ceil(Double(count) / settings.scrollSpeed))
        let duration = String(format: "%d:%02d", seconds / 60, seconds % 60)
        return "\(words)  ·  ≈\(duration) at \(settings.paceLabel)"
    }

    var body: some View {
        Text(summary).font(.callout).monospacedDigit().foregroundStyle(.secondary)
            .lineLimit(1)
            .help("Current page at the selected pace, excluding pauses. Adjust speed in Quick Controls.")
            .task(id: text) {
                do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
                count = splitTextIntoWords(text).count
            }
    }
}

struct PlaybackStatus: View {
    let playback: OverlayContent
    let speech: SpeechRecognizer
    private let settings = NotchSettings.shared

    private var status: String {
        if settings.listeningMode == .classic {
            return playback.isPaused ? "Paused · \(settings.paceLabel)" : settings.paceLabel
        }
        if speech.isStarting { return "Starting mic…" }
        if !speech.isListening { return "Mic off" }
        if settings.listeningMode == .wordTracking { return "Listening" }
        return speech.isSpeaking ? settings.paceLabel : "Waiting · \(settings.paceLabel)"
    }

    var body: some View {
        Text(status)
            .monospacedDigit().foregroundStyle(.white.opacity(0.8))
            .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PrompterMenu: Commands {
    private let settings = NotchSettings.shared
    var body: some Commands {
        CommandMenu("Prompter") {
            Section("Scrolling") {
                ForEach(Array(ListeningMode.displayOrder.enumerated()), id: \.element) { i, mode in
                    Toggle(mode.shortName, isOn: Binding(
                        get: { settings.listeningMode == mode },
                        set: { if $0 { PrompterModes.reading.wrappedValue = mode } }
                    ))
                    .disabled(TextreamService.shared.directorIsReading)
                    .keyboardShortcut(KeyEquivalent(Character(String(i + 1))), modifiers: .command)
                }
            }
            Section("Position") {
                ForEach(Array(OverlayMode.allCases.enumerated()), id: \.element) { i, mode in
                    Toggle(mode.shortName, isOn: Binding(
                        get: { settings.overlayMode == mode },
                        set: { if $0 { PrompterModes.placement.wrappedValue = mode } }
                    ))
                    .keyboardShortcut(KeyEquivalent(Character(String(i + 1))), modifiers: [.command, .option])
                }
            }
        }
    }
}
