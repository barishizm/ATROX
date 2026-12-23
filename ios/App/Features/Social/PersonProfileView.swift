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
        .workoutScreen()
        .navigationBarTitleDisplayMode(.inline)
        .task { await prepare() }
        .screenIdentifier("person-profile")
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
            Group { if let social { SocialProfileForm(model: social, isNew: true, isEmbedded: true) } else { LoadingState() } }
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
                              canOpenLists: !person.isPrivate || person.iFollow == .following, isMe: person.isMe,
                              score: view.stats?.score)
                if !person.isMe {
                    VStack(spacing: Spacing.xs) {
                        followAction(person, model: model)
                        if person.followsMe { Text("social.followsyou").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary) }
                    }
                    .frame(maxWidth: .infinity)
                }
                if let key = model.errorKey { Text(LocalizedStringKey(key)).font(DSFont.subheadline).foregroundStyle(DSColor.error) }
                if view.showsAnything {
                    ProfileSections(view: view, unit: unit)
                } else if person.isPrivate, person.iFollow != .following {
                    PrivateNotice(requested: person.iFollow == .requested)
                } else {
                    Text("social.person.nothing").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                        .frame(maxWidth: .infinity).padding(Spacing.lg).accessibilityIdentifier("person-nothing")
                }
            }
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.sm)
            .padding(.bottom, Spacing.xl)
            .profileColumn()
        }
        .scrollIndicators(.hidden)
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
            .sharedBackgroundVisibility(.hidden)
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
        let isNew = person.iFollow == .none
        return Button {
            Haptics.play(.light)
            if person.iFollow == .following { confirmsUnfollowing = true } else { Task { await model.toggleFollow() } }
        } label: {
            HStack(spacing: Spacing.sm) {
                Image(systemName: isNew ? "person.badge.plus" : (person.iFollow == .requested ? "clock" : "checkmark"))
                    .accessibilityHidden(true)
                Text(actionLabel(person)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .font(DSFont.headline)
            .foregroundStyle(isNew ? DSColor.onAccent : DSColor.textPrimary)
            .padding(.horizontal, Spacing.lg)
            .frame(maxWidth: .infinity, minHeight: HitTarget.button)
            .background(isNew ? DSColor.accentFill : DSColor.surface, in: DSButtonShape())
            .overlay { if !isNew { DSButtonShape().strokeBorder(DSColor.separator.opacity(0.6), lineWidth: 1) } }
            .contentShape(DSButtonShape())
        }
        .buttonStyle(PressScaleStyle())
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

/// Picture ringed by the strength level (when the person shares a score), name, @username, bio and the two counts.
/// Counts open the follower lists when the viewer may see them.
struct ProfileHeader: View {
    let person: SocialPerson
    let followers: Int
    let following: Int
    let canOpenLists: Bool
    let isMe: Bool
    var score: Int?

    var body: some View {
        VStack(spacing: Spacing.md) {
            LevelAvatar(progress: score.map { LevelProgress(score: Double($0)) }, size: 88) {
                AvatarView(avatar: person.avatar, size: 88)
            }
            VStack(spacing: Spacing.xxs) {
                Text(verbatim: person.displayName).font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                    .multilineTextAlignment(.center).lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: Spacing.xs) {
                    Text(verbatim: "@\(person.username)")
                    if person.isPrivate { Image(systemName: "lock.fill").imageScale(.small).accessibilityLabel(Text("social.private")) }
                }
                .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
            }
            if !person.bio.isEmpty {
                Text(verbatim: person.bio).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: Spacing.lg) {
                count(followers, label: "social.followers", kind: .followers)
                Rectangle().fill(DSColor.separator).frame(width: 0.5, height: 28)
                count(following, label: "social.followingcount", kind: .following)
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func count(_ value: Int, label: LocalizedStringKey, kind: FollowListKind) -> some View {
        if canOpenLists {
            NavigationLink(value: ProfileRoute.followList(kind, isMe ? nil : person.id)) { ProfileCount(value: value, label: label) }
                .buttonStyle(.plain)
                .accessibilityIdentifier("profile-count-\(kind.rawValue)")
        } else {
            ProfileCount(value: value, label: label)
        }
    }
}

private struct PrivateNotice: View {
    let requested: Bool

    var body: some View {
        VStack(spacing: Spacing.xs) {
            Image(systemName: "lock").font(DSFont.icon(.large, weight: .regular)).foregroundStyle(DSColor.textSecondary).accessibilityHidden(true)
            Text("social.private.title").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
            Text(requested ? "social.private.requested" : "social.private.body")
                .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary).multilineTextAlignment(.center)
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
        WorkoutForm {
            Picker("social.report.reason", selection: $reason) {
                ForEach(ReportReason.allCases, id: \.self) { Text(LocalizedStringKey.dynamic("social.report.reason.\($0.rawValue)")).tag($0) }
            }
            .pickerStyle(.inline)
            Section("social.report.note") { TextField("social.report.note.hint", text: $note, axis: .vertical).lineLimit(3...6) }
            if sent { Label("social.report.sent", systemImage: "checkmark.circle.fill").foregroundStyle(DSColor.success) }
            if let key = model.errorKey { Text(LocalizedStringKey(key)).foregroundStyle(DSColor.error) }
        }
        .scrollContentBackground(.hidden)
        .workoutScreen()
        .navigationTitle("social.report")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("common.close") { dismiss() } }
            .sharedBackgroundVisibility(.hidden)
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
            .sharedBackgroundVisibility(.hidden)
        }
    }
}
