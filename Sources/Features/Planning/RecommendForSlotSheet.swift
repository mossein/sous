import SwiftUI
import SwiftData

struct SlotRecommendationData: Identifiable {
    let id: UUID
    let date: Date
    let slot: MealSlot

    init(date: Date, slot: MealSlot) {
        self.id = UUID()
        self.date = date
        self.slot = slot
    }
}

struct RecommendForSlotSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var inventory: [Item]
    @State private var settings = AppSettings.shared

    let date: Date
    let slot: MealSlot

    @State private var recipes: [InventoryRecipe] = []
    @State private var loading = false
    @State private var error: String?
    @State private var openFreeForm = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    headerCard

                    if !settings.hasAPIKey {
                        emptyMessage("Add your Grok key in Settings to get suggestions.")
                    } else if inventory.isEmpty {
                        emptyMessage("Your inventory is empty. Add items first to get inventory-aware ideas.")
                    } else if let error {
                        emptyMessage(error)
                    } else if loading && recipes.isEmpty {
                        placeholderStack
                    } else if recipes.isEmpty {
                        emptyMessage("No suggestions yet. Tap refresh.")
                    } else {
                        ForEach(recipes) { recipe in
                            SlotRecipeCard(
                                recipe: recipe,
                                onPick: { pick(recipe) }
                            )
                        }
                    }

                    Color.clear.frame(height: 80)
                }
                .padding(.horizontal)
                .padding(.top, 8)
            }
            .navigationTitle("Plan \(slot.rawValue)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await reload(force: true) }
                    } label: {
                        Image(systemName: loading ? "arrow.clockwise.circle.fill" : "arrow.clockwise")
                    }
                    .disabled(loading)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    openFreeForm = true
                } label: {
                    Label("Or describe a meal yourself", systemImage: "wand.and.stars")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.bordered)
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
            .sheet(isPresented: $openFreeForm) {
                QuickAddMealSheet(defaultDate: date, defaultSlot: slot)
                    .presentationDetents([.medium, .large])
                    .onDisappear { dismiss() }
            }
            .task { await reload(force: false) }
        }
    }

    // MARK: - Pieces

    private var headerCard: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(slotColor.opacity(0.18))
                Image(systemName: slotIcon)
                    .font(.title2)
                    .foregroundStyle(slotColor)
            }
            .frame(width: 50, height: 50)

            VStack(alignment: .leading, spacing: 2) {
                Text(slot.label)
                    .font(.headline)
                Text(date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func emptyMessage(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 24)
    }

    private var placeholderStack: some View {
        VStack(spacing: 10) {
            ForEach(0..<3, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(.tertiarySystemBackground))
                    .frame(height: 160)
                    .overlay(ProgressView())
            }
        }
    }

    private var slotIcon: String {
        switch slot {
        case .breakfast: return "sun.horizon.fill"
        case .lunch: return "sun.max.fill"
        case .dinner: return "moon.stars.fill"
        case .snack: return "leaf.fill"
        }
    }

    private var slotColor: Color {
        switch slot {
        case .breakfast: return .orange
        case .lunch: return .yellow
        case .dinner: return .indigo
        case .snack: return .green
        }
    }

    // MARK: - Actions

    private func reload(force: Bool) async {
        guard settings.hasAPIKey, !inventory.isEmpty else { return }
        loading = true
        error = nil
        defer { loading = false }
        do {
            recipes = try await InventorySuggestionsService.suggest(
                items: Array(inventory),
                slot: slot,
                force: force
            )
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func pick(_ recipe: InventoryRecipe) {
        let cal = Calendar.current
        var comps = cal.dateComponents([.year, .month, .day], from: date)
        comps.hour = slot.defaultHour
        comps.minute = 0
        let cookAt = cal.date(from: comps) ?? date

        let allIngredients = recipe.usesFromInventory + recipe.needsToBuy
        let notifId = NotificationsService.scheduleCookReminder(
            title: recipe.title,
            fireAt: cookAt,
            leadMinutes: settings.defaultCookLeadMinutes
        )

        let plan = MealPlan(
            date: cal.startOfDay(for: date),
            slot: slot,
            title: recipe.title.lowercased(),
            ingredients: allIngredients,
            cookReminderAt: cookAt,
            notificationId: notifId
        )
        context.insert(plan)
        try? context.save()
        dismiss()
    }
}

// MARK: - Recipe card

private struct SlotRecipeCard: View {
    let recipe: InventoryRecipe
    let onPick: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(recipe.title.capitalized)
                    .font(.headline)
                    .lineLimit(2)
                HStack(spacing: 6) {
                    Image(systemName: "clock")
                    Text("\(recipe.cookTimeMinutes) min")
                    if recipe.needsToBuy.isEmpty {
                        Text("· no shopping")
                            .foregroundStyle(.green)
                    } else {
                        Text("· need \(recipe.needsToBuy.count)")
                            .foregroundStyle(.orange)
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }

            if !recipe.summary.isEmpty {
                Text(recipe.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }

            if !recipe.usesFromInventory.isEmpty {
                ingredientLine(
                    label: "In your fridge",
                    icon: "checkmark.circle.fill",
                    tint: .green,
                    items: recipe.usesFromInventory
                )
            }

            if !recipe.needsToBuy.isEmpty {
                ingredientLine(
                    label: "To buy",
                    icon: "cart.fill",
                    tint: .orange,
                    items: recipe.needsToBuy
                )
            }

            Button(action: onPick) {
                Label(
                    recipe.needsToBuy.isEmpty ? "Plan it" : "Plan it · adds to shopping list",
                    systemImage: "calendar.badge.plus"
                )
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 2)
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func ingredientLine(label: String, icon: String, tint: Color, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(label, systemImage: icon)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(tint)
            Text(items.joined(separator: ", "))
                .font(.caption)
                .lineLimit(2)
        }
    }
}
