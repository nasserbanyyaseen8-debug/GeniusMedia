import SwiftUI
import UIKit

// MARK: - Real glass blur (UIVisualEffectView)

struct VisualEffectView: UIViewRepresentable {
    var effect: UIVisualEffect
    var alpha: CGFloat = 1

    func makeUIView(context: Context) -> UIVisualEffectView {
        let view = UIVisualEffectView(effect: effect)
        view.alpha = alpha
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: UIVisualEffectView, context: Context) {
        uiView.effect = effect
        uiView.alpha = alpha
    }
}

// MARK: - Cards & containers

struct GlassCard<Content: View>: View {
    var cornerRadius: CGFloat = 24
    var padding: CGFloat = 18
    let content: Content
    @Environment(\.colorScheme) private var colorScheme

    init(cornerRadius: CGFloat = 24, padding: CGFloat = 18, @ViewBuilder content: () -> Content) {
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.gmCard)
                    .shadow(
                        color: colorScheme == .dark ? Color.black.opacity(0.32) : Color(hex: "#6D28D9").opacity(0.08),
                        radius: colorScheme == .dark ? 18 : 16,
                        x: 0,
                        y: 8
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(colorScheme == .dark ? 0.16 : 0.9),
                                Color.gmAccent.opacity(colorScheme == .dark ? 0.32 : 0.12),
                                Color.gmAccentBlue.opacity(colorScheme == .dark ? 0.18 : 0.08)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
    }
}

// MARK: - Buttons

struct GradientButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 18
    var height: CGFloat = 54
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .bold, design: .rounded))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.gmGradient)
                    .opacity(isEnabled ? 1 : 0.45)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(Color.white.opacity(0.22), lineWidth: 1)
            )
            .shadow(color: Color.gmAccent.opacity(isEnabled ? 0.35 : 0), radius: 16, x: 0, y: 8)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct SoftButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 16
    var height: CGFloat = 46
    var tint: Color = .gmAccent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold, design: .rounded))
            .foregroundColor(tint)
            .padding(.horizontal, 14)
            .frame(minHeight: height)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(tint.opacity(0.13))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(tint.opacity(0.24), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

// MARK: - Selection chips

struct SelectChip: View {
    let title: String
    let subtitle: String?
    let systemImage: String?
    let isSelected: Bool
    let isEnabled: Bool
    let action: () -> Void

    init(title: String, subtitle: String? = nil, systemImage: String? = nil, isSelected: Bool, isEnabled: Bool = true, action: @escaping () -> Void) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.isSelected = isSelected
        self.isEnabled = isEnabled
        self.action = action
    }

    var body: some View {
        Button {
            guard isEnabled else { return }
            Haptics.selection()
            action()
        } label: {
            HStack(spacing: 8) {
                if let systemImage = systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 14, weight: .bold))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                    if let subtitle = subtitle {
                        Text(subtitle)
                            .font(.system(size: 11, weight: .medium))
                            .opacity(0.8)
                    }
                }
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16, weight: .bold))
                }
            }
            .foregroundColor(isSelected ? .white : (isEnabled ? .gmTextPrimary : .gmTextTertiary))
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.gmField)
                    if isSelected {
                        RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.gmGradient)
                    }
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(isSelected ? Color.white.opacity(0.2) : Color.gmSeparator.opacity(0.8), lineWidth: 1)
            )
            .opacity(isEnabled ? 1 : 0.55)
        }
        .buttonStyle(PressableButtonStyle())
    }
}

struct FilterChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.selection()
            action()
        } label: {
            Text(title)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundColor(isSelected ? .white : .gmTextSecondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(
                    ZStack {
                        Capsule(style: .continuous).fill(Color.gmCard)
                        if isSelected {
                            Capsule(style: .continuous).fill(Color.gmGradient)
                        }
                    }
                )
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(isSelected ? Color.clear : Color.gmSeparator, lineWidth: 1)
                )
        }
        .buttonStyle(PressableButtonStyle())
    }
}

// MARK: - Section headers

struct SectionTitle: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundColor(.gmTextPrimary)
            if let subtitle = subtitle {
                Text(subtitle)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.gmTextSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ScreenHeader: View {
    let title: String
    let subtitle: String
    var trailingIcon: String? = nil
    var trailingAction: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundColor(.gmTextPrimary)
                Text(subtitle)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.gmTextSecondary)
            }
            Spacer(minLength: 8)
            if let trailingIcon = trailingIcon, let trailingAction = trailingAction {
                Button {
                    Haptics.impact()
                    trailingAction()
                } label: {
                    Image(systemName: trailingIcon)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(.gmAccent)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Color.gmAccent.opacity(0.13)))
                        .overlay(Circle().stroke(Color.gmAccent.opacity(0.22), lineWidth: 1))
                }
                .buttonStyle(PressableButtonStyle())
            }
        }
    }
}

