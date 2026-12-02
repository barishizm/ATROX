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
        List {
            if let me = model.profile {
                Section {
                    ShareLink(item: Self.invitation(for: me.username)) { Label("social.invite", systemImage: "link") }
                        .accessibilityIdentifier("social-invite")
                }
                .listRowBackground(DSColor.surface)
            }
            Section {
                ForEach(model.results) { person in
                    ZStack {
                        NavigationLink(value: ProfileRoute.person(person.id)) { EmptyView() }.opacity(0)
                        PersonRow(person: person, isBusy: model.isBusy) { Task { await model.toggleFollow(person) } }
                    }
                }
                if model.searched, model.results.isEmpty {
                    Text("social.search.none").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                        .accessibilityIdentifier("social-search-none")
                }
            } footer: {
                Text("social.search.footer")
            }
            .listRowBackground(DSColor.surface)
            if let key = model.errorKey {
                Text(LocalizedStringKey(key)).font(DSFont.callout).foregroundStyle(DSColor.error)
            }
        }
        .scrollContentBackground(.hidden)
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
