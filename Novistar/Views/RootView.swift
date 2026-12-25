import SwiftUI
import UIKit

struct RootView: View {
    @Environment(AppSession.self) private var session
    @Environment(AppDependencies.self) private var dependencies
    /// Фильм из открытой ссылки. Если пользователь ещё не вошёл, страница откроется после входа.
    @State private var linked: LinkedTitle?
    @State private var linkedCollection: LinkedCollection?
    @State private var linkedUser: LinkedUser?
    /// Код комнаты из ссылки: вход выполняется после авторизации.
    @State private var linkedRoom: String?

    var body: some View {
        Group {
            if session.currentUser != nil {
                MainTabView()
                    .fullScreenCover(item: $linked) { LinkedTitleScreen(title: $0) }
                    .fullScreenCover(item: $linkedCollection) { LinkedCollectionScreen(link: $0) }
                    .fullScreenCover(item: $linkedUser) { LinkedUserScreen(link: $0) }
                    .task(id: linkedRoom) {
                        guard let code = linkedRoom, let rooms = dependencies.rooms else { return }
                        linkedRoom = nil
                        // Отдельная задача: смена `linkedRoom` не должна отменить вход.
                        Task { await rooms.join(code: code) }
                    }
            } else {
                AuthView()
            }
        }
        .onChange(of: session.currentUser?.id) { _, id in
            if id == nil { Task { await dependencies.activatePreferences() } }
        }
        // Облачный режим: при запуске сверяем сессию и профиль с сервером.
        .task { await session.refreshFromCloud() }
        .onOpenURL { url in
            if let code = TitleLink.roomCode(from: url) {
                linkedRoom = code
            } else if let id = TitleLink.movieID(from: url) {
                linked = LinkedTitle(id: id)
            } else if let link = TitleLink.collection(from: url) {
                linkedCollection = link
            } else if let id = TitleLink.userID(from: url) {
                linkedUser = LinkedUser(id: id)
            }
        }
    }
}

struct MainTabView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppSession.self) private var session
    @Environment(\.scenePhase) private var scenePhase

    private enum Tab: Hashable { case home, discover, collections, search, profile }
    @State private var tab: Tab = .home
    @State private var searchFocusTick = 0

    var body: some View {
        // Повторное нажатие на уже открытую вкладку Search открывает поиск с клавиатурой.
        TabView(selection: Binding(
            get: { tab },
            set: { new in
                if new == .search, tab == .search { searchFocusTick += 1 }
                tab = new
            })
        ) {
            // Всё одноцветное, и меню тоже.
            FeedView().tint(Color.primary).tabItem { Label("Home", systemImage: "house") }.tag(Tab.home)
            DiscoverTab().tint(Color.primary).tabItem { Label("Discovery", systemImage: "sparkles.rectangle.stack") }.tag(Tab.discover)
            CollectionsView().tint(Color.primary).tabItem { Label("Collections", systemImage: "square.grid.2x2") }.tag(Tab.collections)
            SearchTab(focusTick: searchFocusTick).tint(Color.primary)
                .tabItem { Label("Search", systemImage: "magnifyingglass") }.tag(Tab.search)
            ProfileTab().tint(Color.primary).tabItem { Label("Profile", systemImage: "person.crop.circle") }.tag(Tab.profile)
                .badge(dependencies.collaboration?.unreadCount ?? 0)
        }
        .tint(Color.primary)
        .modifier(MinimizingTabBar())
        // В Discover снизу свои кнопки: подсказка с «Change» не должна их закрывать.
        .overlay(alignment: .bottom) { ToastHost(bottom: tab == .discover ? 165 : 100) }
        .overlay(alignment: .top) {
            if let rooms = dependencies.rooms { RoomInviteBanner(center: rooms) }
        }
        .onChange(of: dependencies.rooms?.openTick) { _, _ in tab = .discover }
        // Опрос комнаты и приглашений, пока приложение на экране.
        .task(id: session.currentUser?.id) {
            dependencies.rooms?.reset()
            guard session.currentUser != nil else { return }
            await dependencies.rooms?.watch { UIApplication.shared.applicationState == .active }
        }
        // Уведомления (пока без пушей): опрос, пока приложение на экране.
        .task(id: session.currentUser?.id) {
            dependencies.collaboration?.reset()
            guard session.currentUser != nil else { return }
            await dependencies.collaboration?.watch { UIApplication.shared.applicationState == .active }
        }
        // Подборки других людей и свои с другого устройства: обновляем при возврате в приложение и при открытии вкладки.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, let me = session.currentUser else { return }
            Task {
                // Досылаем отложенное и забираем изменения с других устройств.
                await dependencies.activatePreferences()
                await dependencies.collections.refresh(for: me)
                await dependencies.reviews.refresh(for: me)
            }
        }
        .onChange(of: tab) { _, new in
            guard new == .collections, let me = session.currentUser else { return }
            Task { await dependencies.collections.refresh(for: me) }
        }
        // Опросник — только тем, кто его ещё не видел (состояние хранится на сервере).
        .fullScreenCover(
            isPresented: Binding(get: { dependencies.preferences.needsOnboarding }, set: { _ in })
        ) { OnboardingView(editing: false) }
        .task(id: session.currentUser?.id) { await dependencies.activatePreferences() }
        // Системные подборки создаём сразу после входа, а не на лету при открытии экранов.
        .task(id: session.currentUser?.id) {
            if let me = session.currentUser {
                dependencies.collections.ensureSystemCollections(for: me)
                await dependencies.directory?.syncMyFollows(me: me.id)
                // Облако: любимое подгружается сразу после входа, чтобы профиль открывался с данными.
                async let collections: Void = dependencies.collections.preload(for: me)
                async let favorites: Void = dependencies.favorites.preload(for: me)
                async let people: Void = dependencies.people.preload(for: me)
                async let reviews: Void = dependencies.reviews.preload(for: me)
                _ = await (collections, favorites, people, reviews)
            }
        }
    }
}

