import SwiftUI

/// Route factory for the onboarding and daily check-in screens.
/// The containing app owns the route value and passes navigation through `navigate`.
struct OnboardingCheckinScreenView: View {
    let screen: String
    let navigate: (String) -> Void
    let toast: (String) -> Void
    let onAuth: (([String: String]) -> Void)?
    let onSaveSetup: (([String: String]) async throws -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var goal = "Cut"
    @State private var plan = ["Push", "Pull", "Legs", "MMA", "MMA", "Run", "MMA"]
    @State private var protein = 130
    @State private var inviteCode = "GYMBROS-24"
    @State private var reps = 7
    @State private var cardStyle = "Poster"
    @State private var cameraStyle = "Poster"
    @State private var cameraSide = "1×"
    @State private var timerOn = true
    @State private var notice: String?
    @State private var authOpen = false
    @State private var authMethod = "phone"
    @State private var authValue = ""
    @State private var authPassword = ""
    @State private var authIsCreatingAccount = false
    @State private var authError = ""
    @State private var checkInOpen = false
    @State private var checkInMood = 4
    @State private var checkInEnergy = 4
    @State private var checkInNote = "Push day · 10 reps verified"
    @State private var checkInSaving = false
    @State private var checkInError = ""
    @State private var isSavingSetup = false
    @State private var dailyQuote: ShowupDailyQuote?
    @State private var quoteFailed = false

    init(
        screen: String,
        navigate: @escaping (String) -> Void,
        toast: @escaping (String) -> Void = { _ in },
        onAuth: (([String: String]) -> Void)? = nil,
        onSaveSetup: (([String: String]) async throws -> Void)? = nil
    ) {
        self.screen = screen
        self.navigate = navigate
        self.toast = toast
        self.onAuth = onAuth
        self.onSaveSetup = onSaveSetup
    }

    var body: some View {
        ZStack {
            background.ignoresSafeArea()
            Group {
                switch screen {
                case "Onboarding": onboarding
                case "SignIn": signIn
                case "Setup": setup
                case "Calibrate": calibrate
                case "JoinCrew": joinCrew
                case "Main": today
                case "Camera": camera
                case "RepVerify": repVerify
                case "DayCard": dayCard
                case "Posted": posted
                case "Notifications": notifications
                default: onboarding
                }
            }
            .id(screen)
            .transition(reduceMotion ? .identity : .opacity.combined(with: .move(edge: .trailing)))
        }
        .preferredColorScheme(.light)
        .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: screen)
        .alert("Showup", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("OK", role: .cancel) { notice = nil }
        } message: { Text(notice ?? "") }
        .sheet(isPresented: $authOpen) { authSheet }
        .sheet(isPresented: $checkInOpen) { checkInSheet }
    }

    private var background: Color {
        ["Onboarding", "SignIn", "Camera", "RepVerify", "DayCard"].contains(screen) ? ShowupStyle.ink : .white
    }

    private func showNotice(_ message: String) {
        notice = message
        toast(message)
    }

    private func submitAuth() {
        let value = authValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if authMethod == "email" {
            let parts = value.split(separator: "@")
            guard parts.count == 2, parts[1].contains("."), !value.contains(" ") else {
                authError = "Enter a valid email address."
                return
            }
            guard !authPassword.isEmpty else { authError = "Enter your password."; return }
            if authIsCreatingAccount && authPassword.count < 8 { authError = "Use at least 8 characters for your password."; return }
            authError = ""
            guard let onAuth else { showNotice("Authentication is not connected yet. Your details were not sent."); authOpen = false; return }
            onAuth(["provider": "email", "email": value, "password": authPassword, "intent": authIsCreatingAccount ? "signup" : "signin"])
            authOpen = false
            return
        }
        let digits = value.filter(\.isNumber)
        guard (8...15).contains(digits.count) else {
            authError = "Enter a phone number with 8–15 digits."
            return
        }
        authError = ""
        guard let onAuth else { showNotice("Authentication is not connected yet. Your details were not sent."); authOpen = false; return }
        onAuth(["provider": "phone", "phone": value])
        authOpen = false
    }

