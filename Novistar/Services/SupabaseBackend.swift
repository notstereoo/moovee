import Foundation
import Supabase

/// Настройки подключения к Supabase из Info.plist (значения приходят из `Config/Secrets.xcconfig`).
/// Publishable-ключ рассчитан на клиентское приложение: доступ к данным ограничивает RLS на сервере.
struct SupabaseConfig: Sendable {
    let url: URL
    let publishableKey: String

    /// `nil`, если ключи не заданы: приложение продолжает работать только с локальными данными.
    static var current: SupabaseConfig? {
        let info = Bundle.main
        guard let raw = info.object(forInfoDictionaryKey: "SupabaseURL") as? String,
            let key = info.object(forInfoDictionaryKey: "SupabasePublishableKey") as? String,
            let url = URL(string: raw), url.host != nil, !key.isEmpty
        else { return nil }
        return SupabaseConfig(url: url, publishableKey: key)
    }
}

enum CloudAuthError: LocalizedError {
    case notConfigured, usernameTaken, invalidEmail, weakPassword, emailTaken, invalidCredentials, network
    case other(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: String(localized: "Cloud sync is not configured.")
        case .usernameTaken: String(localized: "This username is taken. Choose another one.")
        case .invalidEmail: String(localized: "Enter a valid email address.")
        case .weakPassword: String(localized: "Password must be at least 8 characters.")
        case .emailTaken: String(localized: "An account with this email already exists.")
        case .invalidCredentials: String(localized: "Wrong email or password.")
        case .network: String(localized: "No connection. Check your internet and try again.")
        case .other(let message): message
        }
    }
}

/// Строка таблицы `profiles`.
struct CloudProfile: Decodable, Sendable {
    let id: UUID
    var username: String
    var displayName: String
    var bio: String
    var isPrivate: Bool
    var savedThemes: String
    var favoritesThemeID: String
    var bannerMediaType: String?
    var bannerTmdbID: Int?
    var bannerBackdrop: String
    var bannerPoster: String
    var bannerTitle: String
    var avatarPath: String?

    enum CodingKeys: String, CodingKey {
        case id, username, bio
        case displayName = "display_name"
        case isPrivate = "is_private"
        case savedThemes = "saved_themes"
        case favoritesThemeID = "favorites_theme_id"
        case bannerMediaType = "banner_media_type"
        case bannerTmdbID = "banner_tmdb_id"
        case bannerBackdrop = "banner_backdrop"
        case bannerPoster = "banner_poster"
        case bannerTitle = "banner_title"
        case avatarPath = "avatar_path"
    }
}

/// Поля профиля, которые пользователь меняет сам (никнейм после регистрации не меняется).
/// Пустые значения кодируются как `null`, чтобы очистка баннера и аватара доходила до сервера.
struct CloudProfileUpdate: Encodable, Sendable {
    var displayName: String
    var bio: String
    var isPrivate: Bool
    var savedThemes: String
    var favoritesThemeID: String
    var bannerMediaType: String?
    var bannerTmdbID: Int?
    var bannerBackdrop: String
    var bannerPoster: String
    var bannerTitle: String
    var avatarPath: String?

    enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
        case bio
        case isPrivate = "is_private"
        case savedThemes = "saved_themes"
        case favoritesThemeID = "favorites_theme_id"
        case bannerMediaType = "banner_media_type"
        case bannerTmdbID = "banner_tmdb_id"
        case bannerBackdrop = "banner_backdrop"
        case bannerPoster = "banner_poster"
        case bannerTitle = "banner_title"
        case avatarPath = "avatar_path"
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(displayName, forKey: .displayName)
        try c.encode(bio, forKey: .bio)
        try c.encode(isPrivate, forKey: .isPrivate)
        try c.encode(savedThemes, forKey: .savedThemes)
        try c.encode(favoritesThemeID, forKey: .favoritesThemeID)
        try c.encode(bannerMediaType, forKey: .bannerMediaType)  // nil → null
        try c.encode(bannerTmdbID, forKey: .bannerTmdbID)
        try c.encode(bannerBackdrop, forKey: .bannerBackdrop)
        try c.encode(bannerPoster, forKey: .bannerPoster)
        try c.encode(bannerTitle, forKey: .bannerTitle)
        try c.encode(avatarPath, forKey: .avatarPath)
    }
}

