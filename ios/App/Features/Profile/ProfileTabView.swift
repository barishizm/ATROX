import DesignSystem
import SwiftUI

/// The Profile tab: loads the model for the signed-in user, then hosts the tab's navigation stack.
struct ProfileTabView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @Bindable var router: TabRouter<ProfileRoute>
    @State private var model: ProfileModel?
    @State private var account: AccountModel?
    @State private var failed = false

    var body: some View {
        NavigationStack(path: $router.path) {
            content
                // The page draws its own header; the system's would show for the first moments.
                .toolbar(.hidden, for: .navigationBar)
                .navigationTitle("shell.tabbar.profile")
                .navigationBarTitleDisplayMode(.inline)
                .navigationDestination(for: ProfileRoute.self) { route in
                    if let model, let account { destination(route, model: model, account: account) }
                }
        }
        .id(locale.identifier)
        .task { await prepare() }
    }

    @ViewBuilder private var content: some View {
        if let model {
            switch model.loadState {
            case .loading: LoadingState()
            case .failed: ErrorState(message: "profile.error.load") { Task { await model.load() } }
            case .loaded: ProfileRootView(model: model)
            }
        } else if failed {
            ErrorState(message: "profile.error.unavailable") { Task { await prepare() } }
        } else {
            LoadingState()
        }
    }

    @ViewBuilder
    private func destination(_ route: ProfileRoute, model: ProfileModel, account: AccountModel) -> some View {
        switch route {
        case .person(let id): PersonProfileView(target: .id(id), unit: model.weightUnit)
        case .invite(let username): PersonProfileView(target: .username(username), unit: model.weightUnit)
        case .followList(let kind, let owner): FollowListView(kind: kind, owner: owner)
        case .findPeople: FindPeopleView()
        case .ranking: RankingDestination()
        case .sharing: SharingSettingsView()
        case .paywall: PaywallView()
        case .editProfile: ProfileEditView(model: model)
        case .measurements: MeasurementsView(model: model)
        case .records: RecordsView().environment(\.opensWorkoutRoutes, false)
        case .settings: SettingsView(model: model, account: account)
        case .workoutSettings: WorkoutSettingsView(model: model)
        case .coachSettings: CoachSettingsView()
        case .privacySettings: PrivacySettingsView(model: model)
        case .consentHistory: ConsentHistoryView(model: model)
        case .contributionPreview: ContributionPreviewView(model: model)
        case .deleteAccount: DeleteAccountView(account: account)
        case .about: AboutView()
        case .licenses: LicensesView()
        case .howItWorks: HowItWorksView()
        }
    }

    private func prepare() async {
        guard model == nil else { return }
        guard let created = await container.makeProfileModel() else {
            failed = true
            return
        }
        failed = false
        account = container.makeAccountModel(userId: created.userId)
        model = created
        await created.load()
    }
}
