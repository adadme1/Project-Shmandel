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
    @State private var showGrid = true

    private var flashIcon: String {
        switch controller.flashMode {
        case .on: return "bolt.fill"
        case .off: return "bolt.slash.fill"
        default: return "bolt.badge.a.fill"
        }
    }

    private var flashLabel: String {
        switch controller.flashMode {
        case .on: return "ON"
        case .off: return "OFF"
        default: return "AUTO"
        }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if controller.permissionDenied {
                VStack(spacing: 16) {
                    Image(systemName: "camera.fill")
                        .font(.system(size: 38))
                        .foregroundColor(ShmandelColors.accent)
                        .accessibilityHidden(true)
                    Text("Camera access is disabled in iOS Settings.")
                        .font(ShmandelTypography.body)
                        .foregroundColor(ShmandelColors.onBackground)
                        .multilineTextAlignment(.center)
                    GlassPillButton(title: "Close") { dismiss() }
                }
                .padding(24)
            } else {
                CameraPreviewRepresentable(session: controller.session)
                    .ignoresSafeArea()

                if showGrid {
                    ViewfinderRuleOfThirdsGrid()
                        .ignoresSafeArea()
                }

                VStack {
                    HStack(spacing: 10) {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(width: ShmandelSpacing.minTouchTarget, height: ShmandelSpacing.minTouchTarget)
                                .background(Color.black.opacity(0.55))
                                .clipShape(Circle())
                                .overlay(Circle().stroke(Color.white.opacity(0.22), lineWidth: 0.8))
                        }
                        .buttonStyle(ShmandelPressStyle(scaleAmount: 0.94))
                        .accessibilityLabel("Close camera")

                        Spacer()

                        Button {
                            showGrid.toggle()
                        } label: {
                            Image(systemName: "grid")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(showGrid ? ShmandelColors.accent : .white)
                                .frame(width: ShmandelSpacing.minTouchTarget, height: ShmandelSpacing.minTouchTarget)
                                .background(Color.black.opacity(0.55))
                                .clipShape(Circle())
                                .overlay(
                                    Circle().stroke(
                                        showGrid ? ShmandelColors.accent.opacity(0.55) : Color.white.opacity(0.22),
                                        lineWidth: 0.8
                                    )
                                )
                        }
                        .buttonStyle(ShmandelPressStyle(scaleAmount: 0.94))
                        .accessibilityLabel(showGrid ? "Hide viewfinder grid" : "Show viewfinder grid")

                        if controller.position == .back {
                            Button {
                                controller.cycleFlash()
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: flashIcon)
                                        .font(.system(size: 14, weight: .semibold))
                                        .accessibilityHidden(true)
                                    Text(flashLabel)
                                        .font(.system(.caption2, design: .monospaced).weight(.bold))
                                }
                                .foregroundColor(controller.flashMode == .on ? ShmandelColors.accent : .white)
                                .padding(.horizontal, 12)
                                .frame(minHeight: ShmandelSpacing.minTouchTarget)
                                .background(Color.black.opacity(0.55))
                                .clipShape(Capsule())
                                .overlay(CircleOrCapsuleBorder(highlighted: controller.flashMode == .on))
                            }
                            .buttonStyle(ShmandelPressStyle(scaleAmount: 0.94))
                            .accessibilityLabel("Flash mode \(flashLabel)")
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 14)

                    Spacer()

                    HStack {
                        Color.clear
                            .frame(width: 52, height: 52)

                        Spacer()

                        Button {
                            controller.capturePhoto { image in
                                onCaptured(image)
                                dismiss()
                            }
                        } label: {
                            ZStack {
                                Circle()
                                    .stroke(Color.white.opacity(0.92), lineWidth: 3.5)
                                    .frame(width: 78, height: 78)
                                Circle()
                                    .fill(controller.isCapturing ? ShmandelColors.accent : Color.white)
                                    .frame(width: 64, height: 64)
                            }
                        }
                        .buttonStyle(ShmandelPressStyle(scaleAmount: 0.92))
                        .disabled(controller.isCapturing)
                        .accessibilityLabel("Take Photo")

                        Spacer()

                        Button {
                            controller.flipCamera()
                        } label: {
                            Image(systemName: "arrow.triangle.2.circlepath.camera.fill")
                                .font(.system(size: 19, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(width: 52, height: 52)
                                .background(Color.black.opacity(0.55))
                                .clipShape(Circle())
                                .overlay(Circle().stroke(Color.white.opacity(0.22), lineWidth: 0.8))
                        }
                        .buttonStyle(ShmandelPressStyle(scaleAmount: 0.94))
                        .accessibilityLabel("Switch camera")
                    }
                    .padding(.horizontal, 28)
                    .padding(.bottom, 34)
                }
            }
        }
        .onAppear { controller.start() }
        .onDisappear { controller.stop() }
        .statusBarHidden(true)
    }
}

