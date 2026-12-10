import SwiftUI
import PhotosUI
import UIKit
import Supabase

// MARK: - Buddy service (Supabase Edge Function "buddy")

enum BuddyService {
    struct ChatTurn: Codable, Equatable { let role: String; let content: String }

    struct MealEstimate: Decodable, Equatable {
        struct Item: Decodable, Equatable { let name: String; let portion: String; let calories: Int; let protein_g: Int }
        let dish_name: String
        let calories: Int
        let protein_g: Int
        let items: [Item]
    }

    private struct ErrorBody: Decodable { let error: String? }

    private static func call<T: Decodable, P: Encodable>(_ payload: P) async throws -> T {
        let client = try ShowupSupabaseService.client()
        guard client.auth.currentSession != nil else { throw RoyaleError.generic("Sign in to use Buddy.") }
        do {
            return try await client.functions.invoke("buddy", options: FunctionInvokeOptions(body: payload))
        } catch let FunctionsError.httpError(_, data) {
            let message = (try? JSONDecoder().decode(ErrorBody.self, from: data))?.error ?? ""
            if message.contains("OPENAI_API_KEY") { throw RoyaleError.generic("Buddy isn't switched on yet.") }
            throw RoyaleError.generic(message.isEmpty ? "Buddy couldn't answer. Try again." : message)
        } catch let error as RoyaleError {
            throw error
        } catch {
            throw RoyaleError.generic("Buddy couldn't be reached. Check your connection.")
        }
    }

    static func chat(_ message: String, history: [ChatTurn]) async throws -> String {
        struct Payload: Encodable { let action = "chat"; let message: String; let history: [ChatTurn] }
        struct Reply: Decodable { let reply: String }
        let reply: Reply = try await call(Payload(message: message, history: Array(history.suffix(8))))
        return reply.reply
    }

    static func estimate(imageData: Data?, description: String?) async throws -> MealEstimate {
        struct Payload: Encodable { let action = "meal_photo"; let image: String?; let description: String? }
        let image = imageData.map { "data:image/jpeg;base64,\($0.base64EncodedString())" }
        return try await call(Payload(image: image, description: description))
    }

