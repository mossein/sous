import SwiftUI
import SwiftData

struct CookingView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: [SortDescriptor(\MealPlan.date), SortDescriptor(\MealPlan.slotRaw)])
    private var allPlans: [MealPlan]
    @Query private var inventory: [Item]

    @State private var suggestions: [InventoryRecipe] = []
    @State private var suggestionsLoading = false
    @State private var suggestionsError: String?
    @State private var lastInputHash: String = ""
    @State private var pendingChatPrompt: String?
    @State private var showingChat = false
    @State private var settings = AppSettings.shared
    @State private var openRecipeTitle: String?
    @State private var recipeToPlan: PlanRecipeData?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if !inventory.isEmpty {
                        UseWhatYouHaveSection(
                            recipes: suggestions,
                            loading: suggestionsLoading,
                            error: suggestionsError,
                            inventoryEmpty: false,
                            apiKeyMissing: !settings.hasAPIKey,
                            onCookNow: cookNow,
                            onPlan: planRecipe,
                            onRefresh: { Task { await loadSuggestions(force: true) } }
                        )
                    }

                    PlannedSection(plans: combined)
                }
                .padding(.vertical, 8)
            }
            .navigationTitle("Cook")
            .task { await loadSuggestions(force: false) }
            .onChange(of: currentInputHash) { _, _ in
                Task { await loadSuggestions(force: false) }
            }
            .sheet(isPresented: $showingChat) {
                ChatView(initialPrompt: pendingChatPrompt)
                    .presentationDetents([.large])
                    .onDisappear { pendingChatPrompt = nil }
            }
            .sheet(item: Binding<RecipeTitleWrap?>(
                get: { openRecipeTitle.map { RecipeTitleWrap(title: $0) } },
                set: { openRecipeTitle = $0?.title }
            )) { wrap in
                RecipeDetailSheet(
                    recipeTitle: wrap.title,
                    onAskSous: { prompt in
                        pendingChatPrompt = prompt
                        showingChat = true
                    },
                    onPlan: { data in
                        recipeToPlan = data
                    }
                )
                .presentationDetents([.large])
            }
            .sheet(item: $recipeToPlan) { data in
                PlanRecipeSheet(
                    title: data.title,
                    ingredients: data.ingredients,
                    cookTimeMinutes: data.cookTimeMinutes
                )
                .presentationDetents([.medium, .large])
            }
        }
    }

    // MARK: - Data

    private var currentInputHash: String {
        let inv = inventory
            .map { "\($0.name)|\($0.quantity)|\($0.unit)" }
            .sorted()
            .joined(separator: ",")
        let prefs = "\(settings.diet)|\(settings.likedCuisinesRaw)|\(settings.cookTimeMaxMinutes)|\(settings.householdSize)"
        return "\(inv)::\(prefs)"
    }

    private var todays: [MealPlan] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        return allPlans.filter { cal.isDate($0.date, inSameDayAs: today) && !$0.consumed }
    }

    private var upcoming: [MealPlan] {
        let cal = Calendar.current
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: .now)) ?? .now
        return Array(allPlans.filter { $0.date >= tomorrow && !$0.consumed }.prefix(7))
    }

    private var combined: [(label: String, plans: [MealPlan])] {
        var result: [(String, [MealPlan])] = []
        if !todays.isEmpty { result.append(("Today", todays)) }
        if !upcoming.isEmpty { result.append(("Upcoming", upcoming)) }
        return result
    }

    // MARK: - Actions

    private func cookNow(_ recipe: InventoryRecipe) {
        openRecipeTitle = recipe.title
    }

    private func planRecipe(_ recipe: InventoryRecipe) {
        recipeToPlan = PlanRecipeData(
            title: recipe.title,
            ingredients: recipe.usesFromInventory + recipe.needsToBuy,
            cookTimeMinutes: recipe.cookTimeMinutes
        )
    }

    private func loadSuggestions(force: Bool) async {
        guard settings.hasAPIKey, !inventory.isEmpty else {
            suggestions = []
            return
        }
        let snapshot = currentInputHash
        if !force && snapshot == lastInputHash && !suggestions.isEmpty { return }

        suggestionsLoading = true
        suggestionsError = nil
        defer { suggestionsLoading = false }

        do {
            let recipes = try await InventorySuggestionsService.suggest(items: Array(inventory), force: force)
            suggestions = recipes
            lastInputHash = snapshot
        } catch {
            suggestionsError = error.localizedDescription
        }
    }
}

