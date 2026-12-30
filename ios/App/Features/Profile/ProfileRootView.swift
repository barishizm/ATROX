import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

/// The Profile tab: who I am (picture ringed by my strength level, name, followers), what my training adds up to (workouts,
/// hours, weight, score) and what I am climbing towards (milestones). With social on, the sections others see follow; with it
/// off, an invitation to join. Settings and finding people sit in the header capsule.
///
/// Same world as the Workout and Analysis tabs: black ground, flat surfaces, numbers first.
struct ProfileRootView: View {
    let model: ProfileModel
    @Environment(\.locale) private var locale
    @Environment(AppContainer.self) private var container
    @State private var social: SocialModel?
    /// Streak, workout count and the overall score, read the same way the widgets read them (nothing is published).
    @State private var stats: TodayModel?
    @State private var totals: TrainingTotals?
    /// The numbers are known. The name and the picture do not wait for them; everything below comes whole.
    @State private var isReady = false
    @State private var showsForm = false
    @State private var milestone: MilestoneLadderKind?
    /// Bottom edge of the header: the photograph starts that far above the page.
    @State private var headerBottom: CGFloat = 0
    @State private var isScrolled = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        page
            .workoutScreen()
            .toolbar(.hidden, for: .navigationBar)
            .task { await prepare() }
            // The score is worked out a moment after the page first asks for it, and after every change.
            .task(id: StatsReload(data: container.dataRevision, score: stats?.latestScore)) { await loadStats() }
            .onAppear { if let social { Task { await social.load() } } }
            // What stood in the way of the sync stood in the way of the social profile too.
            .onChange(of: container.sync?.lastSyncedAt) { if social?.phase == .failed { Task { await social?.load() } } }
            .sheet(isPresented: $showsForm) {
                if let social { NavigationStack { SocialProfileForm(model: social, isNew: false) } }
            }
            .sheet(item: $milestone) { MilestoneSheet(item: $0, streak: stats?.facts?.streak) }
            .screenIdentifier("profile-root")
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                PhotoHero(art: .locker, topInset: headerBottom, opening: Spacing.lg, hasPinnedHeader: true) { hero }
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    notices
                    actions
                    ProgressCard()
                    figures
                    milestones
                    if let social, isSocialOn { socialBlock(social) }
                    if !container.isGuest, let social, social.phase == .off { SocialJoinCard(model: social) }
                    more
                }
                .padding(.horizontal, Spacing.md)
                .profileColumn()
                .opacity(isReady ? 1 : 0)
                .dsAnimation(DSMotion.state, value: isReady)
            }
            .padding(.bottom, Spacing.xl)
        }
        .scrollIndicators(.hidden)
        .photoScroll()
        .onScrollGeometryChange(for: Bool.self, of: { $0.contentOffset.y + $0.contentInsets.top > Spacing.md }) { _, moved in
            withMotion(DSMotion.state) { isScrolled = moved }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            header.onGeometryChange(for: CGFloat.self, of: { $0.frame(in: .global).maxY }) { headerBottom = $0 }
        }
        .refreshable { await reload() }
    }

    private var isSocialOn: Bool {
        guard let social else { return false }
        return social.phase == .on && !social.viewUnsupported && social.profile != nil
    }

    private func prepare() async {
        guard social == nil, let service = container.social else { return }
        let created = SocialModel(service: service, languageCode: locale.language.languageCode?.identifier ?? "en")
        social = created
        await created.load()
    }

    private func loadStats() async {
        defer { isReady = true }
        async let sums = container.trainingTotals()
        if let stats {
            await stats.load()
        } else {
            let made = await container.makeTodayModel(forWidgets: true)
            await made?.load()
            stats = made
        }
        totals = await sums
    }

    private func reload() async {
        await model.load()
        await social?.load()
        await loadStats()
    }

    // MARK: Header

    private var header: some View {
        WorkoutHeader(title: Text("shell.tabbar.profile"), shortTitle: Text("shell.tabbar.profile")) {
            if container.social != nil {
                NavigationLink(value: ProfileRoute.findPeople) {
                    Image(systemName: "person.badge.plus")
                }
                .buttonStyle(.dsGlass(.clear, size: .icon))
                .accessibilityLabel(Text("social.find"))
                .accessibilityIdentifier("profile-find")
            }
            NavigationLink(value: ProfileRoute.settings) {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.dsGlass(.clear, size: .icon))
            .accessibilityLabel(Text("profile.row.settings"))
            .accessibilityIdentifier("profile-settings")
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.xs)
        .background { WorkoutHeaderFade().opacity(isScrolled ? 1 : 0) }
        // White on the photograph in the light appearance too.
        .environment(\.colorScheme, isScrolled ? colorScheme : .dark)
    }

    // MARK: Identity

    private var level: LevelProgress? { stats?.overall.map { LevelProgress(score: $0.score) } }

    private var person: SocialPerson? {
        guard isSocialOn, let profile = social?.profile else { return nil }
        return social?.view?.person ?? SocialPerson(
            id: model.userId, username: profile.username, displayName: profile.displayName, bio: profile.bio,
            avatar: profile.avatar, isPrivate: profile.isPrivate, isMe: true
        )
    }

    private var hero: some View {
        VStack(spacing: Spacing.md) {
            LevelAvatar(progress: level, size: 116) {
                if let person { AvatarView(avatar: person.avatar, size: 116) } else { InitialAvatar(name: model.displayName) }
            }
            VStack(spacing: Spacing.xxs) {
                Group {
                    if let person { Text(verbatim: person.displayName) } else if let name = model.displayName {
                        Text(verbatim: name)
                    } else { Text("profile.summary.noName") }
                }
                .dsHero(.title).foregroundStyle(DSColor.textPrimary)
                .minimumScaleFactor(0.6)
                .multilineTextAlignment(.center).lineLimit(2)
                .accessibilityAddTraits(.isHeader)
                subtitle
            }
            if let person, !person.bio.isEmpty {
                Text(verbatim: person.bio).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            if let view = social?.view, isSocialOn {
                HStack(spacing: Spacing.lg) {
                    NavigationLink(value: ProfileRoute.followList(.followers, nil)) {
                        ProfileCount(value: view.followersCount, label: "social.followers")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("profile-count-followers")
                    Rectangle().fill(DSColor.separator).frame(width: 0.5, height: 28)
                    NavigationLink(value: ProfileRoute.followList(.following, nil)) {
                        ProfileCount(value: view.followingCount, label: "social.followingcount")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("profile-count-following")
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Spacing.sm)
    }

    private var subtitle: some View {
        HStack(spacing: Spacing.xs) {
            if let person {
                Text(verbatim: "@\(person.username)")
                if person.isPrivate { Image(systemName: "lock.fill").imageScale(.small).accessibilityLabel(Text("social.private")) }
            }
            if let year = model.profile?.createdAt.formatted(.dateTime.year().locale(locale)) {
                if person != nil { Text(verbatim: "·").accessibilityHidden(true) }
                Text("profile.joined.since \(year)")
            }
        }
        .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
        .lineLimit(1).minimumScaleFactor(0.8)
    }

    /// What went wrong, in one card: without a connection the social profile fails along with the sync, which says it all.
    @ViewBuilder private var notices: some View {
        if let sync = container.sync, sync.isAvailable, SyncStatusPresenter.needsAttention(phase: sync.phase, failedRows: sync.failedCount) {
            SyncStatusCard(sync: sync)
        } else if !container.isGuest, let social, social.phase == .failed {
            ProfileNotice(systemImage: "person.2.slash", tint: DSColor.warning, title: Text("social.profile.failed")) {
                Button("common.retry") { Task { await social.load() } }.buttonStyle(.dsGlass(.clear, size: .compact))
            }
            .accessibilityIdentifier("profile-social-failed")
        }
    }

    @ViewBuilder private var actions: some View {
        if container.isGuest {
            GuestAccountCard()
        } else if let social, isSocialOn, let profile = social.profile {
            HStack(spacing: Spacing.sm) {
                WorkoutQuietButton(title: "social.edit", systemImage: "pencil") { showsForm = true }
                    .accessibilityIdentifier("profile-edit-social")
                ShareLink(item: FindPeopleView.invitation(for: profile.username, locale: locale)) {
                    Label("social.invite", systemImage: "square.and.arrow.up")
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                .buttonStyle(.dsGlass(.clear))
                .accessibilityIdentifier("profile-invite")
            }
        }
    }

    // MARK: Figures

    @ViewBuilder private var figures: some View {
        if let totals, let stats {
            ProfileFigures(
                totals: totals, score: stats.overall?.score, context: stats.context,
                onHistory: { container.requestedWorkoutPage = .history }, onScore: { container.requestedTab = .analysis }
            )
        }
    }

    // MARK: Milestones

    private var milestones: some View {
        let facts = stats?.facts
        let items = [
            MilestoneLadderKind(kind: .workouts, value: facts?.finishedWorkouts ?? 0),
            MilestoneLadderKind(kind: .streak, value: facts?.streakWeeks ?? 0),
            MilestoneLadderKind(kind: .weighIns, value: model.measurements.count),
        ]
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("profile.milestones.title")
            ProfileGroup {
                LevelRow(progress: level)
                    .accessibilityIdentifier("profile-level")
                ForEach(items) { item in
                    ProfileDivider(inset: 76)
                    Button {
                        Haptics.play(.selection)
                        milestone = item
                    } label: { MilestoneRow(item: item) }
                    .buttonStyle(RowPressStyle())
                    .accessibilityIdentifier("profile-milestone-\(item.id)")
                }
            }
        }
    }

    // MARK: Social

    @ViewBuilder private func socialBlock(_ social: SocialModel) -> some View {
        let pending = social.view?.pendingCount ?? 0
        let following = social.view?.followingCount ?? 0
        if pending > 0 || following > 0 {
            ProfileGroup {
                if pending > 0 {
                    ProfileNavRow(
                        "social.requests.count \(pending)", systemImage: "person.crop.circle.badge.plus",
                        route: .followList(.requests, nil), tint: DSColor.highlight, identifier: "profile-requests"
                    )
                }
                if pending > 0, following > 0 { ProfileDivider() }
                if following > 0 {
                    ProfileNavRow("social.ranking.title", systemImage: "trophy.fill", route: .ranking, identifier: "profile-ranking")
                }
            }
        }
        if let view = social.view, let profile = social.profile {
            ProfileSections(view: view, unit: model.weightUnit, ownProfile: profile, showsStats: false)
        } else if social.viewFailed {
            Text("social.error.generic").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                .frame(maxWidth: .infinity)
        }
    }

    // MARK: More

    private var more: some View {
        ProfileGroup {
            RecordsEntry { newCount in
                VStack(spacing: 0) {
                    NavigationLink(value: ProfileRoute.records) { RecordsRowLabel(newCount: newCount) }
                        .buttonStyle(RowPressStyle())
                        .accessibilityIdentifier("profile-records")
                    ProfileDivider()
                }
            }
            ProfileNavRow(
                "profile.row.measurements", systemImage: "scalemass.fill", route: .measurements, identifier: "profile-measurements"
            ) {
                if let kg = model.latestWeightKg {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(verbatim: model.weightUnit.value(fromKilograms: kg)
                            .formatted(.number.precision(.fractionLength(0...1)).locale(locale)))
                            .font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
                        Text(verbatim: model.weightUnit.symbol).font(DSFont.footnote)
                    }
                }
            }
            ProfileDivider()
            ProfileNavRow(
                "profile.row.pro", systemImage: "bolt.fill", route: .paywall, tint: DSColor.highlight, identifier: "profile-pro"
            )
        }
    }
}

/// Pushes the ranking with the app's social service.
struct RankingDestination: View {
    @Environment(AppContainer.self) private var container

    var body: some View {
        if let service = container.social { SocialRankingView(service: service) } else { ErrorState(message: "social.unavailable") }
    }
}

private struct StatsReload: Equatable {
    let data: AppContainer.DataRevision
    let score: Double?
}
