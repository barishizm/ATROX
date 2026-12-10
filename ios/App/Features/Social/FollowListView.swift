import DataKit
import DesignSystem
import SwiftUI

extension FollowListKind: @retroactive Identifiable {
    public var id: String { rawValue }
}

/// Followers and following (and, on my own profile, the requests waiting for me) behind one segmented control.
struct FollowListView: View {
    @Environment(AppContainer.self) private var container
    let initial: FollowListKind
    /// nil: my own lists.
    let owner: UUID?
    @State private var model: FollowListModel?
    @State private var kind: FollowListKind

    init(kind: FollowListKind, owner: UUID?) {
        initial = kind
        self.owner = owner
        _kind = State(initialValue: kind)
    }

    private var kinds: [FollowListKind] { owner == nil ? [.followers, .following, .requests] : [.followers, .following] }

    var body: some View {
        VStack(spacing: 0) {
            CapsulePicker(items: kinds, selection: $kind, title: { Self.title($0) }) { "follow-tab-\($0.rawValue)" }
                .padding(.horizontal, Spacing.md).padding(.bottom, Spacing.sm)
                .accessibilityIdentifier("follow-tabs")
            if let model { list(model) } else { LoadingState() }
        }
        .workoutScreen()
        .navigationTitle(Self.title(kind))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard model == nil, let service = container.social else { return }
            model = FollowListModel(owner: owner, service: service)
        }
        .task(id: kind) { await model?.load(kind) }
        .task(id: model == nil) { await model?.load(kind) }
        .accessibilityIdentifier("follow-list")
    }

    private static func title(_ kind: FollowListKind) -> LocalizedStringKey {
        switch kind {
        case .followers: "social.list.followers"
        case .following: "social.list.following"
        case .requests: "social.list.requests"
        }
    }

    @ViewBuilder private func list(_ model: FollowListModel) -> some View {
        let people = model.people[kind] ?? []
        if model.failed.contains(kind) {
            ErrorState(message: "social.error.generic") { Task { await model.load(kind) } }
        } else if !model.loaded.contains(kind) {
            LoadingState()
        } else if people.isEmpty {
            EmptyState(systemImage: kind == .requests ? "tray" : "person.2", title: Self.emptyTitle(kind), message: Self.emptyBody(kind, mine: owner == nil))
        } else {
            ScrollView {
                VStack(spacing: Spacing.sm) {
                    if let key = model.errorKey {
                        Text(LocalizedStringKey(key)).font(DSFont.callout).foregroundStyle(DSColor.error)
                    }
                    ProfileGroup {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(people.enumerated()), id: \.element.id) { index, person in
                                if index > 0 { ProfileDivider(inset: 76) }
                                row(person, model: model).padding(.horizontal, Spacing.md).padding(.vertical, Spacing.xs)
                            }
                        }
                    }
                }
                .padding(.horizontal, Spacing.md)
                .padding(.top, Spacing.xs)
                .padding(.bottom, Spacing.xl)
                .profileColumn()
            }
            .scrollIndicators(.hidden)
            .refreshable { await model.load(kind) }
        }
    }

    @ViewBuilder private func row(_ person: SocialPerson, model: FollowListModel) -> some View {
        if kind == .requests {
            HStack(spacing: Spacing.sm) {
                PersonRow(person: person, opensProfile: true)
                Button("social.accept") { Task { await model.respond(to: person, accept: true) } }
                    .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).tint(DSColor.accentFill)
                    .foregroundStyle(DSColor.onAccent)
                    .accessibilityIdentifier("request-accept-\(person.username)")
                Button { Task { await model.respond(to: person, accept: false) } } label: { Image(systemName: "xmark") }
                    .buttonStyle(.bordered).buttonBorderShape(.circle)
                    .accessibilityLabel("social.decline")
            }
        } else {
            PersonRow(person: person, opensProfile: true, showsFollowsYou: kind != .followers) {
                Task { await model.toggleFollow(person, in: kind) }
            }
            .contextMenu {
                if kind == .followers, owner == nil {
                    Button("social.removefollower", systemImage: "person.fill.xmark", role: .destructive) {
                        Task { await model.removeFollower(person) }
                    }
                }
            }
        }
    }

    private static func emptyTitle(_ kind: FollowListKind) -> LocalizedStringKey {
        switch kind {
        case .followers: "social.empty.followers.title"
        case .following: "social.empty.following.title"
        case .requests: "social.empty.requests.title"
        }
    }

    private static func emptyBody(_ kind: FollowListKind, mine: Bool) -> LocalizedStringKey {
        switch kind {
        case .followers: mine ? "social.empty.followers.mine" : "social.empty.followers.other"
        case .following: mine ? "social.empty.following.mine" : "social.empty.following.other"
        case .requests: "social.empty.requests.body"
        }
    }
}