    private var authSheet: some View {
        NavigationStack {
            Form {
                Section("Sign in") {
                    TextField(authMethod == "email" ? "Email address" : "Phone number", text: $authValue)
                        .keyboardType(authMethod == "email" ? .emailAddress : .phonePad)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityLabel(authMethod == "email" ? "Email address" : "Phone number")
                    if authMethod == "email" {
                        SecureField("Password", text: $authPassword)
                            .textContentType(authIsCreatingAccount ? .newPassword : .password)
                        Toggle("Create a new account", isOn: $authIsCreatingAccount)
                    }
                    if !authError.isEmpty { Text(authError).font(.footnote).foregroundStyle(.red).accessibilityAddTraits(.updatesFrequently) }
                    Button("Continue securely", action: submitAuth).fontWeight(.semibold)
                    Button(authMethod == "email" ? "Use phone instead" : "Use email instead") { authMethod = authMethod == "email" ? "phone" : "email"; authValue = ""; authPassword = ""; authError = "" }
                }
                Section {
                    Text("Your sign-in details are sent only through the authentication handler connected by the app.")
                        .font(.footnote).foregroundStyle(ShowupStyle.muted)
                }
            }
            .navigationTitle("Continue with \(authMethod)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Close") { authOpen = false } } }
        }
        .presentationDetents([.medium])
    }

    // MARK: Welcome and account

    private var onboarding: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { Text("showup").font(ShowupType.title(20)).tracking(-0.6); Spacer(); Button("Skip") { navigate("Main") }.font(ShowupType.body(15)).foregroundStyle(Color(hex: 0x9A9A9A)) }
                .frame(height: 44)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    ZStack(alignment: .bottomLeading) {
                        Image("hero").resizable().scaledToFill().frame(height: 324).clipped().clipShape(RoundedRectangle(cornerRadius: 26))
                        Image("icon_flame").resizable().scaledToFit().frame(width: 84, height: 90).offset(x: -10, y: 26)
                    }
                    .padding(8).frame(height: 340).background(.white, in: RoundedRectangle(cornerRadius: 32)).padding(.top, 18)
                    Text("Show up.\nEvery day.")
                        .font(ShowupType.title(44)).tracking(-1.6).lineSpacing(-3).fixedSize(horizontal: false, vertical: true).padding(.top, 36)
                    Text("Snap a check-in, log meals from a photo, and keep your crew honest. Your buddy handles the rest.")
                        .font(ShowupType.body(15)).foregroundStyle(Color(hex: 0x9A9A9A)).lineSpacing(4).padding(.top, 12)
                    HStack(spacing: 6) { Capsule().fill(.white).frame(width: 22, height: 6); Circle().fill(Color(hex: 0x3A3A3A)).frame(width: 6, height: 6); Circle().fill(Color(hex: 0x3A3A3A)).frame(width: 6, height: 6) }
                        .padding(.top, 22).accessibilityLabel("Welcome, screen 1 of 3")
                }.padding(.bottom, 16)
            }
            VStack(spacing: 4) {
                FlowButton("Get started", light: true) { navigate("SignIn") }
                Button("I have an account") { navigate("SignIn") }.font(ShowupType.body(15, weight: .medium)).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 48)
            }.padding(.top, 8)
        }
        .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 8).foregroundStyle(.white)
    }

    private var signIn: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { FlowIconButton("Back", symbol: "chevron.left", dark: true) { navigate("Onboarding") }; Spacer(); Text("showup").font(ShowupType.title(20)).tracking(-0.6); Spacer(); Color.clear.frame(width: 44, height: 44) }
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    Image("crew").resizable().scaledToFill().frame(height: 284).clipped().clipShape(RoundedRectangle(cornerRadius: 26)).padding(8).frame(height: 300).background(.white, in: RoundedRectangle(cornerRadius: 32)).padding(.top, 18)
                    Text("Your crew is\nwaiting.").font(ShowupType.title(38)).tracking(-1.3).lineSpacing(-2).fixedSize(horizontal: false, vertical: true).padding(.top, 32)
                    Text("Sign in to save your streak, Day Cards and battle results.").font(ShowupType.body(15)).foregroundStyle(Color(hex: 0x9A9A9A)).lineSpacing(4).padding(.top, 12)
                }.padding(.bottom, 16)
            }
            Spacer(minLength: 8)
            VStack(spacing: 10) {
                FlowButton("Continue with Apple", light: true, symbol: "apple.logo") { signInWith(provider: "apple") }
                FlowButton("Continue with email", outline: true, symbol: "envelope") { openAuth("email") }
                FlowButton("Continue with phone", outline: true, symbol: "iphone") { openAuth("phone") }
                FlowButton("Try the demo", outline: true, symbol: "sparkles") {
                    guard let onAuth else { showNotice("Authentication is not connected yet."); return }
                    onAuth(["provider": "email", "email": "demo@showup.fit", "password": "ShowupDemo2026", "intent": "signin"])
                }
                Text("By continuing you agree to the Terms and Privacy Policy.").font(ShowupType.body(11)).foregroundStyle(Color(hex: 0x8A8A8A)).frame(maxWidth: .infinity).multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 8).foregroundStyle(.white)
    }

    private func signInWith(provider: String) {
        guard let onAuth else { showNotice("Authentication is not connected yet. Your details were not sent."); return }
        onAuth(["provider": provider])
    }

    private func openAuth(_ method: String) {
        authMethod = method
        authValue = ""
        authPassword = ""
        authIsCreatingAccount = false
        authError = ""
        authOpen = true
    }

    private func saveCheckInAndPost() {
        guard !checkInSaving else { return }
        checkInSaving = true
        checkInError = ""
        Task {
            do {
                let synced = try await ShowupDataService.upsertWorkoutCheckIn(
                    mood: checkInMood,
                    energy: checkInEnergy,
                    note: checkInNote
                )
                await MainActor.run {
                    checkInSaving = false
                    checkInOpen = false
                    showNotice(synced ? "Workout check-in synced" : "Demo check-in · sign in to sync")
                    navigate("Posted")
                }
            } catch {
                await MainActor.run {
                    checkInSaving = false
                    checkInError = error.localizedDescription
                }
            }
        }
    }

    private var checkInSheet: some View {
        NavigationStack {
            Form {
                Section("Mood") {
                    Picker("How are you feeling?", selection: $checkInMood) {
                        Text("1 · Rough").tag(1)
                        Text("2 · Low").tag(2)
                        Text("3 · Okay").tag(3)
                        Text("4 · Good").tag(4)
                        Text("5 · Great").tag(5)
                    }
                }
                Section("Energy") {
                    Picker("How is your energy?", selection: $checkInEnergy) {
                        Text("1 · Drained").tag(1)
                        Text("2 · Low").tag(2)
                        Text("3 · Steady").tag(3)
                        Text("4 · Strong").tag(4)
                        Text("5 · Full")
                            .tag(5)
                    }
                }
                Section("A note for today") {
                    TextField("How did the session feel?", text: $checkInNote, axis: .vertical)
                        .lineLimit(2...4)
                }
                if !checkInError.isEmpty {
                    Section { Text(checkInError).foregroundStyle(.red) }
                }
                Section {
                    Button(action: saveCheckInAndPost) {
                        HStack {
                            Spacer()
                            if checkInSaving { ProgressView().padding(.trailing, 6) }
                            Text(checkInSaving ? "Saving check-in…" : "Save and post")
                                .fontWeight(.semibold)
                            Spacer()
                        }
                    }
                    .disabled(checkInSaving)
                }
            }
            .navigationTitle("Daily check-in")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") { checkInOpen = false }
                        .disabled(checkInSaving)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    // MARK: Week plan and camera setup

    private var setup: some View {
        flowPage(bottom: { FlowButton(isSavingSetup ? "Saving your plan…" : "Continue") { saveSetupAndContinue() } }) {
            stepHeader(2, back: "SignIn")
            FlowHeading(title: "Set up your week", detail: "Your crew sees your plan, so they know when to drag you to the gym.")
            VStack(alignment: .leading, spacing: 10) {
                FlowSectionLabel("Goal")
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 7) { ForEach(["Cut", "Build", "Stay consistent"], id: \.self) { item in FlowChip(item, selected: goal == item) { withAnimation(.snappy(duration: 0.22)) { goal = item } } } }
                    FlowChip("Fight fit", selected: goal == "Fight fit") { withAnimation(.snappy(duration: 0.22)) { goal = "Fight fit" } }
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack { FlowSectionLabel("Weekly split"); Spacer(); Text("Tap a day to change it").font(ShowupType.body(11)).foregroundStyle(ShowupStyle.muted) }
                HStack(spacing: 5) {
                    ForEach(Array(plan.enumerated()), id: \.offset) { index, activity in
                        Button { cycleDay(index) } label: {
                            VStack(spacing: 0) { Text(["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"][index]).font(ShowupType.body(10)).foregroundStyle(activity == "Rest" ? ShowupStyle.muted : .white.opacity(0.7)); Spacer(minLength: 0); Circle().fill(activityColor(activity)).frame(width: 6, height: 6); Spacer(minLength: 0); Text(activity).font(ShowupType.body(9, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75) }
                                .frame(maxWidth: .infinity).frame(height: 84).padding(.vertical, 9).background(activity == "Rest" ? ShowupStyle.surface : ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 16)).foregroundStyle(activity == "Rest" ? ShowupStyle.muted : .white)
                        }.buttonStyle(.plain).accessibilityLabel("\(["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][index]): \(activity). Tap to change")
                    }
                }
            }
            HStack { VStack(alignment: .leading, spacing: 2) { Text("Daily protein target").font(ShowupType.body(12)).foregroundStyle(ShowupStyle.muted); Text("\(protein) g").font(ShowupType.title(28)).contentTransition(.numericText()) }; Spacer(); HStack(spacing: 8) { FlowIconButton("Less protein", symbol: "minus") { protein = max(60, protein - 5) }; FlowIconButton("More protein", symbol: "plus", dark: true) { protein = min(250, protein + 5) } } }
                .padding(14).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 20))
        }
    }

    private func saveSetupAndContinue() {
        guard !isSavingSetup else { return }
        isSavingSetup = true
        let split = plan.joined(separator: " · ")
        let values = [
            "goal": goal,
            "split": split,
            "days_per_week": String(plan.filter { $0 != "Rest" }.count),
            "protein_target_g": String(protein)
        ]
        Task {
            do {
                try await onSaveSetup?(values)
                await MainActor.run {
                    isSavingSetup = false
                    navigate("Calibrate")
                }
            } catch {
                await MainActor.run {
                    isSavingSetup = false
                    showNotice("Could not save your plan · \(error.localizedDescription)")
                }
            }
        }
    }

    private func cycleDay(_ index: Int) {
        let kinds = ["Push", "Pull", "Legs", "MMA", "Run", "Rest"]
        let current = kinds.firstIndex(of: plan[index]) ?? 0
        withAnimation(.snappy(duration: 0.2)) { plan[index] = kinds[(current + 1) % kinds.count] }
    }

    private func activityColor(_ activity: String) -> Color {
        switch activity { case "MMA": Color(hex: 0xD36BFF); case "Run": Color(hex: 0x5EA8FF); case "Rest": Color(hex: 0xBDBDBD); default: ShowupStyle.violet }
    }

    private var calibrate: some View {
        flowPage(bottom: { FlowButton("Looks good") { navigate("JoinCrew") } }) {
            stepHeader(3, back: "Setup")
            FlowHeading(title: "Find your frame", detail: "Prop your phone up and step back until your whole body shows.")
            ZStack(alignment: .topLeading) {
                Color(hex: 0x161616)
                Image("athlete_cutout").resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                PoseFigureView().padding(.horizontal, 35).padding(.vertical, 12)
                HStack(spacing: 6) { Circle().fill(ShowupStyle.violet).frame(width: 8, height: 8); Text("17 joints tracked").font(ShowupType.body(11, weight: .semibold)) }.padding(.horizontal, 12).frame(height: 30).background(.white.opacity(0.14), in: Capsule()).padding(14)
            }
            .frame(height: 300).clipShape(RoundedRectangle(cornerRadius: 28)).accessibilityLabel("Example framing with 17 body joints tracked")
            VStack(spacing: 0) { checkRow("Full body in frame", state: "Done", done: true); checkRow("Good light", state: "Done", done: true); checkRow("Phone at hip height", state: "Checking…", done: false) }
                .padding(.horizontal, 16).padding(.vertical, 4).overlay(RoundedRectangle(cornerRadius: 20).stroke(ShowupStyle.line))
            HStack(alignment: .top, spacing: 8) { Image(systemName: "lock.fill").font(.system(size: 13)); Text("Reps are counted on your phone. Video never leaves it.").font(ShowupType.body(12)).lineSpacing(3) }.foregroundStyle(ShowupStyle.muted)
        }
    }

    private func checkRow(_ title: String, state: String, done: Bool) -> some View {
        HStack { Text(title).font(ShowupType.body(14)); Spacer(); Text(state).font(ShowupType.body(12, weight: .semibold)).foregroundStyle(done ? ShowupStyle.ink : ShowupStyle.violet) }
            .frame(height: 44).overlay(alignment: .bottom) { Rectangle().fill(ShowupStyle.line).frame(height: title == "Phone at hip height" ? 0 : 1) }
    }

    private var joinCrew: some View {
        flowPage(bottom: { FlowButton("Join Gym Bros and finish") { if inviteCode.trimmingCharacters(in: .whitespaces).count < 4 { showNotice("Enter a valid invite code to continue.") } else { navigate("Main") } } }) {
            stepHeader(4, back: "Calibrate")
            FlowHeading(title: "Join your crew", detail: "Streaks are easier when someone's watching. Join with a code from a friend.")
            VStack(alignment: .leading, spacing: 8) {
                FlowSectionLabel("Invite code")
                HStack(spacing: 8) {
                    TextField("Invite code", text: $inviteCode).textInputAutocapitalization(.characters).autocorrectionDisabled().font(ShowupType.title(18)).tracking(1).accessibilityLabel("Invite code")
                    FlowIconButton("Scan QR code", symbol: "viewfinder") { showNotice("QR scanning is ready to connect to the camera flow.") }.background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 14))
                }.padding(.leading, 18).padding(.trailing, 5).frame(height: 56).overlay(RoundedRectangle(cornerRadius: 18).stroke(ShowupStyle.ink, lineWidth: 1.5))
            }
            VStack(alignment: .leading, spacing: 14) {
                HStack { VStack(alignment: .leading, spacing: 2) { Text("Rahul invited you to").font(ShowupType.body(11)).foregroundStyle(Color(hex: 0x9A9A9A)); Text("Gym Bros").font(ShowupType.title(24)) }; Spacer(); HStack(spacing: 5) { Circle().fill(ShowupStyle.violet).frame(width: 7, height: 7); Text("Battle tonight").font(ShowupType.body(10, weight: .semibold)) }.padding(.horizontal, 10).padding(.vertical, 7).background(.white.opacity(0.12), in: Capsule()) }
                HStack { HStack(spacing: -8) { crewAvatar("R", .white, ShowupStyle.ink); crewAvatar("A", ShowupStyle.violet, .white); crewAvatar("N", Color(hex: 0x2A2A2A), .white); crewAvatar("K", Color(hex: 0x2A2A2A), .white) }; Spacer(minLength: 8); Text("4 members · 41-day best streak").font(ShowupType.body(10)).foregroundStyle(Color(hex: 0xC9C9C9)).multilineTextAlignment(.trailing) }
                HStack(alignment: .top) { crewStat("5×", "a week"); crewStat("6:30", "usual time"); crewStat("12", "battles won") }.padding(.top, 12).overlay(alignment: .top) { Rectangle().fill(Color(hex: 0x262626)).frame(height: 1) }
            }.padding(18).background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 24)).foregroundStyle(.white)
            HStack(spacing: 10) {
                FlowButton("Create a crew", outline: true, symbol: "plus") { navigate("Crew") }
                FlowButton("Share invite link", outline: true, symbol: "link") { showNotice("Invite code copied: \(inviteCode)") }
            }
        }
    }

    private func crewAvatar(_ initial: String, _ fill: Color, _ ink: Color) -> some View {
        Text(initial).font(ShowupType.body(12, weight: .semibold)).frame(width: 38, height: 38).background(fill, in: Circle()).foregroundStyle(ink).overlay(Circle().stroke(ShowupStyle.ink, lineWidth: 2))
    }

    private func crewStat(_ value: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(value).font(ShowupType.title(20)); Text(title).font(ShowupType.body(11)).foregroundStyle(Color(hex: 0x9A9A9A)) }.frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Today and notifications

    private var today: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Text("S").font(ShowupType.body(16, weight: .semibold)).frame(width: 44, height: 44).background(ShowupStyle.ink, in: Circle()).foregroundStyle(.white)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))).font(ShowupType.body(12)).foregroundStyle(ShowupStyle.muted)
                        Text("Good \(greetingPeriod), Soorya").font(ShowupType.title(18))
                    }
                    Spacer(minLength: 4); FlowIconButton("Notifications", symbol: "bell.fill") { navigate("Notifications") }.background(ShowupStyle.surface, in: Circle())
                }
                .padding(.top, 8)

                VStack(alignment: .leading, spacing: 10) {
                    ZStack(alignment: .topTrailing) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Current streak").font(ShowupType.body(12)).foregroundStyle(Color(hex: 0x9A9A9A))
                            HStack(alignment: .firstTextBaseline, spacing: 1) { Text("23").font(ShowupType.title(62)); Text(" days").font(ShowupType.body(18, weight: .medium)).foregroundStyle(Color(hex: 0x9A9A9A)) }
                        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        Image("icon_flame").resizable().scaledToFit().frame(width: 108, height: 116).accessibilityHidden(true)
                    }
                    .frame(height: 78)
                    HStack { ForEach(Array(["M", "T", "W", "T", "F", "S", "S"].enumerated()), id: \.offset) { index, day in VStack(spacing: 6) { Text(day).font(ShowupType.body(10)).foregroundStyle(Color(hex: 0x8E8E8E)); Circle().fill(index < 3 ? .white : index == 3 ? ShowupStyle.violet : Color(hex: 0x3A3A3A)).frame(width: 8, height: 8) }.frame(maxWidth: .infinity) } }
                    Button { navigate("Camera") } label: { HStack(spacing: 12) { Image(systemName: "camera").font(.system(size: 17, weight: .medium)).frame(width: 48, height: 48).background(.white, in: Circle()).foregroundStyle(ShowupStyle.ink); Text("Slide to check in · Push day").font(ShowupType.body(13, weight: .medium)); Spacer(minLength: 0); Text("›››").foregroundStyle(Color(hex: 0x5A5A5A)) }.padding(5).frame(maxWidth: .infinity, minHeight: 58).background(Color(hex: 0x1C1C1C), in: Capsule()) }.buttonStyle(.plain).foregroundStyle(.white)
                }.padding(18).frame(maxWidth: .infinity, alignment: .leading).background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 30)).foregroundStyle(.white)
                HStack { Text("Today").font(ShowupType.title(20)); Spacer(); Button("See journey") { navigate("Progress") }.font(ShowupType.body(12, weight: .medium)).foregroundStyle(ShowupStyle.muted) }
                HStack(spacing: 12) {
                    todayMetric("Protein", note: "46 g left", value: "84", suffix: " / 130 g", progress: 0.65, accent: true, destination: "Nutrition")
                    todayMetric("This week", note: "Goal 6", value: "4", suffix: " sessions", progress: 4.0 / 6, accent: false, destination: "Progress")
                }
                Button { navigate("RoyaleHub") } label: { HStack(spacing: 12) { Image(systemName: "bolt.fill").font(.system(size: 18)).frame(width: 44, height: 44).background(ShowupStyle.ink, in: Circle()).foregroundStyle(.white); VStack(alignment: .leading, spacing: 3) { HStack(spacing: 5) { Text("Rep Royale · today"); Circle().fill(ShowupStyle.violet).frame(width: 6, height: 6); Text("4h left") }.font(ShowupType.body(10)).foregroundStyle(ShowupStyle.muted); Text("60s squats · crew best 51").font(ShowupType.body(13, weight: .semibold)) }; Spacer(minLength: 2); Text("Battle").font(ShowupType.body(11, weight: .semibold)).padding(.horizontal, 14).frame(height: 36).background(ShowupStyle.ink, in: Capsule()).foregroundStyle(.white) }.padding(12).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 24)) }.buttonStyle(.plain)
                Button { navigate("Crew") } label: { HStack(spacing: 12) { Image("crew").resizable().scaledToFill().frame(width: 56, height: 48).clipped().clipShape(RoundedRectangle(cornerRadius: 16)); VStack(alignment: .leading, spacing: 2) { Text("Gym Bros · 6:30 PM").font(ShowupType.body(13, weight: .semibold)); Text("Rahul and Ameen are in").font(ShowupType.body(11)).foregroundStyle(ShowupStyle.muted) }; Spacer(minLength: 3); Label("3 in", systemImage: "circle.fill").font(ShowupType.body(11)).labelStyle(.titleAndIcon).foregroundStyle(Color(hex: 0x5EA8FF)) }.padding(8).padding(.trailing, 8).overlay(RoundedRectangle(cornerRadius: 24).stroke(ShowupStyle.line)) }.buttonStyle(.plain)
                dailyQuoteCard
            }
            .padding(.horizontal, 20).padding(.top, 2).padding(.bottom, 18)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { FlowTabBar(active: 0, navigate: navigate).padding(.bottom, 5).padding(.horizontal, 20).background(LinearGradient(colors: [.white.opacity(0), .white], startPoint: .top, endPoint: .bottom)) }
        .task {
            do {
                dailyQuote = try await ShowupDataService.fetchDailyQuote()
                quoteFailed = dailyQuote == nil
            } catch { quoteFailed = true }
        }
        .background(.white)
        .accessibilityIdentifier("Showup.Today")
    }

    private var greetingPeriod: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: "morning"
        case 12..<17: "afternoon"
        default: "evening"
        }
    }

    private var dailyQuoteCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("TODAY'S NOTE").font(ShowupType.body(10, weight: .semibold)).tracking(1).foregroundStyle(ShowupStyle.muted)
            if let dailyQuote {
                Text("“\(dailyQuote.quote)”").font(ShowupType.title(16)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                if let author = dailyQuote.author, !author.isEmpty { Text(author).font(ShowupType.body(11)).foregroundStyle(ShowupStyle.muted) }
            } else {
                Text(quoteFailed ? "Show up for the next rep. The rest follows." : "Finding today's quote…").font(ShowupType.title(16)).lineSpacing(2)
                Text(quoteFailed ? "Showup" : "Daily quote").font(ShowupType.body(11)).foregroundStyle(ShowupStyle.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(16).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 22))
    }

    private func todayMetric(_ title: String, note: String, value: String, suffix: String, progress: Double, accent: Bool, destination: String) -> some View {
        Button { navigate(destination) } label: { VStack(alignment: .leading, spacing: 10) {
            HStack { Text(title); Spacer(minLength: 1); Text(note).font(.system(size: 10)) }.font(ShowupType.body(11)).foregroundStyle(ShowupStyle.muted)
            HStack(alignment: .firstTextBaseline, spacing: 0) { Text(value).font(ShowupType.title(28)); Text(suffix).font(ShowupType.body(11, weight: .medium)).foregroundStyle(ShowupStyle.muted) }.lineLimit(1).minimumScaleFactor(0.75)
            GeometryReader { geo in ZStack(alignment: .leading) { Capsule().fill(Color(hex: 0xE2E2DF)); Capsule().fill(accent ? ShowupStyle.violet : ShowupStyle.ink).frame(width: geo.size.width * progress) } }.frame(height: 6)
        }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 24)) }.buttonStyle(.plain)
    }

    private var notifications: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                HStack { FlowIconButton("Back", symbol: "chevron.left") { navigate("Main") }; Spacer(); VStack(spacing: 1) { Text("Notifications").font(ShowupType.body(16, weight: .semibold)); Text("4 new").font(ShowupType.body(11)).foregroundStyle(ShowupStyle.muted) }; Spacer(); FlowIconButton("Notification settings", symbol: "gearshape") { navigate("Settings") } }
                Text("Today").font(ShowupType.body(12, weight: .semibold)).foregroundStyle(ShowupStyle.muted).padding(.top, 4)
                notificationRow("Rahul challenged you", detail: "Squats · 60 seconds · now", symbol: "bolt", time: "Accept", unread: true) { navigate("Lobby") }
                notificationRow("Ameen checked in", detail: "Pull day · Day 41", symbol: "camera", time: "6:12 PM", unread: true) { showNotice("Ameen's check-in is ready to view.") }
                notificationRow("100 push-ups this week", detail: "Crew at 64 / 100 · you did 18", symbol: "flag", time: "5:30 PM", unread: true) { showNotice("Your crew challenge is at 64 of 100 reps.") }
                notificationRow("Buddy", detail: "14 g protein left. Paneer roll after push?", symbol: "sparkles", time: "4:00 PM", unread: true) { showNotice("Buddy's meal suggestion is ready.") }
                Text("Earlier").font(ShowupType.body(12, weight: .semibold)).foregroundStyle(ShowupStyle.muted).padding(.top, 6)
                notificationRow("Nikhil and 5 others reacted", detail: "Your Day 22 card", symbol: "heart", time: "Yesterday") { showNotice("Your crew reacted to your Day 22 card.") }
                notificationRow("You won vs Rahul", detail: "51 to 46 squats · form 94%", symbol: "bolt", time: "Tue") { navigate("Lobby") }
                notificationRow("New challenge from Gym Bros", detail: "7-day plank streak starts Monday", symbol: "flag", time: "Mon") { showNotice("The plank streak starts Monday.") }
            }.padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 24)
        }.background(.white)
    }

    private func notificationRow(_ title: String, detail: String, symbol: String, time: String, unread: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.system(size: 16, weight: .regular)).frame(width: 40, height: 40).background(ShowupStyle.surface, in: Circle()).overlay(alignment: .topTrailing) { if unread { Circle().fill(ShowupStyle.violet).frame(width: 9, height: 9).overlay(Circle().stroke(.white, lineWidth: 2)) } }
                VStack(alignment: .leading, spacing: 2) { Text(title).font(ShowupType.body(13, weight: .medium)).lineLimit(1); Text(detail).font(ShowupType.body(11)).foregroundStyle(ShowupStyle.muted).lineLimit(2).multilineTextAlignment(.leading) }
                Spacer(minLength: 2)
                if time == "Accept" { Text(time).font(ShowupType.body(11, weight: .semibold)).padding(.horizontal, 13).frame(height: 34).background(ShowupStyle.ink, in: Capsule()).foregroundStyle(.white) }
                else { Text(time).font(ShowupType.body(10)).foregroundStyle(ShowupStyle.muted).fixedSize() }
            }.padding(.vertical, 9).overlay(alignment: .bottom) { Rectangle().fill(ShowupStyle.line).frame(height: 1) }
        }.buttonStyle(.plain).accessibilityHint("Open notification")
    }

    // MARK: Camera and rep count

    private var camera: some View {
        VStack(spacing: 14) {
            FlowHeader(title: "Day 24 check-in", detail: "Push day · 6:42 PM", back: "Main", dark: true, navigate: navigate, trailing: { FlowIconButton("Flip camera", symbol: "arrow.triangle.2.circlepath", dark: true) { cameraSide = cameraSide == "1×" ? "0.5×" : "1×" } })
            ZStack(alignment: .topLeading) {
                (cameraStyle == "Sprint" ? Color(hex: 0x5B3BFF) : cameraStyle == "Night" ? ShowupStyle.dark : cameraStyle == "Clean" ? ShowupStyle.surface : Color(hex: 0xD36BFF))
                if cameraStyle == "Poster" { Image("bg_pink").resizable().scaledToFill().opacity(0.65) }
                if cameraStyle == "Sprint" { Image("bg_violet").resizable().scaledToFill().opacity(0.72) }
                Image("athlete_cutout").resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                RoundedRectangle(cornerRadius: 140).stroke(style: StrokeStyle(lineWidth: 1.5, dash: [5, 5])).foregroundStyle(.black.opacity(0.35)).padding(.horizontal, 50).padding(.top, 40).padding(.bottom, 24)
                HStack(spacing: 6) { Circle().fill(ShowupStyle.violet).frame(width: 8, height: 8); Text("Body in frame") }.font(ShowupType.body(11, weight: .semibold)).padding(.horizontal, 12).frame(height: 30).background(.black.opacity(0.82), in: Capsule()).padding(14)
                Text("0.5×   \(cameraSide)").font(ShowupType.body(11, weight: .semibold)).padding(.horizontal, 12).frame(height: 30).background(.black.opacity(0.82), in: Capsule()).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(14)
                HStack(alignment: .top, spacing: 8) { Image(systemName: "checkmark.shield"); Text("Your photo is never edited. Only the background behind you changes.") }.font(ShowupType.body(11)).padding(11).background(.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 16)).frame(maxHeight: .infinity, alignment: .bottom).padding(14)
            }
            .frame(height: 430).clipShape(RoundedRectangle(cornerRadius: 32)).accessibilityLabel("Example check-in camera preview")
            HStack(spacing: 8) { ForEach(["Poster", "Sprint", "Clean", "Night"], id: \.self) { item in FlowChip(item, selected: cameraStyle == item, dark: true) { cameraStyle = item } } }.frame(maxWidth: .infinity)
            HStack { Image("flex").resizable().scaledToFill().frame(width: 52, height: 52).clipShape(RoundedRectangle(cornerRadius: 16)); Spacer(); Button { showNotice("Camera preview is a demo. Tap a counted rep on the next screen."); navigate("RepVerify") } label: { Circle().stroke(.white, lineWidth: 4).frame(width: 82, height: 82).overlay(Circle().fill(.white).frame(width: 64, height: 64)) }.accessibilityLabel("Take photo"); Spacer(); FlowIconButton(timerOn ? "Turn timer off" : "Turn timer on", symbol: "timer", dark: true) { timerOn.toggle() } }
                .padding(.horizontal, 22)
            Text("Mirror selfie or front camera · \(timerOn ? "3 s timer" : "timer off")").font(ShowupType.body(11)).foregroundStyle(Color(hex: 0xA9A3B5)).frame(maxWidth: .infinity)
        }.padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 12).foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(ShowupStyle.ink)
    }

    private var repVerify: some View {
        VStack(spacing: 14) {
            FlowHeader(title: "Earn your check-in", detail: "10 squats to unlock Day 24", back: "Camera", dark: true, navigate: navigate)
            Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.72)) { reps = reps >= 10 ? 7 : reps + 1 } } label: {
                ZStack(alignment: .topLeading) {
                    Color(hex: 0x1A1A1A)
                    Image("athlete_cutout").resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    PoseFigureView().padding(.horizontal, 30).padding(.vertical, 8)
                    HStack(spacing: 6) { Circle().fill(ShowupStyle.violet).frame(width: 8, height: 8); Text(reps >= 10 ? "Set complete" : reps.isMultiple(of: 2) ? "Down · go lower" : "Up · rep \(reps) counted") }.font(ShowupType.body(10, weight: .semibold)).padding(.horizontal, 12).frame(height: 30).background(.black.opacity(0.82), in: Capsule()).padding(14)
                    ZStack { Circle().stroke(Color(hex: 0x2E2E2E), lineWidth: 6); Circle().trim(from: 0, to: CGFloat(reps) / 10).stroke(ShowupStyle.violet, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90)); VStack(spacing: 1) { Text("\(reps)").font(ShowupType.title(28)); Text("of 10").font(ShowupType.body(10)).foregroundStyle(Color(hex: 0xA9A3B5)) } }.frame(width: 82, height: 82).padding(11).background(.black.opacity(0.86), in: RoundedRectangle(cornerRadius: 22)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(14)
                }
            }.buttonStyle(.plain).frame(height: 420).clipShape(RoundedRectangle(cornerRadius: 32)).accessibilityLabel("Camera view, tap to add a demo rep. \(reps) of 10 reps")
            HStack(spacing: 8) { repMetric("Depth", value: "Hips below knees"); repMetric("Pace", value: "2.1 s per rep") }
            HStack(alignment: .top, spacing: 8) { Image(systemName: "checkmark.shield"); Text("Your crew only sees reps the camera counted. Half reps don't count.") }.font(ShowupType.body(11)).foregroundStyle(Color(hex: 0xA9A3B5)).frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            if reps >= 10 { FlowButton("Make my Day Card", light: true) { navigate("DayCard") } }
            else { Text("\(10 - reps) more to unlock your Day Card").font(ShowupType.body(13, weight: .medium)).foregroundStyle(Color(hex: 0xA9A3B5)).frame(maxWidth: .infinity).frame(height: 54).overlay(Capsule().stroke(Color(hex: 0x333333))) }
        }.padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 12).foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(ShowupStyle.ink)
    }

    private func repMetric(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) { Text(title).font(ShowupType.body(11)).foregroundStyle(Color(hex: 0x9A9A9A)); Text(value).font(ShowupType.body(13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8) }.frame(maxWidth: .infinity, alignment: .leading).padding(12).background(Color(hex: 0x161616), in: RoundedRectangle(cornerRadius: 18))
    }

    // MARK: Day Card and confirmation

    private var dayCard: some View {
        VStack(spacing: 16) {
            FlowHeader(title: "Day Card", back: "Main", dark: true, navigate: navigate, trailing: { FlowIconButton("Share Day Card", symbol: "square.and.arrow.up", dark: true) { showNotice("Day Card is ready to share.") } })
            VStack(spacing: 0) {
                ZStack(alignment: .topLeading) {
                    cardArtworkBackground
                    Image("athlete_cutout").resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    Text("Day 23").font(ShowupType.body(11, weight: .semibold)).padding(.horizontal, 11).padding(.vertical, 6).background(ShowupStyle.ink, in: Capsule()).foregroundStyle(.white).padding(12)
                    Text("Thu, 10 Dec").font(ShowupType.body(10, weight: .medium)).padding(.horizontal, 11).padding(.vertical, 6).background(.white, in: Capsule()).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(12)
                }.frame(height: 270).clipShape(RoundedRectangle(cornerRadius: 20))
                HStack(alignment: .firstTextBaseline) { Text("Push day, done").font(ShowupType.title(23)); Spacer(); Text("Gym Bros").font(ShowupType.body(11)).foregroundStyle(Color(hex: 0x8E8E8E)) }.padding(.horizontal, 6).padding(.top, 13)
                Rectangle().stroke(style: StrokeStyle(lineWidth: 1, dash: [3, 4])).foregroundStyle(Color(hex: 0xD6D6D3)).frame(height: 1).padding(.vertical, 15)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 12) { cardMetric("Time", "6:42 PM"); cardMetric("Duration", "58 min", trailing: true); cardMetric("New best", "Bench 62.5 kg"); cardMetric("Crew", "3 showed up", trailing: true) }.padding(.horizontal, 6)
                HStack { Text("▏▌▏▍▏▎▌▏▏▍▎▏▏▌▏▍▏▎▌▏▏▍▎▏▌▎▏▏▍").font(.system(size: 18, weight: .regular, design: .monospaced)); Spacer(); Text("#0023").font(ShowupType.body(9)).foregroundStyle(Color(hex: 0x8E8E8E)) }.padding(.horizontal, 6).padding(.top, 14).padding(.bottom, 5)
            }.padding(12).background(.white, in: RoundedRectangle(cornerRadius: 28)).foregroundStyle(ShowupStyle.ink)
            HStack(spacing: 4) { ForEach(["Poster", "Sprint", "Clean"], id: \.self) { item in FlowChip(item, selected: cardStyle == item, dark: true) { withAnimation(.easeInOut(duration: 0.18)) { cardStyle = item } } } }.padding(4).background(Color(hex: 0x1C1C1C), in: Capsule())
            Spacer(minLength: 0)
            HStack(spacing: 10) { FlowIconButton("Save to photos", symbol: "arrow.down.to.line", dark: true) { showNotice("Day Card is ready to save.") }; FlowButton("Slide to post to crew", dark: true, symbol: "paperplane.fill") { checkInOpen = true } }
        }.padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 12).foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(ShowupStyle.ink)
    }

    @ViewBuilder private var cardArtworkBackground: some View {
        switch cardStyle {
        case "Sprint": Image("bg_violet").resizable().scaledToFill()
        case "Clean": ShowupStyle.surface
        default: Image("bg_pink").resizable().scaledToFill()
        }
    }

    private func cardMetric(_ title: String, _ value: String, trailing: Bool = false) -> some View {
        VStack(alignment: trailing ? .trailing : .leading, spacing: 2) { Text(title).font(ShowupType.body(10)).foregroundStyle(Color(hex: 0x8E8E8E)); Text(value).font(ShowupType.body(13, weight: .semibold)) }.frame(maxWidth: .infinity, alignment: trailing ? .trailing : .leading)
    }

    private var posted: some View {
        VStack(spacing: 14) {
            HStack { Spacer(); FlowIconButton("Close", symbol: "xmark") { navigate("Main") } }
            ZStack(alignment: .topLeading) { Image("bg_violet").resizable().scaledToFill(); Image("athlete_cutout").resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom); Text("Day 24").font(ShowupType.body(10, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 5).background(ShowupStyle.ink, in: Capsule()).foregroundStyle(.white).padding(12); Text("10 reps verified").font(ShowupType.body(9, weight: .semibold)).padding(.horizontal, 9).padding(.vertical, 5).background(.white, in: Capsule()).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(12) }
                .frame(width: 180, height: 240).clipShape(RoundedRectangle(cornerRadius: 24)).rotationEffect(.degrees(-3)).shadow(color: .black.opacity(0.18), radius: 20, y: 12)
            VStack(spacing: 6) { Text("Posted to Gym Bros").font(ShowupType.title(31)).tracking(-0.8); Text("Rahul and Ameen will see it on their Today screen.").font(ShowupType.body(14)).foregroundStyle(ShowupStyle.muted).multilineTextAlignment(.center) }.padding(.top, 2)
            HStack(spacing: 12) { Image("icon_flame").resizable().scaledToFit().frame(width: 52, height: 56); VStack(alignment: .leading, spacing: 2) { Text("Day 24 streak").font(ShowupType.title(23)); Text("+1 today · best is 41").font(ShowupType.body(11)).foregroundStyle(Color(hex: 0x9A9A9A)) }; Spacer(); Text("+1").font(ShowupType.body(11, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 6).background(ShowupStyle.violet, in: Capsule()) }.padding(14).background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 24)).foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 8) { FlowSectionLabel("Crew reactions"); reaction("R", name: "Rahul", text: "beat my 41 then talk", time: "now", fill: ShowupStyle.ink); reaction("A", name: "Ameen", text: "ok ok, coming tomorrow", time: "1m", fill: ShowupStyle.violet) }
            Spacer(minLength: 0)
            FlowButton("Challenge Rahul to a battle", symbol: "bolt.fill") { navigate("Lobby") }
            Button("Back to Today") { navigate("Main") }.font(ShowupType.body(14, weight: .medium)).frame(maxWidth: .infinity).frame(height: 44)
        }.padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).background(.white)
    }

    private func reaction(_ initial: String, name: String, text: String, time: String, fill: Color) -> some View {
        HStack(spacing: 10) { Text(initial).font(ShowupType.body(11, weight: .semibold)).frame(width: 32, height: 32).background(fill, in: Circle()).foregroundStyle(.white); HStack(spacing: 0) { Text(name).fontWeight(.semibold); Text(" \(text)") }.font(ShowupType.body(12)); Spacer(minLength: 2); Text(time).font(ShowupType.body(10)).foregroundStyle(ShowupStyle.muted) }.padding(9).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: Reusable page layout

    private func flowPage<Content: View, Bottom: View>(@ViewBuilder bottom: () -> Bottom, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) { VStack(alignment: .leading, spacing: 20, content: content).padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 22).frame(maxWidth: 470).frame(maxWidth: .infinity) }
            bottom().padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 8).background(LinearGradient(colors: [.white.opacity(0), .white], startPoint: .top, endPoint: .bottom))
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(.white)
    }

    private func stepHeader(_ step: Int, back: String) -> some View {
        HStack { FlowIconButton("Back", symbol: "chevron.left") { navigate(back) }; Spacer(); HStack(spacing: 4) { ForEach(1...4, id: \.self) { item in Capsule().fill(item <= step ? ShowupStyle.ink : ShowupStyle.line).frame(width: 22, height: 4) } }.accessibilityLabel("Step \(step) of 4"); Spacer(); Text("\(step)/4").font(ShowupType.body(11)).foregroundStyle(ShowupStyle.muted).frame(width: 44, alignment: .trailing) }
    }
}

