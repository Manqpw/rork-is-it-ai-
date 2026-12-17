import PhotosUI
import SwiftUI
import UIKit

private enum TriggerMode: String, CaseIterable, Identifiable {
    case actionButton, backTap, controlCenter

    var id: String { rawValue }

    var title: String {
        switch self {
        case .actionButton: "Action Button"
        case .backTap: "Back Tap"
        case .controlCenter: "Control Center"
        }
    }

    var symbol: String {
        switch self {
        case .actionButton: "button.vertical.left.press.fill"
        case .backTap: "hand.tap.fill"
        case .controlCenter: "switch.2"
        }
    }

    var headline: String {
        switch self {
        case .actionButton: "One-Tap AI Scan"
        case .backTap: "Double-Tap AI Scan"
        case .controlCenter: "Control Center Scan"
        }
    }

    var detail: String {
        switch self {
        case .actionButton: "Press the Action Button to check anything on your screen."
        case .backTap: "Double-tap the back of your iPhone to check anything on screen."
        case .controlCenter: "Add the shortcut to Control Center for a one-tap check."
        }
    }
}

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Binding var selectedTab: AppTab
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var triggerMode: TriggerMode = DeviceInfo.hasActionButton ? .actionButton : .backTap
    @State private var pasteError: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    header
                    heroCard
                    DarkCTAButton(title: model.hasUsedShortcut ? "Open Setup" : "Set Up One-Tap Shortcut") {
                        selectedTab = .setup
                    }
                    quickActions
                    if let pasteError {
                        Text(pasteError)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Palette.caution)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    recent
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
            .background(ScanlineBackground())
            .navigationDestination(for: CheckRecord.self) { record in
                CheckDetailView(record: record)
            }
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        await model.check(imageData: data, source: .library)
                    }
                    pickerItem = nil
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { data in
                    showCamera = false
                    guard let data else { return }
                    Task { await model.check(imageData: data, source: .library) }
                }
                .ignoresSafeArea()
            }
            .overlay {
                if model.isChecking {
                    ZStack {
                        Color.black.opacity(0.45).ignoresSafeArea()
                        VStack(spacing: 14) {
                            ProgressView()
                                .controlSize(.large)
                                .tint(Palette.accent)
                            Text("Scanning…")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(Palette.text)
                        }
                        .padding(28)
                        .glassCard(cornerRadius: 24)
                    }
                    .transition(.opacity)
                }
            }
            .animation(.snappy, value: model.isChecking)
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            Text("Is it AI?")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(Palette.text)
            Spacer()
            StatusPill(title: "Ready", color: Palette.signal)
        }
        .padding(.top, 4)
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(triggerMode.headline)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(Palette.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(triggerMode.detail)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Palette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                ActionPhoneArt(mode: triggerMode)
                    .frame(width: 92, height: 140)
            }

            HStack(spacing: 6) {
                ForEach(TriggerMode.allCases) { mode in
                    Button {
                        withAnimation(.snappy) { triggerMode = mode }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: mode.symbol)
                            if mode == triggerMode {
                                Text(mode.title)
                                    .lineLimit(1)
                            }
                        }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(mode == triggerMode ? Palette.text : Palette.textSecondary)
                        .padding(.horizontal, mode == triggerMode ? 14 : 12)
                        .frame(minHeight: 36)
                        .background(mode == triggerMode ? Palette.accent : Color.clear, in: .capsule)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .frame(maxWidth: .infinity)
            .background(Palette.surface, in: .capsule)
        }
        .padding(18)
        .glassCard(cornerRadius: 28)
    }

    private var quickActions: some View {
        HStack(spacing: 12) {
            PhotosPicker(selection: $pickerItem, matching: .any(of: [.images, .screenshots])) {
                QuickActionTile(symbol: "photo.on.rectangle", title: "Photos")
            }
            .buttonStyle(PressableStyle())
            .disabled(model.isChecking)

            Button {
                showCamera = true
            } label: {
                QuickActionTile(symbol: "camera", title: "Camera")
            }
            .buttonStyle(PressableStyle())
            .disabled(model.isChecking)

            Button {
                pasteFromClipboard()
            } label: {
                QuickActionTile(symbol: "doc.on.clipboard", title: "Paste")
            }
            .buttonStyle(PressableStyle())
            .disabled(model.isChecking)
        }
    }

    private func pasteFromClipboard() {
        pasteError = nil
        if let data = UIPasteboard.general.image?.jpegData(compressionQuality: 0.92) {
            Task { await model.check(imageData: data, source: .library) }
            return
        }
        pasteError = "No image on the clipboard."
    }

    @ViewBuilder
    private var recent: some View {
        if let record = model.records.first {
            NavigationLink(value: record) {
                RecordRow(record: record, showsRelativeTime: true)
                    .glassCard(cornerRadius: 22)
            }
            .buttonStyle(PressableStyle())
        } else {
            VStack(spacing: 10) {
                Image(systemName: "viewfinder")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Palette.textSecondary)
                Text("No scans yet")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Palette.text)
                Text("Set up one-tap checking, or scan a photo above.")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Palette.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(28)
            .frame(maxWidth: .infinity)
            .glassCard(cornerRadius: 22)
        }
    }
}

