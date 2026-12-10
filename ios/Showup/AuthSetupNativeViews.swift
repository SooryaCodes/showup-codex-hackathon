import SwiftUI
import Supabase

// MARK: - Welcome + sign in / create account

/// First screen for signed-out people: three plain promises and three clear choices.
struct AuthNativeView: View {
    let onSignedIn: (_ isNewAccount: Bool) -> Void

    @State private var mode: Mode?
    @State private var demoBusy = false
    @State private var error: String?

    enum Mode: String, Identifiable { case create, signIn; var id: String { rawValue } }

    var body: some View {
        ZStack {
            ShowupStyle.ink.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(spacing: 10) {
                        Image("ShowupMark").resizable().frame(width: 32, height: 32).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        Text("showup").font(ShowupType.title(22)).foregroundStyle(.white)
                    }
                    .padding(.top, 8)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Showup")
                    Image("hero")
                        .resizable().scaledToFill()
                        .frame(height: 260).frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Show up.\nEvery day.").font(ShowupType.title(42)).foregroundStyle(.white)
                        Text("A simple way to stay consistent with your workouts.").font(.body).foregroundStyle(.white.opacity(0.65))
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        point("camera.fill", "Check in daily", "One photo a day keeps your streak alive.")
                        point("figure.strengthtraining.functional", "Count reps with your camera", "Squats and push-ups, counted for you.")
                        point("person.2.fill", "Train with friends", "Join a crew, plan sessions and battle live.")
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    Button { mode = .create } label: {
                        Text("Create an account").font(.headline).frame(maxWidth: .infinity, minHeight: 54)
                            .background(.white, in: Capsule()).foregroundStyle(ShowupStyle.ink)
                    }.buttonStyle(.plain)
                    Button(action: tryDemo) {
                        Group { if demoBusy { ProgressView().tint(.white) } else { Text("Look around with a demo account") } }
                            .font(.headline).frame(maxWidth: .infinity, minHeight: 54)
                            .overlay(Capsule().stroke(.white.opacity(0.25))).foregroundStyle(.white)
                    }.buttonStyle(.plain).disabled(demoBusy)
                    Button("I already have an account") { mode = .signIn }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.8)).frame(minHeight: 44)
                }
                .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 6)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .background(ShowupStyle.ink)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(item: $mode) { mode in
            AuthFormSheet(mode: mode) { isNew in onSignedIn(isNew) }
                .preferredColorScheme(.light)
        }
        .alert("Showup", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(error ?? "") }
    }

    private func point(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.subheadline.weight(.semibold)).frame(width: 32, height: 32)
                .background(ShowupStyle.violet, in: Circle()).foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(.white)
                Text(detail).font(.subheadline).foregroundStyle(.white.opacity(0.6))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func tryDemo() {
        demoBusy = true
        Task {
            defer { demoBusy = false }
            do {
                _ = try await ShowupSupabaseService.signIn(email: "demo@showup.fit", password: "ShowupDemo2026")
                onSignedIn(false)
            } catch {
                self.error = "The demo account couldn't open. Check your connection and try again."
            }
        }
    }
}

struct AuthFormSheet: View {
    let mode: AuthNativeView.Mode
    let onDone: (_ isNewAccount: Bool) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?
    @State private var info: String?
    @FocusState private var field: Field?
    enum Field { case name, email, password }

    private var creating: Bool { mode == .create }
    private var valid: Bool {
        let parts = email.split(separator: "@")
        return parts.count == 2 && parts[1].contains(".") && password.count >= (creating ? 8 : 1) && (!creating || !name.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if creating {
                        TextField("Your name", text: $name)
                            .textContentType(.name)
                            .focused($field, equals: .name)
                            .submitLabel(.next)
                            .onSubmit { field = .email }
                    }
                    TextField("Email address", text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($field, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { field = .password }
                    SecureField(creating ? "Password (8+ characters)" : "Password", text: $password)
                        .textContentType(creating ? .newPassword : .password)
                        .focused($field, equals: .password)
                        .submitLabel(.go)
                        .onSubmit(submit)
                } footer: {
                    if let error { Text(error).foregroundStyle(.red) }
                    else if let info { Text(info) }
                    else if creating { Text("You can change your name and goals later in Profile.") }
                }

                Section {
                    Button(action: submit) {
                        HStack {
                            Spacer()
                            if busy { ProgressView() } else { Text(creating ? "Create account" : "Sign in").fontWeight(.semibold) }
                            Spacer()
                        }
                    }
                    .disabled(!valid || busy)
                    if !creating {
                        Button("Forgot password?", action: resetPassword).disabled(busy)
                    }
                }
            }
            .navigationTitle(creating ? "Create your account" : "Welcome back")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .onAppear { field = creating ? .name : .email }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(busy)
    }

    private func submit() {
        guard valid, !busy else { return }
        busy = true
        error = nil
        let cleanEmail = email.trimmingCharacters(in: .whitespaces).lowercased()
        Task {
            defer { busy = false }
            do {
                if creating {
                    let response = try await ShowupSupabaseService.signUp(email: cleanEmail, password: password)
                    guard let session = response.session else {
                        info = "Check your email to confirm your account, then sign in."
                        return
                    }
                    struct Update: Encodable { let display_name: String }
                    _ = try? await ShowupSupabaseService.client().from("profiles")
                        .update(Update(display_name: String(name.trimmingCharacters(in: .whitespaces).prefix(40))))
                        .eq("id", value: session.user.id).execute()
                    dismiss()
                    onDone(true)
                } else {
                    _ = try await ShowupSupabaseService.signIn(email: cleanEmail, password: password)
                    dismiss()
                    onDone(false)
                }
            } catch {
                self.error = friendly(error)
            }
        }
    }

    private func resetPassword() {
        let cleanEmail = email.trimmingCharacters(in: .whitespaces).lowercased()
        guard cleanEmail.contains("@") else { error = "Enter your email first."; return }
        busy = true
        Task {
            defer { busy = false }
            do {
                try await ShowupSupabaseService.client().auth.resetPasswordForEmail(cleanEmail, redirectTo: URL(string: "https://showup.zevora.io"))
                error = nil
                info = "We sent a reset link to \(cleanEmail)."
            } catch {
                self.error = "Couldn't send the reset email. Try again in a minute."
            }
        }
    }

    private func friendly(_ error: Error) -> String {
        let text = String(describing: error).lowercased()
        if text.contains("invalid login") || text.contains("invalid_credentials") || text.contains("invalid credentials") { return "That email and password don't match." }
        if text.contains("already registered") || text.contains("user_already_exists") || text.contains("already exists") { return "That email already has an account. Sign in instead." }
        if text.contains("weak") || text.contains("password should") { return "Pick a stronger password (8+ characters)." }
        if text.contains("rate") || text.contains("too many") { return "Too many tries. Wait a minute and try again." }
        if text.contains("network") || text.contains("offline") || text.contains("internet") { return "You seem to be offline. Check your connection." }
        return "Something went wrong. Try again."
    }
}

// MARK: - First-time setup

struct SetupNativeView: View {
    let onDone: () -> Void