// MARK: Shared controls and geometry

private struct FlowButton: View {
    var title: String
    var light: Bool
    var outline: Bool
    var dark: Bool
    var symbol: String?
    var action: () -> Void

    init(_ title: String, light: Bool = false, outline: Bool = false, dark: Bool = false, symbol: String? = nil, action: @escaping () -> Void) {
        self.title = title; self.light = light; self.outline = outline; self.dark = dark; self.symbol = symbol; self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) { if let symbol { Image(systemName: symbol).font(.system(size: 16, weight: .medium)) }; Text(title).lineLimit(1).minimumScaleFactor(0.78) }
                .font(ShowupType.body(14, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 52)
                .background(light ? Color.white : outline ? .clear : dark ? Color(hex: 0x1C1C1C) : ShowupStyle.ink, in: Capsule())
                .foregroundStyle(light ? ShowupStyle.ink : .white)
                .overlay(Capsule().stroke(outline ? Color(hex: 0xE8E8E6) : .clear, lineWidth: 1))
        }.buttonStyle(.plain).accessibilityAddTraits(.isButton)
    }
}

private struct FlowIconButton: View {
    let label: String
    let symbol: String
    var dark: Bool
    var action: () -> Void

    init(_ label: String, symbol: String, dark: Bool = false, action: @escaping () -> Void) { self.label = label; self.symbol = symbol; self.dark = dark; self.action = action }
    var body: some View { Button(action: action) { Image(systemName: symbol).font(.system(size: 16, weight: .medium)).frame(width: 44, height: 44).background(dark ? Color(hex: 0x1C1C1C) : .white, in: Circle()).foregroundStyle(dark ? .white : ShowupStyle.ink).overlay(Circle().stroke(dark ? Color(hex: 0x333333) : ShowupStyle.line, lineWidth: 1)) }.buttonStyle(.plain).accessibilityLabel(label) }
}

