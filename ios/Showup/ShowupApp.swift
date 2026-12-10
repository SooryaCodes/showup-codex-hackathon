import SwiftUI

enum ShowupStyle {
    static let ink = Color(hex: 0x0A0A0A)
    static let muted = Color(hex: 0x6B6B6B)
    static let line = Color(hex: 0xE8E8E6)
    static let surface = Color(hex: 0xF4F4F3)
    static let violet = Color(hex: 0x5B3BFF)
    static let dark = Color(hex: 0x161616)
}

extension Color {
    init(hex: UInt) { self.init(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255) }
}

struct ShowupType {
    // Sizes scale with the person's Text Size setting (Dynamic Type), relative to the closest system style.
    static func title(_ size: CGFloat) -> Font { .custom("InterTight-SemiBold", size: size, relativeTo: size >= 28 ? .largeTitle : size >= 20 ? .title2 : .headline) }
    static func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font { .custom("Inter-\(weight == .semibold ? "SemiBold" : weight == .medium ? "Medium" : "Regular")", size: size, relativeTo: size >= 17 ? .body : size >= 13 ? .subheadline : .caption) }
}

@main
struct ShowupApp: App {
    var body: some Scene {
        WindowGroup {
            ShowupRootView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { Color.white.ignoresSafeArea() }
                .preferredColorScheme(.light)
        }
    }
}

enum RoyaleScreen { case hub, challengeDetail, history, lobby, countdown, battle, results }
enum BattleMode: String, CaseIterable { case squats = "Squats", pushups = "Push-ups", jacks = "Jumping jacks" }
private let onboardingRoutes: Set<String> = ["Onboarding", "SignIn", "Setup", "Calibrate", "JoinCrew", "Main", "Camera", "RepVerify", "DayCard", "Posted", "Notifications"]
private let foodProgressRoutes: Set<String> = ["MealCapture", "Meal", "Nutrition", "Buddy", "BuddyMemory", "SlipRadar", "Progress", "History", "SessionLog", "Gallery", "DayDetail", "Compare", "Reel", "WeeklyRecap"]
private let socialProfileRoutes: Set<String> = ["Crew", "CrewFeed", "CrewChat", "SessionPlan", "Members", "MemberProfile", "Pact", "Leaderboard", "CreateCrew", "Discover", "ActivityDetail", "HostActivity", "Profile", "Paywall", "Settings"]

