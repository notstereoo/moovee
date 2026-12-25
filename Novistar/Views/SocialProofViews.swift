import SwiftUI

/// Матовая плашка под кнопками: аватарки и главное, что сделали мои подписки. Нажатие открывает список.
struct SocialProofBadge: View {
    let people: [ProofPerson]
    let action: () -> Void

    var body: some View {
        if let summary = ProofSummary(people) {
            Button(action: action) {
                HStack(spacing: 9) {
                    HStack(spacing: -9) {
                        ForEach(Array(people.prefix(3).enumerated()), id: \.element.id) { index, person in
                            AvatarView(name: person.name, imageData: person.avatarData, url: person.avatarURL, size: 28)
                                .overlay(Circle().stroke(.white.opacity(0.85), lineWidth: 1.5))
                                .zIndex(Double(3 - index))
                        }
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(summary.title).font(.subheadline.weight(.semibold))
                        if let detail = summary.detail {
                            Text(detail).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    .lineLimit(1)
                    Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                }
                .padding(.leading, 8).padding(.trailing, 12).padding(.vertical, 7)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.primary.opacity(0.14), lineWidth: 1))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows who did what")
            .accessibilityIdentifier("socialProof")
        }
    }
}

/// Кто из подписок что сделал. Нажатие на человека открывает его профиль прямо в этом листе.
struct SocialProofSheet: View {
    let title: String
    let people: [ProofPerson]
    @State private var path = NavigationPath()
    @State private var detent = PresentationDetent.medium
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack(path: $path) {
            List(people) { person in
                NavigationLink(value: UserRoute(id: person.id)) { ProofRow(person: person) }
            }
            .listStyle(.plain)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
            .appDestinations()
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
        // Профилю половины экрана мало.
        .onChange(of: path.isEmpty) { _, empty in if !empty { detent = .large } }
    }
}

private struct ProofRow: View {
    let person: ProofPerson
    @State private var spoilersShown = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            AvatarView(name: person.name, imageData: person.avatarData, url: person.avatarURL, size: 44)
            VStack(alignment: .leading, spacing: 6) {
                Text(person.name).font(.body.weight(.semibold))
                FlowLayout(spacing: 6) {
                    if let rating = person.rating { tag("\(rating)", "star.fill", tint: .brand) }
                    if person.favorite { tag(String(localized: "Favorite"), "heart.fill", tint: .brand) }
                    if person.watched { tag(String(localized: "Watched"), "eye") }
                    if person.saved && !person.watched { tag(String(localized: "Wants to watch"), "bookmark") }
                    ForEach(person.lists, id: \.self) { tag($0, "square.stack") }
                }
                if let review = person.review {
                    if person.hasSpoilers && !spoilersShown {
                        Button("Review with spoilers — show") { spoilersShown = true }
                            .font(.subheadline).buttonStyle(.borderless)
                    } else {
                        Text(review).font(.subheadline).foregroundStyle(.secondary).lineLimit(4)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
    }

    private func tag(_ text: String, _ icon: String, tint: Color = .secondary) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).foregroundStyle(tint)
            Text(text).lineLimit(1)
        }
        .font(.caption.weight(.medium))
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Color.primary.opacity(0.07), in: Capsule())
    }
}
