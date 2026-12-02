import DataKit
import DesignSystem
import SwiftUI

/// Someone else's profile: header, follow button, counts, and every section they let me see. Reached from a list,
/// from search, or from an invite link (`/u/<username>`).
struct PersonProfileView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    let target: PersonProfileModel.Target
    var unit: WeightUnit = .kilograms
    @State private var model: PersonProfileModel?
    @State private var social: SocialModel?
    @State private var confirmsBlock = false
    @State private var confirmsRemove = false
    @State private var showsReport = false

    var body: some View {
        Group {
            if let model { content(model) } else { LoadingState() }
        }
        .background(DSColor.background)
        .navigationBarTitleDisplayMode(.inline)
        .task { await prepare() }
        .accessibilityIdentifier("person-profile")
    }

    private func prepare() async {
        guard model == nil, let service = container.social else { return }
        let code = locale.language.languageCode?.identifier ?? "en"
        social = SocialModel(service: service, languageCode: code)
        let created = PersonProfileModel(target: target, service: service, languageCode: code)
        model = created
        await created.load()
    }

    @ViewBuilder private func content(_ model: PersonProfileModel) -> some View {
        switch model.phase {
        case .loading: LoadingState()
        case .failed: ErrorState(message: "social.error.generic") { Task { await model.load() } }
        case .notFound:
            EmptyState(systemImage: "person.slash", title: "social.invite.notfound.title", message: "social.invite.notfound")
        case .needsProfile:
            VStack { if let social { SocialJoinCard(model: social).padding(Spacing.md) }; Spacer() }
                .task(id: social?.phase) {
                    guard let social else { return }
                    await social.load()
                    if social.phase == .on { await model.load() }
                }
        case .loaded:
            if let view = model.view { loaded(view, model: model) }
        }
    }

    private func loaded(_ view: SocialProfileView, model: PersonProfileModel) -> some View {
        let person = view.person
        return ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                ProfileHeader(person: person, followers: view.followersCount, following: view.followingCount,
                              canOpenLists: !person.isPrivate || person.iFollow == .following, isMe: person.isMe)
                if !person.isMe {
                    HStack(spacing: Spacing.sm) {
                        followAction(person, model: model)
                        if person.followsMe { Text("social.followsyou").font(DSFont.caption).foregroundStyle(DSColor.textSecondary) }
                    }
                }
                if let key = model.errorKey { Text(LocalizedStringKey(key)).font(DSFont.callout).foregroundStyle(DSColor.error) }
                if view.showsAnything {
                    ProfileSections(view: view, unit: unit)
                } else if person.isPrivate, person.iFollow != .following {
                    PrivateNotice(requested: person.iFollow == .requested)
                } else {
                    Text("social.person.nothing").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                        .frame(maxWidth: .infinity).padding(Spacing.lg).accessibilityIdentifier("person-nothing")
                }
            }
            .padding(Spacing.md)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .refreshable { await model.load() }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if person.followsMe {
                        Button("social.removefollower", systemImage: "person.fill.xmark") { confirmsRemove = true }
                    }
                    Button("social.report", systemImage: "flag") { showsReport = true }
                    Button("social.block", systemImage: "hand.raised", role: .destructive) { confirmsBlock = true }
                } label: { Image(systemName: "ellipsis") }
                    .accessibilityLabel("social.more")
                    .accessibilityIdentifier("person-menu")
            }
        }
        .confirmationDialog("social.block.confirm", isPresented: $confirmsBlock, titleVisibility: .visible) {
            Button("social.block", role: .destructive) { Task { if await model.block() { dismiss() } } }
        } message: { Text("social.block.body") }
        .confirmationDialog("social.removefollower.confirm \(person.username)", isPresented: $confirmsRemove, titleVisibility: .visible) {
            Button("social.removefollower", role: .destructive) { Task { await model.removeFollower() } }
        } message: { Text("social.removefollower.body") }
        .sheet(isPresented: $showsReport) { NavigationStack { ReportView(model: model) } }
    }

    private func followAction(_ person: SocialPerson, model: PersonProfileModel) -> some View {
        Button {
            if person.iFollow == .following { confirmsUnfollowing = true } else { Task { await model.toggleFollow() } }
        } label: {
            Text(actionLabel(person)).font(DSFont.headline).frame(maxWidth: .infinity, minHeight: 36)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .tint(person.iFollow == .none ? DSColor.accentFill : DSColor.surfaceOverlay)
        .foregroundStyle(person.iFollow == .none ? DSColor.onAccent : DSColor.textPrimary)
        .disabled(model.isBusy)
        .confirmationDialog("social.unfollow.confirm \(person.username)", isPresented: $confirmsUnfollowing, titleVisibility: .visible) {
            Button("social.unfollow", role: .destructive) { Task { await model.toggleFollow() } }
        }
        .accessibilityIdentifier("person-follow")
    }

    @State private var confirmsUnfollowing = false

    private func actionLabel(_ person: SocialPerson) -> LocalizedStringKey {
        switch person.iFollow {
        case .none: person.followsMe ? "social.followback" : "social.follow"
        case .requested: "social.requested"
        case .following: "social.following"
        }
    }
}

