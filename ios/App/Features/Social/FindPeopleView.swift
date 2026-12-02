import DataKit
import DesignSystem
import SwiftUI

/// Search by username and share my invite link. Joining comes first when I have no public profile.
struct FindPeopleView: View {
    @Environment(AppContainer.self) private var container
    @State private var model: SocialModel?
    @State private var query = ""

    var body: some View {
        Group {
            if let model { content(model) } else { LoadingState() }
        }
        .background(DSColor.background)
        .navigationTitle("social.find")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard model == nil, let service = container.social else { return }
            let created = SocialModel(service: service)
            model = created
            await created.load()
        }
        .accessibilityIdentifier("find-people")
    }

    @ViewBuilder private func content(_ model: SocialModel) -> some View {
        switch model.phase {
        case .loading: LoadingState()
        case .failed: ErrorState(message: "social.error.generic") { Task { await model.load() } }
        case .off: VStack { SocialJoinCard(model: model).padding(Spacing.md); Spacer() }
        case .on: search(model)
        }
    }

    private func search(_ model: SocialModel) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let me = model.profile {
                    ShareLink(item: Self.invitation(for: me.username)) {
                        Label("social.invite", systemImage: "link")
                            .font(DSFont.body).foregroundStyle(DSColor.textPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(Spacing.md).frame(minHeight: HitTarget.button)
                            .background(DSColor.surface, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
                    }
                    .padding(.bottom, Spacing.md)
                    .accessibilityIdentifier("social-invite")
                }
                ForEach(model.results) { person in
                    PersonRow(person: person, isBusy: model.isBusy, opensProfile: true) { Task { await model.toggleFollow(person) } }
                    Divider()
                }
                if model.searched, model.results.isEmpty {
                    Text("social.search.none").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                        .padding(.vertical, Spacing.md).accessibilityIdentifier("social-search-none")
                }
                if let key = model.errorKey {
                    Text(LocalizedStringKey(key)).font(DSFont.callout).foregroundStyle(DSColor.error).padding(.top, Spacing.sm)
                }
                Text("social.search.footer").font(DSFont.caption).foregroundStyle(DSColor.textTertiary).padding(.top, Spacing.md)
            }
            .padding(.horizontal, Spacing.md)
        }
        .scrollDismissesKeyboard(.interactively)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("social.search.prompt"))
        .textInputAutocapitalization(.never)
        .task(id: query) {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await model.search(query)
        }
    }

    /// The invitation text with the universal link (`/u/<username>`); without a configured link host it is text only.
    static func invitation(for username: String) -> String {
        let text = String(localized: "social.invite.text \(username)")
        guard let link = DeepLink.inviteLink(username: username) else { return text }
        return "\(text) \(link.absoluteString)"
    }
}