private struct FlowHeading: View {
    let title: String
    let detail: String
    var body: some View { VStack(alignment: .leading, spacing: 6) { Text(title).font(ShowupType.title(32)).tracking(-1).fixedSize(horizontal: false, vertical: true); Text(detail).font(ShowupType.body(14)).foregroundStyle(ShowupStyle.muted).lineSpacing(3).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, alignment: .leading) }
}

private struct FlowSectionLabel: View {
    let title: String
    init(_ title: String) { self.title = title }
    var body: some View { Text(title.uppercased()).font(ShowupType.body(11, weight: .semibold)).tracking(0.6).foregroundStyle(ShowupStyle.muted) }
}

private struct FlowChip: View {
    let title: String
    let selected: Bool
    var dark: Bool
    let action: () -> Void
    init(_ title: String, selected: Bool, dark: Bool = false, action: @escaping () -> Void) { self.title = title; self.selected = selected; self.dark = dark; self.action = action }
    var body: some View { Button(action: action) { Text(title).font(ShowupType.body(12, weight: .medium)).lineLimit(1).padding(.horizontal, 14).frame(height: 38).background(selected ? (dark ? Color.white : ShowupStyle.ink) : (dark ? Color(hex: 0x1F1F1F) : .white), in: Capsule()).foregroundStyle(selected ? (dark ? ShowupStyle.ink : .white) : (dark ? .white : ShowupStyle.ink)).overlay(Capsule().stroke(selected || dark ? .clear : ShowupStyle.line)) }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : []) }
}

