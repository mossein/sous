import SwiftUI
import SwiftData

@main
struct SousApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    let container: ModelContainer

    init() {
        do {
            container = try ModelContainer(for: Item.self, MealPlan.self, TastePreference.self)
        } catch {
            fatalError("Failed to create ModelContainer: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .task {
                    _ = await NotificationsService.requestAuthorization()
                }
        }
        .modelContainer(container)
    }
}

struct RootTabView: View {
    @State private var router = NotificationRouter.shared

    var body: some View {
        TabView {
            Tab("Home", systemImage: "house.fill") {
                HomeView()
            }
            Tab("Plan", systemImage: "calendar") {
                PlanningView()
            }
            Tab("Inventory", systemImage: "refrigerator") {
                InventoryView()
            }
            Tab("Shop", systemImage: "cart") {
                ShoppingView()
            }
            Tab("Cook", systemImage: "fork.knife") {
                CookingView()
            }
        }
        .sheet(item: Binding<RecipeTitleWrap?>(
            get: { router.pendingMealTitle.map { RecipeTitleWrap(title: $0) } },
            set: { router.pendingMealTitle = $0?.title }
        )) { wrap in
            RecipeDetailSheet(
                recipeTitle: wrap.title,
                onAskSous: { _ in },
                onPlan: nil
            )
            .presentationDetents([.large])
        }
    }
}
