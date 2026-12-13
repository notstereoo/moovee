import SwiftUI

struct RootView: View {
    @Environment(AppSession.self) private var session
    /// Фильм из открытой ссылки. Если пользователь ещё не вошёл, страница откроется после входа.
    @State private var linked: LinkedTitle?
    @State private var linkedCollection: LinkedCollection?

    var body: some View {
        Group {
            if session.currentUser != nil {
                MainTabView()
                    .fullScreenCover(item: $linked) { LinkedTitleScreen(title: $0) }
                    .fullScreenCover(item: $linkedCollection) { LinkedCollectionScreen(link: $0) }
            } else {
                AuthView()
            }
        }
        // Облачный режим: при запуске сверяем сессию и профиль с сервером.
        .task { await session.refreshFromCloud() }
        .onOpenURL { url in
            if let id = TitleLink.movieID(from: url) {
                linked = LinkedTitle(id: id)
            } else if let link = TitleLink.collection(from: url) {
                linkedCollection = link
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
            FeedView().tabItem { Label("Home", systemImage: "house") }.tag(Tab.home)
            DiscoverTab().tabItem { Label("Discover", systemImage: "sparkles.rectangle.stack") }.tag(Tab.discover)
            CollectionsView().tabItem { Label("Collections", systemImage: "square.grid.2x2") }.tag(Tab.collections)
            SearchTab(focusTick: searchFocusTick).tabItem { Label("Search", systemImage: "magnifyingglass") }.tag(Tab.search)
            ProfileTab().tabItem { Label("Profile", systemImage: "person.crop.circle") }.tag(Tab.profile)
        }
        // В Discover снизу свои кнопки: подсказка с «Change» не должна их закрывать.
        .overlay(alignment: .bottom) { ToastHost(bottom: tab == .discover ? 165 : 100) }
        // Подборки других людей и свои с другого устройства: обновляем при возврате в приложение и при открытии вкладки.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, let me = session.currentUser else { return }
            Task {
                await dependencies.collections.refresh(for: me)
                await dependencies.reviews.refresh(for: me)
            }
        }
        .onChange(of: tab) { _, new in
            guard new == .collections, let me = session.currentUser else { return }
            Task { await dependencies.collections.refresh(for: me) }
        }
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
                .buttonStyle(.borderedProminent)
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