/// Тонкая обёртка над клиентом Supabase: вход по email и паролю. Apple и Google добавятся сюда же.
final class SupabaseBackend: Sendable {
    let client: SupabaseClient

    init(config: SupabaseConfig) {
        client = SupabaseClient(supabaseURL: config.url, supabaseKey: config.publishableKey)
    }

    static func makeIfConfigured() -> SupabaseBackend? {
        SupabaseConfig.current.map(SupabaseBackend.init)
    }

    /// Идентификатор вошедшего пользователя, если сессия уже есть (хранится в Keychain самим SDK).
    func currentUserID() async -> UUID? {
        try? await client.auth.session.user.id
    }

    func isUsernameAvailable(_ username: String) async throws -> Bool {
        try await client.rpc("username_available", params: ["name": username]).execute().value
    }

    /// Регистрация: никнейм уходит в метаданные, профиль создаёт триггер на сервере.
    @MainActor func signUp(email: String, password: String, username: String) async throws -> UUID {
        let name = username.lowercased()
        guard LocalAuthProvider.isValid(username: name) else { throw AuthError.invalidUsername }
        guard password.count >= 8 else { throw CloudAuthError.weakPassword }
        if !(try await isUsernameAvailable(name)) { throw CloudAuthError.usernameTaken }
        do {
            let response = try await client.auth.signUp(
                email: email, password: password, data: ["username": .string(name)])
            return response.user.id
        } catch { throw Self.map(error) }
    }

    func signIn(email: String, password: String) async throws -> UUID {
        do { return try await client.auth.signIn(email: email, password: password).user.id } catch { throw Self.map(error) }
    }

    func signOut() async throws { try await client.auth.signOut() }

    /// Есть ли сохранённая сессия (хранится в Keychain самим SDK); сеть не нужна.
    var hasStoredSession: Bool { client.auth.currentSession != nil }

    var currentEmail: String? { client.auth.currentUser?.email }

    func fetchProfile(id: UUID) async throws -> CloudProfile {
        try await client.from("profiles").select().eq("id", value: id).single().execute().value
    }

    func updateProfile(id: UUID, _ update: CloudProfileUpdate) async throws {
        try await client.from("profiles").update(update).eq("id", value: id).execute()
    }

    // MARK: Аватар (Storage, бакет `avatars`, папка = id пользователя)

    func uploadAvatar(_ data: Data, userID: UUID) async throws -> String {
        let path = "\(userID.uuidString.lowercased())/avatar.jpg"
        _ = try await client.storage.from("avatars").upload(
            path, data: data, options: FileOptions(cacheControl: "3600", contentType: "image/jpeg", upsert: true))
        return path
    }

    func downloadAvatar(path: String) async throws -> Data {
        try await client.storage.from("avatars").download(path: path)
    }

    func removeAvatar(path: String) async {
        _ = try? await client.storage.from("avatars").remove(paths: [path])
    }

    /// Удаление аккаунта: сначала проверяем пароль повторным входом, затем серверная функция стирает пользователя и все его данные.
    func deleteAccount(password: String) async throws {
        guard let email = currentEmail else { throw CloudAuthError.invalidCredentials }
        do { _ = try await client.auth.signIn(email: email, password: password) } catch { throw CloudAuthError.invalidCredentials }
        try await client.rpc("delete_my_account").execute()
        try? await client.auth.signOut()
    }

    private static func map(_ error: Error) -> CloudAuthError {
        if (error as? URLError) != nil { return .network }
        let text = String(describing: error).lowercased()
        if text.contains("invalid login") || text.contains("invalid_credentials") { return .invalidCredentials }
        if text.contains("already") && text.contains("registered") { return .emailTaken }
        if text.contains("password") && text.contains("least") { return .weakPassword }
        if text.contains("invalid") && text.contains("email") { return .invalidEmail }
        return .other(error.localizedDescription)
    }
}
