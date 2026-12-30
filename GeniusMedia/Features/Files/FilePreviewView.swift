import SwiftUI
import UIKit

struct FilePreviewView: View {
    let item: FileItem
    let fileURL: URL
    let strings: L10n
    let language: AppLanguage
    let onClose: () -> Void

    @State private var showShare = false

    private var exists: Bool { FileManager.default.fileExists(atPath: fileURL.path) }

    var body: some View {
        ZStack {
            GeniusBackground()
            VStack(spacing: 12) {
                topBar
                if !exists {
                    Spacer()
                    StateView(kind: .error, title: strings.errorTitle, message: strings.itemNotFound, actionTitle: strings.close, action: onClose)
                    Spacer()
                } else {
                    previewContent
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 8)
        }
        .environment(\.layoutDirection, language.layoutDirection)
        .sheet(isPresented: $showShare) {
            ShareSheet(items: [fileURL], onComplete: { showShare = false })
                .environment(\.layoutDirection, language.layoutDirection)
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Button {
                Haptics.impact(.light)
                onClose()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.gmTextPrimary)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.gmCard))
                    .overlay(Circle().stroke(Color.gmSeparator, lineWidth: 1))
            }
            .buttonStyle(PressableButtonStyle())

            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(.gmTextPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text("\(kindLabel) • \(ByteFormatter.string(bytes: item.size, language: language))")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.gmTextSecondary)
            }
            Spacer(minLength: 6)

            Button {
                Haptics.impact(.light)
                showShare = true
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Color.gmGradient))
            }
            .buttonStyle(PressableButtonStyle())
        }
    }

    private var kindLabel: String {
        switch item.category ?? .other {
        case .video: return strings.kindVideo
        case .audio: return strings.kindAudio
        case .image: return strings.kindImage
        case .archive: return strings.kindArchive
        case .document: return strings.kindDocument
        case .other: return strings.kindOther
        }
    }

    @ViewBuilder
    private var previewContent: some View {
        switch item.category ?? .other {
        case .image:
            if let image = UIImage(contentsOfFile: fileURL.path) {
                ZoomableImageView(image: image)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            } else {
                unsupportedView
            }
        case .video, .audio:
            if ["mkv", "avi", "webm", "flv", "wmv", "ogg", "opus", "wma"].contains(item.fileExtension) {
                unsupportedView
            } else {
                playerView
            }
        case .archive, .document, .other:
            QuickLookView(url: fileURL)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color.gmSeparator, lineWidth: 1)
                )
        }
    }

    private var playerView: some View {
        VStack(spacing: 10) {
            PlayerView(url: fileURL)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color.gmAccent.opacity(0.28), lineWidth: 1)
                )
            if item.category == .audio {
                HStack(spacing: 8) {
                    Image(systemName: "music.note")
                        .foregroundColor(.gmAccentBlue)
                    Text(item.name)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundColor(.gmTextSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 6)
            }
        }
    }

    private var unsupportedView: some View {
        GlassCard(cornerRadius: 24, padding: 12) {
            StateView(kind: .empty, title: strings.previewTitle, message: strings.previewUnsupported, actionTitle: nil, action: nil)
        }
    }
}

private struct ZoomableImageView: View {
    let image: UIImage
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1

    var body: some View {
        GeometryReader { geo in
            ScrollView([.horizontal, .vertical], showsIndicators: false) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: geo.size.width * scale, height: geo.size.height * scale)
                    .frame(minWidth: geo.size.width, minHeight: geo.size.height)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            scale = scale > 1 ? 1 : 2.2
                            lastScale = scale
                        }
                    }
            }
            .gesture(
                MagnificationGesture()
                    .onChanged { value in
                        scale = min(max(lastScale * value, 1), 5)
                    }
                    .onEnded { _ in
                        lastScale = scale
                    }
            )
        }
        .background(Color.black.opacity(0.35))
    }
}
