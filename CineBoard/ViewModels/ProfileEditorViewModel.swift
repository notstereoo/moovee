import Foundation

@MainActor @Observable
final class ProfileEditorViewModel {
    var displayName: String
    var bio: String
    var isPrivate: Bool
    var errorMessage: String?
    /// Что показывать в предпросмотре (текущее значение или выбранное, ещё не сохранённое).
    private(set) var avatarPreview: Data?
    private(set) var posterChoice: BannerChoice?
    private(set) var avatarChange: ImageChange = .keep
    private(set) var posterChange: BannerChange = .keep
    let username: String
    private let session: AppSession

    init(session: AppSession) {
        self.session = session
        let user = session.currentUser
        username = user?.username ?? ""
        displayName = user?.displayName ?? ""
        bio = user?.bio ?? ""
        isPrivate = user?.isProfilePrivate ?? false
        avatarPreview = user?.avatarData
        posterChoice = user?.bannerChoice
    }

    var nameRemaining: Int { ProfileRules.maxNameLength - displayName.count }
    var bioRemaining: Int { ProfileRules.maxBioLength - bio.count }
    var canSave: Bool { nameRemaining >= 0 && bioRemaining >= 0 }
    var hasAvatar: Bool { avatarPreview != nil }
    var hasPoster: Bool { posterChoice != nil }

    /// `false`, если файл не удалось прочитать как изображение.
    @discardableResult
    func setAvatar(from raw: Data) -> Bool {
        guard let data = ImageProcessing.avatarJPEG(from: raw) else {
            errorMessage = String(localized: "Could not read this image.")
            return false
        }
        avatarPreview = data
        avatarChange = .set(data)
        return true
    }

    /// Уже кадрированный пользователем JPEG.
    func applyAvatar(jpeg: Data) {
        avatarPreview = jpeg
        avatarChange = .set(jpeg)
    }

    func removeAvatar() {
        avatarPreview = nil
        avatarChange = .remove
    }

    func setPoster(_ choice: BannerChoice) {
        posterChoice = choice
        posterChange = .set(choice)
    }

    func removePoster() {
        posterChoice = nil
        posterChange = .remove
    }

    func save() -> Bool {
        let edit = ProfileEdit(
            displayName: displayName, bio: bio, isPrivate: isPrivate, avatar: avatarChange, poster: posterChange)
        do {
            try session.updateProfile(edit)
            return true
        } catch {
            errorMessage = userMessage(for: error)
            return false
        }
    }
}
