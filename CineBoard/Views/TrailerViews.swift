import SwiftUI
import WebKit

/// Встроенный официальный плеер YouTube (IFrame API). Видео не скачивается и не подменяется — это обычный встроенный плеер.
struct YouTubePlayerView: UIViewRepresentable {
    let videoKey: String
    var muted: Bool
    var controls = false
    var loop = true
    /// Состояние плеера YouTube: 1 — играет, 2 — пауза, 0 — закончилось, 3 — буферизация.
    var onState: (Int) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(onState: onState, muted: muted) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let controller = WKUserContentController()
        controller.add(WeakHandler(context.coordinator), name: "yt")
        config.userContentController = controller
        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.clipsToBounds = true
        web.backgroundColor = .clear
        web.scrollView.isScrollEnabled = false
        web.scrollView.backgroundColor = .clear
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.loadHTMLString(html, baseURL: URL(string: "https://www.youtube-nocookie.com"))
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        let coordinator = context.coordinator
        coordinator.onState = onState
        if coordinator.muted != muted {
            coordinator.muted = muted
            web.evaluateJavaScript("setMuted(\(muted))")
        }
    }

    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinator) {
        web.configuration.userContentController.removeScriptMessageHandler(forName: "yt")
        web.stopLoading()
    }

    private var html: String {
        let loopVars = loop ? ",loop:1,playlist:'\(videoKey)'" : ""
        return """
            <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
            <style>
            html,body{margin:0;padding:0;height:100%;background:transparent;overflow:hidden}
            #p{position:absolute;top:0;left:50%;height:100%;width:177.78vh;transform:translateX(-50%);border:0}
            </style></head><body><div id="p"></div>
            <script src="https://www.youtube.com/iframe_api"></script>
            <script>
            var player;
            function onYouTubeIframeAPIReady(){
              player=new YT.Player('p',{videoId:'\(videoKey)',
                playerVars:{autoplay:1,mute:\(muted ? 1 : 0),controls:\(controls ? 1 : 0),playsinline:1,modestbranding:1,rel:0,
                  iv_load_policy:3,cc_load_policy:0,disablekb:\(controls ? 0 : 1),fs:0,origin:'https://www.youtube-nocookie.com'\(loopVars)},
                events:{onReady:function(e){e.target.playVideo();},
                  onStateChange:function(e){window.webkit.messageHandlers.yt.postMessage({state:e.data});}}});
            }
            function setMuted(m){ if(!player) return; if(m){player.mute();}else{player.unMute();player.setVolume(100);} }
            </script></body></html>
            """
    }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        var onState: (Int) -> Void
        var muted: Bool

        init(onState: @escaping (Int) -> Void, muted: Bool) {
            self.onState = onState
            self.muted = muted
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let state = body["state"] as? Int else { return }
            DispatchQueue.main.async { self.onState(state) }
        }
    }

    /// `WKUserContentController` держит обработчик сильной ссылкой; прокси разрывает цикл.
    private final class WeakHandler: NSObject, WKScriptMessageHandler {
        weak var target: WKScriptMessageHandler?
        init(_ target: WKScriptMessageHandler) { self.target = target }
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            target?.userContentController(controller, didReceive: message)
        }
    }
}

/// Шапка страницы: широкий кадр, а если есть трейлер — беззвучно играющий трейлер. Внизу затухает в чёрный;
/// при протягивании вниз увеличивается. Значок звука включает звук, нажатие на шапку открывает трейлер.
struct DetailHeader: View {
    let backdropPath: String?
    let trailerKey: String?
    @Binding var muted: Bool
    var onOpenTrailer: () -> Void
    @State private var playing = false
    @State private var revealTask: Task<Void, Never>?
    static let scrollSpace = "movieScroll"

    var body: some View {
        if backdropPath != nil || trailerKey != nil {
            Color.clear
                .aspectRatio(16 / 10, contentMode: .fit)
                .overlay {
                    GeometryReader { geo in
                        let pulled = max(0, geo.frame(in: .named(Self.scrollSpace)).minY)
                        ZStack {
                            if let url = TMDBImage.url(backdropPath, .w780) {
                                RemoteImage(url: url) { Color(.secondarySystemBackground) }
                            } else {
                                Color(.secondarySystemBackground)
                            }
                            if let trailerKey {
                                YouTubePlayerView(videoKey: trailerKey, muted: muted) { state in
                                    // Видео показываем, когда оно уже играет секунду-другую: так не мелькают подсказки плеера.
                                    revealTask?.cancel()
                                    if state == 1 {
                                        revealTask = Task {
                                            try? await Task.sleep(for: .seconds(1.3))
                                            if !Task.isCancelled { playing = true }
                                        }
                                    } else {
                                        playing = false
                                    }
                                }
                                    .opacity(playing ? 1 : 0)
                                    .animation(.easeIn(duration: 0.6), value: playing)
                                    .allowsHitTesting(false)
                            }
                            LinearGradient(
                                stops: [
                                    .init(color: Color(.systemBackground).opacity(0.0), location: 0.0),
                                    .init(color: Color(.systemBackground).opacity(0.0), location: 0.5),
                                    .init(color: Color(.systemBackground).opacity(0.7), location: 0.82),
                                    .init(color: Color(.systemBackground), location: 1.0),
                                ], startPoint: .top, endPoint: .bottom)
                            if trailerKey != nil {
                                Color.clear.contentShape(Rectangle()).onTapGesture(perform: onOpenTrailer)
                                    .accessibilityLabel("Play trailer")
                                    .accessibilityAddTraits(.isButton)
                            }
                        }
                        .frame(width: geo.size.width, height: geo.size.height + pulled)
                        .clipShape(Rectangle())
                        .offset(y: -pulled)
                        .overlay(alignment: .bottomTrailing) {
                            if trailerKey != nil, playing {
                                Button { muted.toggle() } label: {
                                    Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .frame(width: 38, height: 38)
                                        .glassCircle()
                                }
                                .buttonStyle(.plain)
                                .padding(.trailing, 16)
                                .padding(.bottom, 64)
                                .accessibilityLabel(muted ? "Turn sound on" : "Turn sound off")
                            }
                        }
                    }
                }
        }
    }
}

/// Полный трейлер: «съезжает» сверху на весь экран, звук включён. Закрывается крестиком или жестом вверх.
struct TrailerOverlay: View {
    let video: TitleVideo
    let title: String
    var onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 14) {
                Spacer()
                YouTubePlayerView(videoKey: video.key, muted: false, controls: true, loop: false)
                    .aspectRatio(16 / 9, contentMode: .fit)
                VStack(spacing: 4) {
                    Text(title).font(.headline)
                    Text(video.name).font(.footnote).foregroundStyle(.secondary)
                }
                .padding(.horizontal)
                if let url = URL(string: "https://www.youtube.com/watch?v=\(video.key)") {
                    Link(destination: url) {
                        Label("Watch on YouTube", systemImage: "arrow.up.right.square").font(.footnote.weight(.semibold))
                    }
                }
                Spacer()
                Image(systemName: "chevron.compact.up").font(.title).foregroundStyle(.tertiary).padding(.bottom, 28)
            }
            VStack {
                HStack {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.headline)
                            .frame(width: 44, height: 44)
                            .glassCircle()
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close trailer")
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                Spacer()
            }
        }
        .foregroundStyle(.white)
        .gesture(DragGesture().onEnded { if $0.translation.height < -70 { onClose() } })
    }
}
