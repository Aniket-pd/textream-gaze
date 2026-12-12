import AppKit
import AVFoundation
import SwiftUI

@Observable
private final class GazeCalibrationState {
    enum Phase: Equatable {
        case ready, starting, target, failed(LocalizedStringResource)
    }

    var phase: Phase = .ready
    var targetIndex = 0
    var eyesVisible = false
}

final class GazeOverlayTracker {
    private struct Setup: Equatable {
        let displayID: UInt32
        let displaySize: CGSize
        let cameraID: String
    }

    private struct ValidatedCalibration {
        let model: GazeCalibration
        let error: CGSize
    }

    private let state = GazeCalibrationState()
    private var camera: GazeCamera?
    private var calibrationPanel: NSPanel?
    private var setup: Setup?
    private var savedCalibration: (setup: Setup, calibration: ValidatedCalibration)?
    private var trackingModel: ValidatedCalibration?
    private var displayID: UInt32 = 0
    private var generation = UUID()
    private var watchdog: Task<Void, Never>?
    private var lastFrameTime: TimeInterval = 0
    private var lastSampleTime: TimeInterval = 0
    private var targetStartTime: TimeInterval?
    private var targetSamples: [GazeSample] = []
    private var calibrationSamples: [GazeSample] = []
    private var candidateModel: GazeCalibration?
    private var validationError: CGSize = .zero
    private var fixation = GazeFixation()
    private weak var overlay: NSPanel?
    private var onReady: (() -> Void)?
    private var onCancel: (() -> Void)?

    func start(on screen: NSScreen, overlay: NSPanel, onReady: @escaping () -> Void, onCancel: @escaping () -> Void) {
        stop()
        self.overlay = overlay
        self.onReady = onReady
        self.onCancel = onCancel
        displayID = screen.displayID

        if let savedCalibration,
           let device = AVCaptureDevice.systemPreferredCamera ?? AVCaptureDevice.default(for: .video),
           AVCaptureDevice.authorizationStatus(for: .video) == .authorized,
           savedCalibration.setup == makeSetup(screen: screen, device: device) {
            startCamera(device: device, screen: screen)
            trackingModel = savedCalibration.calibration
            // Wait for the first camera frame before revealing the overlay.
        } else {
            presentCalibration(on: screen)
        }
    }

    func forgetCalibration() {
        savedCalibration = nil
    }

    func stop() {
        stopCamera()
        closeCalibration()
        overlay = nil
        onReady = nil
        onCancel = nil
    }

    private var screen: NSScreen? {
        NSScreen.screens.first { $0.displayID == displayID }
    }

    private func makeSetup(screen: NSScreen, device: AVCaptureDevice) -> Setup {
        Setup(displayID: screen.displayID, displaySize: screen.visibleFrame.size, cameraID: device.uniqueID)
    }

    private func presentCalibration(on screen: NSScreen) {
        guard calibrationPanel == nil else { return }
        state.phase = .ready
        let frame = screen.visibleFrame
        let panel = PrompterPanel(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        panel.title = String(localized: "Calibrate Follow Gaze")
        panel.level = .screenSaver
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.sharingType = .none
        panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: GazeCalibrationView(
            state: state,
            begin: { [weak self] in self?.beginCalibration() },
            useFixedOverlay: { [weak self] in self?.useFixedOverlay() },
            cancel: { [weak self] in self?.onCancel?() }
        ))
        panel.setFrame(frame, display: true)
        calibrationPanel = panel
        panel.makeKeyAndOrderFront(nil)
    }

    private func closeCalibration() {
        calibrationPanel?.close()
        calibrationPanel = nil
    }

