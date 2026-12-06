import PhotosUI
import SwiftUI
import UIKit

private func prepareUploadImage(_ image: UIImage, mirrorHorizontally: Bool, maxDimension: CGFloat = 1440) -> UIImage {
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

struct CameraPickerRepresentable: UIViewControllerRepresentable {
    let onPicked: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        if picker.sourceType == .camera {
            picker.cameraCaptureMode = .photo
        }
        picker.modalPresentationStyle = .fullScreen
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: CameraPickerRepresentable
        init(_ parent: CameraPickerRepresentable) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage {
                var isFront = (picker.sourceType == .camera && picker.cameraDevice == .front)
                if !isFront, let meta = info[.mediaMetadata] as? [String: Any],
                   let exif = meta["{Exif}"] as? [String: Any],
                   let lens = exif["LensModel"] as? String {
                    isFront = lens.localizedCaseInsensitiveContains("front")
                }
                let processed = prepareUploadImage(img, mirrorHorizontally: isFront)
                parent.onPicked(processed)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

struct CaptureView: View {
    @ObservedObject var store: ShmandelStore
    let relicId: String?
    let questId: String?
    let onDone: () -> Void
    let onCancel: () -> Void

    @State private var capturedImage: UIImage?
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var caption = ""
    @State private var attachLocation = true
    @State private var uploading = false
    @State private var errorText: String?
    @State private var showCamera = false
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
                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(height: 300)
                                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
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
                CameraPickerRepresentable { image in
                    capturedImage = image
                }
                .ignoresSafeArea()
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
