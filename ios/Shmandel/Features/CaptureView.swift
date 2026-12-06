import AVFoundation
import PhotosUI
import SwiftUI
import UIKit

private func prepareUploadImage(_ image: UIImage, mirrorHorizontally: Bool = false, maxDimension: CGFloat = 1440) -> UIImage {
    let origSize = image.size
    let maxSide = max(origSize.width, origSize.height)
    let scale = maxSide > maxDimension ? (maxDimension / maxSide) : 1.0
    let targetSize = CGSize(
        width: max(1, (origSize.width * scale).rounded()),
        height: max(1, (origSize.height * scale).rounded())
    )

    let format = UIGraphicsImageRendererFormat()
    format.scale = 1.0
    format.opaque = true
    let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
    return renderer.image { ctx in
        if mirrorHorizontally {
            ctx.cgContext.translateBy(x: targetSize.width, y: 0)
            ctx.cgContext.scaleBy(x: -1, y: 1)
        }
        image.draw(in: CGRect(origin: .zero, size: targetSize))
    }
}

final class CameraController: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let sessionQueue = DispatchQueue(label: "com.shmandel.camera")

    @Published var position: AVCaptureDevice.Position = .back
    @Published var flashMode: AVCaptureDevice.FlashMode = .auto
    @Published var isCapturing = false
    @Published var permissionDenied = false

    private var onCaptured: ((UIImage) -> Void)?

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndRun()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                if granted {
                    self.configureAndRun()
                } else {
                    DispatchQueue.main.async { self.permissionDenied = true }
                }
            }
        default:
            DispatchQueue.main.async { self.permissionDenied = true }
        }
    }

    func stop() {
        sessionQueue.async {
            if self.session.isRunning {
                self.session.stopRunning()
            }
        }
    }

    func flipCamera() {
        let next: AVCaptureDevice.Position = (position == .back) ? .front : .back
        DispatchQueue.main.async { self.position = next }
        sessionQueue.async {
            self.reconfigureInput(position: next)
        }
    }

    func cycleFlash() {
        let next: AVCaptureDevice.FlashMode
        switch flashMode {
        case .auto: next = .on
        case .on: next = .off
        default: next = .auto
        }
        DispatchQueue.main.async { self.flashMode = next }
    }

    func capturePhoto(completion: @escaping (UIImage) -> Void) {
        guard !isCapturing else { return }
        DispatchQueue.main.async { self.isCapturing = true }
        self.onCaptured = completion

        let currentPos = self.position
        let currentFlash = self.flashMode

        sessionQueue.async {
            if let conn = self.photoOutput.connection(with: .video) {
                if conn.isVideoOrientationSupported {
                    conn.videoOrientation = .portrait
                }
                if conn.isVideoMirroringSupported {
                    conn.isVideoMirrored = (currentPos == .front)
                }
            }
            let settings = AVCapturePhotoSettings()
            if self.photoOutput.supportedFlashModes.contains(currentFlash) && currentPos == .back {
                settings.flashMode = currentFlash
            }
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    private func configureAndRun() {
        sessionQueue.async {
            if self.session.inputs.isEmpty {
                self.session.beginConfiguration()
                self.session.sessionPreset = .photo
                if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: self.position),
                   let input = try? AVCaptureDeviceInput(device: device),
                   self.session.canAddInput(input) {
                    self.session.addInput(input)
                }
                if self.session.canAddOutput(self.photoOutput) {
                    self.session.addOutput(self.photoOutput)
                }
                self.session.commitConfiguration()
            }
            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    private func reconfigureInput(position: AVCaptureDevice.Position) {
        session.beginConfiguration()
        for input in session.inputs {
            session.removeInput(input)
        }
        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
           let input = try? AVCaptureDeviceInput(device: device),
           session.canAddInput(input) {
            session.addInput(input)
        }
        session.commitConfiguration()
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        defer {
            DispatchQueue.main.async { self.isCapturing = false }
        }
        guard error == nil,
              let data = photo.fileDataRepresentation(),
              let raw = UIImage(data: data) else { return }

        let processed = prepareUploadImage(raw, mirrorHorizontally: false, maxDimension: 1440)
        DispatchQueue.main.async {
            self.onCaptured?(processed)
            self.onCaptured = nil
        }
    }
}

private final class PreviewUIView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var videoPreviewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}

private struct CameraPreviewRepresentable: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.backgroundColor = .black
        view.videoPreviewLayer.session = session
        view.videoPreviewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {}
}

