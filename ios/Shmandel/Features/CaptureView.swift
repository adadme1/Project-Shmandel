import SwiftUI
import UIKit

struct ImagePickerRepresentable: UIViewControllerRepresentable {
    let sourceType: UIImagePickerController.SourceType
    let onPicked: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(sourceType) ? sourceType : .photoLibrary
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: ImagePickerRepresentable
        init(_ parent: ImagePickerRepresentable) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage {
                parent.onPicked(img)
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
    @State private var caption = ""
    @State private var attachLocation = true
    @State private var uploading = false
    @State private var errorText: String?
    @State private var pickerSource: UIImagePickerController.SourceType?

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
                                        pickerSource = .camera
                                    }
                                    GlassPillButton(title: "Library", icon: "photo.on.rectangle") {
                                        pickerSource = .photoLibrary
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
                            Task { await upload() }
                        }
                    }
                    .padding(18)
                }
            }
            .navigationTitle("Darkroom")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel", action: onCancel)
                        .foregroundColor(ShmandelColors.onSurfaceMuted)
                }
            }
            .sheet(item: $pickerSource) { source in
                ImagePickerRepresentable(sourceType: source) { image in
                    capturedImage = image
                }
                .ignoresSafeArea()
            }
        }
        .preferredColorScheme(.dark)
    }

    private func upload() async {
        guard let img = capturedImage,
              let jpeg = img.jpegData(compressionQuality: 0.82) else { return }
        uploading = true
        errorText = nil
        defer { uploading = false }

        var lat: Double? = nil
        var lng: Double? = nil
        if attachLocation, let coord = try? await store.location.requestOneShotLocation() {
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

extension UIImagePickerController.SourceType: Identifiable {
    public var id: Int { rawValue }
}
