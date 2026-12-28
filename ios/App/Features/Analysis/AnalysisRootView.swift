import DataKit
import DesignSystem
import SwiftUI

/// The Analysis tab: muscle views (P066), progress charts (P068) and insights (P069). Minimal and flat: no title and no
/// toolbar buttons, only the capsule switch between the three sections pinned on solid black, and opaque cards on a
/// black ground with no glow (`analysisScreen()`). How the scores work is a quiet link at the foot of Muscles.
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
    @State private var section: Section = {
        #if DEBUG
        // `-debug-open analysis/progress`
        if let page = DebugScreens.requested?.split(separator: "/").last, let section = Section(rawValue: String(page)) { return section }
        #endif
        return .muscles
    }()
    @State private var lens: MuscleLens = .strength
    @State private var model: MuscleAnalysisModel?
    @State private var progressModel: ProgressModel?
    @State private var insightsModel: InsightsModel?
    @State private var bodyModel: ProfileModel?
    @State private var actions = InsightActions()
    @State private var isReady = false
    @State private var failed = false
    @State private var showsHowItWorks = false
    private static let topAnchor = "analysis-top"

    var body: some View {
        content
        .analysisScreen()
        .toolbar(.hidden, for: .navigationBar)
        .task(id: container.unitRevision) { await prepare(rebuild: container.unitRevision > 0) }
        .task(id: section) { await prepareSection() }
        .task(id: container.dataRevision) {
            await model?.load()
            await progressModel?.load()
            await insightsModel?.load()
            await bodyModel?.load()
        }
        // Another tab asked for the rest of the muscles.
        .onChange(of: container.requestedLens, initial: true) { _, wanted in
            guard let wanted else { return }
            lens = wanted
            section = .muscles
            container.requestedLens = nil
        }
        .sheet(item: $actions.sheet) { sheet in
            InsightSuggestionsSheet(sheet: sheet) { id in
                actions.sheet = nil
                router.push(.exerciseDetail(catalogId: id))
            }
        }
        .sheet(isPresented: $showsHowItWorks) { HowItWorksSheet() }
        .screenIdentifier("analysis-root")
    }

    /// The outgoing section leaves at once and the new one fades in from the top, so the two never draw over each other.
    private static let sectionSwap = AnyTransition.asymmetric(insertion: .opacity.animation(DSMotion.state), removal: .identity)

    private var content: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    Color.clear.frame(height: 0).id(Self.topAnchor)
                    switch section {
                    case .muscles: musclesContent.transition(Self.sectionSwap)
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
            await model?.load()
            await progressModel?.load()
            await insightsModel?.load()
            await bodyModel?.load()
        }
        .safeAreaInset(edge: .top, spacing: 0) { pinnedHeader }
    }

    /// The section switch alone, on the page colour: content scrolling up fades out under it instead of being cut.
    private var pinnedHeader: some View {
        CapsulePicker(items: Section.allCases, selection: $section, title: \.titleKey) { "analysis-section-\($0.rawValue)" }
            .accessibilityIdentifier("analysis-section-picker")
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.xs)
            .padding(.bottom, Spacing.sm)
            .background { WorkoutHeaderFade() }
    }

    /// The overall score's curve under Progress, with its pace against what is expected for the level.
    private func showProgress() {
        progressModel?.scoreScope = .overall
        withMotion(DSMotion.move) { section = .progress }
    }

    @ViewBuilder private var musclesContent: some View {
        if let model, isReady {
            MuscleOverviewView(
                model: model, bodyModel: bodyModel,
                onOverall: { showProgress() }, onIdealPath: { showProgress() }, onHowItWorks: { showsHowItWorks = true }, lens: $lens
            )
        } else if failed {
            ErrorState(message: "muscles.error") { Task { await prepare() } }.frame(minHeight: 320)
        } else {
            LoadingState().frame(minHeight: 320)
        }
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
            isReady = false
            progressModel = nil
            insightsModel = nil
            bodyModel = nil
        }
        guard model == nil else { return }
        guard let created = await container.makeMuscleAnalysisModel() else {
            failed = true
            return
        }
        failed = false
        // Set before it has loaded, so a change that arrives meanwhile reloads it too.
        model = created
        // Both blocks load at the same time and appear together: an unscored grey figure that turns into the person's own a
        // moment later says something untrue first.
        async let body: Void = prepareBody()
        await created.load()
        await body
        isReady = true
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

    /// "7 Dec": the first of the seven days that ended `weeksAgo` weeks before today.
    static func weekStart(weeksAgo: Int, now: Date, locale: Locale, calendar: Calendar = .current) -> String {
        let start = calendar.date(byAdding: .day, value: -(weeksAgo * 7 + 6), to: now) ?? now
        var style = Date.FormatStyle().day().month(.abbreviated).locale(locale)
        style.timeZone = calendar.timeZone
        return start.formatted(style)
    }
}

/// "+3" / "−2" over four weeks; nothing when unknown.
struct ChangeLabel: View {
    let change: Double?

    var body: some View {
        if let change, abs(change) >= 0.5 {
            let rounded = Int(change.rounded())
            Label {
                Text(verbatim: rounded > 0 ? "+\(rounded)" : "−\(abs(rounded))")
            } icon: {
                Image(systemName: rounded > 0 ? "arrow.up.right" : "arrow.down.right")
            }
            .font(DSFont.footnote)
            .foregroundStyle(rounded > 0 ? DSColor.success : DSColor.textSecondary)
            .labelStyle(.titleAndIcon)
        }
    }
}