    private func beginCalibration() {
        state.phase = .starting
        let generation = generation
        Task { [weak self] in
            guard self?.generation == generation else { return }
            let allowed: Bool
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized:
                allowed = true
            case .notDetermined:
                self?.calibrationPanel?.orderOut(nil)
                allowed = await AVCaptureDevice.requestAccess(for: .video)
            default:
                allowed = false
            }
            guard let self, self.generation == generation else { return }
            calibrationPanel?.makeKeyAndOrderFront(nil)
            guard allowed else {
                fail("Allow Textream Gaze under System Settings → Privacy & Security → Camera, then retry.")
                return
            }
            guard let screen, let device = AVCaptureDevice.systemPreferredCamera ?? AVCaptureDevice.default(for: .video) else {
                fail("Textream Gaze couldn’t find a camera for this display.")
                return
            }
            startCamera(device: device, screen: screen)
        }
    }

    private func startCamera(device: AVCaptureDevice, screen: NSScreen) {
        stopCamera()
        let generation = generation
        setup = makeSetup(screen: screen, device: device)
        fixation = GazeFixation()
        state.targetIndex = 0
        state.eyesVisible = false
        targetSamples.removeAll()
        calibrationSamples.removeAll()
        targetStartTime = nil
        lastSampleTime = 0
        lastFrameTime = ProcessInfo.processInfo.systemUptime

        let camera = GazeCamera { [weak self] event in
            guard let self, self.generation == generation else { return }
            switch event {
            case .sample(let sample, let time):
                receive(sample, at: time)
            case .unavailable:
                fail("The camera is unavailable. Check that it’s connected and retry.")
            }
        }
        self.camera = camera
        camera.start(deviceID: device.uniqueID)
        watchdog = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard let self, !Task.isCancelled else { return }
                guard ProcessInfo.processInfo.systemUptime - lastFrameTime < 7 else {
                    fail("The camera stopped sending frames. Check the camera and retry.")
                    return
                }
            }
        }
    }

    private func stopCamera() {
        generation = UUID()
        watchdog?.cancel()
        watchdog = nil
        camera?.stop()
        camera = nil
        setup = nil
        trackingModel = nil
        targetSamples.removeAll()
        calibrationSamples.removeAll()
        candidateModel = nil
        validationError = .zero
    }

    private func fail(_ message: LocalizedStringResource) {
        stopCamera()
        // A running prompter stays where it was if the camera drops out.
        guard onReady != nil else { return }
        if calibrationPanel == nil, let screen { presentCalibration(on: screen) }
        guard calibrationPanel != nil else {
            useFixedOverlay()
            return
        }
        state.phase = .failed(message)
    }

    private func useFixedOverlay() {
        stopCamera()
        revealOverlay()
    }

    private func revealOverlay() {
        closeCalibration()
        let ready = onReady
        onReady = nil
        ready?()
    }

    private func receive(_ sample: GazeSample?, at time: TimeInterval) {
        guard time > lastFrameTime else { return }
        lastFrameTime = time
        guard let setup, let screen, screen.visibleFrame.size == setup.displaySize else {
            fail("The display changed during gaze tracking. Start again to calibrate to the current display.")
            return
        }
        if let trackingModel {
            if onReady != nil { revealOverlay() }
            updateOverlay(estimate: sample.map(trackingModel.model.estimate),
                          calibrationError: trackingModel.error, on: screen, at: time)
            return
        }

        if state.phase == .starting { state.phase = .target }
        guard state.phase == .target else { return }
        if let sample {
            if time - lastSampleTime > 0.35 {
                targetStartTime = nil
                targetSamples.removeAll(keepingCapacity: true)
            }
            lastSampleTime = time
            if !state.eyesVisible { state.eyesVisible = true }
            if targetStartTime == nil { targetStartTime = time }
            guard let targetStartTime, time - targetStartTime >= 0.45 else { return }

            targetSamples.append(sample)
            guard targetSamples.count >= 7, time - targetStartTime >= 1.0 else { return }
            let measurement = GazeSample.median(of: targetSamples)
            targetSamples.removeAll(keepingCapacity: true)
            self.targetStartTime = nil
            finishTarget(measurement, setup: setup)
        } else if state.eyesVisible, time - lastSampleTime > 0.35 {
            state.eyesVisible = false
        }
    }

    private func finishTarget(_ measurement: GazeSample, setup: Setup) {
        let index = state.targetIndex
        if index < GazeCalibration.targets.count {
            calibrationSamples.append(measurement)
            if calibrationSamples.count == GazeCalibration.targets.count {
                guard let model = GazeCalibration(samples: calibrationSamples) else {
                    fail("Calibration didn’t capture enough movement. Retry and follow each dot with your eyes.")
                    return
                }
                candidateModel = model
            }
        } else {
            guard let candidateModel else {
                fail("Calibration could not be checked. Start calibration again.")
                return
            }
            let target = GazeCalibration.allTargets[index]
            let estimate = candidateModel.estimate(measurement)
            calibrationSamples.append(measurement)
            validationError.width = max(validationError.width, abs(target.x - estimate.x))
            validationError.height = max(validationError.height, abs(target.y - estimate.y))
            if index == GazeCalibration.allTargets.count - 1 {
                guard validationError.width <= 0.20, validationError.height <= 0.20 else {
                    fail("The gaze estimate missed the check points. Face the camera in even light and follow each dot again.")
                    return
                }
                // The check points have served as independent validation. Include
                // them in the final fit to improve coverage between target rows.
                let model = GazeCalibration(samples: calibrationSamples, targets: GazeCalibration.allTargets) ?? candidateModel
                let calibration = ValidatedCalibration(model: model, error: validationError)
                savedCalibration = (setup, calibration)
                trackingModel = calibration
                self.candidateModel = nil
                calibrationSamples.removeAll()
                revealOverlay()
                return
            }
        }
        state.targetIndex += 1
    }

    private func updateOverlay(estimate: CGPoint?, calibrationError: CGSize, on screen: NSScreen, at time: TimeInterval) {
        guard let overlay else { return }
        let visibleFrame = screen.visibleFrame
        let gazePoint = estimate.map { GazeOverlayPlacement.screenPoint(for: $0, in: visibleFrame) }
        let readingArea = GazeOverlayPlacement.readingArea(around: overlay.frame, in: visibleFrame,
                                                           calibrationError: calibrationError)
        let nearbyArea = readingArea.insetBy(dx: -visibleFrame.width * 0.045, dy: -visibleFrame.height * 0.045)
        let location: GazeFixation.Location
        if let gazePoint, readingArea.contains(gazePoint) {
            location = .reading
        } else if let gazePoint, nearbyArea.contains(gazePoint) {
            location = .nearby
        } else {
            location = .distant
        }
        guard let target = fixation.update(estimate, at: time, location: location) else { return }
        let frame = GazeOverlayPlacement.frame(near: target, size: overlay.frame.size, in: visibleFrame)
        guard hypot(frame.minX - overlay.frame.minX, frame.minY - overlay.frame.minY) >= 12 else { return }
        fixation.didMove(at: time)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.15
            overlay.animator().setFrame(frame, display: false)
        }
    }
}

