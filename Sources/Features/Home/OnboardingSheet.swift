import SwiftUI

struct OnboardingSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var settings = AppSettings.shared

    @State private var selectedCuisines: Set<String> = []
    @State private var dietChoice: String = "none"
    @State private var timeChoice: Int = 30
    @State private var householdChoice: Int = 1

    private let cuisines = [
        "Italian", "Japanese", "Mexican", "Indian", "Chinese", "Thai",
        "French", "Greek", "Moroccan", "American", "Spanish", "Vietnamese", "Turkish"
    ]

    private let diets: [(value: String, label: String)] = [
        ("none", "Anything"),
        ("vegetarian", "Vegetarian"),
        ("vegan", "Vegan"),
        ("pescatarian", "Pescatarian"),
        ("gluten-free", "Gluten-free")
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    intro

                    QuestionBlock(
                        title: "Which cuisines are you into?",
                        subtitle: "Pick a few. Sous will lean into these."
                    ) {
                        ChipGrid(items: cuisines, selection: $selectedCuisines)
                    }

                    QuestionBlock(
                        title: "Any dietary restrictions?",
                        subtitle: "Hard rules — Sous won't suggest anything that breaks these."
                    ) {
                        ChipGrid(
                            items: diets.map { $0.label },
                            selection: Binding(
                                get: { Set([currentDietLabel]) },
                                set: { newSet in
                                    if let label = newSet.first,
                                       let match = diets.first(where: { $0.label == label }) {
                                        dietChoice = match.value
                                    }
                                }
                            ),
                            singleSelect: true
                        )
                    }

                    QuestionBlock(
                        title: "Weeknight cook time?",
                        subtitle: "Sous favors recipes that fit."
                    ) {
                        Picker("Cook time", selection: $timeChoice) {
                            Text("15 min").tag(15)
                            Text("30 min").tag(30)
                            Text("45 min").tag(45)
                            Text("60+ min").tag(60)
                        }
                        .pickerStyle(.segmented)
                    }

                    QuestionBlock(
                        title: "How many are you cooking for?",
                        subtitle: "Quantities scale to this."
                    ) {
                        Stepper("\(householdChoice) \(householdChoice == 1 ? "person" : "people")",
                                value: $householdChoice, in: 1...12)
                            .padding(.horizontal, 8)
                    }
                }
                .padding(.horizontal)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .navigationTitle("Quick taste check")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Skip") {
                        settings.hasOnboarded = true
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(selectedCuisines.isEmpty)
                }
            }
            .onAppear {
                // pre-fill from any existing settings
                if !settings.likedCuisines.isEmpty {
                    selectedCuisines = Set(settings.likedCuisines)
                }
                if !settings.diet.isEmpty {
                    dietChoice = settings.diet
                }
                timeChoice = settings.cookTimeMaxMinutes > 0 ? settings.cookTimeMaxMinutes : 30
                householdChoice = max(1, settings.householdSize)
            }
        }
    }

    private var currentDietLabel: String {
        diets.first(where: { $0.value == dietChoice })?.label ?? "Anything"
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Tell Sous about you")
                .font(.title.bold())
            Text("Takes 20 seconds. You can change anything later in Settings.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private func save() {
        settings.likedCuisinesRaw = selectedCuisines.sorted().joined(separator: ",")
        settings.diet = dietChoice
        settings.cookTimeMaxMinutes = timeChoice
        settings.householdSize = householdChoice
        settings.hasOnboarded = true
        dismiss()
    }
}

private struct QuestionBlock<Content: View>: View {
    let title: String
    let subtitle: String?
    @ViewBuilder var content: () -> Content

    init(title: String, subtitle: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                if let subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
            }
            content()
        }
    }
}

private struct ChipGrid: View {
    let items: [String]
    @Binding var selection: Set<String>
    var singleSelect: Bool = false

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 8)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
            ForEach(items, id: \.self) { item in
                Chip(label: item, isSelected: selection.contains(item)) {
                    toggle(item)
                }
            }
        }
    }

    private func toggle(_ item: String) {
        if singleSelect {
            selection = [item]
        } else {
            if selection.contains(item) { selection.remove(item) }
            else { selection.insert(item) }
        }
    }
}

private struct Chip: View {
    let label: String
    let isSelected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity)
                .foregroundStyle(isSelected ? Color.white : .primary)
                .background(
                    isSelected
                        ? AnyShapeStyle(Color.accentColor)
                        : AnyShapeStyle(Color(.tertiarySystemBackground)),
                    in: Capsule()
                )
                .overlay(
                    Capsule()
                        .strokeBorder(isSelected ? Color.accentColor : Color.secondary.opacity(0.2), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}
