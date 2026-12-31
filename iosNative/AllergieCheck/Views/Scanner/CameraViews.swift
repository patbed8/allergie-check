// CameraViews.swift — Live camera, for barcodes and for label photos

import SwiftUI
import AVFoundation

// MARK: - Access

/// Shows a camera once access is granted, or explains how to allow it.
struct CameraAccess<Camera: View>: View {
    let t: Labels
    @ViewBuilder let camera: () -> Camera

    @State private var status = AVCaptureDevice.authorizationStatus(for: .video)
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch status {
            case .authorized:
                camera()
            case .notDetermined:
                Color.black
                    .task {
                        _ = await AVCaptureDevice.requestAccess(for: .video)
                        status = AVCaptureDevice.authorizationStatus(for: .video)
                    }
            default:
                denied
            }
        }
        .onChange(of: scenePhase) { _, phase in
            // The user may come back from Settings
            if phase == .active { status = AVCaptureDevice.authorizationStatus(for: .video) }
        }
    }

    private var denied: some View {
        VStack(spacing: 10) {
            Text(t.cameraDeniedTitle)
                .font(.title3.bold())
            Text(t.cameraDeniedText)
                .font(.subheadline)
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            } label: {
                Text(t.openSettings)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 22)
                    .frame(minHeight: 48)
                    .background(.white, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(.white)
        .padding(.horizontal, 28)
        .padding(.top, 72)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
    }
}

// MARK: - Shared camera

/// Starting and stopping a session takes time, so both happen in order on one queue.
/// @unchecked: the session is only handed over to call startRunning() and stopRunning().
private struct CaptureSession: @unchecked Sendable {
    let session = AVCaptureSession()
    private static let queue = DispatchQueue(label: "allergie-check.camera")

    func start() { Self.queue.async { if !session.isRunning { session.startRunning() } } }
    func stop() { Self.queue.async { if session.isRunning { session.stopRunning() } } }
}

/// Rear camera that runs only while it is on screen and wanted.
class CameraViewController: UIViewController {
    private let capture = CaptureSession()
    private var isOnScreen = false
    private(set) var isRunning = false
    private(set) var previewLayer: AVCaptureVideoPreviewLayer?

    var session: AVCaptureSession { capture.session }
    var isWanted = true { didSet { if isWanted != oldValue { refresh() } } }
    var torchOn = false { didSet { if torchOn != oldValue { applyTorch() } } }

    /// To add an output, in subclasses.
    func addOutput() {}
    func didStart() {}

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        guard let device = Self.device,
              let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else { return }
        session.addInput(input)
        addOutput()

        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(layer)
        previewLayer = layer
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        isOnScreen = true
        refresh()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        isOnScreen = false
        refresh()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    private static var device: AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
    }

    private func refresh() {
        let shouldRun = isWanted && isOnScreen && previewLayer != nil
        guard shouldRun != isRunning else { return }
        isRunning = shouldRun
        if shouldRun {
            capture.start()
            didStart()
        } else {
            capture.stop()
        }
        applyTorch()
    }

    private func applyTorch() {
        guard let device = Self.device, device.hasTorch, (try? device.lockForConfiguration()) != nil else { return }
        device.torchMode = torchOn && isRunning ? .on : .off
        device.unlockForConfiguration()
    }
}

// MARK: - Barcode

struct BarcodeCamera: UIViewControllerRepresentable {
    let isActive: Bool
    let torchOn: Bool
    let onBarcode: (String) -> Void

    func makeUIViewController(context: Context) -> BarcodeViewController { BarcodeViewController() }

    func updateUIViewController(_ controller: BarcodeViewController, context: Context) {
        controller.onBarcode = onBarcode
        controller.isWanted = isActive
        controller.torchOn = torchOn
    }
}

final class BarcodeViewController: CameraViewController {
    var onBarcode: ((String) -> Void)?

    /// The camera stays open after a scan: a product still in front of it must not be read again
    /// until it has left the image for a moment.
    private var lastCode: String?
    private var lastSeen = Date.distantPast
    private var isPaused = false

    override func addOutput() {
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.ean13, .ean8, .upce]
    }

    override func didStart() {
        isPaused = false
        lastSeen = Date(timeIntervalSinceNow: 1.5) // time for the camera to start
    }

    private func found(_ code: String, in area: CGRect) {
        // The image is cropped to fill the screen: ignore the codes that are out of sight
        guard isRunning, !isPaused, let previewLayer,
              view.bounds.intersects(previewLayer.layerRectConverted(fromMetadataOutputRect: area)) else { return }
        let isSame = code == lastCode && Date().timeIntervalSince(lastSeen) < 2
        lastSeen = Date()
        guard !isSame else { return }
        lastCode = code
        isPaused = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        onBarcode?(code)
    }
}

// nonisolated: avoids Swift 6 concurrency issues with the delegate
extension BarcodeViewController: AVCaptureMetadataOutputObjectsDelegate {
    nonisolated func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let value = object.stringValue else { return }
        let area = object.bounds
        DispatchQueue.main.async { [weak self] in self?.found(value, in: area) }
    }
}

// MARK: - Label photo

/// Lets a SwiftUI button take the photo.
@MainActor
final class Shutter {
    fileprivate weak var camera: PhotoViewController?

    func press() { camera?.takePhoto() }
}

struct PhotoCamera: UIViewControllerRepresentable {
    let isActive: Bool
    let torchOn: Bool
    let shutter: Shutter
    let onPhoto: (UIImage) -> Void

    func makeUIViewController(context: Context) -> PhotoViewController { PhotoViewController() }

    func updateUIViewController(_ controller: PhotoViewController, context: Context) {
        shutter.camera = controller
        controller.onPhoto = onPhoto
        controller.isWanted = isActive
        controller.torchOn = torchOn
    }
}

final class PhotoViewController: CameraViewController {
    var onPhoto: ((UIImage) -> Void)?

    private let photoOutput = AVCapturePhotoOutput()
    private var isTaking = false

    override func addOutput() {
        if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }
    }

    override func didStart() { isTaking = false }

    func takePhoto() {
        // Taking a photo without a running camera would stop the app
        guard isRunning, session.isRunning, !isTaking,
              photoOutput.connection(with: .video)?.isActive == true else { return }
        isTaking = true
        photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
    }

    private func finish(_ image: UIImage?) {
        isTaking = false
        if let image { onPhoto?(image) }
    }
}

extension PhotoViewController: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let image = photo.fileDataRepresentation().flatMap { UIImage(data: $0) }
        DispatchQueue.main.async { [weak self] in self?.finish(image) }
    }
}