private struct CircleOrCapsuleBorder: View {
    let highlighted: Bool

    var body: some View {
        Capsule()
            .stroke(
                highlighted ? ShmandelColors.accent.opacity(0.55) : Color.white.opacity(0.22),
                lineWidth: 0.8
            )
    }
}

private struct ViewfinderRuleOfThirdsGrid: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            Path { path in
                path.move(to: CGPoint(x: w / 3, y: 0))
                path.addLine(to: CGPoint(x: w / 3, y: h))
                path.move(to: CGPoint(x: 2 * w / 3, y: 0))
                path.addLine(to: CGPoint(x: 2 * w / 3, y: h))
                path.move(to: CGPoint(x: 0, y: h / 3))
                path.addLine(to: CGPoint(x: w, y: h / 3))
                path.move(to: CGPoint(x: 0, y: 2 * h / 3))
                path.addLine(to: CGPoint(x: w, y: 2 * h / 3))
            }
            .stroke(Color.white.opacity(0.16), lineWidth: 0.6)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct CaptureView: View {
    @ObservedObject var store: ShmandelStore
    let relicId: String?
    let questId: String?
    var initialSource: String? = nil
    var lockedSpicy: Bool = false
    var onSpicyChanged: (Bool) -> Void = { _ in }
    let onDone: () -> Void
    let onCancel: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var capturedImage: UIImage?
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var caption = ""
    @State private var attachLocation = true
    @State private var isSpicy = false
    @State private var uploading = false
    @State private var errorText: String?
    @State private var showCamera = false
    @State private var showPhotoPicker = false
    @State private var didAutoOpen = false
    @FocusState private var captionFocused: Bool

    private var effectiveLockedSpicy: Bool {
        lockedSpicy || (relicId.flatMap { id in store.relics.first(where: { $0.id == id })?.spicy } ?? false)
    }

    private var spicyBinding: Binding<Bool> {
        Binding(
            get: { isSpicy },
            set: { next in
                guard !effectiveLockedSpicy else { return }
                withAnimation(reduceMotion ? nil : ShmandelMotion.gentle) {
                    isSpicy = next
                    if next {
                        attachLocation = false
                    }
                }
                if next {
                    RedRoomHaptics.shared.playTogglePulse()
                }
                onSpicyChanged(next)
            }
        )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                if isSpicy {
                    RedRoomBackdrop()
                    RedRoomVinesOverlay(intensity: 0.72, animated: true)
                        .ignoresSafeArea()
                } else {
                    LiquidBackdrop()
                }

                ScrollView {
                    VStack(spacing: 16) {
                        filmPreviewStage

                        RedRoomToggleCard(
                            isSpicy: spicyBinding,
                            lockedSpicy: effectiveLockedSpicy,
                            disabled: uploading
                        )

                        noteAndLocationCard

                        if let errorText {
                            LiquidGlassCard(cornerRadius: ShmandelRadius.field, highlighted: true) {
                                HStack(spacing: 8) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundColor(ShmandelColors.danger)
                                        .accessibilityHidden(true)
                                    Text(errorText)
                                        .font(.system(.footnote, design: .default))
                                        .foregroundColor(ShmandelColors.onBackground)
                                    Spacer()
                                }
                                .padding(12)
                            }
                        }

                        submitButton
                    }
                    .padding(18)
                }
                .scrollDismissesKeyboard(.interactively)
                .onTapGesture {
                    captionFocused = false
                }
            }
            .animation(reduceMotion ? nil : ShmandelMotion.gentle, value: isSpicy)
            .navigationTitle(isSpicy ? "Red Room" : "Darkroom")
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
                        .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent)
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                NativeCameraView { image in
                    capturedImage = image
                }
            }
            .photosPicker(isPresented: $showPhotoPicker, selection: $selectedPhotoItem, matching: .images)
            .onAppear {
                syncLockedSpicyIfNeeded()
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
            .onChange(of: store.relics) { _ in
                syncLockedSpicyIfNeeded()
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
        .overlay {
            if isSpicy && scenePhase != .active {
                RedRoomPrivacyVeil()
            }
        }
    }

    private var filmPreviewStage: some View {
        CaptureAdaptiveCard(isSpicy: isSpicy) {
            VStack(spacing: 14) {
                if let img = capturedImage {
                    ZStack(alignment: .topTrailing) {
                        AdaptiveAspectLayout(
                            aspectRatio: RelicImageCache.clampedRatio(for: img),
                            maxHeight: 410
                        ) {
                            GeometryReader { geo in
                                Image(uiImage: img)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: geo.size.width, height: geo.size.height)
                                    .clipped()
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(Color.white.opacity(0.22), lineWidth: 0.9)
                        )

                        Button {
                            capturedImage = prepareUploadImage(img, mirrorHorizontally: true, maxDimension: 1440)
                        } label: {
                            Image(systemName: "arrow.left.and.right.righttriangle.left.righttriangle.right.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(width: ShmandelSpacing.minTouchTarget, height: ShmandelSpacing.minTouchTarget)
                                .background(Color.black.opacity(0.62))
                                .clipShape(Circle())
                                .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 0.8))
                        }
                        .buttonStyle(ShmandelPressStyle(scaleAmount: 0.94))
                        .padding(8)
                        .accessibilityLabel("Mirror photo horizontally")
                    }
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill((isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.surfaceVariant).opacity(0.45))
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(
                                (isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent).opacity(0.42),
                                style: StrokeStyle(lineWidth: 1.1, dash: [6, 5])
                            )

                        VStack(spacing: 10) {
                            ZStack {
                                Circle()
                                    .fill((isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.surfaceElevated).opacity(0.92))
                                    .frame(width: 62, height: 62)
                                    .overlay(
                                        Circle().stroke(
                                            (isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent).opacity(0.42),
                                            lineWidth: 1
                                        )
                                    )
                                Image(systemName: isSpicy ? "flame.fill" : "camera.aperture")
                                    .font(.system(size: 28, weight: .semibold))
                                    .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent)
                            }
                            .accessibilityHidden(true)

                            Text(
                                relicId != nil
                                    ? (isSpicy ? "Expose Red Room" : "Respond to Partner's Relic")
                                    : (isSpicy ? "New Red Room Film" : "New Polaroid Relic")
                            )
                            .font(ShmandelTypography.sectionTitle)
                            .foregroundColor(ShmandelColors.onBackground)

                            Text(
                                relicId != nil
                                    ? "Your half stays dark until uploaded."
                                    : "Capture a frame with Camera or pick from Library."
                            )
                            .font(ShmandelTypography.body)
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                            .multilineTextAlignment(.center)
                        }
                        .padding(20)
                    }
                    .frame(minHeight: 224)
                }

                HStack(spacing: 10) {
                    GlassPillButton(title: capturedImage == nil ? "Camera" : "Retake", icon: "camera.fill") {
                        captionFocused = false
                        showCamera = true
                    }
                    .frame(maxWidth: .infinity)

                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        HStack(spacing: 6) {
                            Image(systemName: "photo.on.rectangle")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent)
                                .accessibilityHidden(true)
                            Text("Library")
                                .font(ShmandelTypography.pillLabel)
                                .foregroundColor(ShmandelColors.onBackground)
                        }
                        .padding(.horizontal, 16)
                        .frame(maxWidth: .infinity, minHeight: ShmandelSpacing.minTouchTarget)
                        .background(ShmandelColors.surfaceVariant.opacity(0.90))
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(ShmandelColors.borderStrong, lineWidth: 0.9))
                    }
                    .buttonStyle(ShmandelPressStyle())
                }
            }
            .padding(16)
        }
    }

    private var noteAndLocationCard: some View {
        CaptureAdaptiveCard(isSpicy: isSpicy) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    SectionEyebrow(
                        title: "Memory Note",
                        icon: "quote.opening",
                        tint: isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.onSurfaceMuted
                    )

                    TextField("Add a caption for your frame...", text: $caption)
                        .focused($captionFocused)
                        .submitLabel(.done)
                        .onSubmit { captionFocused = false }
                        .foregroundColor(ShmandelColors.onBackground)
                        .padding(12)
                        .frame(minHeight: ShmandelSpacing.minTouchTarget)
                        .background(
                            (isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.surfaceVariant)
                                .opacity(0.85)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: ShmandelRadius.field, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: ShmandelRadius.field, style: .continuous)
                                .stroke(
                                    captionFocused
                                        ? (isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent)
                                        : ShmandelColors.borderSubtle,
                                    lineWidth: captionFocused ? 1.2 : 0.85
                                )
                        )
                }

                EditorialDivider()

                if isSpicy {
                    HStack(spacing: 8) {
                        Image(systemName: "location.slash.fill")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(ShmandelColors.spicyAccentGlow)
                            .accessibilityHidden(true)
                        Text("GPS coordinates automatically stripped in Red Room")
                            .font(.system(.caption, design: .default).weight(.medium))
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                    }
                    .frame(minHeight: 32)
                } else {
                    Toggle(isOn: $attachLocation) {
                        HStack(spacing: 8) {
                            Image(systemName: "mappin.and.ellipse")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(ShmandelColors.accent)
                                .accessibilityHidden(true)
                            Text("Attach GPS pin to Codex map")
                                .font(ShmandelTypography.body)
                                .foregroundColor(ShmandelColors.onBackground)
                        }
                    }
                    .tint(ShmandelColors.accent)
                }
            }
            .padding(18)
        }
    }

    @ViewBuilder
    private var submitButton: some View {
        let isDisabled = capturedImage == nil || uploading
        if isSpicy {
            Button {
                captionFocused = false
                Task { await upload() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .accessibilityHidden(true)
                    Text(uploading ? "Developing..." : (relicId != nil ? "Reveal Red Room" : "Seal in Red Room"))
                        .font(ShmandelTypography.pillLabel)
                }
                .foregroundColor(ShmandelColors.spicyOnAccent.opacity(isDisabled ? 0.65 : 1.0))
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(
                    Capsule()
                        .fill(ShmandelColors.spicyAccent.opacity(isDisabled ? 0.38 : 1.0))
                        .overlay(
                            Capsule().stroke(ShmandelColors.spicyAccentGlow.opacity(isDisabled ? 0.15 : 0.55), lineWidth: 0.9)
                        )
                )
            }
            .buttonStyle(ShmandelPressStyle())
            .disabled(isDisabled)
        } else {
            AccentPillButton(
                title: uploading ? "Developing..." : (relicId != nil ? "Expose Relic" : "Seal Polaroid"),
                icon: "arrow.up.circle.fill",
                disabled: isDisabled
            ) {
                captionFocused = false
                Task { await upload() }
            }
        }
    }

    private func syncLockedSpicyIfNeeded() {
        if effectiveLockedSpicy && !isSpicy {
            isSpicy = true
            attachLocation = false
            onSpicyChanged(true)
        }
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
        if !isSpicy && attachLocation,
           let coord = try? await store.location.requestOneShotLocation(timeoutSeconds: 2.0) {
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
                jpegData: jpeg,
                isSpicy: isSpicy
            )
            await store.syncAll()
            onDone()
        } catch {
            errorText = error.localizedDescription
        }
    }
}