private struct FlowHeader<Trailing: View>: View {
    let title: String
    var detail: String?
    let back: String
    var dark: Bool
    let navigate: (String) -> Void
    let trailing: Trailing

    init(title: String, detail: String? = nil, back: String, dark: Bool = false, navigate: @escaping (String) -> Void, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title; self.detail = detail; self.back = back; self.dark = dark; self.navigate = navigate; self.trailing = trailing()
    }
    var body: some View {
        HStack { FlowIconButton("Back", symbol: "chevron.left", dark: dark) { navigate(back) }; Spacer(minLength: 8); VStack(spacing: 2) { Text(title).font(ShowupType.body(15, weight: .semibold)); if let detail { Text(detail).font(ShowupType.body(10)).foregroundStyle(dark ? Color(hex: 0xA9A3B5) : ShowupStyle.muted) } }; Spacer(minLength: 8); trailing.frame(width: 44, height: 44) }
            .foregroundStyle(dark ? .white : ShowupStyle.ink).frame(height: 44)
    }
}

private struct FlowTabBar: View {
    let active: Int
    let navigate: (String) -> Void
    private let symbols = ["house", "bolt", "plus", "person.2", "person.crop.circle"]
    private let names = ["Today", "Royale", "Check in", "Crew", "Profile"]
    var body: some View {
        HStack(spacing: 0) {
            ForEach(symbols.indices, id: \.self) { index in
                Button { if index == 2 { navigate("Camera") } else if index == 1 { navigate("RoyaleHub") } else if index == 0 { navigate("Main") } else if index == 3 { navigate("Crew") } else { navigate("Profile") } }
                    label: { Image(systemName: symbols[index]).font(.system(size: index == 2 ? 23 : 20, weight: .medium)).frame(maxWidth: .infinity).frame(height: 46).background(index == 2 ? ShowupStyle.violet : index == active ? .white : .clear, in: Circle()).foregroundStyle(index == 2 || index == active ? (index == 2 ? Color.white : ShowupStyle.ink) : .white) }
                    .buttonStyle(.plain).accessibilityLabel(names[index]).accessibilityAddTraits(index == active ? .isSelected : [])
            }
        }.padding(.horizontal, 8).frame(height: 64).background(ShowupStyle.ink, in: Capsule()).shadow(color: .black.opacity(0.14), radius: 12, y: 6)
    }
}

