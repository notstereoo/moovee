import CommonCrypto
import Foundation
import SwiftData

enum AuthError: LocalizedError, Equatable {
    case invalidUsername, weakPassword, usernameTaken, invalidCredentials, storage
    /// Слишком много неудачных попыток входа; повторить можно через `retryAfter` секунд.
    case tooManyAttempts(retryAfter: Int)

    var errorDescription: String? {
        switch self {
        case .invalidUsername: String(localized: "Username: 3–20 characters, Latin letters, digits and \"_\".")
        case .weakPassword: String(localized: "Password must be at least 8 characters.")
        case .usernameTaken: String(localized: "This username is taken. Choose another one.")
        case .invalidCredentials: String(localized: "Wrong username or password.")
        case .storage: String(localized: "Could not save data on this device. Please try again.")
        case .tooManyAttempts(let seconds):
            seconds >= 60
                ? String(localized: "Too many attempts. Try again in \((seconds + 59) / 60) min.")
                : String(localized: "Too many attempts. Try again in \(seconds) s.")
        }
    }
}

/// PBKDF2-HMAC-SHA256 с индивидуальной солью.
enum PasswordHasher {
    static func randomSalt() -> Data { Data((0..<16).map { _ in UInt8.random(in: 0...255) }) }

    static func hash(_ password: String, salt: Data, rounds: UInt32 = 120_000) -> Data {
        let keyLength = 32
        var key = [UInt8](repeating: 0, count: keyLength)
        let status = salt.withUnsafeBytes { (saltBuf: UnsafeRawBufferPointer) -> Int32 in
            CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2), password, password.utf8.count,
                saltBuf.bindMemory(to: UInt8.self).baseAddress, salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), rounds,
                &key, keyLength)
        }
        precondition(status == Int32(kCCSuccess), "PBKDF2 failed")
        return Data(key)
    }

    static func constantTimeEqual(_ a: Data, _ b: Data) -> Bool {
        guard a.count == b.count else { return false }
        var diff: UInt8 = 0
        for (x, y) in zip(a, b) { diff |= x ^ y }
        return diff == 0
    }
}

/// Локальные аккаунты: профиль — в SwiftData, секреты входа (соль и хэш пароля) — только в `SecretStore`.
@MainActor
struct LocalAuthProvider: AuthProvider {
    let context: ModelContext
    let secrets: any SecretStore
    private let throttle: LoginThrottle
    /// Хэш для сравнения, когда пользователя нет: время ответа не выдаёт, существует ли имя.
    private static let dummyCredentials = (salt: Data(repeating: 7, count: 16), hash: Data(repeating: 9, count: 32))

    init(context: ModelContext, secrets: any SecretStore, now: @escaping @Sendable () -> Date = { Date() }) {
        self.context = context
        self.secrets = secrets
        self.throttle = LoginThrottle(secrets: secrets, now: now)
    }

    static func isValid(username: String) -> Bool {
        username.range(of: "^[a-z0-9_]{3,20}$", options: .regularExpression) != nil
    }

    // MARK: Секреты

    private static func credentialsKey(_ id: UUID) -> String { "credentials.\(id.uuidString)" }

    private func storeCredentials(salt: Data, hash: Data, for id: UUID) throws {
        do { try secrets.set(salt + hash, for: Self.credentialsKey(id)) } catch { throw AuthError.storage }
    }

    private func credentials(for id: UUID) -> (salt: Data, hash: Data)? {
        guard let blob = secrets.data(for: Self.credentialsKey(id)), blob.count == 48 else { return nil }
        return (Data(blob.prefix(16)), Data(blob.suffix(32)))
    }

    /// Переносит пароли из старых версий (хэш лежал в SwiftData) в защищённое хранилище.
    func migrateLegacyCredentials() {
        let users = (try? context.fetch(FetchDescriptor<UserAccount>())) ?? []
        var changed = false
        for user in users {
            guard let hash = user.passwordHash, let salt = user.salt else { continue }
            if credentials(for: user.id) == nil {
                guard (try? storeCredentials(salt: salt, hash: hash, for: user.id)) != nil else { continue }
            }
            user.passwordHash = nil
            user.salt = nil
            changed = true
        }
        if changed { try? context.save() }
    }

    // MARK: AuthProvider

