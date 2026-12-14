import SwiftUI
import WebKit

struct TrailerLink: Identifiable {
    let key: String
    var id: String { key }
}

extension Binding where Value == TrailerLink? {
    /// Открыть или закрыть без системного выезда снизу: экран просто темнеет.
    @MainActor func present(_ link: TrailerLink?) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { wrappedValue = link }
    }
}

extension View {
    func trailerPlayer(_ link: Binding<TrailerLink?>) -> some View {
        fullScreenCover(item: link) { item in
            TrailerPlayer(videoKey: item.key) { link.present(nil) }
                .presentationBackground(.clear)
        }
    }
}

/// Стеклянная капсула «▶ Trailer»: на главной и на странице фильма.
struct TrailerButton: View {
    var height: CGFloat = 44
    var padding: CGFloat = 22
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Trailer", systemImage: "play.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.primary)
                .lineLimit(1)
                .padding(.horizontal, padding)
                .frame(height: height)
                .glassCapsule()
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Трейлер поверх затемнённого экрана в официальном встроенном плеере YouTube.
/// Правила YouTube: ничего не класть поверх плеера и не прятать его элементы, поэтому крестик стоит отдельно над ним.
struct TrailerPlayer: View {
    let videoKey: String
    var onClose: () -> Void
    @State private var shown = false

    var body: some View {
        GeometryReader { geo in
            // 16:9 во всю ширину, но так, чтобы поместиться и в повёрнутом экране.
            let width = min(geo.size.width, (geo.size.height - 130) * 16 / 9)
            ZStack {
                Color.black.opacity(0.9)
                    .ignoresSafeArea()
                    .onTapGesture(perform: onClose)
                    .accessibilityHidden(true)
                VStack(alignment: .trailing, spacing: 14) {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .glassCircle()
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 14)
                    .accessibilityLabel("Close")

                    YouTubeEmbed(videoKey: videoKey)
                        .frame(width: width, height: width * 9 / 16)
                        .background(Color.black)
                }
                // Крестик сверху, а плеер ровно по центру экрана.
                .offset(y: -29)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .environment(\.colorScheme, .dark)
        .opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.easeOut(duration: 0.25)) { shown = true } }
        .accessibilityAction(.escape, onClose)
    }
}

private struct YouTubeEmbed: UIViewRepresentable {
    let videoKey: String

    /// YouTube требует, чтобы приложение представлялось в Referer своим bundle id в виде https-адреса.
    private var appURL: String { "https://\((Bundle.main.bundleIdentifier ?? "app.novistar").lowercased())" }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        // Видео запускается сразу: пользователь уже нажал «Trailer».
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.preferences.isElementFullscreenEnabled = true
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.isOpaque = false
        view.backgroundColor = .black
        view.scrollView.isScrollEnabled = false
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator

        let key = videoKey.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        let html = """
            <!doctype html><meta name="viewport" content="width=device-width, initial-scale=1">
            <style>html,body{margin:0;height:100%;background:#000}iframe{border:0;width:100%;height:100%}</style>
            <iframe src="https://www.youtube.com/embed/\(key)?autoplay=1&playsinline=1&origin=\(appURL)"
              referrerpolicy="strict-origin-when-cross-origin"
              allow="autoplay; encrypted-media; fullscreen; picture-in-picture" allowfullscreen></iframe>
            """
        view.loadHTMLString(html, baseURL: URL(string: appURL))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}

    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        // Останавливаем звук сразу при закрытии.
        view.loadHTMLString("", baseURL: nil)
    }

    /// Ссылки из плеера («Watch on YouTube», логотип) открываются в YouTube, а не внутри окошка.
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        func webView(
            _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
            decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
        ) {
            if action.navigationType == .linkActivated, let url = action.request.url {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        }

        func webView(
            _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
            for action: WKNavigationAction, windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if let url = action.request.url { UIApplication.shared.open(url) }
            return nil
        }
    }
}
