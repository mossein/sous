import SwiftUI
import SwiftData

struct PlanningView: View {
    @Environment(\.modelContext) private var context
    @State private var selectedDate: Date = Calendar.current.startOfDay(for: .now)
    @State private var showingQuickAdd = false
    @State private var addingForSlot: MealSlot?
    @State private var slotRecommendation: SlotRecommendationData?
    @Query private var allPlans: [MealPlan]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    WeekStrip(selected: $selectedDate, plans: allPlans)

                    SelectedDayHeader(date: selectedDate)
                        .padding(.horizontal)

                    VStack(spacing: 12) {
                        ForEach(MealSlot.allCases) { slot in
                            SlotCard(
                                slot: slot,
                                plans: plansFor(date: selectedDate, slot: slot),
                                onAdd: {
                                    slotRecommendation = SlotRecommendationData(
                                        date: selectedDate,
                                        slot: slot
                                    )
                                },
                                onDelete: { plan in
                                    NotificationsService.cancel(id: plan.notificationId)
                                    context.delete(plan)
                                },
                                onToggleConsumed: { plan in
                                    plan.consumed.toggle()
                                    if plan.consumed {
                                        NotificationsService.cancel(id: plan.notificationId)
                                    }
                                }
                            )
                        }
                    }
                    .padding(.horizontal)

                    Color.clear.frame(height: 24)
                }
                .padding(.vertical, 8)
            }
            .navigationTitle("Plan")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        addingForSlot = nil
                        showingQuickAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingQuickAdd) {
                QuickAddMealSheet(
                    defaultDate: selectedDate,
                    defaultSlot: addingForSlot ?? defaultSlotForToday()
                )
                .presentationDetents([.medium, .large])
                .onDisappear { addingForSlot = nil }
            }
            .sheet(item: $slotRecommendation) { data in
                RecommendForSlotSheet(date: data.date, slot: data.slot)
                    .presentationDetents([.large])
            }
        }
    }

    private func plansFor(date: Date, slot: MealSlot) -> [MealPlan] {
        let cal = Calendar.current
        let day = cal.startOfDay(for: date)
        return allPlans
            .filter { cal.isDate($0.date, inSameDayAs: day) && $0.slot == slot }
    }

    private func defaultSlotForToday() -> MealSlot {
        let hour = Calendar.current.component(.hour, from: .now)
        switch hour {
        case 4..<10: return .breakfast
        case 10..<15: return .lunch
        case 15..<22: return .dinner
        default: return .snack
        }
    }
}

// MARK: - Week strip

private struct WeekStrip: View {
    @Binding var selected: Date
    let plans: [MealPlan]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(nextDays(), id: \.self) { day in
                    DayChip(
                        date: day,
                        isSelected: Calendar.current.isDate(day, inSameDayAs: selected),
                        isToday: Calendar.current.isDateInToday(day),
                        slotsFilled: slotsFor(day)
                    )
                    .onTapGesture { selected = day }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func nextDays() -> [Date] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        return (0..<14).compactMap { cal.date(byAdding: .day, value: $0, to: today) }
    }

    private func slotsFor(_ day: Date) -> Int {
        plans.filter { Calendar.current.isDate($0.date, inSameDayAs: day) }.count
    }
}

private struct DayChip: View {
    let date: Date
    let isSelected: Bool
    let isToday: Bool
    let slotsFilled: Int