struct RoyaleFlowView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var screen: RoyaleScreen = .hub
    @State private var externalRoute: String? = "Onboarding"
    @State private var mode: BattleMode = .squats
    @State private var countdownSeconds = 3
    @State private var seconds = 60
    @State private var reps = 27
    @State private var timer: Timer?
    @State private var historyFilter = "All"
    @State private var toastMessage = ""
    @State private var signedInEmail: String?
    @StateObject private var cameraModel = ShowupCameraModel()

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()

            Group {
                if let externalRoute {
                    if onboardingRoutes.contains(externalRoute) {
                        OnboardingCheckinScreenView(screen: externalRoute, navigate: navigateRoute, toast: showToast, onAuth: handleAuth, onSaveSetup: saveSetupPreferences, cameraModel: cameraModel)
                    } else if foodProgressRoutes.contains(externalRoute) {
                        FoodProgressView(screen: externalRoute, navigate: navigateRoute, toast: showToast)
                    } else {
                        SocialProfileViews(screenID: externalRoute, navigate: navigateRoute, toast: showToast, userEmail: signedInEmail, onSignOut: handleSignOut)
                    }
                } else {
                    switch screen {
                    case .hub: hub
                    case .challengeDetail: challengeDetail
                    case .history: battleHistory
                    case .lobby: lobby
                    case .countdown: countdown
                    case .battle: battle
                    case .results: results
                    }
                }
            }
            .id(externalRoute ?? String(describing: screen))
            .transition(reduceMotion ? .identity : .opacity.combined(with: .move(edge: .trailing)))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if externalRoute == nil && (screen == .hub || screen == .history) {
                FloatingTabBar(active: 1) { index in
                    switch index {
                    case 0: navigateRoute("Main")
                    case 1: navigate(to: .hub)
                    case 2: navigateRoute("Camera")
                    case 3: navigateRoute("Crew")
                    default: navigateRoute("Profile")
                    }
                }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                    .padding(.bottom, 8)
                    .background(.white)
            }
        }
        .background(.white)
        .sensoryFeedback(.selection, trigger: mode)
        .alert("Showup", isPresented: Binding(get: { !toastMessage.isEmpty }, set: { if !$0 { toastMessage = "" } })) {
            Button("OK", role: .cancel) { toastMessage = "" }
        } message: { Text(toastMessage) }
        .onDisappear { timer?.invalidate() }
        .task {
            guard let client = try? ShowupSupabaseService.client() else { return }
            for await (event, session) in client.auth.authStateChanges {
                signedInEmail = session?.user.email
                switch event {
                case .initialSession:
                    navigateRoute(session == nil ? "Onboarding" : "Main")
                case .signedOut:
                    navigateRoute("Onboarding")
                default:
                    break
                }
            }
        }
    }

    private var hub: some View {
        ScrollView(showsIndicators: false) {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) { Text("Camera-counted reps only").font(ShowupType.body(13)).foregroundStyle(ShowupStyle.muted); Text("Rep Royale").font(ShowupType.title(30)) }
                Spacer(); CircleButton(symbol: "clock") { navigate(to: .history) }
            }
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Live · up to 8 players").font(ShowupType.body(12, weight: .medium)).foregroundStyle(.white.opacity(0.6))
                        Text("Battle your crew live").font(ShowupType.title(26)).tracking(-0.78).lineSpacing(-2).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        Text("Everyone props a phone up. The camera counts every rep.").font(ShowupType.body(13)).foregroundStyle(.white.opacity(0.6)).lineSpacing(2)
                    }
                    Spacer(minLength: 0)
                    Image("icon_trophy").resizable().scaledToFit().frame(width: 84, height: 84).offset(x: 6, y: -8)
                }
                HStack(spacing: 8) {
                    RoyaleButton(title: "Start battle", light: true) { navigate(to: .lobby) }
                    RoyaleButton(title: "Join with code", outline: true) { navigate(to: .lobby) }
                }
            }
            .padding(18).foregroundStyle(.white).background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 28))
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Today's challenge · ends 11:59 PM").font(ShowupType.body(12)).foregroundStyle(ShowupStyle.muted)
                    Text("60-second squat sprint").font(ShowupType.body(15, weight: .semibold))
                    Text("Your best 42 · Crew best 51 (Rahul)").font(ShowupType.body(12)).foregroundStyle(ShowupStyle.muted)
                }; Spacer(); CircleButton(symbol: "play.fill", dark: true) { selectMode(.squats); navigate(to: .countdown); beginCountdown() }
            }.padding(14).overlay(RoundedRectangle(cornerRadius: 22).stroke(ShowupStyle.line))
            HStack { Text("Small challenges").font(ShowupType.body(16, weight: .semibold)); Spacer(); Text("3 active").font(ShowupType.body(13)).foregroundStyle(ShowupStyle.muted) }
            VStack(spacing: 0) {
                ChallengeRow(name: "100 push-ups this week", meta: "Crew · 64/100", progress: 0.64) { navigate(to: .challengeDetail) }
                ChallengeRow(name: "7-day plank streak", meta: "You · 4/7 days", progress: 0.57, dark: true) { navigate(to: .challengeDetail) }
                ChallengeRow(name: "Morning 20 squats", meta: "Before 9 AM · 0/20", progress: 0) { navigate(to: .challengeDetail) }
            }.padding(.horizontal, 14).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 22))
            HStack(spacing: 8) { RecentCard(day: "Yesterday", place: "2nd", detail: "Squats · 48"); RecentCard(day: "Mon", place: "1st", detail: "Push-ups · 31"); RecentCard(day: "Sat", place: "3rd", detail: "Burpees · 19") }
            Spacer(minLength: 74)
        }
        .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 20)
        }
        .contentMargins(.top, 0, for: .scrollContent)
    }

    private var challengeDetail: some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack { CircleButton(symbol: "chevron.left") { navigate(to: .hub) }; Spacer(); Text("Crew challenge").font(ShowupType.body(16, weight: .semibold)); Spacer(); CircleButton(symbol: "square.and.arrow.up") { showToast("Challenge link copied") } }
                    VStack(alignment: .leading, spacing: 14) {
                        HStack { Text("Gym Bros · this week"); Spacer(); Label("Ends Sun, 11:59 PM", systemImage: "clock").labelStyle(.titleAndIcon) }.font(ShowupType.body(11, weight: .medium)).foregroundStyle(Color(hex: 0x9A9A9A))
                        Text("100 push-ups this week").font(ShowupType.title(22)).tracking(-0.65)
                        HStack(alignment: .firstTextBaseline, spacing: 6) { Text("64").font(ShowupType.title(68)).tracking(-3); Text("/ 100 reps").font(ShowupType.body(15)).foregroundStyle(Color(hex: 0x9A9A9A)) }
                        ProgressView(value: 0.64).tint(ShowupStyle.violet).scaleEffect(x: 1, y: 1.5, anchor: .center)
                        Text("36 to go · about 7 each if everyone does one set").font(ShowupType.body(12)).foregroundStyle(Color(hex: 0x9A9A9A))
                    }.padding(20).foregroundStyle(.white).background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 28))
                    HStack { Text("Who's carrying").font(ShowupType.body(16, weight: .semibold)); Spacer(); Text("Reps counted by camera").font(ShowupType.body(11)).foregroundStyle(ShowupStyle.muted) }
                    VStack(spacing: 14) {
                        challengeMember(initial: "R", name: "Rahul", reps: 22)
                        challengeMember(initial: "S", name: "You", reps: 18, you: true)
                        challengeMember(initial: "A", name: "Ameen", reps: 14)
                        challengeMember(initial: "N", name: "Nikhil", reps: 10)
                        challengeMember(initial: "J", name: "Arjun", reps: 0)
                    }
                    VStack(alignment: .leading, spacing: 9) {
                        Text("Rules").font(ShowupType.body(14, weight: .semibold))
                        Label("Only reps the camera sees count. Chest close to the floor, arms locked at the top.", systemImage: "checkmark").font(ShowupType.body(12)).lineSpacing(2)
                        Label("Any number of sets, any time before Sunday night.", systemImage: "checkmark").font(ShowupType.body(12)).lineSpacing(2)
                    }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 22))
                }.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 18)
            }
            HStack(spacing: 10) {
                RoyaleButton(title: "Do 10 now", dot: true) { navigate(to: .countdown); beginCountdown() }.frame(maxWidth: .infinity).frame(height: 54)
                Button("Nudge crew") { showToast("Nudge sent to your crew") }.font(ShowupType.body(13, weight: .semibold)).padding(.horizontal, 17).frame(height: 54).overlay(Capsule().stroke(ShowupStyle.line))
            }.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 8).background(.white)
        }
    }

    private func challengeMember(initial: String, name: String, reps: Int, you: Bool = false) -> some View {
        HStack(spacing: 10) {
            Text(initial).font(ShowupType.body(12, weight: .semibold)).frame(width: 30, height: 30).background(you ? ShowupStyle.violet : ShowupStyle.surface, in: Circle()).foregroundStyle(you ? .white : ShowupStyle.ink)
            Text(name).font(ShowupType.body(13, weight: you ? .semibold : .medium)).frame(width: 54, alignment: .leading)
            GeometryReader { proxy in ZStack(alignment: .leading) { Capsule().fill(ShowupStyle.surface); Capsule().fill(you ? ShowupStyle.violet : ShowupStyle.ink).frame(width: proxy.size.width * min(CGFloat(reps) / 30, 1)) } }.frame(height: 8)
            Text("\(reps)").font(ShowupType.title(15)).frame(width: 25, alignment: .trailing)
        }.frame(height: 32)
    }

    private var battleHistory: some View {
        let rows: [(String, String, String, Int, String, Bool)] = [
            ("2nd", "Squats · 60s", "Today · vs Ameen 51", 47, "Squats", false),
            ("2nd", "Push-ups · 60s", "Tue · vs Rahul 38", 35, "Push-ups", false),
            ("1st", "Squats · 60s", "Sun · vs Rahul 49", 52, "Squats", true),
            ("3rd", "Burpees · 45s", "Fri · vs Ameen 18", 14, "Burpees", false),
            ("1st", "Squats · 60s", "Wed · vs Arjun 41", 44, "Squats", true),
            ("1st", "Push-ups · 30s", "Mon · vs Nikhil 20", 24, "Push-ups", true)
        ]
        let filtered = rows.filter { historyFilter == "All" || (historyFilter == "Wins" ? $0.5 : $0.4 == historyFilter) }
        return ScrollView(showsIndicators: false) {
            VStack(spacing: 12) {
                HStack { CircleButton(symbol: "chevron.left") { navigate(to: .hub) }; Spacer(); VStack(spacing: 1) { Text("Battle history").font(ShowupType.body(16, weight: .semibold)); Text("Rep Royale · Season 1").font(ShowupType.body(11)).foregroundStyle(ShowupStyle.muted) }; Spacer(); Color.clear.frame(width: 44, height: 44) }
                VStack(alignment: .leading, spacing: 10) {
                    Image("icon_medal").resizable().scaledToFit().frame(width: 72, height: 78).frame(maxWidth: .infinity, alignment: .trailing).overlay(alignment: .topLeading) { Text("Season rank").font(ShowupType.body(12)).foregroundStyle(Color(hex: 0x9A9A9A)).padding(.top, 8) }
                    Text("Silver II").font(ShowupType.title(34)).tracking(-1.1).offset(y: -18)
                    Text("11 battles · 3 wins · best 52 squats").font(ShowupType.body(12)).foregroundStyle(Color(hex: 0x9A9A9A)).offset(y: -17)
                    VStack(spacing: 6) { HStack { Text("To Gold I"); Spacer(); Text("140 / 200 pts") }; ProgressView(value: 0.7).tint(ShowupStyle.violet) }.font(ShowupType.body(11)).foregroundStyle(Color(hex: 0x9A9A9A)).offset(y: -12)
                }.padding(.horizontal, 18).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading).foregroundStyle(.white).background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 26))
                ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 6) { ForEach(["All", "Wins", "Squats", "Push-ups"], id: \.self) { item in Button(item) { withAnimation(.snappy(duration: 0.22)) { historyFilter = item } }.font(ShowupType.body(12, weight: .semibold)).padding(.horizontal, 14).frame(height: 36).background(historyFilter == item ? .white : ShowupStyle.surface, in: Capsule()).foregroundStyle(ShowupStyle.ink).overlay(Capsule().stroke(historyFilter == item ? ShowupStyle.ink : ShowupStyle.line, lineWidth: historyFilter == item ? 1.5 : 1)) } } }
                VStack(spacing: 0) {
                    ForEach(Array(filtered.enumerated()), id: \.offset) { _, row in
                        HStack(spacing: 10) {
                            Text(row.0).font(ShowupType.body(12, weight: .semibold)).frame(width: 40, height: 40).background(row.5 ? ShowupStyle.ink : ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 13)).foregroundStyle(row.5 ? .white : ShowupStyle.ink)
                            VStack(alignment: .leading, spacing: 2) { Text(row.1).font(ShowupType.body(13, weight: .semibold)); Text(row.2).font(ShowupType.body(10)).foregroundStyle(ShowupStyle.muted) }.frame(maxWidth: .infinity, alignment: .leading)
                            VStack(alignment: .trailing, spacing: 1) { Text("\(row.3)").font(ShowupType.title(18)); Text("reps").font(ShowupType.body(10)).foregroundStyle(ShowupStyle.muted) }
                            Button { navigate(to: .lobby) } label: { Image(systemName: "arrow.clockwise").font(.system(size: 14, weight: .medium)).frame(width: 36, height: 36).overlay(Circle().stroke(ShowupStyle.line)) }.buttonStyle(.plain).accessibilityLabel("Rematch \(row.1)")
                        }.frame(height: 60).overlay(alignment: .bottom) { Rectangle().fill(ShowupStyle.line).frame(height: 1) }
                    }
                }
            }.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 18)
        }
    }

    private var lobby: some View {
        ScrollView(showsIndicators: false) {
        VStack(spacing: 14) {
            HStack { CircleButton(symbol: "xmark") { navigate(to: .hub) }; Spacer(); HStack(spacing: 6) { Circle().fill(ShowupStyle.violet).frame(width: 8,height: 8); Text("Lobby open").font(ShowupType.body(14, weight: .semibold)) }; Spacer(); CircleButton(symbol: "slider.horizontal.3") { } }
            HStack(spacing: 8) { ForEach(BattleMode.allCases, id: \.self) { item in Button { selectMode(item) } label: { Text(item.rawValue).font(ShowupType.body(12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity).frame(height: 40).background(mode == item ? ShowupStyle.ink : .white, in: Capsule()).foregroundStyle(mode == item ? .white : ShowupStyle.ink).overlay(Capsule().stroke(mode == item ? ShowupStyle.ink : ShowupStyle.line)) }.buttonStyle(.plain).animation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.78), value: mode) } }
            VStack(spacing: 12) {
                Text("\(mode.rawValue) · 60 seconds · most reps wins").font(ShowupType.body(12, weight: .medium)).foregroundStyle(.white.opacity(0.62))
                QRPattern().frame(width: 126, height: 126).padding(12).background(.white, in: RoundedRectangle(cornerRadius: 18))
                Text("Scan, or enter code").font(ShowupType.body(12)).foregroundStyle(.white.opacity(0.62))
                Text("KX7Q").font(ShowupType.title(40)).tracking(7)
            }.frame(maxWidth: .infinity).padding(16).background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 28)).foregroundStyle(.white)
            HStack { Text("Players").font(ShowupType.body(16, weight: .semibold)); Spacer(); Text("4 joined · 3 ready").font(ShowupType.body(13)).foregroundStyle(ShowupStyle.muted) }
            VStack(spacing: 0) { PlayerRow(initial: "S", name: "You", camera: "Body found", you: true); PlayerRow(initial: "R", name: "Rahul", camera: "Body found"); PlayerRow(initial: "A", name: "Ameen", camera: "Body found"); PlayerRow(initial: "J", name: "Judge 1", camera: "Step back", waiting: true) }.padding(.horizontal, 14).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 22))
            Spacer(minLength: 0)
            Text("Prop your phone 2 m away so your whole body is in frame").font(ShowupType.body(12)).foregroundStyle(ShowupStyle.muted).multilineTextAlignment(.center)
            RoyaleButton(title: "Start battle", dot: true) { navigate(to: .countdown); beginCountdown() }.frame(height: 56)
        }.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
        }
        .contentMargins(.top, 0, for: .scrollContent)
    }

    private var countdown: some View {
        ZStack {
            stageBackground
            VStack { HStack { CircleButton(symbol: "xmark", inverse: true) { timer?.invalidate(); navigate(to: .lobby) }; Spacer(); Text("\(mode.rawValue) · 60 s").font(ShowupType.body(13, weight: .semibold)).padding(.horizontal, 14).frame(height: 36).background(ShowupStyle.ink, in: Capsule()); Spacer(); HStack(spacing: 5) { Circle().fill(ShowupStyle.violet).frame(width: 6, height: 6); Text("4/4 ready") }.font(ShowupType.body(12)).padding(.horizontal, 12).frame(height: 36).background(ShowupStyle.ink, in: Capsule()) }.padding(.horizontal, 20).padding(.top, 8); Spacer() }
            VStack(spacing: 0) { Text("Battle starts in").font(ShowupType.body(13)).foregroundStyle(.white.opacity(0.7)); Text("\(countdownSeconds)").font(ShowupType.title(150)).tracking(-7).contentTransition(reduceMotion ? .identity : .numericText()).animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.72), value: countdownSeconds) }.offset(y: -180)
            VStack { Spacer(); HStack(spacing: 7) { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)); Text("Full body in frame — hold still") }.font(ShowupType.body(14, weight: .semibold)).foregroundStyle(ShowupStyle.ink).padding(.horizontal, 18).frame(height: 44).background(.white, in: Capsule()); Button("Skip countdown") { navigate(to: .battle); startBattle() }.font(ShowupType.body(12)).foregroundStyle(.white.opacity(0.7)).padding(.top, 10) }.padding(.bottom, 8)
        }.foregroundStyle(.white)
    }

    private var battle: some View {
        ZStack(alignment: .topLeading) {
            stageBackground
            VStack(alignment: .leading, spacing: 0) { HStack(spacing: 6) { Circle().fill(ShowupStyle.violet).frame(width: 7, height: 7); Text("LIVE · \(mode.rawValue.uppercased())") }.font(ShowupType.body(12, weight: .semibold)).foregroundStyle(.white.opacity(0.72)); Text("\(reps)").font(ShowupType.title(112)).tracking(-5).contentTransition(reduceMotion ? .identity : .numericText()).animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.76), value: reps); Text("reps · great pace").font(ShowupType.body(13)).foregroundStyle(.white.opacity(0.7)) }.padding(.leading, 20).padding(.top, 8)
            Text("0:\(String(format: "%02d", seconds))").font(ShowupType.title(16)).contentTransition(reduceMotion ? .identity : .numericText()).animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.76), value: seconds).frame(width: 58,height: 58).overlay(Circle().stroke(.white.opacity(0.35))).frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 20).padding(.top, 8)
            VStack { Spacer(); VStack(spacing: 0) { HStack { Text("LEADERBOARD"); Spacer(); Text("PLACE · REP") }.font(ShowupType.body(10, weight: .semibold)).foregroundStyle(.white.opacity(0.55)).padding(.bottom, 6); ForEach(Array([("1","You",reps),("2","Rahul",26),("3","Ameen",21),("4","Judge 1",17)].enumerated()), id: \.offset) { idx, row in HStack { Text(row.0).frame(width: 24, alignment: .leading); Text(row.1); Spacer(); Text("\(row.2)") }.font(ShowupType.body(12, weight: idx == 0 ? .semibold : .medium)).padding(.horizontal, 8).frame(height: 36).background(idx == 0 ? ShowupStyle.violet : .clear, in: RoundedRectangle(cornerRadius: 8)) }; Button("End battle") { timer?.invalidate(); navigate(to: .results) }.font(ShowupType.body(13, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 36).background(.white, in: Capsule()).foregroundStyle(ShowupStyle.ink).padding(.top, 7) }.padding(12).background(ShowupStyle.ink.opacity(0.94), in: RoundedRectangle(cornerRadius: 22)).padding(.horizontal, 20).padding(.bottom, 8) }
        }.foregroundStyle(.white)
    }

    private var results: some View {
        ScrollView(showsIndicators: false) {
        VStack(spacing: 12) {
            HStack { CircleButton(symbol: "xmark") { navigate(to: .hub) }; Spacer(); Text("\(mode.rawValue) · 60 s").font(ShowupType.body(16, weight: .semibold)); Spacer(); CircleButton(symbol: "square.and.arrow.up") { } }
            VStack(alignment: .leading, spacing: 10) {
                HStack { VStack(alignment: .leading, spacing: 5) { Text("Winner").font(ShowupType.body(12)).foregroundStyle(.white.opacity(0.62)); HStack(alignment: .firstTextBaseline, spacing: 10) { Text("You").font(ShowupType.title(34)); Text("beat Rahul by 2 reps").font(ShowupType.body(14)).foregroundStyle(.white.opacity(0.62)) } }; Spacer(); Image("icon_crown").resizable().scaledToFit().frame(width: 78,height: 70) }
                HStack(spacing: 8) { MetricBox(title: "Reps", value: "44"); MetricBox(title: "Best 10 s", value: "9"); MetricBox(title: "Form", value: "92%") }
                Text("2 reps didn't count: not deep enough").font(ShowupType.body(12)).foregroundStyle(.white.opacity(0.62))
            }.padding(18).background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 28)).foregroundStyle(.white)
            VStack(spacing: 0) { ResultRow(rank: "1", name: "You", reps: "44", form: "92%"); ResultRow(rank: "2", name: "Rahul", reps: "42", form: "88%"); ResultRow(rank: "3", name: "Ameen", reps: "36", form: "90%"); ResultRow(rank: "4", name: "Judge 1", reps: "29", form: "81%") }.padding(.horizontal, 14).background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 22))
            HStack(spacing: 12) { Image("bg_pink").resizable().scaledToFill().frame(width: 54,height: 66).clipped().clipShape(RoundedRectangle(cornerRadius: 12)); VStack(alignment: .leading, spacing: 3) { Text("Your Day Card is ready").font(ShowupType.body(14, weight: .semibold)); Text("Day 24 · Battle win · 44 \(mode.rawValue.lowercased())").font(ShowupType.body(12)).foregroundStyle(ShowupStyle.muted) }; Spacer(); Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(ShowupStyle.muted) }.padding(10).overlay(RoundedRectangle(cornerRadius: 22).stroke(ShowupStyle.line))
            Spacer(minLength: 0)
            HStack(spacing: 10) { RoyaleButton(title: "Rematch", dot: true) { navigate(to: .lobby) }.frame(maxWidth: .infinity).frame(height: 54); Button("Post to crew") { }.font(ShowupType.body(14, weight: .semibold)).frame(width: 140,height: 54).overlay(Capsule().stroke(ShowupStyle.line)) }
        }.padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 24)
        }
        .contentMargins(.top, 0, for: .scrollContent)
    }

    private var stageBackground: some View { ZStack { ShowupStyle.dark; Image("athlete_cutout").resizable().scaledToFill().opacity(0.34); LinearGradient(colors: [.black.opacity(0.2), .clear, .black.opacity(0.45)], startPoint: .top, endPoint: .bottom) }.clipped().ignoresSafeArea() }
    private func navigate(to destination: RoyaleScreen) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.92)) {
            externalRoute = nil
            screen = destination
        }
    }

    private func navigateRoute(_ destination: String) {
        let route = destination.replacingOccurrences(of: ".dc.html", with: "", options: .caseInsensitive)
        switch route.lowercased() {
        case "hub", "royalehub": navigate(to: .hub)
        case "challengedetail": navigate(to: .challengeDetail)
        case "battlehistory", "royalehistory": navigate(to: .history)
        case "lobby": timer?.invalidate(); navigate(to: .lobby)
        case "countdown": navigate(to: .countdown); beginCountdown()
        case "battle": navigate(to: .battle); startBattle()
        case "results": timer?.invalidate(); navigate(to: .results)
        default:
            let allRoutes = Array(onboardingRoutes) + Array(foodProgressRoutes) + Array(socialProfileRoutes)
            guard let canonical = allRoutes.first(where: { $0.caseInsensitiveCompare(route) == .orderedSame }) else {
                showToast("That screen is not available yet.")
                return
            }
            timer?.invalidate()
            withAnimation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.92)) { externalRoute = canonical }
        }
    }

    private func showToast(_ message: String) { toastMessage = message }

    private func handleAuth(_ values: [String: String]) {
        let method = values["provider"] ?? "email"
        guard method == "email" else {
            showToast("\(method.capitalized) sign-in needs its provider configured in Supabase. Use email for now.")
            return
        }
        guard let email = values["email"], let password = values["password"], !password.isEmpty else {
            showToast("Enter your email and password to continue.")
            return
        }
        let creating = values["intent"] == "signup"
        Task { @MainActor in
            do {
                let nextScreen: String
                if creating {
                    let response = try await ShowupSupabaseService.signUp(email: email, password: password)
                    guard response.session != nil else {
                        showToast("Check your email to confirm your Showup account, then sign in.")
                        return
                    }
                    nextScreen = "Setup"
                } else {
                    _ = try await ShowupSupabaseService.signIn(email: email, password: password)
                    nextScreen = "Main"
                }
                signedInEmail = email
                navigateRoute(nextScreen)
                showToast("You’re signed in. Your Showup account is ready.")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    private func saveSetupPreferences(_ values: [String: String]) async throws {
        for (key, value) in values {
            UserDefaults.standard.set(value, forKey: "showup.setup.\(key)")
        }
        if let client = try? ShowupSupabaseService.client(), client.auth.currentSession != nil {
            try await ShowupSupabaseService.saveOnboardingPreferences(values)
        }
    }

    private func handleSignOut() {
        Task { @MainActor in
            do {
                try await ShowupSupabaseService.signOut()
                signedInEmail = nil
                navigateRoute("Onboarding")
                showToast("You’re signed out.")
            } catch {
                showToast(error.localizedDescription)
            }
        }
    }

    private func selectMode(_ selection: BattleMode) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.78)) {
            mode = selection
        }
    }

    private func beginCountdown() {
        timer?.invalidate()
        withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.72)) {
            countdownSeconds = 3
        }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { tick in
            guard screen == .countdown else { tick.invalidate(); return }
            if countdownSeconds > 1 {
                withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.72)) {
                    countdownSeconds -= 1
                }
            } else {
                tick.invalidate()
                timer = nil
                navigate(to: .battle)
                startBattle()
            }
        }
    }

    private func startBattle() {
        seconds = 60
        reps = 27
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { tick in
            if seconds > 0 {
                withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.76)) {
                    seconds -= 1
                    if seconds % 2 == 0 { reps += 1 }
                }
            } else {
                tick.invalidate()
                timer = nil
                navigate(to: .results)
            }
        }
    }
}

