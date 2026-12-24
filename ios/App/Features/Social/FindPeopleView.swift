import DataKit
import DesignSystem
import SwiftUI

/// Search by username and share my invite link. Without a public profile the page is the form for one, then the search.
struct FindPeopleView: View {
    @Environment(\.locale) private var locale
    @Environment(AppContainer.self) private var container
    @State private var model: SocialModel?
    @State private var query = ""

    var body: some View {
        Group {
            if let model { content(model) } else { LoadingState() }
        }
        .workoutScreen()
        .navigationTitle("social.find")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard model == nil, let service = container.social else { return }
            let created = SocialModel(service: service)
            model = created
            await created.load()
        }
        .screenIdentifier("find-people")
    }

    @ViewBuilder private func content(_ model: SocialModel) -> some View {
        switch model.phase {
        case .loading: LoadingState()
        case .failed: ErrorState(message: "social.error.generic") { Task { await model.load() } }
        // The invitation was on the page before; here it is the form itself.
        case .off: SocialProfileForm(model: model, isNew: true, isEmbedded: true)
        case .on: search(model)
        }
    }

    private func search(_ model: SocialModel) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let me = model.profile {
                    ProfileGroup {
                        ShareLink(item: Self.invitation(for: me.username, locale: locale)) {
                            ProfileRowLabel("social.invite", systemImage: "link", subtitle: Text(verbatim: "@\(me.username)"))
                        }
                        .buttonStyle(RowPressStyle())
                    }
                    .padding(.bottom, Spacing.md)
                    .accessibilityIdentifier("social-invite")
                }
                if !model.results.isEmpty {
                    ProfileGroup {
                        ForEach(Array(model.results.enumerated()), id: \.element.id) { index, person in
                            if index > 0 { ProfileDivider(inset: 76) }
                            PersonRow(person: person, isBusy: model.isBusy, opensProfile: true) { Task { await model.toggleFollow(person) } }
                                .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.xs)
                        }
                    }
                }
                if model.searched, model.results.isEmpty {
                    Text("social.search.none").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                        .padding(.vertical, Spacing.md).accessibilityIdentifier("social-search-none")
                }
                if let key = model.errorKey {
                    Text(LocalizedStringKey(key)).font(DSFont.subheadline).foregroundStyle(DSColor.error).padding(.top, Spacing.sm)
                }
                Text("social.search.footer").font(DSFont.footnote).foregroundStyle(DSColor.textTertiary).padding(.top, Spacing.md)
            }
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.sm)
            .profileColumn()
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .top, spacing: 0) {
            FlatSearchField(prompt: "social.search.prompt", text: $query, identifier: "people-search")
                .padding(.horizontal, Spacing.md)
                .padding(.bottom, Spacing.sm)
                .background(DSColor.background)
        }
        .task(id: query) {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await model.search(query)
        }
    }

    /// The invitation text with the universal link (`/u/<username>`); without a configured link host it is text only.
    static func invitation(for username: String, locale: Locale) -> String {
        let text = LocalizedText.text("social.invite.text \(username)", locale: locale)
        guard let link = DeepLink.inviteLink(username: username) else { return text }
        return "\(text) \(link.absoluteString)"
    }
}
