import SwiftUI
import SwiftData

struct PlanRecipeData: Identifiable {
    let id: UUID
    let title: String
    let ingredients: [String]
    let cookTimeMinutes: Int

    init(title: String, ingredients: [String], cookTimeMinutes: Int) {
        self.id = UUID()
        self.title = title
        self.ingredients = ingredients
        self.cookTimeMinutes = cookTimeMinutes
    }
}

struct PlanRecipeSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let title: String
    let ingredients: [String]
    let cookTimeMinutes: Int

    @Query private var allPlans: [MealPlan]
    @State private var selectedDate: Date = Calendar.current.startOfDay(for: .now)
    @State private var selectedSlot: MealSlot = .dinner
    @State private var replaceExisting: Bool = false
    @State private var settings = AppSettings.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    headerCard

                    section("When?") {
                        DateStrip(selected: $selectedDate)
                    }

                    section("Which meal?") {
                        SlotRow(selected: $selectedSlot)
                    }

                    if !existingMeals.isEmpty {
                        ConflictBanner(meals: existingMeals, replace: $replaceExisting)
                    }

                    Color.clear.frame(height: 80)
                }
                .padding(.horizontal)
                .padding(.top, 8)
            }
            .navigationTitle("Plan it")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(action: save) {
                    Label(buttonLabel, systemImage: "calendar.badge.plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .tint(buttonTint)
                .disabled(!existingMeals.isEmpty && !replaceExisting)
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
            .onAppear {
                let hour = Calendar.current.component(.hour, from: .now)
                if Calendar.current.isDateInToday(selectedDate) {
                    switch hour {
                    case 4..<10: selectedSlot = .breakfast
                    case 10..<15: selectedSlot = .lunch
                    case 15..<22: selectedSlot = .dinner
                    default: selectedSlot = .dinner
                    }
                }
            }
        }
    }

    // MARK: - Pieces

    private var headerCard: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.accentColor.opacity(0.15))
                Image(systemName: "fork.knife.circle.fill")
                    .font(.title)
                    .foregroundStyle(.tint)
            }
            .frame(width: 50, height: 50)

            VStack(alignment: .leading, spacing: 3) {
                Text(title.capitalized)
                    .font(.headline)
                    .lineLimit(2)
                HStack(spacing: 8) {
                    Label("\(cookTimeMinutes) min", systemImage: "clock")
                    Text("·")
                    Label("\(ingredients.count) items", systemImage: "list.bullet")
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder
    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
            content()
        }
    }

    private var existingMeals: [MealPlan] {
        let cal = Calendar.current
        return allPlans.filter {
            cal.isDate($0.date, inSameDayAs: selectedDate) && $0.slot == selectedSlot
        }
    }

    private var buttonLabel: String {
        if existingMeals.isEmpty { return "Plan it" }
        if replaceExisting { return "Replace and plan" }
        return "Slot already taken"
    }

    private var buttonTint: Color {
        existingMeals.isEmpty ? .accentColor : (replaceExisting ? .orange : .gray)
    }

    private func save() {
        if !existingMeals.isEmpty && replaceExisting {
            for meal in existingMeals {
                NotificationsService.cancel(id: meal.notificationId)
                context.delete(meal)
            }
        }

        let cal = Calendar.current
        var comps = cal.dateComponents([.year, .month, .day], from: selectedDate)
        comps.hour = selectedSlot.defaultHour
        comps.minute = 0
        let cookAt = cal.date(from: comps) ?? selectedDate

        let notifId = NotificationsService.scheduleCookReminder(
            title: title,
            fireAt: cookAt,
            leadMinutes: settings.defaultCookLeadMinutes
        )

        let plan = MealPlan(
            date: cal.startOfDay(for: selectedDate),
            slot: selectedSlot,
            title: title.lowercased(),
            ingredients: ingredients,
            cookReminderAt: cookAt,
            notificationId: notifId
        )
        context.insert(plan)
        try? context.save()
        dismiss()
    }
}

// MARK: - Day strip

private struct DateStrip: View {
    @Binding var selected: Date

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(nextDays(), id: \.self) { day in
                    DayPill(
                        date: day,
                        isSelected: Calendar.current.isDate(day, inSameDayAs: selected),
                        isToday: Calendar.current.isDateInToday(day)
                    )
                    .onTapGesture { selected = day }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func nextDays() -> [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        return (0..<14).compactMap { cal.date(byAdding: .day, value: $0, to: today) }
    }
}

private struct DayPill: View {
    let date: Date
    let isSelected: Bool
    let isToday: Bool

    var body: some View {
        VStack(spacing: 4) {
            Text(date.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(weekdayColor)
            Text(date.formatted(.dateTime.day()))
                .font(.title3.weight(.bold))
                .foregroundStyle(numberColor)
        }
        .frame(width: 50, height: 64)
        .background(background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isToday && !isSelected ? Color.accentColor.opacity(0.5) : .clear, lineWidth: 1.5)
        )
    }

    private var weekdayColor: Color {
        if isSelected { return .white }
        if isToday { return .accentColor }
        return .secondary
    }
    private var numberColor: Color {
        isSelected ? .white : .primary
    }
    private var background: AnyShapeStyle {
        isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color(.secondarySystemBackground))
    }
}

// MARK: - Slot row

private struct SlotRow: View {
    @Binding var selected: MealSlot

    var body: some View {
        HStack(spacing: 8) {
            ForEach(MealSlot.allCases) { slot in
                SlotPill(slot: slot, isSelected: selected == slot) {
                    selected = slot
                }
            }
        }
    }
}

private struct SlotPill: View {
    let slot: MealSlot
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 6) {
                Image(systemName: slotIcon)
                    .font(.caption)
                Text(slot.label)
                    .font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .foregroundStyle(isSelected ? .white : .primary)
            .background(
                isSelected ? Color.accentColor : Color(.secondarySystemBackground),
                in: Capsule()
            )
        }
        .buttonStyle(.plain)
    }

    private var slotIcon: String {
        switch slot {
        case .breakfast: return "sun.horizon.fill"
        case .lunch: return "sun.max.fill"
        case .dinner: return "moon.stars.fill"
        case .snack: return "leaf.fill"
        }
    }
}

// MARK: - Conflict banner

private struct ConflictBanner: View {
    let meals: [MealPlan]
    @Binding var replace: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text("Already planned")
                    .font(.subheadline.weight(.semibold))
                Spacer()
            }
            VStack(alignment: .leading, spacing: 4) {
                ForEach(meals) { meal in
                    HStack(spacing: 6) {
                        Image(systemName: "circle.fill")
                            .font(.system(size: 4))
                        Text(meal.title.capitalized)
                    }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                }
            }
            Toggle("Replace it", isOn: $replace)
                .font(.subheadline.weight(.medium))
                .tint(.orange)
        }
        .padding(14)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.3), lineWidth: 1)
        )
    }
}
