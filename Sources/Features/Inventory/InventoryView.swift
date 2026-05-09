import SwiftUI
import SwiftData
import PhotosUI

struct InventoryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\Item.addedAt, order: .reverse)]) private var items: [Item]

    @State private var showingQuickAdd = false
    @State private var selectedItemID: PersistentIdentifier?
    @State private var showingChat = false
    @State private var pendingChatPrompt: String?
    @State private var showingClearConfirm = false
    @State private var pendingReplaceAfterClear = false

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    ContentUnavailableView {
                        Label("Nothing in the fridge yet", systemImage: "refrigerator")
                    } description: {
                        Text("Tap + to describe what you bought, or snap a photo of your fridge / receipt.")
                    } actions: {
                        Button {
                            showingQuickAdd = true
                        } label: {
                            Label("Add", systemImage: "plus")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else {
                    List {
                        ForEach(grouped, id: \.0) { (cat, items) in
                            Section {
                                ForEach(items) { item in
                                    Button {
                                        selectedItemID = item.persistentModelID
                                    } label: {
                                        ItemRow(item: item)
                                    }
                                    .buttonStyle(.plain)
                                    .swipeActions(edge: .trailing) {
                                        Button(role: .destructive) {
                                            context.delete(item)
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                                    .swipeActions(edge: .leading) {
                                        Button {
                                            context.delete(item)
                                        } label: {
                                            Label("Used", systemImage: "checkmark")
                                        }
                                        .tint(.green)
                                    }
                                }
                            } header: {
                                Label(cat.label, systemImage: cat.icon)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Inventory")
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        showingQuickAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }

                    Menu {
                        Button {
                            pendingReplaceAfterClear = true
                            showingClearConfirm = true
                        } label: {
                            Label("Replace from new receipt", systemImage: "arrow.triangle.2.circlepath")
                        }
                        .disabled(items.isEmpty)

                        Divider()

                        Button(role: .destructive) {
                            pendingReplaceAfterClear = false
                            showingClearConfirm = true
                        } label: {
                            Label("Clear all", systemImage: "trash")
                        }
                        .disabled(items.isEmpty)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .confirmationDialog(
                pendingReplaceAfterClear
                    ? "Replace inventory? This deletes all \(items.count) items, then opens add."
                    : "Delete all \(items.count) inventory items?",
                isPresented: $showingClearConfirm,
                titleVisibility: .visible
            ) {
                Button(
                    pendingReplaceAfterClear ? "Clear and add new" : "Clear all",
                    role: .destructive
                ) {
                    for item in items { context.delete(item) }
                    try? context.save()
                    if pendingReplaceAfterClear {
                        pendingReplaceAfterClear = false
                        showingQuickAdd = true
                    }
                }
                Button("Cancel", role: .cancel) {
                    pendingReplaceAfterClear = false
                }
            }
            .sheet(isPresented: $showingQuickAdd) {
                QuickAddInventorySheet()
                    .presentationDetents([.medium, .large])
            }
            .sheet(item: Binding<ItemIDWrap?>(
                get: { selectedItemID.map { ItemIDWrap(id: $0) } },
                set: { selectedItemID = $0?.id }
            )) { wrap in
                if let item = items.first(where: { $0.persistentModelID == wrap.id }) {
                    InventoryItemDetailSheet(item: item) { prompt in
                        pendingChatPrompt = prompt
                        showingChat = true
                    }
                    .presentationDetents([.large])
                }
            }
            .sheet(isPresented: $showingChat) {
                ChatView(initialPrompt: pendingChatPrompt)
                    .presentationDetents([.large])
                    .onDisappear { pendingChatPrompt = nil }
            }
        }
    }

    private var grouped: [(FoodCategory, [Item])] {
        let dict = Dictionary(grouping: items) { $0.category }
        return FoodCategory.allCases.compactMap { cat in
            guard let arr = dict[cat], !arr.isEmpty else { return nil }
            return (cat, arr)
        }
    }
}

private struct ItemIDWrap: Identifiable {
    let id: PersistentIdentifier
}

private struct ItemRow: View {
    let item: Item

    var body: some View {
        HStack(spacing: 12) {
            ItemThumbnail(name: item.name, fallback: item.category.icon)
                .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name.capitalized)
                    .font(.body)
                if let exp = item.estimatedExpiry {
                    Text("good through ~\(exp.formatted(.dateTime.month().day()))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(quantityLabel)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private var quantityLabel: String {
        let q = item.quantity == floor(item.quantity)
            ? String(Int(item.quantity))
            : String(format: "%.1f", item.quantity)
        return "\(q) \(item.unit)"
    }
}

struct ItemThumbnail: View {
    let name: String
    let fallback: String

    var body: some View {
        AsyncImage(url: IngredientImages.url(for: name, small: true)) { phase in
            switch phase {
            case .success(let img):
                img.resizable().scaledToFit().padding(4)
            default:
                ZStack {
                    Color(.tertiarySystemBackground)
                    Image(systemName: fallback)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .background(Color(.tertiarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct QuickAddInventorySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var agent: SousAgent?
    @State private var input: String = ""
    @State private var photoSelections: [PhotosPickerItem] = []
    @State private var pendingImages: [UIImage] = []
    @State private var thinking = false
    @State private var error: String?
    @State private var settings = AppSettings.shared

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                if !settings.hasAPIKey {
                    Text("Set your Grok API key in Settings to use this.")
                        .foregroundStyle(.secondary)
                        .padding(.horizontal)
                }

                TextField(
                    "Describe what you have… or snap a photo",
                    text: $input,
                    axis: .vertical
                )
                .lineLimit(3...8)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal)

                if !pendingImages.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(pendingImages.enumerated()), id: \.offset) { (i, img) in
                                ZStack(alignment: .topTrailing) {
                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 80, height: 80)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))
                                    Button {
                                        pendingImages.remove(at: i)
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(.white, .black.opacity(0.6))
                                    }
                                    .padding(4)
                                }
                            }
                        }
                        .padding(.horizontal)
                    }
                }

                HStack {
                    PhotosPicker(selection: $photoSelections, maxSelectionCount: 4, matching: .images) {
                        Label("Photo", systemImage: "photo.on.rectangle")
                    }
                    .onChange(of: photoSelections) { _, newItems in
                        Task {
                            var loaded: [UIImage] = []
                            for item in newItems {
                                if let data = try? await item.loadTransferable(type: Data.self),
                                   let img = UIImage(data: data) {
                                    loaded.append(img)
                                }
                            }
                            pendingImages.append(contentsOf: loaded)
                            photoSelections = []
                        }
                    }
                    Spacer()
                    Button {
                        Task { await submit() }
                    } label: {
                        if thinking { ProgressView() }
                        else { Label("Add", systemImage: "sparkles") }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(thinking || (input.trimmingCharacters(in: .whitespaces).isEmpty && pendingImages.isEmpty) || !settings.hasAPIKey)
                }
                .padding(.horizontal)

                Spacer()
            }
            .padding(.vertical)
            .navigationTitle("Add to inventory")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Error", isPresented: Binding(
                get: { error != nil }, set: { if !$0 { error = nil } }
            ), presenting: error) { _ in Button("OK") { error = nil } } message: { Text($0) }
            .onAppear { if agent == nil { agent = SousAgent(context: context) } }
        }
    }

    private func submit() async {
        guard let agent else { return }
        thinking = true
        defer { thinking = false }
        let prompt = input.trimmingCharacters(in: .whitespaces).isEmpty
            ? "Add what you see in these photos to my inventory."
            : input
        let imgs = pendingImages
        input = ""
        pendingImages = []
        await agent.send(text: prompt, images: imgs)
        if let last = agent.visibleMessages.last, last.isError {
            error = last.text
        } else {
            dismiss()
        }
    }
}

#Preview {
    InventoryView()
        .modelContainer(for: [Item.self, MealPlan.self, TastePreference.self], inMemory: true)
}
