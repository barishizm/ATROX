import DesignSystem
import SwiftUI

/// App version, scoring-model version, the "How is it calculated?" screen and the licenses screen.
struct AboutView: View {
    @Environment(AppContainer.self) private var container
    @State private var modelVersion: String?

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.lg) {
                VStack(spacing: Spacing.sm) {
                    Image("MascotCool")
                        .resizable().scaledToFill()
                        .frame(width: 96, height: 96)
                        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(DSColor.separator, lineWidth: 1))
                        .accessibilityHidden(true)
                    Text(verbatim: "ATROX").font(.system(.title, design: .rounded, weight: .heavy)).foregroundStyle(DSColor.textPrimary)
                        .tracking(2)
                    Text("about.tagline").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, Spacing.md)
                ProfileGroup {
                    infoRow("about.version", systemImage: "app.badge", value: Text(verbatim: Self.versionString))
                        .accessibilityIdentifier("about-version")
                    ProfileDivider()
                    infoRow(
                        "about.model", systemImage: "cpu",
                        value: modelVersion.map { Text(verbatim: $0) } ?? Text("about.model.none")
                    )
                    .accessibilityIdentifier("about-model")
                }
                ProfileGroup {
                    ProfileNavRow("how.title", systemImage: "function", route: .howItWorks, identifier: "about-how-it-works")
                    ProfileDivider()
                    ProfileNavRow(
                        "about.licenses", systemImage: "doc.text", route: .licenses, tint: DSColor.textSecondary,
                        identifier: "about-licenses"
                    )
                }
            }
            .padding(.horizontal, Spacing.md)
            .padding(.bottom, Spacing.xl)
            .profileColumn()
        }
        .workoutScreen()
        .navigationTitle("about.title")
        .navigationBarTitleDisplayMode(.inline)
        .task { modelVersion = await container.scoringModelInfo()?.version }
        .accessibilityIdentifier("about-screen")
    }

    private func infoRow(_ title: LocalizedStringKey, systemImage: String, value: Text) -> some View {
        HStack(spacing: Spacing.md) {
            ProfileIcon(systemImage: systemImage, tint: DSColor.textSecondary)
            Text(title).font(DSFont.body).foregroundStyle(DSColor.textPrimary)
            Spacer(minLength: Spacing.sm)
            value.font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
        }
        .padding(.horizontal, Spacing.md)
        .frame(minHeight: HitTarget.button)
    }

    static var versionString: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "–"
        let build = info["CFBundleVersion"] as? String ?? "–"
        return "\(version) (\(build))"
    }
}

/// Third-party components the app ships with. Add a row here whenever a dependency or dataset is added.
struct LicenseEntry: Identifiable, Equatable {
    let name: String
    let license: String
    let url: URL
    var id: String { name }

    static let all: [LicenseEntry] = [
        LicenseEntry(name: "supabase-swift", license: "MIT", url: URL(string: "https://github.com/supabase/supabase-swift")!),
        LicenseEntry(name: "GoogleSignIn-iOS", license: "Apache-2.0", url: URL(string: "https://github.com/google/GoogleSignIn-iOS")!),
        LicenseEntry(name: "DGCharts", license: "Apache-2.0", url: URL(string: "https://github.com/ChartsOrg/Charts")!),
        LicenseEntry(
            name: "react-native-body-highlighter (muscle map paths)", license: "MIT",
            url: URL(string: "https://github.com/HichamELBSI/react-native-body-highlighter")!),
        LicenseEntry(
            name: "BodyParts3D, © The Database Center for Life Science (anatomical figure, modified)", license: "CC BY 4.0",
            url: URL(string: "https://dbarchive.biosciencedbc.jp/en/bodyparts3d/lic.html")!),
    ]
}

struct LicensesView: View {
    var body: some View {
        List {
            Section {
                ForEach(LicenseEntry.all) { entry in
                    Link(destination: entry.url) {
                        LabeledContent {
                            Text(verbatim: entry.license).foregroundStyle(DSColor.textSecondary)
                        } label: {
                            Text(verbatim: entry.name).foregroundStyle(DSColor.textPrimary)
                        }
                    }
                }
            } footer: {
                Text("about.licenses.footer")
            }
            .workoutListRow()
        }
        .profileForm()
        .navigationTitle("about.licenses")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("licenses-screen")
    }
}
