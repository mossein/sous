import SwiftUI
import SwiftData
import PhotosUI

struct ChatView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var agent: SousAgent?
    @State private var input: String = ""
    @State private var photoSelections: [PhotosPickerItem] = []
    @State private var pendingImages: [UIImage] = []
    @FocusState private var inputFocused: Bool
    @State private var settings = AppSettings.shared
    @State private var didSendInitial = false

    var initialPrompt: String? = nil
    var initialImages: [UIImage] = []

    var body: some View {
        NavigationStack {
            chatScroll
                .navigationTitle("Sous")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Done") { dismiss() }
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Button(role: .destructive) {
                                agent?.resetConversation()
                            } label: {
                                Label("New conversation", systemImage: "arrow.counterclockwise")
                            }
                            NavigationLink {
                                SettingsView()
                            } label: {
                                Label("Settings", systemImage: "gearshape")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    composerStack
                }
                .onAppear {
                    if agent == nil { agent = SousAgent(context: context) }
                    if !didSendInitial,
                       let prompt = initialPrompt?.trimmingCharacters(in: .whitespacesAndNewlines),
                       (!prompt.isEmpty || !initialImages.isEmpty),
                       let agent {
                        didSendInitial = true
                        let imgs = initialImages
                        Task { await agent.send(text: prompt, images: imgs) }
                    }
                }
        }
    }

    // MARK: - Conversation

    private var chatScroll: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 6) {
                    if showsEmpty {
                        EmptyHint().padding(.top, 40)
                    }
                    ForEach(messages) { msg in
                        ChatRow(message: msg)
                            .id(msg.id)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                    if isThinking {
                        TypingIndicator().id("thinking")
                            .transition(.opacity)
                    }
                    Color.clear.frame(height: 4).id("bottom")
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .animation(.snappy(duration: 0.25), value: messages.count)
                .animation(.snappy(duration: 0.2), value: isThinking)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: messages.count) { _, _ in
                withAnimation(.smooth) { proxy.scrollTo("bottom", anchor: .bottom) }
            }
            .onChange(of: isThinking) { _, t in
                if t {
                    withAnimation(.smooth) { proxy.scrollTo("bottom", anchor: .bottom) }
                }
            }
        }
    }

    private var messages: [ChatMessage] { agent?.visibleMessages ?? [] }
    private var isThinking: Bool { agent?.isThinking ?? false }
    private var showsEmpty: Bool { messages.isEmpty && !isThinking }

    // MARK: - Composer

    private var composerStack: some View {
        GlassEffectContainer(spacing: 8) {
            VStack(spacing: 8) {
                if !pendingImages.isEmpty {
                    photoStrip
                        .glassEffect(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                composerCapsule
                    .glassEffect(in: Capsule())
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 4)
    }

    private var photoStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(pendingImages.enumerated()), id: \.offset) { (i, img) in
                    ZStack(alignment: .topTrailing) {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 54, height: 54)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        Button {
                            pendingImages.remove(at: i)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.white, .black.opacity(0.7))
                        }
                        .offset(x: 4, y: -4)
                    }
                }
            }
            .padding(8)
        }
        .frame(height: 70)
    }

    private var composerCapsule: some View {
        HStack(spacing: 8) {
            PhotosPicker(
                selection: $photoSelections,
                maxSelectionCount: 4,
                matching: .images
            ) {
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 20, weight: .regular))
                    .frame(width: 32, height: 32)
                    .foregroundStyle(.secondary)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onChange(of: photoSelections) { _, items in
                Task { await loadPhotos(items) }
            }

            TextField("Tell Sous what you want…", text: $input, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...5)
                .focused($inputFocused)
                .submitLabel(.send)

            Button(action: send) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 30, weight: .regular))
                    .foregroundStyle(canSend ? Color.accentColor : Color.secondary.opacity(0.5))
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .animation(.easeInOut(duration: 0.15), value: canSend)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private var canSend: Bool {
        guard let agent else { return false }
        if agent.isThinking { return false }
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty || !pendingImages.isEmpty
    }

    private func send() {
        guard let agent, canSend else { return }
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let imgs = pendingImages
        input = ""
        pendingImages = []
        Task { await agent.send(text: text, images: imgs) }
    }

    @MainActor
    private func loadPhotos(_ items: [PhotosPickerItem]) async {
        var loaded: [UIImage] = []
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self),
               let img = UIImage(data: data) {
                loaded.append(img)
            }
        }
        pendingImages.append(contentsOf: loaded)
        photoSelections = []
    }
}

