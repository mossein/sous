import SwiftUI
import SwiftData

struct InventoryItemDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var item: Item

    var onAskSous: (String) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    AsyncImage(url: IngredientImages.url(for: item.name)) { phase in
                        switch phase {
                        case .success(let img):
                            img.resizable().scaledToFit()
                        default:
                            Image(systemName: item.category.icon)
                                .font(.system(size: 80))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(height: 200)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 16)

                    VStack(alignment: .leading, spacing: 10) {
                        Text(item.name.capitalized)
                            .font(.largeTitle.bold())

                        HStack(spacing: 8) {
                            Tag(text: "\(formattedQty) \(item.unit)", systemImage: "number")
                            Tag(text: item.category.label, systemImage: item.category.icon)
                            if let exp = item.estimatedExpiry {
                                Tag(
                                    text: "use by \(exp.formatted(.dateTime.month().day()))",
                                    systemImage: "clock"
                                )
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)

                    VStack(spacing: 10) {
                        Button {
                            onAskSous("What can I make tonight using \(item.name)?")
                            dismiss()
                        } label: {
                            Label("Cook with this", systemImage: "fork.knife.circle.fill")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.borderedProminent)

                        Button {
                            onAskSous("Suggest a recipe that uses \(item.name) before it goes bad.")
                            dismiss()
                        } label: {
                            Label("Use it up", systemImage: "leaf.fill")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            onAskSous("What pairs well with \(item.name)?")
                            dismiss()
                        } label: {
                            Label("What pairs well", systemImage: "sparkles")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)

                    Color.clear.frame(height: 24)
                }
            }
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
        }
    }

    private var formattedQty: String {
        if item.quantity == floor(item.quantity) { return String(Int(item.quantity)) }
        return String(format: "%.2g", item.quantity)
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