// MARK: - Use what you have

private struct UseWhatYouHaveSection: View {
    let recipes: [InventoryRecipe]
    let loading: Bool
    let error: String?
    let inventoryEmpty: Bool
    let apiKeyMissing: Bool
    var onCookNow: (InventoryRecipe) -> Void
    var onPlan: (InventoryRecipe) -> Void
    var onRefresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "wand.and.stars")
                    .foregroundStyle(.tint)
                Text("Use what you have")
                    .font(.headline)
                Spacer()
                Button(action: onRefresh) {
                    Image(systemName: "arrow.clockwise")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(loading)
            }
            .padding(.horizontal)

            if apiKeyMissing {
                Text("Add your Grok key in Settings to get suggestions.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
            } else if let error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
            } else if loading && recipes.isEmpty {
                placeholders
            } else if recipes.isEmpty {
                Text("Tap refresh to ask Sous what you can make.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(recipes) { recipe in
                            RecipeSuggestionCard(
                                recipe: recipe,
                                onCookNow: { onCookNow(recipe) },
                                onPlan: { onPlan(recipe) }
                            )
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
    }

    private var placeholders: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(0..<3, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color(.tertiarySystemBackground))
                        .frame(width: 260, height: 200)
                        .overlay(ProgressView())
                }
            }
            .padding(.horizontal)
        }
    }
}

private struct RecipeSuggestionCard: View {
    let recipe: InventoryRecipe
    var onCookNow: () -> Void
    var onPlan: () -> Void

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
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }

            if !recipe.summary.isEmpty {
                Text(recipe.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            if !recipe.usesFromInventory.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Label("In your fridge", systemImage: "checkmark.circle.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.green)
                    Text(recipe.usesFromInventory.joined(separator: ", "))
                        .font(.caption)
                        .lineLimit(2)
                }
            }

            if !recipe.needsToBuy.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Label("To buy", systemImage: "cart.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.orange)
                    Text(recipe.needsToBuy.joined(separator: ", "))
                        .font(.caption)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                Button(action: onCookNow) {
                    Label("Cook now", systemImage: "fork.knife.circle.fill")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button(action: onPlan) {
                    Label("Plan", systemImage: "calendar.badge.plus")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .padding(14)
        .frame(width: 268, height: 280, alignment: .topLeading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// MARK: - Planned meals

private struct PlannedSection: View {
    let plans: [(label: String, plans: [MealPlan])]

    var body: some View {
        if plans.isEmpty {
            ContentUnavailableView(
                "Nothing cooking",
                systemImage: "fork.knife",
                description: Text("Plan a meal to see it here.")
            )
            .padding(.top, 40)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(plans, id: \.label) { group in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(group.label)
                            .font(.headline)
                            .padding(.horizontal)
                        VStack(spacing: 6) {
                            ForEach(group.plans) { plan in
                                PlanCookRow(plan: plan)
                            }
                        }
                        .padding(.horizontal)
                    }
                }
            }
        }
    }
}

private struct PlanCookRow: View {
    @Environment(\.modelContext) private var context
    @Bindable var plan: MealPlan

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(plan.title.capitalized)
                    .font(.callout.weight(.medium))
                HStack(spacing: 8) {
                    Text(plan.date.formatted(.dateTime.weekday(.abbreviated).month().day()))
                    Text("· \(plan.slot.label)")
                    if let r = plan.cookReminderAt {
                        Image(systemName: "bell.fill").font(.caption2)
                        Text(r.formatted(.dateTime.hour().minute()))
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                if !plan.ingredients.isEmpty {
                    Text(plan.ingredients.prefix(4).joined(separator: " · "))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            Button {
                NotificationsService.cancel(id: plan.notificationId)
                plan.consumed = true
            } label: {
                Image(systemName: "checkmark.circle")
                    .font(.title2)
                    .foregroundStyle(.green)
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct RecipeTitleWrap: Identifiable {
    let title: String
    var id: String { title }
}

#Preview {
    CookingView()
        .modelContainer(for: [Item.self, MealPlan.self, TastePreference.self], inMemory: true)
}
