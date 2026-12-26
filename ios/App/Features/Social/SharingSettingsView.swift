import DataKit
import DesignSystem
import SwiftUI

/// Who can find me, who may follow freely, and what each follower sees. Every change saves at once; the server
/// enforces these flags on every read, so a switch flipped off takes effect immediately for everyone.
struct SharingSettingsView: View {
    @Environment(AppContainer.self) private var container
    @State private var model: SocialModel?
    @State private var confirmsOff = false
    @State private var editing = false

    var body: some View {
        Group {
            if let model { content(model) } else { LoadingState() }
        }
        .workoutScreen()
        .navigationTitle("social.sharing.title")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard model == nil, let service = container.social else { return }
            let created = SocialModel(service: service)
            model = created
            await created.load()
            await created.loadBlocked()
        }
        .accessibilityIdentifier("sharing-settings")
    }

    @ViewBuilder private func content(_ model: SocialModel) -> some View {
        switch model.phase {
        case .loading: LoadingState()
        case .failed: ErrorState(message: "social.error.generic") { Task { await model.load(); await model.loadBlocked() } }
        case .off: preview(model)
        case .on:
            if let profile = model.profile { form(model, profile: profile) }
        }
    }

    /// No profile yet: nothing is shared, and this is what there will be to decide. A new profile starts exactly like this.
    private func preview(_ model: SocialModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                SocialJoinCard(model: model)
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text("social.setting.visible").font(DSFont.title).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
                    VStack(spacing: 0) {
                        ForEach(Self.previewed, id: \.self) { key in
                            AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                                Text(LocalizedStringKey.dynamic(key)).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Label("social.audience.off", systemImage: "lock.fill").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                            }
                            .accessibilityElement(children: .combine)
                            .frame(minHeight: HitTarget.minimum + Spacing.xs)
                            .accessibilityElement(children: .combine)
                            if key != Self.previewed.last { Divider().overlay(DSColor.separator) }
                        }
                    }
                    .padding(.horizontal, Spacing.md)
                    .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
                    Text("social.setting.preview").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(Spacing.md)
        }
    }

    private static let previewed = [
        "social.setting.score", "social.section.activity", "social.section.programs", "social.section.records", "social.section.bodyweight",
    ]

    private func form(_ model: SocialModel, profile: SocialProfile) -> some View {
        WorkoutForm {
            Section {
                HStack(spacing: Spacing.md) {
                    AvatarView(avatar: profile.avatar)
                    VStack(alignment: .leading) {
                        Text(verbatim: profile.displayName).font(DSFont.headline)
                        Text(verbatim: "@\(profile.username)").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                    }
                    Spacer()
                    Button("social.edit") { editing = true }.accessibilityIdentifier("social-edit")
                }
            }
            .workoutListRow()
            Section {
                Toggle("social.setting.private", isOn: bind(model, \.isPrivate)).accessibilityIdentifier("sharing-private")
                Toggle("social.setting.discoverable", isOn: bind(model, \.isDiscoverable)).accessibilityIdentifier("sharing-discoverable")
            } header: {
                Text("social.setting.account")
            } footer: {
                Text(profile.isPrivate ? "social.setting.private.on" : "social.setting.private.off")
            }
            .workoutListRow()
            Section {
                Toggle("social.setting.score", isOn: bind(model, \.sharesScore)).accessibilityIdentifier("sharing-score")
                level("social.section.activity", model: model, profile: profile, key: \.activity, id: "activity")
                level("social.section.programs", model: model, profile: profile, key: \.programs, id: "programs")
                level("social.section.records", model: model, profile: profile, key: \.records, id: "records")
                level("social.section.bodyweight", model: model, profile: profile, key: \.bodyWeight, id: "bodyweight")
            } header: {
                Text("social.setting.visible")
            } footer: {
                Text("social.setting.visible.footer")
            }
            .workoutListRow()
            if let key = model.errorKey {
                Text(LocalizedStringKey(key)).font(DSFont.subheadline).foregroundStyle(DSColor.error)
            }
            Section("social.blocked.title") {
                if model.blockedFailed {
                    // Never "nobody" when the list could not be read: somebody blocked would seem to be free again.
                    Text("social.blocked.failed").foregroundStyle(DSColor.error)
                    Button("common.retry") { Task { await model.loadBlocked() } }
                } else if model.blocked.isEmpty {
                    Text("social.blocked.none").foregroundStyle(DSColor.textSecondary)
                }
                ForEach(model.blocked) { person in
                    HStack {
                        PersonRow(person: person)
                        Button("social.unblock") { Task { await model.unblock(person) } }.buttonStyle(.dsGlass(.clear, size: .compact))
                    }
                }
            }
            .workoutListRow()
            Section {
                Button("social.turnoff", role: .destructive) { confirmsOff = true }.foregroundStyle(DSColor.error)
                    .confirmationDialog("social.turnoff.confirm", isPresented: $confirmsOff, titleVisibility: .visible) {
                        Button("social.turnoff", role: .destructive) { Task { await model.turnOff() } }
                    } message: { Text("social.turnoff.body") }
                    .accessibilityIdentifier("social-turnoff")
            } footer: { Text("social.turnoff.footer") }
            .workoutListRow()
        }
        .scrollContentBackground(.hidden)
        .tint(DSColor.accent)
        .disabled(model.isBusy)
        .sheet(isPresented: $editing) { NavigationStack { SocialProfileForm(model: model, isNew: false) } }
    }

    private func bind(_ model: SocialModel, _ key: WritableKeyPath<SocialProfile, Bool>) -> Binding<Bool> {
        Binding(
            get: { model.profile?[keyPath: key] ?? false },
            set: { value in Task { await model.update { $0[keyPath: key] = value } } }
        )
    }

    /// Off / Followers / (Everyone, only while the account is open: a private account never shows people it has not accepted).
    private func level(
        _ title: LocalizedStringKey, model: SocialModel, profile: SocialProfile, key: WritableKeyPath<SocialProfile, SharingLevel>, id: String
    ) -> some View {
        let current = profile[keyPath: key]
        let shown: SharingLevel = profile.isPrivate && current == .everyone ? .followers : current
        return Picker(title, selection: Binding(
            get: { shown },
            set: { value in Task { await model.update { $0[keyPath: key] = value } } }
        )) {
            Text("social.audience.off").tag(SharingLevel.off)
            Text("social.audience.followers").tag(SharingLevel.followers)
            if !profile.isPrivate { Text("social.audience.everyone").tag(SharingLevel.everyone) }
        }
        .accessibilityIdentifier("sharing-\(id)")
    }
}
