import Foundation
import SwiftData

/// Облачный режим: на устройстве не должно оставаться локальных аккаунтов. Удаляются демо-профили и старые
/// аккаунты с паролем только на этом устройстве (вместе с их подборками и отзывами). Облачные аккаунты и
/// служебный редакционный профиль Novistar не трогаются.
@MainActor
enum LocalAccountsCleanup {
    static func run(_ context: ModelContext, secrets: any SecretStore = KeychainSecretStore.standard) {
        EditorialSeeder.renameLegacyProfile(context)
        let users = (try? context.fetch(FetchDescriptor<UserAccount>())) ?? []
        for user in users where user.username != EditorialSeeder.username {
            let key = "credentials.\(user.id.uuidString)"
            let isLocal = user.isDemo || user.passwordHash != nil || secrets.data(for: key) != nil
            guard isLocal else { continue }
            SocialCleanup.removeData(of: user, in: context)
            secrets.remove(key)
            context.delete(user)
        }
        try? context.save()
    }
}