struct NativeCameraView: View {
    let onCaptured: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var controller = CameraController()

    private var flashIcon: String {
        switch controller.flashMode {
        case .on: return "bolt.fill"
        case .off: return "bolt.slash.fill"
        default: return "bolt.badge.a.fill"
        }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if controller.permissionDenied {
                VStack(spacing: 14) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 36))
                        .foregroundColor(ShmandelColors.accent)
                    Text("Camera access is disabled in iOS Settings.")
                        .foregroundColor(.white)
                    Button("Close") { dismiss() }
                        .foregroundColor(ShmandelColors.accent)
                }
            } else {
                CameraPreviewRepresentable(session: controller.session)
                    .ignoresSafeArea()

                VStack {
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(12)
                                .background(Color.black.opacity(0.45))
                                .clipShape(Circle())
                        }
                        Spacer()
                        if controller.position == .back {
                            Button {
                                controller.cycleFlash()
                            } label: {
                                Image(systemName: flashIcon)
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundColor(controller.flashMode == .on ? ShmandelColors.accent : .white)
                                    .padding(12)
                                    .background(Color.black.opacity(0.45))
                                    .clipShape(Circle())
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)

                    Spacer()

                    HStack {
                        Spacer()
                            .frame(width: 52)
                        Spacer()
                        Button {
                            controller.capturePhoto { image in
                                onCaptured(image)
                                dismiss()
                            }
                        } label: {
                            ZStack {
                                Circle()
                                    .stroke(Color.white, lineWidth: 4)
                                    .frame(width: 76, height: 76)
                                Circle()
                                    .fill(controller.isCapturing ? ShmandelColors.accent : Color.white)
                                    .frame(width: 64, height: 64)
                            }
                        }
                        .disabled(controller.isCapturing)
                        Spacer()
                        Button {
                            controller.flipCamera()
                        } label: {
                            Image(systemName: "arrow.triangle.2.circlepath.camera.fill")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(width: 52, height: 52)
                                .background(Color.black.opacity(0.45))
                                .clipShape(Circle())
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.bottom, 36)
                }
            }
        }
        .onAppear { controller.start() }
        .onDisappear { controller.stop() }
        .statusBarHidden(true)
    }
}

struct CaptureView: View {
    @ObservedObject var store: ShmandelStore
    let relicId: String?
    let questId: String?
    var initialSource: String? = nil
    let onDone: () -> Void
    let onCancel: () -> Void

    @State private var capturedImage: UIImage?
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var caption = ""
    @State private var attachLocation = true
    @State private var uploading = false
    @State private var errorText: String?
    @State private var showCamera = false
    @State private var showPhotoPicker = false
    @State private var didAutoOpen = false
    @FocusState private var captionFocused: Bool