// MARK: - State views (Loading / Empty / Error)

struct StateView: View {
    enum Kind {
        case loading
        case empty
        case error
    }

    let kind: Kind
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(kind == .error ? Color.gmDanger.opacity(0.14) : Color.gmAccent.opacity(0.14))
                    .frame(width: 76, height: 76)
                if kind == .loading {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .gmAccent))
                        .scaleEffect(1.2)
                } else {
                    Image(systemName: kind == .error ? "exclamationmark.triangle.fill" : "tray.fill")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(kind == .error ? .gmDanger : .gmAccent)
                }
            }
            Text(title)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundColor(.gmTextPrimary)
                .multilineTextAlignment(.center)
            Text(message)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.gmTextSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
            if let actionTitle = actionTitle, let action = action {
                Button(actionTitle, action: action)
                    .buttonStyle(SoftButtonStyle(height: 44))
                    .padding(.top, 4)
            }
        }
        .padding(26)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Progress

struct GradientProgressBar: View {
    let progress: Double
    var height: CGFloat = 8
    var tint: LinearGradient = Color.gmGradientHorizontal

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(Color.gmSeparator.opacity(0.65))
                Capsule(style: .continuous)
                    .fill(tint)
                    .frame(width: max(height, geo.size.width * CGFloat(min(max(progress, 0), 1))))
                    .animation(.easeInOut(duration: 0.25), value: progress)
            }
        }
        .frame(height: height)
    }
}

struct BadgePill: View {
    let text: String
    var color: Color = .gmAccent
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 5) {
            if let icon = icon {
                Image(systemName: icon).font(.system(size: 10, weight: .bold))
            }
            Text(text).font(.system(size: 11, weight: .bold, design: .rounded))
        }
        .foregroundColor(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule(style: .continuous).fill(color.opacity(0.14)))
        .overlay(Capsule(style: .continuous).stroke(color.opacity(0.22), lineWidth: 1))
    }
}

// MARK: - Toast

struct ToastMessage: Identifiable, Equatable {
    enum Style { case success, info, error }
    let id = UUID()
    let text: String
    let style: Style
}

struct ToastBanner: View {
    let message: ToastMessage

    private var tint: Color {
        switch message.style {
        case .success: return .gmSuccess
        case .info: return .gmAccentBlue
        case .error: return .gmDanger
        }
    }

    private var icon: String {
        switch message.style {
        case .success: return "checkmark.circle.fill"
        case .info: return "sparkles"
        case .error: return "exclamationmark.triangle.fill"
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(tint)
            Text(message.text)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundColor(.gmTextPrimary)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.gmCardElevated)
                .shadow(color: Color.black.opacity(0.22), radius: 16, x: 0, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(tint.opacity(0.4), lineWidth: 1)
        )
        .padding(.horizontal, 18)
    }
}

struct ToastOverlay: ViewModifier {
    @Binding var message: ToastMessage?

    func body(content: Content) -> some View {
        content.overlay(
            VStack {
                if let message = message {
                    ToastBanner(message: message)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .onTapGesture { withAnimation(.easeOut(duration: 0.2)) { self.message = nil } }
                }
                Spacer()
            }
            .padding(.top, 8)
            .animation(.spring(response: 0.4, dampingFraction: 0.82), value: message)
            .zIndex(99)
        )
    }
}

extension View {
    func toastOverlay(_ message: Binding<ToastMessage?>) -> some View {
        modifier(ToastOverlay(message: message))
    }

    func cardShadow() -> some View {
        shadow(color: Color.black.opacity(0.16), radius: 12, x: 0, y: 6)
    }
}

// MARK: - Remote image (no AsyncImage; iOS 14 compatible)

final class RemoteImageLoader: ObservableObject {
    @Published var image: UIImage?
    private var task: URLSessionDataTask?

    func load(url: URL) {
        task?.cancel()
        image = nil
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        task = URLSession.shared.dataTask(with: request) { [weak self] data, _, _ in
            guard let data = data, let loaded = UIImage(data: data) else { return }
            DispatchQueue.main.async { self?.image = loaded }
        }
        task?.resume()
    }

    deinit { task?.cancel() }
}

struct RemoteImageView: View {
    let url: URL?
    @StateObject private var loader = RemoteImageLoader()

    var body: some View {
        ZStack {
            Color.gmField
            if let image = loader.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.gmTextTertiary)
            }
        }
        .onAppear {
            if let url = url { loader.load(url: url) }
        }
    }
}
