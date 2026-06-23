import AVFoundation
import Combine
import Foundation

enum CameraPermissionState: Equatable {
    case unknown
    case granted
    case denied
}

final class CameraMirrorService: NSObject, ObservableObject {
    static let shared = CameraMirrorService()

    @Published private(set) var permission: CameraPermissionState = .unknown
    @Published private(set) var isPreviewRunning = false
    @Published private(set) var lastError: String?

    let session = AVCaptureSession()

    private let queue = DispatchQueue(label: "com.nookflow.camera.session", qos: .userInitiated)
    private var configured = false

    private override init() {
        super.init()
        refreshPermission()
    }

    func refreshPermission() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            permission = .granted
        case .denied, .restricted:
            permission = .denied
        case .notDetermined:
            permission = .unknown
        @unknown default:
            permission = .denied
        }
    }

    func requestAccessAndStart() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            permission = .granted
            startPreview()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.permission = granted ? .granted : .denied
                    if granted {
                        self.startPreview()
                    }
                }
            }
        case .denied, .restricted:
            permission = .denied
            stopPreview()
        @unknown default:
            permission = .denied
            stopPreview()
        }
    }

    func startPreview() {
        guard permission == .granted else { return }
        queue.async { [weak self] in
            guard let self else { return }
            do {
                if !self.configured {
                    try self.configureSessionIfNeeded()
                }
                guard !self.session.isRunning else {
                    DispatchQueue.main.async {
                        self.isPreviewRunning = true
                    }
                    return
                }
                self.session.startRunning()
                DispatchQueue.main.async {
                    self.lastError = nil
                    self.isPreviewRunning = true
                }
            } catch {
                DispatchQueue.main.async {
                    self.lastError = error.localizedDescription
                    self.isPreviewRunning = false
                }
            }
        }
    }

    func stopPreview() {
        queue.async { [weak self] in
            guard let self else { return }
            if self.session.isRunning {
                self.session.stopRunning()
            }
            DispatchQueue.main.async {
                self.isPreviewRunning = false
            }
        }
    }

    private func configureSessionIfNeeded() throws {
        guard !configured else { return }

        session.beginConfiguration()
        defer { session.commitConfiguration() }

        session.sessionPreset = .medium

        guard let camera = AVCaptureDevice.default(for: .video) else {
            throw NSError(domain: "CameraMirrorService", code: -1, userInfo: [NSLocalizedDescriptionKey: "No camera available"])
        }

        let input = try AVCaptureDeviceInput(device: camera)
        if session.canAddInput(input) {
            session.addInput(input)
        } else {
            throw NSError(domain: "CameraMirrorService", code: -2, userInfo: [NSLocalizedDescriptionKey: "Cannot attach camera input"])
        }

        configured = true
    }
}