    func register(username raw: String, password: String) throws -> UserAccount {
        let name = Self.normalized(raw)
        guard Self.isValid(username: name) else { throw AuthError.invalidUsername }
        guard password.count >= 8 else { throw AuthError.weakPassword }
        guard try findUser(named: name) == nil else { throw AuthError.usernameTaken }

        let salt = PasswordHasher.randomSalt()
        let user = UserAccount(username: name)
        try storeCredentials(salt: salt, hash: PasswordHasher.hash(password, salt: salt), for: user.id)
        context.insert(user)
        do { try context.save() } catch {
            context.rollback()
            secrets.remove(Self.credentialsKey(user.id))
            throw AuthError.storage
        }
        return user
    }

    func login(username raw: String, password: String) throws -> UserAccount {
        let name = Self.normalized(raw)
        try ensureNotLocked(name)
        let user = try findUser(named: name)
        let verified = user.map { !$0.isDemo && verify(password, for: $0) } ?? dummyVerify(password)
        guard verified, let user else {
            throttle.recordFailure(for: name)
            throw AuthError.invalidCredentials
        }
        throttle.reset(for: name)
        return user
    }

    func user(id: UUID) -> UserAccount? {
        let descriptor = FetchDescriptor<UserAccount>(predicate: #Predicate { $0.id == id })
        return (try? context.fetch(descriptor))?.first
    }

    func updateBio(_ bio: String, for user: UserAccount) throws {
        user.bio = String(bio.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160))
        try save()
    }

    func setProfilePrivate(_ isPrivate: Bool, for user: UserAccount) throws {
        user.isProfilePrivate = isPrivate
        try save()
    }

    func updateProfile(_ edit: ProfileEdit, for user: UserAccount) throws {
        user.displayName = String(
            edit.displayName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(ProfileRules.maxNameLength))
        user.bio = String(edit.bio.trimmingCharacters(in: .whitespacesAndNewlines).prefix(ProfileRules.maxBioLength))
        user.isProfilePrivate = edit.isPrivate
        switch edit.avatar {
        case .keep: break
        case .remove: user.avatarData = nil
        case .set(let data): user.avatarData = data
        }
        user.bannerData = nil  // свои баннеры больше не поддерживаются
        switch edit.poster {
        case .keep: break
        case .remove:
            user.bannerMovieID = 0
            user.bannerBackdrop = ""
            user.bannerPoster = ""
            user.bannerTitle = ""
        case .set(let choice):
            user.bannerMovieID = choice.movieID
            user.bannerBackdrop = choice.backdropPath ?? ""
            user.bannerPoster = choice.posterPath ?? ""
            user.bannerTitle = choice.title
        }
        try save()
    }

    func setSavedThemes(_ codes: [String], for user: UserAccount) throws {
        var unique: [String] = []
        for code in codes where CollectionTheme.parseCustom(code) != nil && !unique.contains(code) { unique.append(code) }
        user.savedThemes = unique.prefix(CollectionRules.savedThemesLimit).joined(separator: ",")
        try save()
    }

    /// Удаляет аккаунт и все его данные (подборки, отзывы, любимые) после подтверждения паролем.
    func deleteAccount(_ user: UserAccount, password: String) throws {
        let name = user.username
        try ensureNotLocked(name)
        guard !user.isDemo, verify(password, for: user) else {
            throttle.recordFailure(for: name)
            throw AuthError.invalidCredentials
        }
        let id = user.id
        SocialCleanup.removeData(of: user, in: context)
        context.delete(user)
        do { try context.save() } catch {
            context.rollback()
            throw AuthError.storage
        }
        secrets.remove(Self.credentialsKey(id))
        throttle.reset(for: name)
    }

    // MARK: Облачный профиль

    func adoptCloudProfile(_ profile: CloudProfile, avatar: Data?) throws -> UserAccount {
        let id = profile.id
        let name = Self.normalized(profile.username)
        let user: UserAccount
        if let existing = self.user(id: id) {
            user = existing
        } else {
            // Старый локальный пользователь с таким же никнеймом (демо или до перехода в облако): уступаем имя.
            if let clash = try findUser(named: name), clash.id != id {
                clash.username = "\(name)_\(clash.id.uuidString.prefix(4).lowercased())"
            }
            user = UserAccount(username: name)
            user.id = id
            context.insert(user)
        }
        user.username = name
        user.displayName = profile.displayName
        user.bio = profile.bio
        user.isProfilePrivate = profile.isPrivate
        user.savedThemes = profile.savedThemes
        user.favoritesThemeID = profile.favoritesThemeID
        if let type = profile.bannerMediaType, let tmdb = profile.bannerTmdbID {
            user.bannerMovieID = type == "tv" ? -tmdb : tmdb
            user.bannerBackdrop = profile.bannerBackdrop
            user.bannerPoster = profile.bannerPoster
            user.bannerTitle = profile.bannerTitle
        } else {
            user.bannerMovieID = 0
            user.bannerBackdrop = ""
            user.bannerPoster = ""
            user.bannerTitle = ""
        }
        if profile.avatarPath == nil {
            user.avatarData = nil
        } else if let avatar {
            user.avatarData = avatar
        }
        try save()
        return user
    }

