import SwiftUI
import SwiftData

struct RecipeDetailSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var inventory: [Item]

    let recipeTitle: String
    var preloaded: DetailedRecipe? = nil
    var onAskSous: (String) -> Void
    var onPlan: ((PlanRecipeData) -> Void)? = nil

    @State private var recipe: DetailedRecipe?
    @State private var loading = false
    @State private var error: String?
    @State private var completedSteps: Set<Int> = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let recipe {
                        heroHeader(recipe)
                        if !recipe.summary.isEmpty {
                            Text(recipe.summary)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal)
                        }
                        ingredientsSection(recipe)
                        stepsSection(recipe)
                        if !recipe.tips.isEmpty {
                            tipsSection(recipe)
                        }
                        Color.clear.frame(height: 96)
                    } else if loading {
                        loadingView
                    } else if let error {
                        errorView(error)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 8)
            }
            .ignoresSafeArea(edges: .top)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.white, .black.opacity(0.35))
                    }
                }
                if recipe != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Button {
                                Task { await reload(force: true) }
                            } label: {
                                Label("Regenerate", systemImage: "arrow.clockwise")
                            }
                            Button {
                                askSous("Make this recipe simpler / faster.")
                            } label: {
                                Label("Make it simpler", systemImage: "wand.and.sparkles")
                            }
                            Button {
                                askSous("What can I substitute in this recipe if I'm missing things?")
                            } label: {
                                Label("Substitutes", systemImage: "arrow.left.arrow.right")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle.fill")
                                .font(.title2)
                                .foregroundStyle(.white, .black.opacity(0.35))
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let recipe {
                    HStack(spacing: 8) {
                        Button {
                            let data = PlanRecipeData(
                                title: recipe.title,
                                ingredients: recipe.ingredients.map { $0.name },
                                cookTimeMinutes: recipe.cookTimeMinutes
                            )
                            dismiss()
                            onPlan?(data)
                        } label: {
                            Label("Plan it", systemImage: "calendar.badge.plus")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(onPlan == nil)

                        Button {
                            askSous("I'm cooking \(recipeTitle). I have a question about it.")
                        } label: {
                            Image(systemName: "bubble.left.and.bubble.right.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(width: 56)
                                .padding(.vertical, 14)
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                }
            }
            .task {
                if recipe == nil {
                    if let preloaded {
                        recipe = preloaded
                    } else {
                        await reload(force: false)
                    }
                }
            }
        }
    }

    // MARK: - Hero

    private func heroHeader(_ r: DetailedRecipe) -> some View {
        ZStack(alignment: .bottomLeading) {
            AsyncImage(url: r.imageURL) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                default:
                    fallbackHero
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 280)
            .clipped()

            LinearGradient(
                colors: [.clear, .black.opacity(0.78)],
                startPoint: .center,
                endPoint: .bottom
            )
            .frame(height: 280)

            VStack(alignment: .leading, spacing: 12) {
                Text(r.title.capitalized)
                    .font(.title.bold())
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.4), radius: 6, x: 0, y: 2)

                HStack(spacing: 6) {
                    chip(text: "\(r.cookTimeMinutes) min", icon: "clock")
                    chip(text: "\(r.servings) \(r.servings == 1 ? "serving" : "servings")", icon: "person.2")
                    if r.ingredients.allSatisfy({ $0.inFridge }), !r.ingredients.isEmpty {
                        chip(text: "Ready", icon: "checkmark", tint: .green)
                    } else {
                        let need = r.ingredients.filter { !$0.inFridge }.count
                        if need > 0 {
                            chip(text: "Need \(need)", icon: "cart", tint: .orange)
                        }
                    }
                }
            }
            .padding(20)
        }
        .frame(height: 280)
        .frame(maxWidth: .infinity)
    }

    private var fallbackHero: some View {
        LinearGradient(
            colors: [
                Color(red: 0.96, green: 0.32, blue: 0.28),
                Color(red: 1.00, green: 0.62, blue: 0.27)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .overlay(
            Image(systemName: "fork.knife")
                .font(.system(size: 64))
                .foregroundStyle(.white.opacity(0.6))
        )
    }

    private func chip(text: String, icon: String, tint: Color = .white) -> some View {
        Label(text, systemImage: icon)
            .font(.caption.weight(.semibold))
            .foregroundStyle(tint == .white ? Color.white : tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.ultraThinMaterial, in: Capsule())
    }

    // MARK: - Ingredients

    private func ingredientsSection(_ r: DetailedRecipe) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Ingredients")
                    .font(.title3.bold())
                Spacer()
                Text("\(r.ingredients.count)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            VStack(spacing: 0) {
                ForEach(r.ingredients) { ing in
                    IngredientRow(ingredient: ing)
                    if ing.id != r.ingredients.last?.id {
                        Divider().padding(.leading, 56)
                    }
                }
            }
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .padding(.horizontal)
    }

    // MARK: - Steps

    private func stepsSection(_ r: DetailedRecipe) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Method")
                    .font(.title3.bold())
                Spacer()
                Text("\(completedSteps.count) / \(r.steps.count)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            VStack(spacing: 10) {
                ForEach(Array(r.steps.enumerated()), id: \.offset) { (i, step) in
                    StepRow(
                        index: i + 1,
                        text: step,
                        completed: completedSteps.contains(i),
                        onToggle: {
                            if completedSteps.contains(i) {
                                completedSteps.remove(i)
                            } else {
                                completedSteps.insert(i)
                            }
                        }
                    )
                }
            }
        }
        .padding(.horizontal)
    }

    // MARK: - Tips

    private func tipsSection(_ r: DetailedRecipe) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Tips")
                .font(.title3.bold())
            VStack(alignment: .leading, spacing: 10) {
                ForEach(r.tips, id: \.self) { tip in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "lightbulb.fill")
                            .foregroundStyle(.yellow)
                            .font(.callout)
                            .padding(.top, 2)
                        Text(tip)
                            .font(.callout)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .padding(.horizontal)
    }

    // MARK: - Loading / error

    private var loadingView: some View {
        VStack(spacing: 14) {
            ProgressView().controlSize(.large)
            Text("Sous is writing the recipe…")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 120)
    }

    private func errorView(_ message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.largeTitle)
                .foregroundStyle(.orange)
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Button("Try again") { Task { await reload(force: true) } }
                .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
    }

    // MARK: - Actions

    private func reload(force: Bool) async {
        loading = true
        error = nil
        defer { loading = false }
        do {
            recipe = try await RecipeService.fetchRecipe(
                title: recipeTitle,
                inventoryItems: Array(inventory),
                force: force
            )
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func askSous(_ prompt: String) {
        dismiss()
        onAskSous(prompt)
    }
}

// MARK: - Ingredient row

private struct IngredientRow: View {
    let ingredient: RecipeIngredient

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: IngredientImages.url(for: ingredient.name, small: true)) { phase in
                switch phase {
                case .success(let img):
                    img.resizable().scaledToFit().padding(4)
                default:
                    Image(systemName: "leaf")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 36, height: 36)
            .background(Color(.tertiarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(ingredient.name.capitalized)
                    .font(.callout)
                if !ingredient.quantity.isEmpty {
                    Text(ingredient.quantity)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if ingredient.inFridge {
                Label("Have", systemImage: "checkmark")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.green)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(.green.opacity(0.12), in: Capsule())
            } else {
                Label("Buy", systemImage: "cart")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(.orange.opacity(0.12), in: Capsule())
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
    }
}

// MARK: - Step row

private struct StepRow: View {
    let index: Int
    let text: String
    let completed: Bool
    let onToggle: () -> Void

    private var visual: RecipeStepIcons.Visual {
        RecipeStepIcons.visual(for: text)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Button(action: onToggle) {
                stepBadge
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Text(text)
                .font(.body)
                .foregroundStyle(completed ? .secondary : .primary)
                .strikethrough(completed)
                .lineSpacing(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 6)
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(completed ? Color.green.opacity(0.35) : Color.clear, lineWidth: 1)
        )
    }

    private var stepBadge: some View {
        ZStack(alignment: .bottomTrailing) {
            ZStack {
                Circle()
                    .fill(
                        completed
                            ? AnyShapeStyle(Color.green)
                            : AnyShapeStyle(visual.tint.opacity(0.18))
                    )
                Circle()
                    .strokeBorder(
                        completed ? Color.green : visual.tint.opacity(0.35),
                        lineWidth: 1.2
                    )
                Image(systemName: completed ? "checkmark" : visual.icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(completed ? Color.white : visual.tint)
            }
            .frame(width: 48, height: 48)

            Text("\(index)")
                .font(.system(size: 10, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 18, height: 18)
                .background(
                    Circle().fill(completed ? Color.green : Color.accentColor)
                )
                .overlay(
                    Circle().strokeBorder(Color(.systemBackground), lineWidth: 2)
                )
                .offset(x: 4, y: 4)
        }
        .frame(width: 52, height: 52, alignment: .center)
    }
}