/// Системное меню сворачивается в кружок, когда листаем вниз (iOS 26). Само оно раскрывается только нажатием
/// или у самого верха списка, поэтому по движению пальца вниз «нажимаем» на кружок сами: тогда раскрытие идёт
/// той же системной анимацией, что и сворачивание.
private struct MinimizingTabBar: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .tabBarMinimizeBehavior(.onScrollDown)
                .background(ScrollDirectionObserver { TabBarExpander.expand() })
        } else {
            content
        }
    }
}

@MainActor
private enum TabBarExpander {
    private static var lastExpand = Date.distantPast

    static func expand() {
        // Пока идёт раскрытие, второй раз не нажимаем: по уже открытой вкладке это перемотало бы список наверх.
        guard Date().timeIntervalSince(lastExpand) > 0.8, let button = button() else { return }
        lastExpand = Date()
        button.sendActions(for: .primaryActionTriggered)
    }

    private static func button() -> UIControl? {
        let window = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        guard let tabBar = window?.rootViewController.flatMap(tabs)?.tabBar else { return nil }
        return collapsedButton(of: tabBar)
    }

    private static func tabs(in controller: UIViewController) -> UITabBarController? {
        if let tabs = controller as? UITabBarController { return tabs }
        return controller.children.lazy.compactMap { tabs(in: $0) }.first
    }

    /// Свёрнутое меню — маленькая круглая подложка с одной кнопкой. Ищем по форме, а не по внутренним именам
    /// системы: если в новой iOS меню устроят иначе, просто ничего не найдём (нажатие на кружок останется).
    private static func collapsedButton(of tabBar: UITabBar) -> UIControl? {
        let circle = tabBar.subviews.first {
            !$0.isHidden && $0.alpha > 0.01 && $0.bounds.width > 30 && $0.bounds.width < 80
                && abs($0.bounds.width - $0.bounds.height) < 2
        }
        return circle.flatMap(firstControl)
    }

    private static func firstControl(in view: UIView) -> UIControl? {
        if let control = view as? UIControl { return control }
        return view.subviews.lazy.compactMap { firstControl(in: $0) }.first
    }
}

/// Следит за вертикальной прокруткой по всему окну, не мешая ей и нажатиям: сообщает, когда палец идёт вниз
/// (листаем назад, к началу списка).
private struct ScrollDirectionObserver: UIViewRepresentable {
    let onScrollBack: () -> Void

    func makeUIView(context: Context) -> ObserverView { ObserverView() }
    func updateUIView(_ view: ObserverView, context: Context) { view.onScrollBack = onScrollBack }

    final class ObserverView: UIView, UIGestureRecognizerDelegate {
        var onScrollBack: () -> Void = {}
        private weak var scrollView: UIScrollView?
        private lazy var pan: UIPanGestureRecognizer = {
            let pan = UIPanGestureRecognizer(target: self, action: #selector(moved))
            pan.cancelsTouchesInView = false
            pan.delaysTouchesEnded = false
            pan.delegate = self
            return pan
        }()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            pan.view?.removeGestureRecognizer(pan)
            window?.addGestureRecognizer(pan)
        }