struct CircleButton: View { var symbol: String; var dark = false; var inverse = false; var action: () -> Void; var body: some View { Button(action: action) { Image(systemName: symbol).font(.system(size: 16, weight: .medium)).frame(width: 44,height: 44).background(dark || inverse ? ShowupStyle.ink : .white, in: Circle()).foregroundStyle(dark || inverse ? .white : ShowupStyle.ink).overlay(Circle().stroke(inverse ? Color.white.opacity(0.2) : ShowupStyle.line)) }.buttonStyle(.plain).accessibilityLabel(symbol == "xmark" ? "Close" : symbol == "clock" ? "Battle history" : symbol == "play.fill" ? "Start challenge" : symbol == "square.and.arrow.up" ? "Share results" : "Options") } }
struct RoyaleButton: View { var title: String; var light = false; var outline = false; var dot = false; var action: () -> Void; var body: some View { Button(action: action) { HStack(spacing: 8) { if dot { Circle().fill(ShowupStyle.violet).frame(width: 8,height: 8) }; Text(title).lineLimit(1).minimumScaleFactor(0.8) }.font(ShowupType.body(14, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 46).background(light ? Color.white : outline ? .clear : ShowupStyle.ink, in: Capsule()).foregroundStyle(light ? ShowupStyle.ink : .white).overlay(Capsule().stroke(outline ? Color.white.opacity(0.22) : .clear)) } } }
struct ChallengeRow: View {
    var name: String
    var meta: String
    var progress: Double
    var dark = false
    var action: () -> Void = {}
    var body: some View {
        Button(action: action) {
            VStack(spacing: 7) {
                HStack { Text(name).font(ShowupType.body(14, weight: .medium)); Spacer(); Text(meta).font(ShowupType.body(12)).foregroundStyle(ShowupStyle.muted) }
                GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(Color(hex: 0xE3E3E1)); Capsule().fill(dark ? ShowupStyle.ink : ShowupStyle.violet).frame(width: g.size.width * progress) } }.frame(height: 5)
            }.padding(.vertical, 11).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()).overlay(alignment: .bottom) { Rectangle().fill(Color(hex: 0xE3E3E1)).frame(height: 1) }
        }.buttonStyle(.plain).accessibilityLabel("\(name), \(meta)")
    }
}
struct RecentCard: View { var day:String; var place:String; var detail:String; var body:some View { VStack(alignment:.leading,spacing:3) { Text(day).font(ShowupType.body(11)).foregroundStyle(ShowupStyle.muted); Text(place).font(ShowupType.title(18)); Text(detail).font(ShowupType.body(11)).foregroundStyle(ShowupStyle.muted) }.frame(maxWidth:.infinity,alignment:.leading).padding(10).overlay(RoundedRectangle(cornerRadius:18).stroke(ShowupStyle.line)) } }
struct PlayerRow: View { var initial:String; var name:String; var camera:String; var you=false; var waiting=false; var body:some View { HStack(spacing:10) { Text(initial).font(ShowupType.body(12,weight:.semibold)).frame(width:30,height:30).background(you ? ShowupStyle.violet : .white,in:Circle()).foregroundStyle(you ? .white : ShowupStyle.ink); Text(name).font(ShowupType.body(14,weight:.medium)); Spacer(minLength: 4); HStack(spacing: 4) { Image(systemName: "viewfinder").font(.system(size: 10, weight: .medium)); Text(camera) }.font(ShowupType.body(11)).foregroundStyle(ShowupStyle.muted); Text(waiting ? "Joining" : "Ready").font(ShowupType.body(11,weight:.semibold)).padding(.horizontal,9).padding(.vertical,6).background(waiting ? .white : ShowupStyle.ink,in:Capsule()).foregroundStyle(waiting ? ShowupStyle.muted : .white) }.frame(height:46).overlay(alignment:.bottom) { Rectangle().fill(Color(hex:0xE3E3E1)).frame(height:1) } } }
struct MetricBox: View { var title:String; var value:String; var body:some View { VStack(alignment:.leading,spacing:2) { Text(title).font(ShowupType.body(11)).foregroundStyle(.white.opacity(0.6)); Text(value).font(ShowupType.title(24)) }.frame(maxWidth:.infinity,alignment:.leading).padding(10).background(Color(hex:0x1A1A1A),in:RoundedRectangle(cornerRadius:16)) } }
struct ResultRow: View { var rank:String; var name:String; var reps:String; var form:String; var body:some View { HStack(spacing:10) { Text(rank).font(ShowupType.title(15)).foregroundStyle(name == "You" ? ShowupStyle.violet : ShowupStyle.muted).frame(width:18,alignment:.leading); Text(name).font(ShowupType.body(14,weight:name == "You" ? .semibold : .medium)); Spacer(); Text("Form \(form)").font(ShowupType.body(12)).foregroundStyle(ShowupStyle.muted); Text(reps).font(ShowupType.title(17)).frame(width:34,alignment:.trailing) }.frame(height:44).overlay(alignment:.bottom) { Rectangle().fill(Color(hex:0xE3E3E1)).frame(height:1) } } }
struct QRPattern: View { var body: some View { GeometryReader { geo in Canvas { ctx, size in let side=size.width/21; for r in 0..<21 { for c in 0..<21 { let on = finder(r,c,0,0) ?? finder(r,c,0,14) ?? finder(r,c,14,0) ?? ((r*7+c*13)%5 < 2); if on { ctx.fill(Path(CGRect(x:CGFloat(c)*side,y:CGFloat(r)*side,width:side,height:side)),with:.color(ShowupStyle.ink)) } } } } }.accessibilityLabel("QR code to join battle") } }
private func finder(_ r:Int,_ c:Int,_ r0:Int,_ c0:Int)->Bool? { let y=r-r0,x=c-c0; guard (0...6).contains(y),(0...6).contains(x) else{return nil};return y==0 || y==6 || x==0 || x==6 || ((2...4).contains(y) && (2...4).contains(x)) }
struct FloatingTabBar: View {
    var active: Int
    var action: (Int) -> Void
    private let symbols = ["house.fill", "bolt.fill", "plus", "person.2.fill", "person.crop.circle"]
    private let labels = ["Home", "Challenges", "Create", "Crew", "Profile"]

    var body: some View {
        HStack {
            ForEach(symbols.indices, id: \.self) { i in
                Button { action(i) } label: {
                    Image(systemName: symbols[i])
                        .font(.system(size: i == 2 ? 19 : 17, weight: .semibold))
                        .foregroundStyle(i == 2 ? .white : i == active ? ShowupStyle.ink : .white)
                        .frame(width: 48, height: 48)
                        .background(i == 2 ? ShowupStyle.violet : i == active ? .white : .clear, in: Circle())
                }.buttonStyle(.plain).accessibilityLabel(labels[i])
            }
        }
        .padding(.horizontal, 8).frame(height: 64).background(ShowupStyle.ink, in: Capsule())
        .padding(.horizontal, 20).padding(.bottom, 14)
    }
}