// MARK: - Row dispatch

private struct ChatRow: View {
    let message: ChatMessage

    var body: some View {
        switch message.role {
        case .user:
            UserBubble(message: message)
        case .assistant:
            AssistantBubble(message: message)
        case .tool:
            ToolStatusRow(message: message)
        case .system:
            EmptyView()
        }
    }
}

private struct UserBubble: View {
    let message: ChatMessage

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            Spacer(minLength: 56)
            VStack(alignment: .trailing, spacing: 6) {
                if !message.imageDataB64.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(message.imageDataB64, id: \.self) { b64 in
                            if let data = Data(base64Encoded: b64), let img = UIImage(data: data) {
                                Image(uiImage: img)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 110, height: 110)
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                            }
                        }
                    }
                }
                if !message.text.isEmpty {
                    Text(message.text)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .foregroundStyle(.white)
                        .background(Color.accentColor, in: BubbleShape(corner: 18))
                        .frame(maxWidth: 320, alignment: .trailing)
                }
            }
        }
    }
}

private struct AssistantBubble: View {
    let message: ChatMessage

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                if !message.text.isEmpty {
                    Text(message.text)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .foregroundStyle(message.isError ? .red : .primary)
                        .background(
                            (message.isError ? Color.red.opacity(0.12) : Color(.secondarySystemBackground)),
                            in: BubbleShape(corner: 18)
                        )
                        .frame(maxWidth: 320, alignment: .leading)
                }
            }
            Spacer(minLength: 56)
        }
    }
}

private struct ToolStatusRow: View {
    let message: ChatMessage

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: message.toolIcon ?? "wand.and.stars")
                .font(.caption2.weight(.medium))
            Text(message.text)
                .font(.caption)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.thinMaterial, in: Capsule())
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.vertical, 2)
    }
}

private struct BubbleShape: Shape {
    var corner: CGFloat

    func path(in rect: CGRect) -> Path {
        Path(roundedRect: rect, cornerRadius: corner, style: .continuous)
    }
}

// MARK: - Empty + thinking states

private struct EmptyHint: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "sparkles")
                .font(.largeTitle)
                .foregroundStyle(.tint)
            Text("Just tell Sous what you want.")
                .font(.title3.bold())
            VStack(alignment: .leading, spacing: 8) {
                hint("\"tacos for tomorrow night\"")
                hint("\"plan 3 dinners this week using the chicken\"")
                hint("\"I'm out of milk\"")
                hint("[snap a fridge photo]")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }

    private func hint(_ s: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.right")
                .foregroundStyle(.secondary)
                .font(.caption)
            Text(s).foregroundStyle(.secondary)
        }
    }
}

private struct TypingIndicator: View {
    @State private var phase: Int = 0
    private let timer = Timer.publish(every: 0.45, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            HStack(spacing: 5) {
                Dot(active: phase == 0)
                Dot(active: phase == 1)
                Dot(active: phase == 2)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(Color(.secondarySystemBackground), in: BubbleShape(corner: 18))
            Spacer(minLength: 56)
        }
        .onReceive(timer) { _ in
            phase = (phase + 1) % 3
        }
    }

    private struct Dot: View {
        let active: Bool
        var body: some View {
            Circle()
                .fill(.secondary)
                .opacity(active ? 1.0 : 0.4)
                .frame(width: 7, height: 7)
                .animation(.easeInOut(duration: 0.3), value: active)
        }
    }
}

#Preview {
    ChatView()
        .modelContainer(for: [Item.self, MealPlan.self, TastePreference.self], inMemory: true)
}
