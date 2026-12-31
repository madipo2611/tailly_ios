import SwiftUI

struct HighlightEditorContext: Identifiable {
    let id = UUID()
    let highlight: Highlight?
}

struct HighlightEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.graphQLClient) private var api

    let highlight: Highlight?
    let onSaved: (Highlight) -> Void

    @State private var archived: [Story] = []
    @State private var selectedIDs: [Int] = []
    @State private var title: String
    @State private var loading = true
    @State private var saving = false
    @State private var error: String?

    init(highlight: Highlight?, onSaved: @escaping (Highlight) -> Void) {
        self.highlight = highlight
        self.onSaved = onSaved
        _title = State(initialValue: highlight?.title ?? "")
    }

    var body: some View {
        TaillyScreen {
            VStack(spacing: 0) {
                header
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        NeonField(
                            label: "Название подборки",
                            text: $title,
                            capitalization: .sentences
                        )
                        Text("Выбрано: \(selectedIDs.count)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(TaillyTheme.muted)

                        if let error {
                            TaillyErrorBanner(message: error)
                        }

                        if loading && archived.isEmpty {
                            TaillyLoader()
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 40)
                        } else if archived.isEmpty {
                            TaillyEmptyState(
                                title: "Архив пока пуст",
                                systemImage: "archivebox",
                                description: "Истории появятся здесь после публикации и истечения срока."
                            )
                        } else {
                            LazyVStack(spacing: 8) {
                                ForEach(archived) { story in
                                    Button {
                                        toggle(story.id)
                                    } label: {
                                        HStack(spacing: 12) {
                                            TaillyRemoteImage(
                                                url: story.previewUrl?.isEmpty == false
                                                    ? story.previewUrl
                                                    : story.sourceUrl
                                            )
                                                .frame(width: 56, height: 56)
                                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(story.caption.isEmpty ? "История" : story.caption)
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundStyle(.white)
                                                    .lineLimit(2)
                                                Text(String(story.createdAt.prefix(10)))
                                                    .font(.caption2)
                                                    .foregroundStyle(TaillyTheme.muted)
                                            }
                                            Spacer()
                                            Image(systemName: selectedIDs.contains(story.id) ? "checkmark.circle.fill" : "circle")
                                                .font(.system(size: 22, weight: .semibold))
                                                .foregroundStyle(
                                                    selectedIDs.contains(story.id)
                                                        ? TaillyTheme.accent
                                                        : TaillyTheme.muted
                                                )
                                        }
                                        .padding(10)
                                        .background(
                                            selectedIDs.contains(story.id)
                                                ? TaillyTheme.accent.opacity(0.10)
                                                : Color.white.opacity(0.04),
                                            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("История \(story.caption)")
                                }
                            }
                        }
                    }
                    .padding(14)
                    .padding(.bottom, 20)
                }
                .scrollDismissesKeyboard(.interactively)

                Button {
                    Task { await save() }
                } label: {
                    if saving {
                        HStack(spacing: 10) {
                            ProgressView().tint(.white)
                            Text("Публикация…")
                        }
                    } else {
                        Text(highlight == nil ? "Создать" : "Добавить")
                    }
                }
                .buttonStyle(.taillyPrimary)
                .disabled(saving || selectedIDs.isEmpty)
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
            }
        }
        .task { await load() }
    }

    private var header: some View {
        HStack {
            Text(highlight == nil ? "Новая подборка" : "Добавить в подборку")
                .font(.headline.weight(.bold))
            Spacer()
            Button("Отмена") { dismiss() }
                .foregroundStyle(TaillyTheme.accent)
                .disabled(saving)
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private func toggle(_ id: Int) {
        if let index = selectedIDs.firstIndex(of: id) {
            selectedIDs.remove(at: index)
        } else {
            selectedIDs.append(id)
        }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            let page = try await api.archivedStories(limit: 20)
            archived = page.stories
            error = nil
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }

    private func save() async {
        guard !selectedIDs.isEmpty, !saving else { return }
        saving = true
        defer { saving = false }
        let firstSelected = selectedIDs.first.flatMap { id in
            archived.first(where: { $0.id == id })
        }
        let cover = firstSelected.map { story in
            (story.previewUrl?.isEmpty == false ? story.previewUrl : story.sourceUrl) ?? story.sourceUrl
        }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let highlight = try await api.addStoriesToHighlight(
                highlightId: highlight?.id,
                storyIds: selectedIDs,
                title: trimmedTitle.isEmpty ? nil : trimmedTitle,
                coverUrl: cover
            )
            onSaved(highlight)
            dismiss()
        } catch {
            self.error = TaillyValidation.friendlyMessage(for: error)
        }
    }
}