        @objc private func moved(_ pan: UIPanGestureRecognizer) {
            guard let window, window.rootViewController?.presentedViewController == nil else { return }
            if pan.state == .began {
                scrollView = Self.verticalScrollView(at: pan.location(in: window), in: window)
            }
            guard pan.state == .changed, scrollView != nil else { return }
            let move = pan.translation(in: window)
            guard abs(move.y) > abs(move.x), abs(move.y) > 12 else { return }
            if move.y > 0 { onScrollBack() }
        }

        /// Прокрутка под пальцем, которой есть куда листаться по вертикали (горизонтальные ряды пропускаются).
        private static func verticalScrollView(at point: CGPoint, in window: UIWindow) -> UIScrollView? {
            var view = window.hitTest(point, with: nil)
            while let current = view {
                if let scroll = current as? UIScrollView, scroll.contentSize.height > scroll.bounds.height + 40 {
                    return scroll
                }
                view = current.superview
            }
            return nil
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool { true }
    }
}

struct AuthView: View {
    enum Mode: String, CaseIterable, Identifiable {
        case login, register
        var id: String { rawValue }

        var title: LocalizedStringResource {
            switch self {
            case .login: "Log in"
            case .register: "Sign up"
            }
        }
    }

    @Environment(AppSession.self) private var session
    @State private var mode: Mode = .login
    @State private var email = ""
    @State private var username = ""
    @State private var password = ""
    @State private var errorMessage: String?
    @State private var isBusy = false

    private var cloud: Bool { session.isCloud }
    private var canSubmit: Bool {
        guard !password.isEmpty, !isBusy else { return false }
        if !cloud { return !username.trimmingCharacters(in: .whitespaces).isEmpty }
        let hasEmail = !email.trimmingCharacters(in: .whitespaces).isEmpty
        return mode == .login ? hasEmail : hasEmail && !username.trimmingCharacters(in: .whitespaces).isEmpty
    }

    /// В UI-тестах подсказка «надёжный пароль» перехватывает фокус и ломает ввод.
    private var passwordContentType: UITextContentType? {
        #if DEBUG
            if UITestSupport.isActive { return nil }
        #endif
        return mode == .login ? .password : .newPassword
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: "film.stack").font(.system(size: 56)).foregroundStyle(.tint).padding(.top, 40)
                Text("Novistar").font(.largeTitle.bold())
                Text("Find movies and build collections")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)

                Picker("Mode", selection: $mode) {
                    ForEach(Mode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .onChange(of: mode) { errorMessage = nil }

                VStack(spacing: 12) {
                    if cloud {
                        TextField("Email", text: $email)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.emailAddress)
                            .textContentType(.emailAddress)
                            .textFieldStyle(.roundedBorder)
                    }
                    if !cloud || mode == .register {
                        TextField("Username", text: $username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .textContentType(cloud ? nil : .username)
                            .textFieldStyle(.roundedBorder)
                    }
                    SecureField(mode == .register ? "Password (8+ characters)" : "Password", text: $password)
                        .textContentType(passwordContentType)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(submit)
                }

                if let errorMessage {
                    Text(errorMessage).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center)
                }

                Button(action: submit) {
                    Group {
                        if isBusy { ProgressView() } else { Text(mode == .login ? "Log in" : "Create account") }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.primary)
                .controlSize(.large)
                .disabled(!canSubmit)

                Text(cloud ? "Your account is stored in the cloud." : "Accounts are stored only on this device.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding()
            .frame(maxWidth: 420)
            .frame(maxWidth: .infinity)
        }
    }

    private func submit() {
        guard canSubmit else { return }
        errorMessage = nil
        if cloud {
            isBusy = true
            Task {
                defer { isBusy = false }
                do {
                    switch mode {
                    case .login: try await session.cloudLogin(email: email, password: password)
                    case .register: try await session.cloudRegister(email: email, username: username, password: password)
                    }
                } catch {
                    errorMessage = userMessage(for: error)
                }
            }
            return
        }
        do {
            switch mode {
            case .login: try session.login(username: username, password: password)
            case .register: try session.register(username: username, password: password)
            }
        } catch {
            errorMessage = userMessage(for: error)
        }
    }
}
