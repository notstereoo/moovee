import Foundation
import Observation

/// Опросник и «не интересно» вошедшего пользователя. Главный источник — сервер; на устройстве лежит только
/// копия и то, что ещё не отправлено (очередь переживает перезапуск и работу без сети).
/// Всё хранится отдельно для каждого аккаунта.
@MainActor @Observable
final class PreferencesStore {
    /// Растёт, когда меняется список скрытого или сохранён опросник.
    private(set) var revision = 0
    /// Пора показать опросник.
    private(set) var needsOnboarding = false

    @ObservationIgnored private let remote: (any PreferencesRemote)?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var flushTail: Task<Void, Never>?
    private var userID: UUID?

    init(remote: (any PreferencesRemote)?, defaults: UserDefaults = .standard) {
        self.remote = remote
        self.defaults = defaults
    }

    var isAvailable: Bool { remote != nil }

    // MARK: Хранение

    private func key(_ name: String, _ user: UUID) -> String { "preferences.\(name).\(user.uuidString)" }

    private func read<T: Decodable>(_ name: String, _ user: UUID) -> T? {
        defaults.data(forKey: key(name, user)).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private func write<T: Encodable>(_ value: T?, _ name: String, _ user: UUID) {
        guard let value, let data = try? JSONEncoder().encode(value) else {
            defaults.removeObject(forKey: key(name, user))
            return
        }
        defaults.set(data, forKey: key(name, user))
    }

    /// События «не интересно», которые ещё не дошли до сервера (по одному на название: новое заменяет старое).
    func pending(of user: UUID) -> [TitleFeedback] { read("pending", user) ?? [] }

    /// Сколько «не интересно» убирает название из выдачи; потом оно может попасться снова.
    static let hideDuration: TimeInterval = 14 * 24 * 3600

    /// Скрытое сейчас: копия серверного списка плюс неотправленное поверх неё, без истёкшего.
    var hiddenTitles: [TitleFeedback] {
        _ = revision
        guard let userID else { return [] }
        var byID: [Int: TitleFeedback] = [:]
        for f in (read("hidden", userID) ?? [TitleFeedback]()) + pending(of: userID) { byID[f.movieID] = f }
        let since = Date().addingTimeInterval(-Self.hideDuration)
        return byID.values.filter { $0.hidden && $0.at > since }.sorted { $0.at > $1.at }
    }

    var hiddenIDs: Set<Int> { Set(hiddenTitles.map(\.movieID)) }

    // MARK: Вход

    /// Вызывается после входа и при возврате в приложение: досылает очередь и читает состояние с сервера.
    func activate(userID id: UUID?) async {
        if userID != id {
            userID = id
            needsOnboarding = false
            revision += 1
        }
        guard let id, let remote else { return }
        await flush()
        if let hidden = try? await remote.hidden(userID: id), userID == id {
            write(hidden, "hidden", id)
            revision += 1
        }
        guard !defaults.bool(forKey: key("onboarded", id)) else { return }
        // Ответ неизвестен (нет сети, не применена миграция) — не мешаем, спросим в другой раз.
        do {
            let status = try await remote.onboardingStatus(userID: id)
            guard userID == id else { return }
            if status == nil { needsOnboarding = true } else { defaults.set(true, forKey: key("onboarded", id)) }
        } catch {}
    }

    // MARK: Опросник

    /// Сохраняет результат. `false` — сервер недоступен: ответы отложены и уйдут позже, приложение не блокируется.
    @discardableResult
    func submit(_ submission: OnboardingSubmission) async -> Bool {
        guard let userID, remote != nil else { return false }
        needsOnboarding = false
        defaults.set(true, forKey: key("onboarded", userID))
        write(submission, "submission", userID)
        await flush()
        revision += 1
        return read("submission", userID) as OnboardingSubmission? == nil
    }

    func currentFavorites() async throws -> CurrentFavorites {
        guard let userID, let remote else { throw CloudAuthError.notConfigured }
        return try await remote.currentFavorites(userID: userID)
    }

    // MARK: «Не интересно»

    func hide(_ movie: Movie, at date: Date = .now) {
        record(TitleFeedback(movieID: movie.id, hidden: true, at: date, title: movie.title, posterPath: movie.posterPath))
    }

    func restore(_ movieID: Int, at date: Date = .now) {
        guard let old = hiddenTitles.first(where: { $0.movieID == movieID }) else { return }
        record(TitleFeedback(movieID: movieID, hidden: false, at: date, title: old.title, posterPath: old.posterPath))
    }

    private func record(_ feedback: TitleFeedback) {
        guard let userID else { return }
        var queue = pending(of: userID).filter { $0.movieID != feedback.movieID }
        queue.append(feedback)
        write(queue, "pending", userID)
        revision += 1
        Task { await flush() }
    }

    /// Отправляет очередь по порядку. Повтор после обрыва безопасен: сервер хранит одну строку на название.
    /// Вызовы идут друг за другом: добавленное во время отправки тоже уйдёт.
    func flush() async {
        let previous = flushTail
        let task = Task { @MainActor in
            await previous?.value
            await drain()
        }
        flushTail = task
        await task.value
    }

    private func drain() async {
        guard let userID, let remote else { return }
        if let submission: OnboardingSubmission = read("submission", userID) {
            guard (try? await remote.saveOnboarding(submission)) != nil else { return }
            write(OnboardingSubmission?.none, "submission", userID)
        }
        // Сменили аккаунт во время отправки — остаток ждёт своего хозяина: сервер пишет под текущим токеном.
        while self.userID == userID, let next = pending(of: userID).first {
            guard (try? await remote.send(next)) != nil else { return }
            // Отправленное переносим в копию серверного списка; если за это время пришло новое действие с тем же
            // названием, оно осталось в очереди.
            var hidden: [TitleFeedback] = read("hidden", userID) ?? []
            hidden.removeAll { $0.movieID == next.movieID }
            if next.hidden { hidden.append(next) }
            write(hidden, "hidden", userID)
            write(pending(of: userID).filter { $0 != next }, "pending", userID)
        }
    }
}
