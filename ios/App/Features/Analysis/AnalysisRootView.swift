import DataKit
import DesignSystem
import SwiftUI

/// The Analysis tab: muscle views (P066), progress charts (P068) and insights (P069). It shares the Workout and
/// Calories world: a pinned title with a glass capsule of controls, a capsule switch between the three sections,
/// and glass cards on a black ground with one blue glow.
struct AnalysisRootView: View {
    enum Section: String, CaseIterable, Identifiable {
        case muscles, progress, insights
        var id: String { rawValue }

        var titleKey: LocalizedStringKey {
            switch self {
            case .muscles: "analysis.section.muscles"
            case .progress: "analysis.section.progress"
            case .insights: "analysis.section.insights"
            }
        }
    }

    let router: TabRouter<AnalysisRoute>
    @Environment(AppContainer.self) private var container
    @State private var section: Section = .muscles
    @State private var model: MuscleAnalysisModel?
    @State private var progressModel: ProgressModel?
    @State private var insightsModel: InsightsModel?
    @State private var bodyModel: ProfileModel?
    @State private var actions = InsightActions()
    @State private var failed = false
    @State private var showsHowItWorks = false
    private static let topAnchor = "analysis-top"

    var body: some View {
        Group {
            if let model {
                content(model)
            } else if failed {
                ErrorState(message: "muscles.error") { Task { await prepare() } }
            } else {
                LoadingState()
            }
        }
        .workoutScreen()
        .toolbar(.hidden, for: .navigationBar)
        .task(id: container.unitRevision) { await prepare(rebuild: container.unitRevision > 0) }
        .task(id: section) { await prepareSection() }
        .task(id: container.dataRevision) {
            await model?.load()
            await progressModel?.load()
            await insightsModel?.load()
            await bodyModel?.load()
        }
        .sheet(item: $actions.sheet) { sheet in
            InsightSuggestionsSheet(sheet: sheet) { id in
                actions.sheet = nil
                router.push(.exerciseDetail(catalogId: id))
            }
        }
        .sheet(isPresented: $showsHowItWorks) { HowItWorksSheet() }
        .accessibilityIdentifier("analysis-root")
    }

    /// The outgoing section leaves at once and the new one fades in from the top, so the two never draw over each other.
    private static let sectionSwap = AnyTransition.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.22)), removal: .identity)

    private func content(_ model: MuscleAnalysisModel) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    Color.clear.frame(height: 0).id(Self.topAnchor)
                    switch section {
                    case .muscles:
                        MuscleOverviewView(model: model, bodyModel: bodyModel) { showProgress() }
                            .transition(Self.sectionSwap)
                    case .progress: progressContent.transition(Self.sectionSwap)
                    case .insights: insightsContent.transition(Self.sectionSwap)
                    }
                }
                .padding(.horizontal, Spacing.md)
                .padding(.top, Spacing.sm)
                .padding(.bottom, Spacing.xl)
            }
            .onChange(of: section) { proxy.scrollTo(Self.topAnchor, anchor: .top) }
        }
        .scrollIndicators(.hidden)
        .refreshable {
            await model.load()
            await progressModel?.load()
            await insightsModel?.load()
            await bodyModel?.load()
        }
        .safeAreaInset(edge: .top, spacing: 0) { pinnedHeader(model) }
    }

    private func pinnedHeader(_ model: MuscleAnalysisModel) -> some View {
        VStack(spacing: Spacing.sm) {
            WorkoutHeader(title: Text("shell.tabbar.analysis"), shortTitle: Text("shell.tabbar.analysis")) { headerControls(model) }
            CapsulePicker(items: Section.allCases, selection: $section, title: \.titleKey) { "analysis-section-\($0.rawValue)" }
                .accessibilityIdentifier("analysis-section-picker")
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.xs)
        .background { WorkoutHeaderFade() }
    }

    /// The overall strength score (opens its curve under Progress) and how the scores work.
    @ViewBuilder
    private func headerControls(_ model: MuscleAnalysisModel) -> some View {
        if let overall = model.overall {
            Button {
                showProgress()
            } label: {
                HStack(spacing: Spacing.xxs) {
                    Image(systemName: "bolt.fill").foregroundStyle(DSColor.accent)
                    Text(verbatim: "\(Int(overall.rounded()))").font(DSFont.numericMedium).contentTransition(.numericText())
                }
                .frame(minHeight: HitTarget.minimum)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("analysis.overall.a11y \(Int(overall.rounded()))"))
            .accessibilityIdentifier("analysis-overall")
        }
        Button { showsHowItWorks = true } label: { Image(systemName: "info.circle") }
            .accessibilityLabel(Text("how.open"))
            .accessibilityIdentifier("analysis-how")
    }

    /// The overall score's curve under Progress, with its pace against what is expected for the level.
    private func showProgress() {
        progressModel?.scoreScope = .overall
        withAnimation(.snappy) { section = .progress }
    }

    @ViewBuilder private var progressContent: some View {
        if let progressModel {
            ProgressChartsView(model: progressModel)
        } else {
            LoadingState().frame(minHeight: 240)
        }
    }

    @ViewBuilder private var insightsContent: some View {
        if let insightsModel {
            InsightsSection(model: insightsModel) { item in
                Task { await actions.perform(item, container: container) { router.push(.exerciseDetail(catalogId: $0)) } }
            }
        } else {
            LoadingState().frame(minHeight: 240)
        }
    }

    private func prepareSection() async {
        switch section {
        case .muscles: break
        case .progress:
            guard progressModel == nil, let created = await container.makeProgressModel() else { return }
            progressModel = created
            await created.load()
        case .insights:
            guard insightsModel == nil, let created = await container.makeInsightsModel() else { return }
            insightsModel = created
            await created.load()
        }
    }

    private func prepare(rebuild: Bool = false) async {
        if rebuild {
            model = nil
            progressModel = nil
            insightsModel = nil
            bodyModel = nil
        }
        guard model == nil else { return }
        guard let created = await container.makeMuscleAnalysisModel() else {
            failed = true
            return
        }
        model = created
        // The body block loads alongside the muscles, so neither waits on the other.
        async let body: Void = prepareBody()
        await created.load()
        await body
        if rebuild { await prepareSection() }
    }

    private func prepareBody() async {
        guard let body = await container.makeProfileModel() else { return }
        await body.load()
        bodyModel = body
        container.analysisProfileModel = body
    }
}

enum MuscleFormat {
    /// "12" or "7,5": at most one decimal.
    static func sets(_ value: Double, locale: Locale) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)).locale(locale))
    }
}

/// "+3" / "−2" over four weeks; nothing when unknown.
struct ChangeLabel: View {
    let change: Double?

    var body: some View {
        if let change, abs(change) >= 0.5 {
            let rounded = Int(change.rounded())
            Label {
                Text(verbatim: rounded > 0 ? "+\(rounded)" : "\(rounded)")
            } icon: {
                Image(systemName: rounded > 0 ? "arrow.up.right" : "arrow.down.right")
            }
            .font(DSFont.caption)
            .foregroundStyle(rounded > 0 ? DSColor.success : DSColor.textSecondary)
            .labelStyle(.titleAndIcon)
        }
    }
}