    var body: some View {
        VStack(spacing: 5) {
            Text(date.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(weekdayColor)

            Text(date.formatted(.dateTime.day()))
                .font(.title3.weight(.bold))
                .foregroundStyle(numberColor)

            HStack(spacing: 3) {
                if slotsFilled > 0 {
                    ForEach(0..<min(slotsFilled, 3), id: \.self) { _ in
                        Circle()
                            .fill(isSelected ? Color.white : Color.accentColor)
                            .frame(width: 4, height: 4)
                    }
                } else {
                    Circle().fill(Color.clear).frame(width: 4, height: 4)
                }
            }
        }
        .frame(width: 52, height: 78)
        .background(background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(isToday && !isSelected ? Color.accentColor.opacity(0.5) : .clear, lineWidth: 1.5)
        )
    }

    private var weekdayColor: Color {
        if isSelected { return .white }
        if isToday { return .accentColor }
        return .secondary
    }
    private var numberColor: Color {
        if isSelected { return .white }
        return .primary
    }
    private var background: AnyShapeStyle {
        if isSelected { return AnyShapeStyle(Color.accentColor) }
        return AnyShapeStyle(Color(.secondarySystemBackground))
    }
}

// MARK: - Selected day header

private struct SelectedDayHeader: View {
    let date: Date

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(date.formatted(.dateTime.weekday(.wide)))
                    .font(.title2.bold())
                Text(date.formatted(.dateTime.month().day().year()))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if Calendar.current.isDateInToday(date) {
                Text("TODAY")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Color.accentColor, in: Capsule())
                    .foregroundStyle(.white)
            } else if let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: Calendar.current.startOfDay(for: date)).day, days > 0 {
                Text("in \(days) day\(days == 1 ? "" : "s")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Slot card

private struct SlotCard: View {
    let slot: MealSlot
    let plans: [MealPlan]
    var onAdd: () -> Void
    var onDelete: (MealPlan) -> Void
    var onToggleConsumed: (MealPlan) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: slotIcon)
                    .foregroundStyle(slotColor)
                Text(slot.label)
                    .font(.headline)
                Spacer()
                Text(slotTimeHint)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if plans.isEmpty {
                Button(action: onAdd) {
                    HStack(spacing: 6) {
                        Image(systemName: "plus")
                            .font(.caption)
                        Text("Plan \(slot.rawValue)")
                            .font(.callout)
                    }
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                            .foregroundStyle(.secondary.opacity(0.35))
                    )
                }
                .buttonStyle(.plain)
            } else {
                VStack(spacing: 6) {
                    ForEach(plans) { plan in
                        MealRowCard(
                            plan: plan,
                            onToggleConsumed: { onToggleConsumed(plan) },
                            onDelete: { onDelete(plan) }
                        )
                    }
                }
            }
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var slotIcon: String {
        switch slot {
        case .breakfast: return "sun.horizon.fill"
        case .lunch: return "sun.max.fill"
        case .dinner: return "moon.stars.fill"
        case .snack: return "leaf.fill"
        }
    }
    private var slotColor: Color {
        switch slot {
        case .breakfast: return .orange
        case .lunch: return .yellow
        case .dinner: return .indigo
        case .snack: return .green
        }
    }
    private var slotTimeHint: String {
        switch slot {
        case .breakfast: return "morning"
        case .lunch: return "midday"
        case .dinner: return "evening"
        case .snack: return "anytime"
        }
    }
}

private struct MealRowCard: View {
    let plan: MealPlan
    var onToggleConsumed: () -> Void
    var onDelete: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onToggleConsumed) {
                Image(systemName: plan.consumed ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(plan.consumed ? .green : .secondary)
                    .font(.title3)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 3) {
                Text(plan.title.capitalized)
                    .font(.callout.weight(.medium))
                    .strikethrough(plan.consumed)
                    .foregroundStyle(plan.consumed ? .secondary : .primary)

                HStack(spacing: 8) {
                    if let r = plan.cookReminderAt {
                        Label(r.formatted(.dateTime.hour().minute()), systemImage: "bell")
                            .labelStyle(.titleAndIcon)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    if !plan.ingredients.isEmpty {
                        Text("\(plan.ingredients.count) ingredient\(plan.ingredients.count == 1 ? "" : "s")")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                if !plan.ingredients.isEmpty {
                    Text(plan.ingredients.prefix(4).joined(separator: " · "))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            Menu {
                Button(role: .destructive, action: onDelete) {
                    Label("Delete", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(10)
        .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - Quick add

struct QuickAddMealSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let defaultDate: Date
    let defaultSlot: MealSlot

    @State private var agent: SousAgent?
    @State private var input: String = ""
    @State private var thinking = false
    @State private var error: String?
    @State private var settings = AppSettings.shared

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                if !settings.hasAPIKey {
                    Text("Set your Grok API key in Settings to use this.")
                        .foregroundStyle(.secondary)
                        .padding(.horizontal)
                }
                Text("What do you want to eat?")
                    .font(.headline)
                    .padding(.horizontal)

                TextField("e.g. tacos for tomorrow night", text: $input, axis: .vertical)
                    .lineLimit(3...8)
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal)

                HStack(spacing: 6) {
                    Image(systemName: "calendar")
                    Text(defaultDate.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                    Text("·")
                    Text(defaultSlot.label)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal)

                HStack {
                    Spacer()
                    Button {
                        Task { await submit() }
                    } label: {
                        if thinking { ProgressView() }
                        else { Label("Add", systemImage: "sparkles") }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(thinking || input.trimmingCharacters(in: .whitespaces).isEmpty || !settings.hasAPIKey)
                }
                .padding(.horizontal)
                Spacer()
            }
            .padding(.vertical)
            .navigationTitle("Add a meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Error", isPresented: Binding(
                get: { error != nil }, set: { if !$0 { error = nil } }
            ), presenting: error) { _ in Button("OK") { error = nil } } message: { Text($0) }
            .onAppear { if agent == nil { agent = SousAgent(context: context) } }
        }
    }

    private func submit() async {
        guard let agent else { return }
        thinking = true
        defer { thinking = false }
        let dateHint = ISO8601DateFormatter.dateOnly.string(from: defaultDate)
        let prompt = "\(input.trimmingCharacters(in: .whitespaces)) (default date: \(dateHint), default slot: \(defaultSlot.rawValue))"
        input = ""
        await agent.send(text: prompt)
        if let last = agent.visibleMessages.last, last.isError {
            error = last.text
        } else {
            dismiss()
        }
    }
}

#Preview {
    PlanningView()
        .modelContainer(for: [Item.self, MealPlan.self, TastePreference.self], inMemory: true)
}
