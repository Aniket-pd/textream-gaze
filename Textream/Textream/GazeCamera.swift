import AVFoundation
import Vision

// The capture session, its output delegate, and Vision requests run on the
// same serial queue. Only gaze measurements cross back to the main actor.
nonisolated final class GazeCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    enum Event: Sendable {
        case sample(GazeSample?, at: TimeInterval)
        case unavailable
    }

    private let queue = DispatchQueue(label: "dev.fka.textream.gaze-camera", qos: .userInitiated)
    private let session = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()
    private let request = VNDetectFaceLandmarksRequest()
    private let receive: @MainActor @Sendable (Event) -> Void
    private var lastFrameTime: TimeInterval = -.infinity
    private var errorObserver: NSObjectProtocol?

    init(receive: @escaping @MainActor @Sendable (Event) -> Void) {
        self.receive = receive
    }

    func start(deviceID: String) {
        queue.async { [self] in
            guard let device = AVCaptureDevice(uniqueID: deviceID), configure(device: device) else {
                send(.unavailable)
                return
            }
            errorObserver = NotificationCenter.default.addObserver(
                forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: nil
            ) { [weak self] _ in self?.send(.unavailable) }
            session.startRunning()
            if !session.isRunning {
                send(.unavailable)
            }
        }
    }

    func stop() {
        queue.async { [self] in
            if let errorObserver {
                NotificationCenter.default.removeObserver(errorObserver)
                self.errorObserver = nil
            }
            output.setSampleBufferDelegate(nil, queue: nil)
            if session.isRunning { session.stopRunning() }
        }
    }

    private func configure(device: AVCaptureDevice) -> Bool {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        if session.canSetSessionPreset(.hd1280x720) {
            session.sessionPreset = .hd1280x720
        }
        guard let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else { return false }
        session.addInput(input)
        guard session.canAddOutput(output) else { return false }
        output.alwaysDiscardsLateVideoFrames = true
        session.addOutput(output)
        output.setSampleBufferDelegate(self, queue: queue)
        return true
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let time = ProcessInfo.processInfo.systemUptime
        // A 30 fps camera can supply every other frame at this interval.
        guard time - lastFrameTime >= 1.0 / 18.0 else { return }
        lastFrameTime = time
        let handler = VNImageRequestHandler(cmSampleBuffer: buffer, orientation: .up)
        do {
            try handler.perform([request])
            send(.sample(measureFace(), at: time))
        } catch {
            send(.sample(nil, at: time))
        }
    }

    private func measureFace() -> GazeSample? {
        guard let faces = request.results, faces.count == 1, let face = faces.first,
              face.boundingBox.width > 0.12, let landmarks = face.landmarks,
              let left = pupilOffset(eye: landmarks.leftEye, pupil: landmarks.leftPupil),
              let right = pupilOffset(eye: landmarks.rightEye, pupil: landmarks.rightPupil) else { return nil }

        return GazeSample(
            pupilOffset: CGPoint(x: (left.x + right.x) / 2, y: (left.y + right.y) / 2),
            yaw: face.yaw?.doubleValue ?? 0,
            pitch: face.pitch?.doubleValue ?? 0
        )
    }

    private func pupilOffset(eye: VNFaceLandmarkRegion2D?, pupil: VNFaceLandmarkRegion2D?) -> CGPoint? {
        guard let points = eye?.normalizedPoints, let center = pupil?.normalizedPoints.first,
              let left = points.map(\.x).min(), let right = points.map(\.x).max(),
              let bottom = points.map(\.y).min(), let top = points.map(\.y).max() else { return nil }
        let width = right - left
        // Discard closed eyes and improbable pupil fits near the edge of the lid.
        guard width > 0.035, top - bottom > width * 0.12,
              (left...right).contains(center.x), (bottom...top).contains(center.y) else { return nil }
        return CGPoint(x: (center.x - (left + right) / 2) / width,
                       y: (center.y - (bottom + top) / 2) / width)
    }

    private func send(_ event: Event) {
        Task { @MainActor [receive] in receive(event) }
    }
}