private struct CaptureAdaptiveCard<Content: View>: View {
    let isSpicy: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        if isSpicy {
            RedRoomGlassCard(vineIntensity: 0.85, animated: true, content: content)
        } else {
            LiquidGlassCard(content: content)
        }
    }
}

private struct RedRoomToggleCard: View {
    @Binding var isSpicy: Bool
    let lockedSpicy: Bool
    let disabled: Bool

    var body: some View {
        CaptureAdaptiveCard(isSpicy: isSpicy) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(isSpicy ? ShmandelColors.spicyAccent.opacity(0.25) : ShmandelColors.surfaceVariant)
                            .frame(width: 38, height: 38)
                        Image(systemName: isSpicy ? "flame.fill" : "flame")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(isSpicy ? ShmandelColors.spicyAccentGlow : ShmandelColors.accent)
                    }
                    .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Red Room")
                            .font(ShmandelTypography.cardTitle)
                            .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent : ShmandelColors.onBackground)
                        Text("Private velvet film mode")
                            .font(.system(.caption, design: .default))
                            .foregroundColor(ShmandelColors.onSurfaceMuted)
                    }

                    Spacer()

                    Toggle("", isOn: $isSpicy)
                        .labelsHidden()
                        .tint(ShmandelColors.spicyAccent)
                        .disabled(lockedSpicy || disabled)
                        .accessibilityLabel("Red Room privacy mode")
                }

                HStack(spacing: 6) {
                    featureChip(icon: "eye.slash", label: "Blurred")
                    featureChip(icon: "hand.tap", label: "Hold Reveal")
                    featureChip(icon: "location.slash", label: "No GPS")
                }

                if lockedSpicy {
                    StatusBadgePill(
                        text: "MATCHING PARTNER SEAL",
                        icon: "lock.fill",
                        foreground: ShmandelColors.spicyAccentGlow,
                        background: ShmandelColors.spicySurfaceElevated.opacity(0.92),
                        border: ShmandelColors.spicyOutline
                    )
                }
            }
            .padding(16)
        }
    }

    private func featureChip(icon: String, label: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .accessibilityHidden(true)
            Text(label)
                .font(.system(.caption2, design: .default).weight(.medium))
        }
        .foregroundColor(isSpicy ? ShmandelColors.spicyOnAccent.opacity(0.92) : ShmandelColors.onSurfaceMuted)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Capsule()
                .fill((isSpicy ? ShmandelColors.spicySurfaceElevated : ShmandelColors.surfaceVariant).opacity(0.75))
                .overlay(
                    Capsule().stroke(isSpicy ? ShmandelColors.spicyOutline : ShmandelColors.borderSubtle, lineWidth: 0.7)
                )
        )
    }
}