    func discardLocalCopy(of user: UserAccount) {
        SocialCleanup.removeData(of: user, in: context)
        context.delete(user)
        try? context.save()
    }

    // MARK: Внутреннее

    private func ensureNotLocked(_ name: String) throws {
        let wait = throttle.lockRemaining(for: name)
        if wait > 0 { throw AuthError.tooManyAttempts(retryAfter: Int(wait.rounded(.up))) }
    }

    private func verify(_ password: String, for user: UserAccount) -> Bool {
        guard let stored = credentials(for: user.id) else {
            dummyVerify(password)
            return false
        }
        return PasswordHasher.constantTimeEqual(stored.hash, PasswordHasher.hash(password, salt: stored.salt))
    }

    @discardableResult
    private func dummyVerify(_ password: String) -> Bool {
        _ = PasswordHasher.hash(password, salt: Self.dummyCredentials.salt)
        return false
    }

    private func save() throws {
        do { try context.save() } catch {
            context.rollback()
            throw AuthError.storage
        }
    }

    private static func normalized(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func findUser(named name: String) throws -> UserAccount? {
        do {
            let descriptor = FetchDescriptor<UserAccount>(predicate: #Predicate { $0.username == name })
            return try context.fetch(descriptor).first
        } catch { throw AuthError.storage }
    }
}

/// Текущая сессия: кто вошёл. Идентификатор сессии хранится в `SecretStore` (Keychain), а не в `UserDefaults`.
@MainActor @Observable
final class AppSession {
    private(set) var currentUser: UserAccount?
    @ObservationIgnored private let auth: any AuthProvider
    @ObservationIgnored private let secrets: any SecretStore
    /// Supabase; `nil` — чисто локальный режим (тесты, превью, ключи не заданы).
    @ObservationIgnored private let cloud: SupabaseBackend?
    private static let sessionKey = "session.userID"
    private static let legacyDefaultsKey = "session.userID"

    /// `legacyDefaults` — откуда забрать сессию, сохранённую старой версией (и удалить оттуда).
    init(
        auth: any AuthProvider, secrets: any SecretStore, legacyDefaults: UserDefaults? = nil,
        cloud: SupabaseBackend? = nil
    ) {
        self.auth = auth
        self.secrets = secrets
        self.cloud = cloud
        if let legacy = legacyDefaults?.string(forKey: Self.legacyDefaultsKey) {
            if secrets.data(for: Self.sessionKey) == nil { try? secrets.set(Data(legacy.utf8), for: Self.sessionKey) }
            legacyDefaults?.removeObject(forKey: Self.legacyDefaultsKey)
        }
        restore()
    }

    var isCloud: Bool { cloud != nil }

    // MARK: Облако

    func cloudRegister(email: String, username: String, password: String) async throws {
        guard let cloud else { throw CloudAuthError.notConfigured }
        let id = try await cloud.signUp(
            email: email.trimmingCharacters(in: .whitespaces).lowercased(), password: password, username: username)
        try await finishCloudSignIn(id: id, cloud: cloud)
    }

    func cloudLogin(email: String, password: String) async throws {
        guard let cloud else { throw CloudAuthError.notConfigured }
        let id = try await cloud.signIn(email: email.trimmingCharacters(in: .whitespaces).lowercased(), password: password)
        try await finishCloudSignIn(id: id, cloud: cloud)
    }

    /// Подтягивает профиль и аватар с сервера и делает пользователя текущим.
    private func finishCloudSignIn(id: UUID, cloud: SupabaseBackend) async throws {
        do {
            let user = try await loadCloudUser(id: id, cloud: cloud)
            try start(user)
        } catch let error as CloudAuthError { throw error } catch let error as AuthError { throw error } catch {
            throw CloudAuthError.network
        }
    }

    private func loadCloudUser(id: UUID, cloud: SupabaseBackend) async throws -> UserAccount {
        let profile = try await cloud.fetchProfile(id: id)
        var avatar: Data?
        if let path = profile.avatarPath { avatar = try? await cloud.downloadAvatar(path: path) }
        return try auth.adoptCloudProfile(profile, avatar: avatar)
    }

    /// При запуске: если облачной сессии больше нет — выходим; иначе тихо обновляем профиль с сервера.
    func refreshFromCloud() async {
        guard let cloud, let user = currentUser else { return }
        guard cloud.hasStoredSession else {
            logout()
            return
        }
        if let fresh = try? await loadCloudUser(id: user.id, cloud: cloud) { currentUser = fresh }
    }

    /// Отправляет текущий профиль на сервер. Вызывается после локальной правки; ошибка показывается тостом.
    private func pushProfile(avatar: ImageChange = .keep) {
        guard let cloud, let user = currentUser else { return }
        let id = user.id
        var update = CloudProfileUpdate(
            displayName: user.displayName, bio: user.bio, isPrivate: user.isProfilePrivate,
            savedThemes: user.savedThemes, favoritesThemeID: user.favoritesThemeID,
            bannerMediaType: user.bannerMovieID == 0 ? nil : (user.bannerMovieID < 0 ? "tv" : "movie"),
            bannerTmdbID: user.bannerMovieID == 0 ? nil : abs(user.bannerMovieID),
            bannerBackdrop: user.bannerBackdrop, bannerPoster: user.bannerPoster, bannerTitle: user.bannerTitle,
            avatarPath: user.avatarData == nil ? nil : "\(id.uuidString.lowercased())/avatar.jpg")
        let avatarData: Data? = { if case .set(let d) = avatar { return d } else { return nil } }()
        let removeAvatar: Bool = { if case .remove = avatar { return true } else { return false } }()
        Task {
            do {
                if let avatarData { update.avatarPath = try await cloud.uploadAvatar(avatarData, userID: id) }
                try await cloud.updateProfile(id: id, update)
                if removeAvatar { await cloud.removeAvatar(path: "\(id.uuidString.lowercased())/avatar.jpg") }
            } catch {
                ToastCenter.shared.show(String(localized: "Could not save to the cloud. Check your connection."))
            }
        }
    }

    /// Удаление облачного аккаунта: пароль проверяет сервер, затем стираем локальную копию и выходим.
    func deleteCloudAccount(password: String) async throws {
        guard let cloud, let user = currentUser else { return }
        try await cloud.deleteAccount(password: password)
        auth.discardLocalCopy(of: user)
        logout()
    }

    func register(username: String, password: String) throws {
        try start(auth.register(username: username, password: password))
    }

    func login(username: String, password: String) throws {
        try start(auth.login(username: username, password: password))
    }

    func logout() {
        secrets.remove(Self.sessionKey)
        currentUser = nil
        if let cloud { Task { try? await cloud.signOut() } }
    }

    func updateBio(_ bio: String) throws {
        guard let user = currentUser else { return }
        try auth.updateBio(bio, for: user)
        pushProfile()
    }

    func setProfilePrivate(_ isPrivate: Bool) throws {
        guard let user = currentUser else { return }
        try auth.setProfilePrivate(isPrivate, for: user)
        pushProfile()
    }

    func updateProfile(_ edit: ProfileEdit) throws {
        guard let user = currentUser else { return }
        try auth.updateProfile(edit, for: user)
        pushProfile(avatar: edit.avatar)
    }

    /// Ставит кадр фильма в шапку профиля, не меняя остальные поля.
    func setProfilePoster(_ choice: BannerChoice) throws {
        guard let user = currentUser else { return }
        try auth.updateProfile(
            ProfileEdit(displayName: user.displayName, bio: user.bio, isPrivate: user.isProfilePrivate, poster: .set(choice)),
            for: user)
        pushProfile()
    }

    func setSavedThemes(_ codes: [String]) throws {
        guard let user = currentUser else { return }
        try auth.setSavedThemes(codes, for: user)
        pushProfile()
    }

    /// Цвет карточки избранного: сохраняется локально и в облаке.
    func setFavoritesTheme(_ id: String) throws {
        guard let user = currentUser else { return }
        user.favoritesThemeID = id
        try user.modelContext?.save()
        pushProfile()
    }

    /// Необратимо удаляет аккаунт и все данные пользователя, затем выходит.
    func deleteAccount(password: String) throws {
        guard let user = currentUser else { return }
        try auth.deleteAccount(user, password: password)
        logout()
    }

    private func start(_ user: UserAccount) throws {
        do { try secrets.set(Data(user.id.uuidString.utf8), for: Self.sessionKey) } catch { throw AuthError.storage }
        currentUser = user
    }

    private func restore() {
        guard let data = secrets.data(for: Self.sessionKey),
            let raw = String(data: data, encoding: .utf8), let id = UUID(uuidString: raw)
        else { return }
        currentUser = auth.user(id: id)
        if currentUser == nil { secrets.remove(Self.sessionKey) }
    }
}