/// Avatar, name, bio and the three counts. Counts open the follower lists when the viewer may see them.
struct ProfileHeader: View {
    let person: SocialPerson
    let followers: Int
    let following: Int
    let canOpenLists: Bool
    let isMe: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(spacing: Spacing.md) {
                AvatarView(emoji: person.avatarEmoji, color: person.avatarColor, size: 72)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: person.displayName).font(DSFont.title).foregroundStyle(DSColor.textPrimary).lineLimit(2)
                        .accessibilityAddTraits(.isHeader)
                    HStack(spacing: Spacing.xs) {
                        Text(verbatim: "@\(person.username)")
                        if person.isPrivate { Image(systemName: "lock.fill").imageScale(.small).accessibilityLabel("social.private") }
                    }
                    .font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                }
                Spacer(minLength: 0)
            }
            if !person.bio.isEmpty {
                Text(verbatim: person.bio).font(DSFont.callout).foregroundStyle(DSColor.textPrimary)
            }
            HStack(spacing: Spacing.lg) {
                count(followers, label: "social.followers", kind: .followers)
                count(following, label: "social.followingcount", kind: .following)
            }
        }
    }

    @ViewBuilder private func count(_ value: Int, label: LocalizedStringKey, kind: FollowListKind) -> some View {
        let text = HStack(spacing: Spacing.xs) {
            Text(verbatim: value.formatted(.number.locale(locale))).font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
            Text(label).font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
        }
        .frame(minHeight: HitTarget.minimum)
        if canOpenLists {
            NavigationLink(value: ProfileRoute.followList(kind, isMe ? nil : person.id)) { text }
                .buttonStyle(.plain)
                .accessibilityIdentifier("profile-count-\(kind.rawValue)")
        } else {
            text.accessibilityElement(children: .combine)
        }
    }
}

private struct PrivateNotice: View {
    let requested: Bool

    var body: some View {
        VStack(spacing: Spacing.xs) {
            Image(systemName: "lock").font(.title2).foregroundStyle(DSColor.textSecondary).accessibilityHidden(true)
            Text("social.private.title").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
            Text(requested ? "social.private.requested" : "social.private.body")
                .font(DSFont.callout).foregroundStyle(DSColor.textSecondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(Spacing.lg)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("person-private")
    }
}

struct ReportView: View {
    let model: PersonProfileModel
    @Environment(\.dismiss) private var dismiss
    @State private var reason: ReportReason = .inappropriateName
    @State private var note = ""
    @State private var sent = false

    var body: some View {
        Form {
            Picker("social.report.reason", selection: $reason) {
                ForEach(ReportReason.allCases, id: \.self) { Text(LocalizedStringKey.dynamic("social.report.reason.\($0.rawValue)")).tag($0) }
            }
            .pickerStyle(.inline)
            Section("social.report.note") { TextField("social.report.note.hint", text: $note, axis: .vertical).lineLimit(3...6) }
            if sent { Label("social.report.sent", systemImage: "checkmark.circle.fill").foregroundStyle(DSColor.success) }
            if let key = model.errorKey { Text(LocalizedStringKey(key)).foregroundStyle(DSColor.error) }
        }
        .navigationTitle("social.report")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("social.close") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("social.report.send") {
                    Task {
                        if await model.report(reason: reason, note: String(note.prefix(500))) {
                            sent = true
                            try? await Task.sleep(for: .seconds(1))
                            dismiss()
                        }
                    }
                }
                .disabled(sent || model.isBusy)
            }
        }
    }
}
