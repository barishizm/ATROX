import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

/// The Profile tab: who I am (picture ringed by my strength level, name, followers), what I have done (streak, score,
/// workouts, this week) and what I am climbing towards (milestones). With social on, the sections others see follow;
/// with it off, an invitation to join. Settings and finding people sit in the header capsule.
///
/// Same world as the Workout and Analysis tabs: black ground, flat surfaces, numbers first.
struct ProfileRootView: View {
    let model: ProfileModel
    @Environment(\.locale) private var locale
    @Environment(AppContainer.self) private var container
    @State private var social: SocialModel?
    /// Streak, workout count and the overall score, read the same way the widgets read them (nothing is published).
    @State private var stats: TodayModel?
    /// The numbers are known, or took so long that the rest of the page should not wait for them.
    @State private var isReady = false
    @State private var showsForm = false
    @State private var milestone: MilestoneLadderKind?
    /// Bottom edge of the header: the photograph starts that far above the page.
    @State private var headerBottom: CGFloat = 0
    @State private var isScrolled = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Group { if isReady { page } else { LoadingState() } }
            .workoutScreen()
            .toolbar(.hidden, for: .navigationBar)
            .task { await prepare() }
            // The score is worked out a moment after the page first asks for it, and after every change.
            .task(id: StatsReload(data: container.dataRevision, score: stats?.latestScore)) { await loadStats() }
            .onAppear { if let social { Task { await social.load() } } }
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
                if let sync = container.sync, sync.isAvailable,
                   SyncStatusPresenter.needsAttention(phase: sync.phase, failedRows: sync.failedCount) {
                    SyncStatusCard(sync: sync)
                }
                actions
                ProgressCard()
                statistics
                milestones
                if let social, isSocialOn { socialBlock(social) }
                more
                }
                .padding(.horizontal, Spacing.md)
                .profileColumn()
            }
            .padding(.bottom, Spacing.xl)
        }
        .scrollIndicators(.hidden)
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
        if let stats { return await stats.load() }
        let limit = Task {
            try? await Task.sleep(for: .milliseconds(800))
            isReady = true
        }
        defer { limit.cancel(); isReady = true }
        let made = await container.makeTodayModel(forWidgets: true)
        await made?.load()
        stats = made
    }

    private func reload() async {
        await model.load()
        await social?.load()
        await stats?.load()
    }

    // MARK: Header

    private var header: some View {
        WorkoutHeader(title: Text("shell.tabbar.profile"), shortTitle: Text("shell.tabbar.profile")) {
            if container.social != nil {
                NavigationLink(value: ProfileRoute.findPeople) {
                    Image(systemName: "person.badge.plus")
                        .frame(minWidth: 28, minHeight: HitTarget.minimum)
                        .contentShape(Rectangle().inset(by: -(HitTarget.minimum - 28) / 2))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("social.find"))
                .accessibilityIdentifier("profile-find")
            }
            NavigationLink(value: ProfileRoute.settings) {
                Image(systemName: "gearshape")
                    .frame(minWidth: 28, minHeight: HitTarget.minimum)
                    .contentShape(Rectangle().inset(by: -(HitTarget.minimum - 28) / 2))
            }
            .buttonStyle(.plain)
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

    @ViewBuilder private var actions: some View {
        if container.isGuest {
            GuestAccountCard()
        } else if let social, isSocialOn, let profile = social.profile {
            HStack(spacing: Spacing.sm) {
                WorkoutQuietButton(title: "social.edit", systemImage: "pencil") { showsForm = true }
                    .accessibilityIdentifier("profile-edit-social")
                ShareLink(item: FindPeopleView.invitation(for: profile.username, locale: locale)) {
                    Label("social.invite", systemImage: "square.and.arrow.up")
                        .font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.horizontal, Spacing.lg)
                        .frame(maxWidth: .infinity, minHeight: HitTarget.button)
                        .dsChromeSurface(DSButtonShape(), interactive: true)
                        .contentShape(DSButtonShape())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("profile-invite")
            }
        } else if let social {
            switch social.phase {
            case .off: SocialJoinCard(model: social)
            case .loading: ProgressView().frame(maxWidth: .infinity)
            case .failed:
                HStack(spacing: Spacing.sm) {
                    Text("social.profile.failed").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    Spacer(minLength: 0)
                    Button("common.retry") { Task { await social.load() } }
                        .font(DSFont.subheadline.weight(.semibold)).tint(DSColor.accent).frame(minHeight: HitTarget.minimum)
                }
                .accessibilityElement(children: .contain).accessibilityIdentifier("profile-social-failed")
            case .on: EmptyView()
            }
        }
    }

    // MARK: Statistics

    private var statistics: some View {
        let facts = stats?.facts
        let streak = facts?.streakWeeks ?? 0
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("profile.stats.title")
            Grid(horizontalSpacing: Spacing.sm + 4, verticalSpacing: Spacing.sm + 4) {
                GridRow {
                    tileButton(open: { milestone = MilestoneLadderKind(kind: .streak, value: streak) }) {
                        ProfileStatTile(
                            value: streak.formatted(.number.locale(locale)), label: Text("profile.stat.streak"),
                            icon: "calendar", iconTint: DSColor.highlight
                        )
                    }
                    .accessibilityIdentifier("profile-stat-streak")
                    tileButton(open: { container.requestedTab = .analysis }) {
                        // Read out as "no score yet" instead of a dash.
                        if stats?.overall == nil {
                            scoreTile
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel("profile.stat.score")
                                .accessibilityValue("muscles.noScore")
                        } else { scoreTile }
                    }
                        .accessibilityIdentifier("profile-stat-score")
                }
                GridRow {
                    tileButton(open: { milestone = MilestoneLadderKind(kind: .workouts, value: facts?.finishedWorkouts ?? 0) }) {
                        ProfileStatTile(
                            value: (facts?.finishedWorkouts ?? 0).formatted(.number.locale(locale)),
                            label: Text("profile.stat.workouts")
                        )
                    }
                    .accessibilityIdentifier("profile-stat-workouts")
                    tileButton(open: { container.requestedTab = .workout }) { weekTile(facts) }
                        .accessibilityIdentifier("profile-stat-week")
                }
            }
        }
    }

    private var scoreTile: some View {
        let overall = stats?.overall
        let tint = overall.map { DSColor.level(ScoreLevel(score: $0.score)) } ?? DSColor.textPrimary
        let value = overall.map { "\(Int($0.score.rounded()))" } ?? "—"
        let label: Text = overall.map { Text(verbatim: ScoreLevel(score: $0.score).localizedName(locale: locale)) } ?? Text("profile.stat.score")
        return ProfileStatTile(value: value, label: label, tint: tint, icon: "bolt.fill", iconTint: overall == nil ? DSColor.accent : tint)
    }

    /// A stat tile is a way in: the streak and workout counts open their ladders, the score opens Analysis and the
    /// week opens Workout.
    private func tileButton<Tile: View>(open: @escaping () -> Void, @ViewBuilder tile: () -> Tile) -> some View {
        Button {
            Haptics.play(.selection)
            open()
        } label: { tile() }
        .buttonStyle(PressScaleStyle())
    }

    private func weekTile(_ facts: DashboardFacts?) -> some View {
        let done = facts?.workoutsThisWeek ?? 0
        let goal = max(facts?.goal ?? 1, 1)
        return ProfileStatTile(
            value: "\(done)/\(goal)", label: Text("profile.stat.week"), tint: done >= goal ? DSColor.success : DSColor.textPrimary,
            icon: "target", iconTint: DSColor.success, fraction: Double(done) / Double(goal)
        )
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
