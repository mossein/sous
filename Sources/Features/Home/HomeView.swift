import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @State private var settings = AppSettings.shared

    @State private var pendingChatPrompt: String?
    @State private var pendingChatImages: [UIImage] = []
    @State private var showingChat = false
    @State private var selectedMealID: String?
    @State private var showingOnboarding = false
    @State private var reloadTrigger: UUID = UUID()

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    WeekStatsCard()
                    TodayPlanCard()
                }
                .padding(.horizontal)

                HStack {
                    Label("For You", systemImage: "sparkles")
                        .font(.headline)
                    Spacer()
                    if !settings.hasOnboarded {
                        Button("Tune") {
                            showingOnboarding = true
                        }
                        .font(.caption)
                    }
                }
                .padding(.horizontal)

                CardStackView(
                    onTap: { meal in selectedMealID = meal.id },
                    onPlan: { meal in
                        pendingChatPrompt = "Plan \(meal.title) for tomorrow's dinner."
                        showingChat = true
                    }
                )
                .id(reloadTrigger)
                .padding(.horizontal, 16)
                .frame(maxHeight: .infinity)
                .padding(.bottom, 16)
            }
            .padding(.top, 4)
            .navigationTitle("Sous")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        pendingChatPrompt = nil
                        pendingChatImages = []
                        showingChat = true
                    } label: {
                        Image(systemName: "bubble.left.and.bubble.right.fill")
                    }
                }
            }
            .sheet(isPresented: $showingChat) {
                ChatView(
                    initialPrompt: pendingChatPrompt,
                    initialImages: pendingChatImages
                )
                .presentationDetents([.large])
                .onDisappear {
                    pendingChatPrompt = nil
                    pendingChatImages = []
                }
            }
            .sheet(item: Binding<MealIDWrap?>(
                get: { selectedMealID.map { MealIDWrap(id: $0) } },
                set: { selectedMealID = $0?.id }
            )) { wrap in
                MealDetailSheet(mealID: wrap.id) { prompt in
                    pendingChatPrompt = prompt
                    selectedMealID = nil
                    showingChat = true
                }
                .presentationDetents([.large])
            }
            .sheet(isPresented: $showingOnboarding) {
                OnboardingSheet()
                    .presentationDetents([.large])
                    .onDisappear {
                        // re-fetch recommendations against fresh prefs
                        reloadTrigger = UUID()
                    }
            }
            .onAppear {
                if !settings.hasOnboarded {
                    showingOnboarding = true
                }
            }
        }
    }
}

struct MealIDWrap: Identifiable {
    let id: String
}

#Preview {
    HomeView()
        .modelContainer(for: [Item.self, MealPlan.self, TastePreference.self], inMemory: true)
}
