import AVFoundation
import Combine
import SwiftUI

/// The camera as a bottom sheet, the size of the photo picker. The photo is what the preview shows.
struct CameraSheet: View {
    let onCapture: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var camera = CameraModel()
    @State private var zoomAtStart: CGFloat?

    var body: some View {
        ZStack {
            CameraPreview(view: camera.preview)
                .ignoresSafeArea()
                .gesture(MagnifyGesture()
                    .onChanged { value in
                        let start = zoomAtStart ?? camera.zoom
                        zoomAtStart = start
                        camera.zoom = start * value.magnification
                    }
                    .onEnded { _ in zoomAtStart = nil })
                .accessibilityLabel("Vista de la cámara")
            if let error = camera.error {
                Text(error)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .padding(32)
            }
            VStack {
                Spacer()
                HStack {
                    button("xmark", "Cerrar") { dismiss() }
                    Spacer()
                    Button(action: capture) {
                        Circle()
                            .fill(.white)
                            .padding(6)
                            .overlay { Circle().strokeBorder(.white, lineWidth: 3) }
                            .frame(width: 70, height: 70)
                    }
                    .buttonStyle(.plain)
                    .disabled(!camera.isReady)
                    .opacity(camera.isReady ? 1 : 0.4)
                    .accessibilityLabel("Tomar foto")
                    Spacer()
                    button("arrow.triangle.2.circlepath", "Cambiar de cámara", action: camera.flip)
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 12)
            }
        }
        .foregroundStyle(.white)
        .background(.black)
        .presentationDetents([.fraction(0.45), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(.black)
        .onAppear(perform: camera.start)
        .onDisappear(perform: camera.stop)
    }

    private func button(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 46, height: 46)
                .background(.black.opacity(0.45), in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func capture() {
        camera.capture { image in
            onCapture(image)
            dismiss()
        }
    }
}

private struct CameraPreview: UIViewRepresentable {
    let view: PreviewView

    func makeUIView(context: Context) -> PreviewView { view }
    func updateUIView(_ view: PreviewView, context: Context) {}
}

private final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}

private final class CameraModel: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    @Published private(set) var isReady = false
    @Published private(set) var error: String?

    let preview = PreviewView()
    /// Starting and stopping block, so they run in order on their own queue.
    private nonisolated(unsafe) let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "makima.camera")
    private let output = AVCapturePhotoOutput()
    private var device: AVCaptureDevice?
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var visibleArea = CGRect(x: 0, y: 0, width: 1, height: 1)
    private var completion: ((UIImage) -> Void)?

    var zoom: CGFloat {
        get { device?.videoZoomFactor ?? 1 }
        set {
            guard let device, (try? device.lockForConfiguration()) != nil else { return }
            device.videoZoomFactor = min(max(newValue, 1), min(device.maxAvailableVideoZoomFactor, 8))
            device.unlockForConfiguration()
        }
    }

    func start() {
        preview.previewLayer.session = session
        preview.previewLayer.videoGravity = .resizeAspectFill
        if session.inputs.isEmpty { use(.back) }
        guard device != nil else { return }
        queue.async { [weak self, session] in
            session.startRunning()
            let isRunning = session.isRunning
            Task { @MainActor [weak self] in
                self?.isReady = isRunning
                if !isRunning { self?.error = "La cámara no está disponible ahora. Ciérrala e inténtalo de nuevo." }
            }
        }
    }

    func stop() {
        isReady = false
        queue.async { [session] in session.stopRunning() }
    }

    func flip() {
        guard isReady, completion == nil else { return }
        use(device?.position == .front ? .back : .front)
    }

    private func use(_ position: AVCaptureDevice.Position) {
        guard let next = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
              let input = try? AVCaptureDeviceInput(device: next) else {
            if device == nil { error = "Este dispositivo no tiene una cámara disponible." }
            return
        }
        session.beginConfiguration()
        session.sessionPreset = .photo
        session.inputs.forEach(session.removeInput)
        if session.canAddInput(input) { session.addInput(input) }
        if session.outputs.isEmpty, session.canAddOutput(output) { session.addOutput(output) }
        // Selfies come out as the preview shows them.
        if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = position == .front
        }
        session.commitConfiguration()
        device = next
        rotation = AVCaptureDevice.RotationCoordinator(device: next, previewLayer: preview.previewLayer)
    }

    func capture(_ completion: @escaping (UIImage) -> Void) {
        guard isReady, self.completion == nil, let connection = output.connection(with: .video) else { return }
        self.completion = completion
        error = nil
        if let angle = rotation?.videoRotationAngleForHorizonLevelCapture, connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
        visibleArea = preview.previewLayer.metadataOutputRectConverted(fromLayerRect: preview.bounds)
        let settings = AVCapturePhotoSettings()
        if output.supportedFlashModes.contains(.auto) { settings.flashMode = .auto }
        output.capturePhoto(with: settings, delegate: self)
    }

    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {
        let data = photo.fileDataRepresentation()
        Task { @MainActor in finish(data) }
    }

    private func finish(_ data: Data?) {
        let completion = completion
        self.completion = nil
        guard let data, let image = UIImage(data: data) else {
            error = "No se pudo tomar la foto. Inténtalo de nuevo."
            return
        }
        completion?(cropped(image))
    }

    /// The sensor sees more than the sheet shows. Both rectangles are centered, so only the size matters.
    private func cropped(_ image: UIImage) -> UIImage {
        let isPortrait = image.size.height > image.size.width
        // The visible area comes in the sensor's own orientation, which is landscape.
        let width = image.size.width * (isPortrait ? visibleArea.height : visibleArea.width)
        let height = image.size.height * (isPortrait ? visibleArea.width : visibleArea.height)
        guard width > 1, height > 1 else { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { _ in
            image.draw(at: CGPoint(x: (width - image.size.width) / 2, y: (height - image.size.height) / 2))
        }
    }
}
