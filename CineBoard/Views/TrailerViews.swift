import AVFoundation
import SwiftUI
import WebKit

/// Встроенный официальный плеер YouTube (IFrame API). Видео не скачивается и не подменяется — это обычный встроенный плеер.
struct YouTubePlayerView: UIViewRepresentable {
    let videoKey: String
    var muted: Bool
    var controls = false
    var loop = true
    /// Увеличение видео: убирает чёрные полосы сверху и снизу, которые встроены в сами трейлеры.
    var zoom: CGFloat = 1
    /// Состояние плеера YouTube: 1 — играет, 2 — пауза, 0 — закончилось, 3 — буферизация.
    var onState: (Int) -> Void = { _ in }

    func makeCoordinator() -> Coordinator {
        Coordinator(key: videoKey, controls: controls, loop: loop, zoom: zoom, muted: muted, onState: onState)
    }

    func makeUIView(context: Context) -> WKWebView {
        if !muted { Coordinator.activateAudio() }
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
        context.coordinator.load(into: web, muted: muted, start: 0)
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        let coordinator = context.coordinator
        coordinator.onState = onState
        if coordinator.muted != muted {
            coordinator.muted = muted
            coordinator.apply(muted: muted, on: web)
        }
    }

    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinator) {
        web.configuration.userContentController.removeScriptMessageHandler(forName: "yt")
        web.stopLoading()
    }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        var onState: (Int) -> Void
        var muted: Bool
        private let key: String
        private let controls: Bool
        private let loop: Bool
        private let zoom: CGFloat

        init(key: String, controls: Bool, loop: Bool, zoom: CGFloat, muted: Bool, onState: @escaping (Int) -> Void) {
            self.key = key
            self.controls = controls
            self.loop = loop
            self.zoom = zoom
            self.muted = muted
            self.onState = onState
        }

        /// Без этого звук игнорирует переключатель «без звука» на телефоне и может не включаться.
        static func activateAudio() {
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.playback, mode: .moviePlayback)
            try? session.setActive(true)
        }

        func load(into web: WKWebView, muted: Bool, start: Double) {
            web.loadHTMLString(html(muted: muted, start: start), baseURL: URL(string: "https://www.youtube-nocookie.com"))
        }

        /// Выключить звук можно всегда; включить — пробуем скриптом, а если iOS не пустил, пересоздаём плеер со звуком.
        func apply(muted: Bool, on web: WKWebView) {
            if muted {
                web.evaluateJavaScript("setMuted(true)")
                return
            }
            Self.activateAudio()
            web.evaluateJavaScript("setMuted(false)")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self, weak web] in
                guard let self, let web, !self.muted else { return }
                web.evaluateJavaScript("player ? player.isMuted() : true") { result, _ in
                    guard (result as? Bool) == true else { return }
                    web.evaluateJavaScript("player ? player.getCurrentTime() : 0") { time, _ in
                        self.load(into: web, muted: false, start: (time as? Double) ?? 0)
                    }
                }
            }
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? [String: Any], let state = body["state"] as? Int else { return }
            DispatchQueue.main.async { self.onState(state) }
        }

        private func html(muted: Bool, start: Double) -> String {
            let loopVars = loop ? ",loop:1,playlist:'\(key)'" : ""
            return """
                <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
                <style>
                html,body{margin:0;padding:0;height:100%;background:transparent;overflow:hidden}
                #p{position:absolute;top:0;left:50%;height:100%;width:177.78vh;border:0;pointer-events:none;
                   transform:translateX(-50%) scale(\(zoom));transform-origin:center center}
                </style></head><body><div id="p"></div>
                <script src="https://www.youtube.com/iframe_api"></script>
                <script>
                var player;
                function onYouTubeIframeAPIReady(){
                  player=new YT.Player('p',{videoId:'\(key)',
                    playerVars:{autoplay:1,mute:\(muted ? 1 : 0),controls:\(controls ? 1 : 0),playsinline:1,modestbranding:1,rel:0,
                      iv_load_policy:3,cc_load_policy:0,disablekb:\(controls ? 0 : 1),fs:0,start:\(Int(start)),
                      origin:'https://www.youtube-nocookie.com'\(loopVars)},
                    events:{onReady:function(e){e.target.playVideo();},
                      onStateChange:function(e){window.webkit.messageHandlers.yt.postMessage({state:e.data});}}});
                }
                function setMuted(m){ if(!player) return; if(m){player.mute();}else{player.unMute();player.setVolume(100);} }
                </script></body></html>
                """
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
    @AppStorage(SettingsKeys.autoplayTrailers) private var autoplay = true
    static let scrollSpace = "movieScroll"

    var body: some View {
        if backdropPath != nil || trailerKey != nil {
            Color.clear
                .aspectRatio(16 / 9, contentMode: .fit)
                .overlay {
                    GeometryReader { geo in
                        let pulled = max(0, geo.frame(in: .named(Self.scrollSpace)).minY)
                        ZStack {
                            if let url = TMDBImage.url(backdropPath, .w780) {
                                RemoteImage(url: url) { Color(.secondarySystemBackground) }
                            } else {
                                Color(.secondarySystemBackground)
                            }
                            if let trailerKey, autoplay {
                                YouTubePlayerView(videoKey: trailerKey, muted: muted, zoom: 1.65) { state in
                                    // Видео показываем, когда оно уже играет несколько секунд: к этому времени плеер YouTube прячет свои кнопки.
                                    if state == 1 {
                                        guard !playing, revealTask == nil else { return }
                                        revealTask = Task {
                                            try? await Task.sleep(for: .seconds(5.5))
                                            if !Task.isCancelled { playing = true }
                                            revealTask = nil
                                        }
                                    } else if state == 0 || state == 2 {
                                        revealTask?.cancel()
                                        revealTask = nil
                                        playing = false
                                    }
                                }
                                    .opacity(playing ? 1 : 0)
                                    .animation(.easeIn(duration: 0.8), value: playing)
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
                    }
                }
                // Значок звука — вверху справа, зеркально кнопке «назад» слева.
                .overlay(alignment: .topTrailing) {
                    if trailerKey != nil, autoplay {
                        Button { muted.toggle() } label: {
                            Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                                .font(.headline)
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .glassCircle()
                        }
                        .buttonStyle(.plain)
                        .padding(.trailing, 16)
                        .padding(.top, Self.safeTop)
                        .accessibilityLabel(muted ? "Turn sound on" : "Turn sound off")
                    } else if trailerKey != nil {
                        Image(systemName: "play.circle.fill")
                            .font(.system(size: 54)).foregroundStyle(.white.opacity(0.9))
                            .shadow(radius: 8)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .allowsHitTesting(false)
                    }
                }
        }
    }

    /// Верхний отступ безопасной зоны: так значок звука встаёт ровно напротив кнопки «назад».
    private static var safeTop: CGFloat {
        let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene
        return scene?.windows.first?.safeAreaInsets.top ?? 59
    }
}

/// Полный трейлер: «съезжает» сверху, видео сразу по центру экрана и звуком; телефон можно повернуть на бок.
/// Закрывается крестиком или жестом вверх.
struct TrailerOverlay: View {
    let video: TitleVideo
    let title: String
    var onClose: () -> Void

    var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            ZStack {
                Color.black.ignoresSafeArea()
                VStack(spacing: 14) {
                    YouTubePlayerView(videoKey: video.key, muted: false, controls: true, loop: false)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if !landscape {
                        VStack(spacing: 4) {
                            Text(title).font(.headline)
                            Text(video.name).font(.footnote).foregroundStyle(.secondary)
                            if let url = URL(string: "https://www.youtube.com/watch?v=\(video.key)") {
                                Link(destination: url) {
                                    Label("Watch on YouTube", systemImage: "arrow.up.right.square")
                                        .font(.footnote.weight(.semibold))
                                }
                                .padding(.top, 4)
                            }
                        }
                        .padding(.bottom, 40)
                    }
                }
                .ignoresSafeArea(edges: landscape ? .all : [])
                VStack {
                    HStack {
                        Button(action: onClose) {
                            Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44).glassCircle()
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Close trailer")
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, landscape ? 12 : 8)
                    Spacer()
                }
            }
        }
        .foregroundStyle(.white)
        .gesture(DragGesture().onEnded { if $0.translation.height < -70 { onClose() } })
        .onAppear { OrientationLock.allowRotation(true) }
        .onDisappear { OrientationLock.allowRotation(false) }
        .statusBarHidden(true)
    }
}