    var body: some View {
        NavigationStack {
            ZStack {
                LiquidBackdrop()
                ScrollView {
                    VStack(spacing: 16) {
                        LiquidGlassCard {
                            VStack(spacing: 14) {
                                if let img = capturedImage {
                                    ZStack(alignment: .topTrailing) {
                                        Image(uiImage: img)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(height: 300)
                                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                        Button {
                                            capturedImage = prepareUploadImage(img, mirrorHorizontally: true, maxDimension: 1440)
                                        } label: {
                                            Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right.fill")
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundColor(.white)
                                                .padding(8)
                                                .background(Color.black.opacity(0.55))
                                                .clipShape(Circle())
                                        }
                                        .padding(10)
                                    }
                                } else {
                                    VStack(spacing: 10) {
                                        Image(systemName: "camera.aperture")
                                            .font(.system(size: 40))
                                            .foregroundColor(ShmandelColors.accent)
                                        Text(relicId != nil ? "Respond to Partner's Relic" : "New Polaroid Relic")
                                            .font(.system(size: 17, weight: .semibold))
                                            .foregroundColor(ShmandelColors.onBackground)
                                    }
                                    .frame(height: 220)
                                    .frame(maxWidth: .infinity)
                                }

                                HStack(spacing: 10) {
                                    GlassPillButton(title: "Camera", icon: "camera.fill") {
                                        captionFocused = false
                                        showCamera = true
                                    }
                                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                        HStack(spacing: 6) {
                                            Image(systemName: "photo.on.rectangle")
                                                .font(.system(size: 13, weight: .medium))
                                            Text("Library")
                                                .font(.system(size: 13, weight: .semibold))
                                        }
                                        .foregroundColor(ShmandelColors.onBackground)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 10)
                                        .background(ShmandelColors.surfaceVariant.opacity(0.85))
                                        .clipShape(Capsule())
                                        .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
                                    }
                                }
                            }
                            .padding(16)
                        }

                        LiquidGlassCard {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("CAPTION")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                                TextField("Add a memory note...", text: $caption)
                                    .focused($captionFocused)
                                    .submitLabel(.done)
                                    .onSubmit { captionFocused = false }
                                    .foregroundColor(ShmandelColors.onBackground)
                                    .padding(12)
                                    .background(ShmandelColors.surfaceVariant)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))

                                Toggle("Attach GPS pin", isOn: $attachLocation)
                                    .tint(ShmandelColors.accent)
                                    .foregroundColor(ShmandelColors.onBackground)
                                    .font(.system(size: 14))
                            }
                            .padding(16)
                        }

                        if let errorText {
                            Text(errorText)
                                .font(.system(size: 13))
                                .foregroundColor(.red)
                        }

                        AccentPillButton(
                            title: uploading ? "Developing..." : "Upload Relic",
                            icon: "arrow.up.circle.fill",
                            disabled: capturedImage == nil || uploading
                        ) {
                            captionFocused = false
                            Task { await upload() }
                        }
                    }
                    .padding(18)
                }
                .scrollDismissesKeyboard(.interactively)
                .onTapGesture {
                    captionFocused = false
                }
            }
            .navigationTitle("Darkroom")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        captionFocused = false
                        onCancel()
                    }
                    .foregroundColor(ShmandelColors.onSurfaceMuted)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { captionFocused = false }
                        .foregroundColor(ShmandelColors.accent)
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                NativeCameraView { image in
                    capturedImage = image
                }
            }
            .photosPicker(isPresented: $showPhotoPicker, selection: $selectedPhotoItem, matching: .images)
            .onAppear {
                guard !didAutoOpen, capturedImage == nil, let initialSource else { return }
                didAutoOpen = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    if initialSource == "camera" {
                        showCamera = true
                    } else if initialSource == "library" {
                        showPhotoPicker = true
                    }
                }
            }
            .onChange(of: selectedPhotoItem) { newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self),
                       let raw = UIImage(data: data) {
                        let resized = await Task.detached(priority: .userInitiated) {
                            prepareUploadImage(raw, mirrorHorizontally: false)
                        }.value
                        await MainActor.run {
                            capturedImage = resized
                        }
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func upload() async {
        guard let img = capturedImage else { return }
        uploading = true
        errorText = nil
        defer { uploading = false }

        let jpeg = await Task.detached(priority: .userInitiated) {
            prepareUploadImage(img, mirrorHorizontally: false, maxDimension: 1440)
                .jpegData(compressionQuality: 0.76)
        }.value

        guard let jpeg else {
            errorText = "Failed to encode image."
            return
        }

        var lat: Double? = nil
        var lng: Double? = nil
        if attachLocation, let coord = try? await store.location.requestOneShotLocation(timeoutSeconds: 2.0) {
            lat = coord.latitude
            lng = coord.longitude
        }

        do {
            _ = try await store.api.uploadRelic(
                relicId: relicId,
                questId: questId,
                caption: caption,
                lat: lat,
                lng: lng,
                jpegData: jpeg
            )
            await store.syncAll()
            onDone()
        } catch {
            errorText = error.localizedDescription
        }
    }
}