private struct QuickActionTile: View {
    let symbol: String
    let title: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Palette.text)
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Palette.text)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 104)
        .background(
            LinearGradient(colors: [Palette.surfaceElevated, Palette.surfaceRaised], startPoint: .top, endPoint: .bottom),
            in: .rect(cornerRadius: 22, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(
                    LinearGradient(colors: [Color.white.opacity(0.18), Color.white.opacity(0.05)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 1
                )
        }
    }
}

private struct ActionPhoneArt: View {
    let mode: TriggerMode
    @State private var pulse = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.42, green: 0.43, blue: 0.45), Color(red: 0.22, green: 0.23, blue: 0.25)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.45), radius: 16, y: 8)

            Capsule()
                .fill(Color.black.opacity(0.35))
                .frame(width: 38, height: 10)
                .offset(y: -52)

            if mode == .actionButton {
                Capsule()
                    .fill(Palette.accent)
                    .frame(width: 7, height: 28)
                    .shadow(color: Palette.accent.opacity(0.9), radius: pulse ? 14 : 4)
                    .offset(x: -40, y: -28)
                ForEach(0..<2, id: \.self) { ring in
                    Circle()
                        .stroke(Palette.accent.opacity(0.7), lineWidth: 1.5)
                        .frame(width: 18, height: 18)
                        .scaleEffect(pulse ? 3.4 : 0.7)
                        .opacity(pulse ? 0 : 0.9)
                        .offset(x: -40, y: -28)
                        .animation(.easeOut(duration: 1.3).repeatForever(autoreverses: false).delay(Double(ring) * 0.25), value: pulse)
                }
            } else if mode == .backTap {
                ForEach(0..<2, id: \.self) { ring in
                    Circle()
                        .stroke(Palette.accent, lineWidth: 1.5)
                        .frame(width: 16, height: 16)
                        .scaleEffect(pulse ? 3.2 : 0.6)
                        .opacity(pulse ? 0 : 0.85)
                        .animation(.easeOut(duration: 1.2).repeatForever(autoreverses: false).delay(Double(ring) * 0.2), value: pulse)
                }
            } else {
                Image(systemName: "switch.2")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(Palette.accent)
                    .shadow(color: Palette.accent.opacity(0.7), radius: pulse ? 12 : 4)
            }
        }
        .onAppear { pulse = true }
        .accessibilityHidden(true)
    }
}

/// Camera capture bridge for the Scan quick action.
private struct CameraPicker: UIViewControllerRepresentable {
    var onComplete: (Data?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.delegate = context.coordinator
        picker.allowsEditing = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onComplete: onComplete) }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let onComplete: (Data?) -> Void
        init(onComplete: @escaping (Data?) -> Void) { self.onComplete = onComplete }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onComplete(nil)
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let image = (info[.editedImage] ?? info[.originalImage]) as? UIImage
            onComplete(image?.jpegData(compressionQuality: 0.92))
        }
    }
}