    /// Shrinks a photo to at most 1440 px on its long side as JPEG, so uploads stay small and quick.
    static func prepare(_ image: UIImage) -> Data? {
        let longest = max(image.size.width, image.size.height)
        let scale = min(1, 1440 / max(longest, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        return resized.jpegData(compressionQuality: 0.8)
    }

    static func saveMeal(dish: String, items: [EditableItem], photo: Data?) async throws {
        let client = try ShowupSupabaseService.client()
        guard let user = client.auth.currentSession?.user.id else { throw RoyaleError.generic("Sign in to save meals.") }
        let now = Date.now
        let hour = Calendar.current.component(.hour, from: now)
        let mealType = (5..<11).contains(hour) ? "breakfast" : (11..<16).contains(hour) ? "lunch" : (18..<23).contains(hour) ? "dinner" : "snack"

        var photoPath: String?
        if let photo {
            let day = now.formatted(.iso8601.year().month().day())
            let path = "\(user.uuidString.lowercased())/meals/\(day)/\(UUID().uuidString.lowercased()).jpg"
            if (try? await client.storage.from("progress").upload(path, data: photo, options: FileOptions(contentType: "image/jpeg"))) != nil {
                photoPath = path
            }
        }

        struct MealRow: Encodable { let user_id: UUID; let meal_type: String; let eaten_at: String; let notes: String?; let photo_path: String?; let source: String }
        struct Created: Decodable { let id: UUID }
        let meal: Created = try await client.from("meals")
            .insert(MealRow(user_id: user, meal_type: mealType, eaten_at: ISO8601DateFormatter().string(from: now), notes: dish, photo_path: photoPath, source: photo == nil ? "manual" : "photo"))
            .select("id").single().execute().value

        struct ItemRow: Encodable { let meal_id: UUID; let user_id: UUID; let name: String; let quantity: Double; let unit: String; let calories: Int?; let protein_g: Int }
        do {
            try await client.from("meal_items").insert(items.map {
                ItemRow(meal_id: meal.id, user_id: user, name: $0.name, quantity: 1, unit: $0.portion.isEmpty ? "serving" : String($0.portion.prefix(40)), calories: $0.calories, protein_g: $0.protein)
            }).execute()
        } catch {
            _ = try? await client.from("meals").delete().eq("id", value: meal.id).execute()
            if let photoPath { _ = try? await client.storage.from("progress").remove(paths: [photoPath]) }
            throw error
        }
    }
}

struct EditableItem: Identifiable, Equatable {
    let id = UUID()
    var name: String
    var portion: String
    var calories: Int
    var protein: Int
}

// MARK: - Buddy chat

struct BuddyChatNativeView: View {
    let navigate: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var turns: [BuddyService.ChatTurn] = []
    @State private var draft = ""
    @State private var thinking = false
    @State private var name = ""
    @FocusState private var focused: Bool

    private let suggestions = ["What should I eat tonight?", "How am I doing this week?", "Plan tomorrow's workout", "I skipped yesterday. Help me get back on track."]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    bubble("Hi\(name.isEmpty ? "" : " \(name)")! Ask me anything about your training or food. I can see your recent check-ins and meals, so my answers fit your week.", mine: false)
                    if turns.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(suggestions, id: \.self) { suggestion in
                                Button(suggestion) { send(suggestion) }
                                    .font(.subheadline.weight(.medium))
                                    .padding(.horizontal, 14).frame(minHeight: 40)
                                    .overlay(Capsule().stroke(ShowupStyle.line))
                                    .foregroundStyle(ShowupStyle.ink)
                            }
                        }
                    }
                    ForEach(Array(turns.enumerated()), id: \.offset) { _, turn in
                        bubble(turn.content, mine: turn.role == "user")
                    }
                    if thinking {
                        HStack(spacing: 8) { ProgressView(); Text("Buddy is thinking…").font(.subheadline).foregroundStyle(ShowupStyle.muted) }
                            .id("thinking")
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(20)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: turns.count) { _, _ in withAnimation { proxy.scrollTo("bottom") } }
            .onChange(of: thinking) { _, _ in withAnimation { proxy.scrollTo("bottom") } }
        }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 10) {
                TextField("Ask Buddy", text: $draft, axis: .vertical)
                    .lineLimit(1...4)
                    .focused($focused)
                    .submitLabel(.send)
                    .onSubmit { send(draft) }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                Button { send(draft) } label: {
                    Image(systemName: "arrow.up").font(.headline).frame(width: 44, height: 44)
                        .background(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || thinking ? ShowupStyle.line : ShowupStyle.ink, in: Circle())
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || thinking)
                .accessibilityLabel("Send to Buddy")
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(.bar)
        }
        .background(Color.white)
        .navigationTitle("Buddy")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { navigate("BuddyMemory") } label: { Image(systemName: "brain.head.profile") }
                    .accessibilityLabel("What Buddy knows")
            }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: turns.count)
        .task { name = (await CrewNativeService.profile())?.display_name?.split(separator: " ").first.map(String.init) ?? "" }
    }

    private func bubble(_ text: String, mine: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            if mine { Spacer(minLength: 48) } else {
                Image(systemName: "sparkles").font(.footnote.weight(.semibold)).foregroundStyle(.white)
                    .frame(width: 30, height: 30).background(ShowupStyle.violet, in: Circle())
                    .accessibilityHidden(true)
            }
            Text(text)
                .font(.body)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(mine ? ShowupStyle.ink : ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .foregroundStyle(mine ? .white : ShowupStyle.ink)
                .textSelection(.enabled)
            if !mine { Spacer(minLength: 24) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(mine ? "You: \(text)" : "Buddy: \(text)")
    }

    private func send(_ text: String) {
        let message = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty, !thinking else { return }
        let history = turns
        turns.append(.init(role: "user", content: message))
        draft = ""
        thinking = true
        Task {
            defer { thinking = false }
            do {
                let reply = try await BuddyService.chat(message, history: history)
                turns.append(.init(role: "assistant", content: reply))
            } catch {
                turns.append(.init(role: "assistant", content: (error as? LocalizedError)?.errorDescription ?? "Buddy couldn't answer. Try again."))
            }
        }
    }
}

// MARK: - Meal capture

struct MealCaptureNativeView: View {
    let navigate: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var photo: UIImage?
    @State private var photoData: Data?
    @State private var describing = false
    @State private var description = ""
    @State private var estimating = false
    @State private var estimate: BuddyService.MealEstimate?
    @State private var items: [EditableItem] = []
    @State private var saving = false
    @State private var error: String?
    @State private var saved = false

    var body: some View {
        Group {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    preview
                    if estimate == nil { captureButtons } else { review }
                }
                .padding(20)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Log a meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { close() } }
            }
            .safeAreaInset(edge: .bottom) {
                if estimate != nil {
                    Button(action: save) {
                        Group { if saving { ProgressView().tint(.white) } else { Text("Save meal · \(items.reduce(0) { $0 + $1.protein }) g protein") } }
                            .font(.headline).frame(maxWidth: .infinity, minHeight: 56)
                            .background(ShowupStyle.ink, in: Capsule()).foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .disabled(saving || items.isEmpty)
                    .padding(.horizontal, 20).padding(.vertical, 10)
                    .background(.bar)
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { image in use(image) }.ignoresSafeArea()
            }
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) { use(image) }
                    pickerItem = nil
                }
            }
            .alert("Meal", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(error ?? "") }
            .sensoryFeedback(.success, trigger: saved)
        }
    }

    private var preview: some View {
        ZStack {
            if let photo {
                Image(uiImage: photo).resizable().scaledToFill()
            } else {
                VStack(spacing: 10) {
                    Image("EmptyMeals").resizable().scaledToFit().frame(width: 140, height: 140)
                    Text("Snap your plate. Buddy guesses the protein and calories, and you can fix any number.")
                        .font(.subheadline).foregroundStyle(ShowupStyle.muted).multilineTextAlignment(.center)
                }
                .padding(24)
            }
            if estimating {
                Color.black.opacity(0.45)
                VStack(spacing: 10) { ProgressView().tint(.white); Text("Reading your plate…").font(.headline).foregroundStyle(.white) }
            }
        }
        .frame(height: 300)
        .frame(maxWidth: .infinity)
        .background(ShowupStyle.surface)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var captureButtons: some View {
        VStack(spacing: 10) {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { showCamera = true } label: {
                    Label("Take a photo", systemImage: "camera.fill").font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 54).background(ShowupStyle.ink, in: Capsule()).foregroundStyle(.white)
                }.buttonStyle(.plain)
            }
            PhotosPicker(selection: $pickerItem, matching: .images) {
                Label("Choose from photos", systemImage: "photo.on.rectangle").font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 54).overlay(Capsule().stroke(ShowupStyle.line)).foregroundStyle(ShowupStyle.ink)
            }
            if describing {
                HStack(spacing: 10) {
                    TextField("e.g. 2 chapati, dal and an omelette", text: $description, axis: .vertical)
                        .lineLimit(1...3)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    Button("Estimate") { run(imageData: nil, text: description) }
                        .font(.headline).disabled(description.trimmingCharacters(in: .whitespaces).isEmpty || estimating)
                }
            } else {
                Button("Describe it instead") { describing = true }.font(.subheadline.weight(.semibold)).frame(minHeight: 44)
            }
        }
        .disabled(estimating)
    }

    private var review: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(estimate?.dish_name ?? "").font(ShowupType.title(26))
                Text("\(items.reduce(0) { $0 + $1.calories }) kcal · \(items.reduce(0) { $0 + $1.protein }) g protein · Buddy's estimate").font(.subheadline).foregroundStyle(ShowupStyle.muted)
            }
            VStack(spacing: 0) {
                ForEach($items) { $item in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(.body.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                            Text("\(item.portion) · \(item.calories) kcal").font(.footnote).foregroundStyle(ShowupStyle.muted)
                        }
                        Spacer()
                        Stepper(value: $item.protein, in: 0...200) {
                            Text("\(item.protein) g").font(.headline.monospacedDigit())
                        }
                        .fixedSize()
                        .accessibilityLabel("\(item.name) protein")
                    }
                    .frame(minHeight: 60)
                    Divider()
                }
            }
            .padding(.horizontal, 14)
            .background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            Button("Start over") { reset() }.font(.subheadline.weight(.semibold))
        }
    }

    private func use(_ image: UIImage) {
        photo = image
        photoData = BuddyService.prepare(image)
        run(imageData: photoData, text: nil)
    }

    private func run(imageData: Data?, text: String?) {
        estimating = true
        Task {
            defer { estimating = false }
            do {
                let result = try await BuddyService.estimate(imageData: imageData, description: text?.trimmingCharacters(in: .whitespacesAndNewlines))
                if result.dish_name == "No meal detected" {
                    error = "Buddy couldn't spot a meal. Try another photo."
                    return
                }
                withAnimation(.snappy) {
                    estimate = result
                    items = result.items.isEmpty
                        ? [EditableItem(name: result.dish_name, portion: "1 serving", calories: result.calories, protein: result.protein_g)]
                        : result.items.map { EditableItem(name: $0.name, portion: $0.portion, calories: $0.calories, protein: $0.protein_g) }
                }
            } catch {
                self.error = (error as? LocalizedError)?.errorDescription ?? "Couldn't estimate this meal."
            }
        }
    }

    private func save() {
        saving = true
        Task {
            defer { saving = false }
            do {
                try await BuddyService.saveMeal(dish: estimate?.dish_name ?? "Meal", items: items, photo: photoData)
                saved = true
                close()
                navigate("Nutrition")
            } catch {
                self.error = "Couldn't save this meal. Check your connection and try again."
            }
        }
    }

    private func reset() {
        withAnimation { estimate = nil; items = []; photo = nil; photoData = nil; description = "" }
    }

    private func close() {
        navigate("Main")
        dismiss()
    }
}

/// System camera for meal photos.
struct CameraPicker: UIViewControllerRepresentable {
    let onPick: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onPick(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
