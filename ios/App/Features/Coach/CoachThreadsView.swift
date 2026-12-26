import CoachKit
import DesignSystem
import SwiftUI

/// Conversation list: open, rename, delete one or all (P078 deletes are permanent, also on the server).
struct CoachThreadsView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let model: CoachModel
    let close: () -> Void
    @State private var renaming: CoachThread?
    @State private var newTitle = ""
    @State private var confirmsDeleteAll = false
    @State private var failed = false

    var body: some View {
        Group {
            if model.threads.isEmpty {
                MascotState(pose: .cool, title: "coach.threads.empty")
            } else {
                List {
                    ForEach(model.threads) { thread in
                        Button {
                            Task {
                                await model.open(thread)
                                close()
                            }
                        } label: { row(thread) }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) { Task { failed = !(await model.delete(thread)) } } label: { Label("coach.threads.delete",
                                    systemImage: "trash") }
                                Button {
                                    newTitle = thread.title ?? ""
                                    renaming = thread
                                } label: { Label("coach.threads.rename", systemImage: "pencil") }
                                    .tint(DSColor.swipeAction)
                            }
                            .accessibilityIdentifier("coach-thread-row")
                    }
                    .listRowBackground(DSColor.surface)
                }
                .scrollContentBackground(.hidden)
                .background(DSColor.background.ignoresSafeArea())
            }
        }
        .navigationTitle("coach.threads.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            DSToolbarItem(placement: .cancellationAction) { Button("coach.preview.close", action: close) }
            if !model.threads.isEmpty {
                DSToolbarItem(placement: .primaryAction) {
                    // An icon: with words on both sides the title does not fit on a small phone. The question that follows says it in full.
                    Button(role: .destructive) { confirmsDeleteAll = true } label: { Image(systemName: "trash") }
                        .accessibilityLabel("coach.threads.deleteAll")
                        .confirmationDialog("coach.threads.deleteAll.confirm", isPresented: $confirmsDeleteAll, titleVisibility: .visible) {
                            Button("coach.threads.deleteAll", role: .destructive) {
                                Task {
                                    if await model.deleteAll() { close() } else { failed = true }
                                }
                            }
                        } message: {
                            Text("coach.threads.deleteAll.message")
                        }
                        .accessibilityIdentifier("coach-delete-all")
                }
            }
        }
        .alert("coach.threads.rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("coach.threads.name", text: $newTitle)
            Button("coach.threads.save") {
                if let thread = renaming {
                    Task {
                        let done = await model.rename(thread, to: newTitle)
                        // Without a network the answer is there before this alert has gone, and a second one would be dropped.
                        if !done { try? await Task.sleep(for: .milliseconds(500)); failed = true }
                    }
                }
                renaming = nil
            }
            Button("coach.threads.cancel", role: .cancel) { renaming = nil }
        }
        .alert("coach.change.failed.title", isPresented: $failed) {
            Button("coach.ok", role: .cancel) {}
        } message: {
            Text("coach.change.failed.message")
        }
    }

    private func row(_ thread: CoachThread) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            if let title = thread.title, !title.isEmpty {
                Text(verbatim: title).font(DSFont.body).foregroundStyle(DSColor.textPrimary).lineLimit(typeSize.isAccessibilitySize ? nil : 2)
            } else {
                Text("coach.threads.untitled").font(DSFont.body).foregroundStyle(DSColor.textPrimary)
            }
            Text(thread.updatedAt, style: .relative).font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
        }
        .frame(maxWidth: .infinity, minHeight: HitTarget.minimum, alignment: .leading)
    }
}