private struct GazeCalibrationView: View {
    let state: GazeCalibrationState
    let begin: () -> Void
    let useFixedOverlay: () -> Void
    let cancel: () -> Void

    var body: some View {
        GeometryReader { geometry in
            if state.phase == .target {
                let point = GazeCalibration.allTargets[state.targetIndex]
                Image(systemName: "circle.inset.filled")
                    .font(.system(size: 30))
                    .foregroundStyle(state.eyesVisible ? Color.cyan : Color.orange)
                    .position(x: point.x * geometry.size.width, y: (1 - point.y) * geometry.size.height)
                    .accessibilityHidden(true)
                HStack(spacing: 16) {
                    if state.targetIndex < GazeCalibration.targets.count {
                        Text("Calibration \(state.targetIndex + 1) of \(GazeCalibration.targets.count)")
                            .font(.headline.monospacedDigit())
                    } else {
                        Text("Accuracy check \(state.targetIndex - GazeCalibration.targets.count + 1) of \(GazeCalibration.validationTargets.count)")
                            .font(.headline.monospacedDigit())
                    }
                    Text(state.eyesVisible ? "Look at the dot until it moves." : "Face the camera with both eyes visible.")
                    actions
                }
                .padding(18)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else {
                VStack(spacing: 12) {
                    Text("Calibrate Follow Gaze")
                        .font(.title2.bold())
                    switch state.phase {
                    case .ready:
                        Text("Sit where you’ll read from and look at each dot until it moves. The last two dots check the accuracy. Camera frames are processed on this Mac.")
                        Button("Start Calibration", action: begin)
                            .buttonStyle(.borderedProminent)
                            .keyboardShortcut(.defaultAction)
                    case .starting:
                        ProgressView("Starting camera…")
                    case .failed(let message):
                        Text(message)
                        Button("Retry Calibration", action: begin)
                            .buttonStyle(.borderedProminent)
                            .keyboardShortcut(.defaultAction)
                    case .target:
                        EmptyView()
                    }
                    actions
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: 400)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(24)
            }
        }
        .foregroundStyle(.white)
        .background(Color(red: 0.07, green: 0.08, blue: 0.1))
        .preferredColorScheme(.dark)
    }

    private var actions: some View {
        HStack {
            Button("Use Fixed Overlay", action: useFixedOverlay)
            Button("Cancel", role: .cancel, action: cancel)
        }
    }
}
