import SwiftUI
import SwiftData

struct CardStackView: View {
    @Environment(\.modelContext) private var context

    @State private var meals: [RecommendedMeal] = []
    @State private var dragOffset: CGSize = .zero
    @State private var loading = true

    var onTap: (RecommendedMeal) -> Void
    var onPlan: (RecommendedMeal) -> Void

    var body: some View {
        VStack(spacing: 12) {
            cardArea
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if !meals.isEmpty {
                actionButtons
            }
        }
        .task {
            if meals.isEmpty { await reload(append: false) }
        }
    }

    private var cardArea: some View {
        ZStack {
            if loading && meals.isEmpty {
                ProgressView().controlSize(.large)
            } else if meals.isEmpty {
                emptyState
            } else {
                ForEach(visibleStack.indices.reversed(), id: \.self) { idx in
                    let meal = visibleStack[idx]
                    let isTop = idx == 0
                    MealSwipeCard(meal: meal)
                        .scaleEffect(isTop ? 1.0 : 1.0 - CGFloat(idx) * 0.04)
                        .offset(y: isTop ? 0 : CGFloat(idx) * 8)
                        .offset(isTop ? dragOffset : .zero)
                        .rotationEffect(.degrees(isTop ? Double(dragOffset.width / 18) : 0))
                        .opacity(isTop ? 1 : 0.85)
                        .overlay(alignment: .topLeading) {
                            if isTop && dragOffset.width < -40 {
                                badge("SKIP", color: .red)
                                    .rotationEffect(.degrees(-15))
                                    .padding(20)
                            }
                        }
                        .overlay(alignment: .topTrailing) {
                            if isTop && dragOffset.width > 40 {
                                badge("LIKE", color: .green)
                                    .rotationEffect(.degrees(15))
                                    .padding(20)
                            }
                        }
                        .overlay(alignment: .top) {
                            if isTop && dragOffset.height < -40 {
                                badge("PLAN IT", color: .accentColor)
                                    .padding(.top, 32)
                            }
                        }
                        .gesture(isTop ? dragGesture : nil)
                        .onTapGesture { if isTop { onTap(meal) } }
                }
            }
        }
    }

    private var actionButtons: some View {
        HStack(spacing: 28) {
            ActionButton(systemName: "xmark", color: .red) {
                Task { await dislike() }
            }
            ActionButton(systemName: "calendar.badge.plus", color: .accentColor, large: true) {
                Task { await planIt() }
            }
            ActionButton(systemName: "heart.fill", color: .green) {
                Task { await like() }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.largeTitle)
                .foregroundStyle(.tint)
            Text("No more for now")
                .font(.headline)
            Text("Sous learned something. Refresh for more.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Refresh") {
                Task { await reload(append: false, ignoreCache: true) }
            }
            .buttonStyle(.bordered)
        }
        .padding()
    }

    private var visibleStack: [RecommendedMeal] {
        Array(meals.prefix(3))
    }

    // MARK: - Gestures

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                dragOffset = value.translation
            }
            .onEnded { value in
                let h: CGFloat = 110
                if value.translation.width > h {
                    Task { await like() }
                } else if value.translation.width < -h {
                    Task { await dislike() }
                } else if value.translation.height < -h {
                    Task { await planIt() }
                } else {
                    withAnimation(.interactiveSpring()) { dragOffset = .zero }
                }
            }
    }

    // MARK: - Actions

    private func like() async {
        guard let top = meals.first else { return }
        savePref(top, liked: true)
        await advance(direction: .right)
    }

    private func dislike() async {
        guard let top = meals.first else { return }
        savePref(top, liked: false)
        await advance(direction: .left)
    }

    private func planIt() async {
        guard let top = meals.first else { return }
        savePref(top, liked: true)
        onPlan(top)
        await advance(direction: .up)
    }

    private enum SwipeDir { case left, right, up }

    private func advance(direction: SwipeDir) async {
        withAnimation(.easeOut(duration: 0.28)) {
            switch direction {
            case .right: dragOffset = CGSize(width: 800, height: 0)
            case .left: dragOffset = CGSize(width: -800, height: 0)
            case .up: dragOffset = CGSize(width: 0, height: -1000)
            }
        }
        try? await Task.sleep(nanoseconds: 280_000_000)
        if !meals.isEmpty { meals.removeFirst() }
        dragOffset = .zero
        if meals.count < 4 {
            await reload(append: true)
        }
    }

    private func savePref(_ meal: RecommendedMeal, liked: Bool) {
        let pref = TastePreference(
            mealID: meal.id,
            mealTitle: meal.title,
            area: meal.area,
            category: nil,
            liked: liked
        )
        context.insert(pref)
        try? context.save()
    }

    // MARK: - Loading

    private func reload(append: Bool, ignoreCache: Bool = false) async {
        loading = true
        defer { loading = false }
        let batch = await RecommendationEngine.nextBatch(context: context)
        if append {
            let existing = Set(meals.map { $0.id })
            meals.append(contentsOf: batch.filter { !existing.contains($0.id) })
        } else {
            meals = batch
        }
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 28, weight: .heavy))
            .foregroundStyle(color)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(color, lineWidth: 4)
            )
    }
}

private struct ActionButton: View {
    let systemName: String
    let color: Color
    var large: Bool = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: large ? 24 : 20, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: large ? 56 : 46, height: large ? 56 : 46)
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(color.opacity(0.35), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .shadow(color: .black.opacity(0.08), radius: 6, x: 0, y: 3)
    }
}

struct MealSwipeCard: View {
    let meal: RecommendedMeal

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            AsyncImage(url: meal.thumbURL) { phase in
                switch phase {
                case .success(let img):
                    img.resizable().scaledToFill()
                case .failure:
                    Color(.tertiarySystemBackground)
                        .overlay(Image(systemName: "fork.knife").font(.largeTitle).foregroundStyle(.secondary))
                default:
                    Color(.tertiarySystemBackground).overlay(ProgressView())
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            LinearGradient(
                colors: [.clear, .black.opacity(0.75)],
                startPoint: .center,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 6) {
                Text(meal.area.uppercased())
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(.ultraThinMaterial, in: Capsule())
                Text(meal.title)
                    .font(.title2.bold())
                    .foregroundStyle(.white)
                    .lineLimit(2)
                Text("Tap for details · swipe to pick")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
            }
            .padding(20)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 16, x: 0, y: 8)
    }
}
