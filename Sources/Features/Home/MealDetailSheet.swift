import SwiftUI

struct MealDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let mealID: String
    var onAddToPlan: (String) -> Void

    @State private var meal: MealDetail?
    @State private var loading = true

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    AsyncImage(url: meal?.thumbURL) { phase in
                        switch phase {
                        case .success(let img):
                            img.resizable().scaledToFill()
                        case .failure:
                            Color(.tertiarySystemBackground)
                                .overlay(Image(systemName: "fork.knife").font(.largeTitle))
                        default:
                            Color(.tertiarySystemBackground)
                                .overlay(ProgressView())
                        }
                    }
                    .frame(height: 280)
                    .clipped()

                    VStack(alignment: .leading, spacing: 10) {
                        if let meal {
                            HStack(spacing: 8) {
                                if let area = meal.strArea {
                                    Tag(text: area, systemImage: "globe")
                                }
                                if let cat = meal.strCategory {
                                    Tag(text: cat, systemImage: "tag")
                                }
                            }

                            Text(meal.strMeal)
                                .font(.title.bold())

                            if !meal.ingredientLines.isEmpty {
                                Text("Ingredients")
                                    .font(.headline)
                                    .padding(.top, 8)
                                ForEach(Array(meal.ingredientLines.enumerated()), id: \.offset) { (_, line) in
                                    HStack(alignment: .top, spacing: 8) {
                                        Image(systemName: "circle.fill")
                                            .font(.system(size: 4))
                                            .foregroundStyle(.secondary)
                                            .padding(.top, 8)
                                        Text(line)
                                    }
                                }
                            }

                            if let instr = meal.strInstructions, !instr.isEmpty {
                                Text("Method")
                                    .font(.headline)
                                    .padding(.top, 12)
                                Text(instr)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }

                            Color.clear.frame(height: 100)
                        } else if loading {
                            ProgressView().frame(maxWidth: .infinity, alignment: .center).padding(.top, 40)
                        } else {
                            Text("Could not load this recipe.")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal)
                }
            }
            .ignoresSafeArea(edges: .top)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary, .ultraThinMaterial)
                            .font(.title2)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let meal {
                    Button {
                        let prompt = buildPrompt(meal)
                        onAddToPlan(prompt)
                    } label: {
                        Label("Add to my plan", systemImage: "calendar.badge.plus")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.borderedProminent)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 6)
                }
            }
            .task {
                if meal == nil {
                    meal = await MealDBClient.shared.details(id: mealID)
                    loading = false
                }
            }
        }
    }

    private func buildPrompt(_ meal: MealDetail) -> String {
        let ings = meal.ingredientLines.joined(separator: ", ")
        return "Plan \(meal.strMeal) for tomorrow's dinner. Ingredients: \(ings)."
    }
}

private struct Tag: View {
    let text: String
    let systemImage: String
    var body: some View {
        Label(text, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color(.secondarySystemBackground), in: Capsule())
    }
}
