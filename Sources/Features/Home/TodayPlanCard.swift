import SwiftUI
import SwiftData

struct TodayPlanCard: View {
    @Query private var allPlans: [MealPlan]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Today")
                .font(.caption)
                .foregroundStyle(.secondary)

            if let meal = todays.first {
                Text(meal.title.capitalized)
                    .font(.headline)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    if let when = meal.cookReminderAt {
                        Image(systemName: "clock")
                            .font(.caption2)
                        Text(when.formatted(.dateTime.hour().minute()))
                            .font(.caption2)
                    } else {
                        Text(meal.slot.label)
                            .font(.caption2)
                    }
                    if todays.count > 1 {
                        Text("· +\(todays.count - 1)")
                            .font(.caption2)
                    }
                }
                .foregroundStyle(.secondary)
            } else {
                Text("Nothing planned")
                    .font(.headline)
                Text("Pick a card or chat to plan")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var todays: [MealPlan] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        return allPlans
            .filter { cal.isDate($0.date, inSameDayAs: today) && !$0.consumed }
            .sorted { ($0.cookReminderAt ?? .distantFuture) < ($1.cookReminderAt ?? .distantFuture) }
    }
}