private struct PoseFigureView: View {
    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width, h = proxy.size.height
            Path { path in
                path.move(to: CGPoint(x: w * 0.50, y: h * 0.14)); path.addLine(to: CGPoint(x: w * 0.50, y: h * 0.38))
                path.move(to: CGPoint(x: w * 0.50, y: h * 0.22)); path.addLine(to: CGPoint(x: w * 0.24, y: h * 0.13)); path.addLine(to: CGPoint(x: w * 0.08, y: h * 0.30)); path.addLine(to: CGPoint(x: w * 0.28, y: h * 0.30))
                path.move(to: CGPoint(x: w * 0.50, y: h * 0.22)); path.addLine(to: CGPoint(x: w * 0.76, y: h * 0.13)); path.addLine(to: CGPoint(x: w * 0.92, y: h * 0.30)); path.addLine(to: CGPoint(x: w * 0.72, y: h * 0.30))
                path.move(to: CGPoint(x: w * 0.28, y: h * 0.30)); path.addLine(to: CGPoint(x: w * 0.38, y: h * 0.66)); path.addLine(to: CGPoint(x: w * 0.36, y: h * 0.94))
                path.move(to: CGPoint(x: w * 0.72, y: h * 0.30)); path.addLine(to: CGPoint(x: w * 0.62, y: h * 0.66)); path.addLine(to: CGPoint(x: w * 0.64, y: h * 0.94))
                path.move(to: CGPoint(x: w * 0.38, y: h * 0.66)); path.addLine(to: CGPoint(x: w * 0.62, y: h * 0.66))
            }.stroke(.white.opacity(0.92), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            ForEach(0..<11, id: \.self) { index in Circle().fill(ShowupStyle.violet).frame(width: 7, height: 7).overlay(Circle().stroke(.white, lineWidth: 1.5)).position(joint(index, width: w, height: h)) }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private func joint(_ index: Int, width: CGFloat, height: CGFloat) -> CGPoint {
        let points: [(CGFloat, CGFloat)] = [(0.5,0.14),(0.24,0.13),(0.08,0.3),(0.28,0.3),(0.76,0.13),(0.92,0.3),(0.72,0.3),(0.5,0.22),(0.38,0.66),(0.62,0.66),(0.36,0.94)]
        return CGPoint(x: width * points[index].0, y: height * points[index].1)
    }
}