    @State private var goal = "lose_fat"
    @State private var days = 4
    @State private var protein = 130
    @State private var proteinTouched = false
    @State private var saving = false
    @State private var error: String?

    private let goals: [(String, String, String, String)] = [
        ("lose_fat", "Lose fat", "Get leaner, keep strength", "flame"),
        ("build_muscle", "Build muscle", "Get bigger and stronger", "dumbbell"),
        ("get_fit", "Get fitter", "More energy and stamina", "heart"),
        ("stay_consistent", "Stay consistent", "Just keep showing up", "calendar"),
    ]

    private var planName: String { days <= 3 ? "Full body" : days == 4 ? "Upper/Lower" : "PPL" }
    private var planHint: String { days <= 3 ? "We'll plan full-body days for you." : days == 4 ? "We'll plan upper body / lower body days for you." : "We'll plan push, pull and leg days for you." }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Step 1 of 1").font(.footnote.weight(.semibold)).foregroundStyle(ShowupStyle.muted)
                    Text("What are you training for?").font(ShowupType.title(32))
                    Text("You can change all of this later in Profile.").font(.subheadline).foregroundStyle(ShowupStyle.muted)
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(goals, id: \.0) { item in
                        let on = goal == item.0
                        Button {
                            withAnimation(.snappy) { goal = item.0; if !proteinTouched { protein = suggested(for: item.0) } }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Image(systemName: item.3).font(.headline)
                                Text(item.1).font(.headline)
                                Text(item.2).font(.caption).foregroundStyle(on ? .white.opacity(0.7) : ShowupStyle.muted).multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
                            .padding(14)
                            .background(on ? ShowupStyle.ink : .white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(on ? .clear : ShowupStyle.line))
                            .foregroundStyle(on ? .white : ShowupStyle.ink)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .sensoryFeedback(.selection, trigger: goal)

                VStack(alignment: .leading, spacing: 10) {
                    Text("Workouts per week").font(.subheadline.weight(.semibold)).foregroundStyle(ShowupStyle.muted)
                    Picker("Workouts per week", selection: $days) {
                        ForEach(2...6, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Text(planHint).font(.footnote).foregroundStyle(ShowupStyle.muted)
                }

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Daily protein goal").font(.subheadline).foregroundStyle(ShowupStyle.muted)
                        Text("\(protein) g").font(ShowupType.title(32)).contentTransition(.numericText())
                        Text("Protein helps your muscles recover. We suggested this from your goal.").font(.caption).foregroundStyle(ShowupStyle.muted)
                    }
                    Spacer()
                    Stepper("Daily protein goal", value: Binding(get: { protein }, set: { protein = $0; proteinTouched = true }), in: 60...250, step: 10)
                        .labelsHidden()
                }
                .padding(16)
                .background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
            .padding(24)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(Color.white)
        .safeAreaInset(edge: .bottom) {
            Button(action: save) {
                Group { if saving { ProgressView().tint(.white) } else { Text("Continue") } }
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 56)
                    .background(ShowupStyle.ink, in: Capsule()).foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .disabled(saving)
            .padding(.horizontal, 24).padding(.vertical, 10)
            .background(.bar)
        }
        .alert("Setup", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(error ?? "") }
    }

    private func suggested(for goal: String) -> Int {
        switch goal {
        case "build_muscle": 150
        case "lose_fat": 130
        case "get_fit": 110
        default: 100
        }
    }

    private func save() {
        saving = true
        Task {
            defer { saving = false }
            do {
                let client = try ShowupSupabaseService.client()
                guard let user = client.auth.currentSession?.user else { throw RoyaleError.generic("Sign in first.") }
                struct Update: Encodable { let goal: String; let days_per_week: Int; let protein_target_g: Int; let split: String; let onboarded_at: String }
                try await client.from("profiles")
                    .update(Update(goal: goal, days_per_week: days, protein_target_g: protein, split: planName, onboarded_at: ISO8601DateFormatter().string(from: .now)))
                    .eq("id", value: user.id).execute()
                onDone()
            } catch {
                self.error = "Couldn't save your plan. Check your connection and try again."
            }
        }
    }
}
