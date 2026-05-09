import SwiftUI
import SwiftData

struct WeekStatsCard: View {
    @Query private var allPlans: [MealPlan]

    private let trackedSlots: [MealSlot] = [.breakfast, .lunch, .dinner]
    private var totalSlots: Int { trackedSlots.count * 7 }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("This week")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(filledSlots)")
                    .font(.title2.bold())
                Text("/ \(totalSlots)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 6)
                Text("\(Int(progress * 100))%")
                    .font(.subheadline.bold())
                    .foregroundStyle(.tint)
            }

            ProgressView(value: progress)
                .tint(.accentColor)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var thisWeekPlans: [MealPlan] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        guard let weekEnd = cal.date(byAdding: .day, value: 7, to: today) else { return [] }
        return allPlans.filter { $0.date >= today && $0.date < weekEnd }
    }

    private var filledSlots: Int {
        let cal = Calendar.current
        let valid = thisWeekPlans.filter { trackedSlots.contains($0.slot) }
        let pairs = Set(valid.map { "\(cal.startOfDay(for: $0.date).timeIntervalSince1970)|\($0.slot.rawValue)" })
        return pairs.count
    }

    private var progress: Double {
        Double(filledSlots) / Double(totalSlots)
    }
}
