import DataKit
import DesignSystem
import SwiftUI

/// The Profile tab: who I am to other people (header, counts, what I share) and the way in to settings.
///
/// With social off it is a quiet local page: my name, my numbers, and an invitation to join. Joining makes the
/// profile private with nothing shared; the sharing settings decide what followers see.
struct ProfileRootView: View {
    let model: ProfileModel
    @Environment(\.locale) private var locale
    @Environment(AppContainer.self) private var container
    @State private var social: SocialModel?
    @State private var showsForm = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                if let social, social.phase == .on, !social.viewUnsupported { socialContent(social) } else { localContent }
                if let sync = container.sync, sync.isAvailable,
                   SyncStatusPresenter.needsAttention(phase: sync.phase, failedRows: sync.failedCount) {
                    SyncStatusCard(sync: sync)
                }
                rows
            }
            .padding(Spacing.md)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(DSColor.background)
        .toolbar(removing: .title)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                NavigationLink(value: ProfileRoute.findPeople) { Image(systemName: "person.badge.plus") }
                    .accessibilityLabel("social.find").accessibilityIdentifier("profile-find")
                NavigationLink(value: ProfileRoute.settings) { Image(systemName: "gearshape") }
                    .accessibilityLabel("profile.row.settings").accessibilityIdentifier("profile-settings")
            }
        }
        .refreshable { await reload() }
        .task { await prepare() }
        .onAppear { if let social { Task { await social.load() } } }
        .sheet(isPresented: $showsForm) {
            if let social { NavigationStack { SocialProfileForm(model: social, isNew: false) } }
        }
        .accessibilityIdentifier("profile-root")
    }

    private func prepare() async {
        guard social == nil, let service = container.social else { return }
        let created = SocialModel(service: service, languageCode: locale.language.languageCode?.identifier ?? "en")
        social = created
        await created.load()
    }

    private func reload() async {
        await model.load()
        await social?.load()
    }

    // MARK: Social on

    @ViewBuilder private func socialContent(_ social: SocialModel) -> some View {
        if let profile = social.profile {
            let person = social.view?.person ?? SocialPerson(
                id: model.userId, username: profile.username, displayName: profile.displayName, bio: profile.bio,
                avatarEmoji: profile.avatarEmoji, avatarColor: profile.avatarColor, isPrivate: profile.isPrivate, isMe: true
            )
            ProfileHeader(
                person: person, followers: social.view?.followersCount ?? 0, following: social.view?.followingCount ?? 0,
                canOpenLists: social.view != nil, isMe: true
            )
            HStack(spacing: Spacing.sm) {
                Button { showsForm = true } label: { Text("social.edit").frame(maxWidth: .infinity, minHeight: 36) }
                    .buttonStyle(.bordered).buttonBorderShape(.capsule).tint(DSColor.textPrimary)
                    .accessibilityIdentifier("profile-edit-social")
                ShareLink(item: FindPeopleView.invitation(for: profile.username)) {
                    Label("social.invite", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.bordered).buttonBorderShape(.capsule).tint(DSColor.textPrimary)
                .accessibilityIdentifier("profile-invite")
            }
            if let view = social.view, view.pendingCount > 0 {
                requestsRow(count: view.pendingCount)
            }
            if (social.view?.followingCount ?? 0) > 0 {
                navRow("social.ranking.title", systemImage: "trophy", route: .ranking, id: "profile-ranking")
            }
            if let view = social.view {
                ProfileSections(view: view, unit: model.weightUnit, ownProfile: profile)
            } else if social.viewFailed {
                Text("social.error.generic").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func requestsRow(count: Int) -> some View {
        NavigationLink(value: ProfileRoute.followList(.requests, nil)) {
            HStack(spacing: Spacing.md) {
                Image(systemName: "person.crop.circle.badge.plus").foregroundStyle(DSColor.accent).accessibilityHidden(true)
                Text("social.requests.count \(count)").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                Spacer(minLength: Spacing.sm)
                chevron
            }
            .padding(Spacing.md).frame(minHeight: HitTarget.button)
            .background(DSColor.surface, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("profile-requests")
    }

    // MARK: Social off

    @ViewBuilder private var localContent: some View {
        HStack(spacing: Spacing.md) {
            Text(verbatim: String((model.displayName ?? "A").prefix(1)).uppercased())
                .font(.system(.title, design: .rounded, weight: .bold))
                .frame(width: 72, height: 72)
                .background(DSColor.surfaceOverlay, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Group {
                    if let name = model.displayName { Text(verbatim: name) } else { Text("profile.summary.noName") }
                }
                .font(DSFont.title).foregroundStyle(DSColor.textPrimary).lineLimit(2)
                .accessibilityAddTraits(.isHeader)
                if let year = model.profile?.createdAt.formatted(.dateTime.year().locale(locale)) {
                    Text("profile.joined \(year)").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                }
            }
            Spacer(minLength: 0)
        }
        localStats
        if let social {
            switch social.phase {
            case .off: SocialJoinCard(model: social)
            case .failed: EmptyView()
            default: ProgressView().frame(maxWidth: .infinity)
            }
        }
    }

    private var localStats: some View {
        HStack(spacing: Spacing.sm) {
            if let kg = model.latestWeightKg {
                let unit = model.weightUnit
                StatTile(
                    "profile.stat.weight",
                    value: unit.value(fromKilograms: kg).formatted(.number.precision(.fractionLength(0...1)).locale(locale)),
                    unit: unit.symbol
                )
            }
            if let height = model.profile?.input.heightCm {
                switch model.lengthUnit {
                case .centimeters: StatTile("profile.stat.height", value: height.formatted(.number.precision(.fractionLength(0))), unit: "cm")
                case .feetInches: StatTile("profile.stat.height", value: LengthFormat.string(centimeters: height, unit: .feetInches, locale: locale))
                }
            }
            if let age = model.age { StatTile("profile.stat.age", value: "\(age)") }
        }
    }

    // MARK: Rows

    @ViewBuilder private var rows: some View {
        VStack(spacing: 0) {
            row("profile.row.measurements", systemImage: "scalemass", route: .measurements, id: "profile-measurements", trailing: "\(model.measurements.count)")
            Divider().padding(.leading, 52)
            row("profile.row.pro", systemImage: "bolt.fill", route: .paywall, id: "profile-pro", tint: DSColor.highlight)
        }
        .background(DSColor.surface, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
    }

    private func row(
        _ title: LocalizedStringKey, systemImage: String, route: ProfileRoute, id: String, tint: Color = DSColor.accent, trailing: String? = nil
    ) -> some View {
        NavigationLink(value: route) {
            HStack(spacing: Spacing.md) {
                Image(systemName: systemImage).foregroundStyle(tint).frame(width: 24).accessibilityHidden(true)
                Text(title).font(DSFont.body).foregroundStyle(DSColor.textPrimary)
                Spacer(minLength: Spacing.sm)
                if let trailing { Text(verbatim: trailing).font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary) }
                chevron
            }
            .padding(.horizontal, Spacing.md).frame(minHeight: HitTarget.button)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func navRow(_ title: LocalizedStringKey, systemImage: String, route: ProfileRoute, id: String) -> some View {
        row(title, systemImage: systemImage, route: route, id: id)
            .background(DSColor.surface, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(DSColor.textTertiary).accessibilityHidden(true)
    }
}

/// Pushes the ranking with the app's social service.
struct RankingDestination: View {
    @Environment(AppContainer.self) private var container

    var body: some View {
        if let service = container.social { SocialRankingView(service: service) } else { ErrorState(message: "social.unavailable") }
    }
}
