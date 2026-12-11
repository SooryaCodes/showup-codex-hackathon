import SwiftUI
import UIKit
import Supabase

// MARK: - Shell environment

/// True when a screen is shown inside the native tab bar, so screens hide their own floating bars.
private struct ShowupNativeShellKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var showupNativeShell: Bool {
        get { self[ShowupNativeShellKey.self] }
        set { self[ShowupNativeShellKey.self] = newValue }
    }
}

/// Screens draw their own headers, so the system bar is hidden. This keeps the
/// standard edge swipe-back gesture working anyway (Human Interface Guidelines: navigation).
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}

// MARK: - Routes

enum ShowupTab: String, CaseIterable, Identifiable {
    case today, royale, discover, crew, profile
    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: "Today"
        case .royale: "Rep Royale"
        case .discover: "Discover"
        case .crew: "Crew"
        case .profile: "Profile"
        }
    }

    var symbol: String {
        switch self {
        case .today: "house"
        case .royale: "bolt"
        case .discover: "map"
        case .crew: "person.2"
        case .profile: "person.crop.circle"
        }
    }

    var rootRoute: String {
        switch self {
        case .today: "Main"
        case .royale: "RoyaleHub"
        case .discover: "Discover"
        case .crew: "Crew"
        case .profile: "Profile"
        }
    }
}

enum ShowupRoutes {
    /// Shown full screen before the tabs exist (welcome, sign in, first setup).
    static let flow: Set<String> = ["Onboarding", "SignIn", "Setup", "Calibrate", "JoinCrew"]
    /// Camera and capture steps are presented full screen over the tabs.
    static let modal: Set<String> = ["Camera", "RepVerify", "DayCard", "Posted", "MealCapture", "Meal"]
    static let onboardingScreens: Set<String> = ["Onboarding", "SignIn", "Setup", "Calibrate", "JoinCrew", "Main", "Camera", "RepVerify", "DayCard", "Posted", "Notifications"]
    static let foodScreens: Set<String> = ["MealCapture", "Meal", "Nutrition", "Buddy", "BuddyMemory", "SlipRadar", "Progress", "History", "SessionLog", "Gallery", "DayDetail", "Compare", "Reel", "WeeklyRecap"]
    static let socialScreens: Set<String> = ["Crew", "CrewFeed", "CrewChat", "SessionPlan", "Members", "MemberProfile", "Pact", "Leaderboard", "CreateCrew", "Discover", "ActivityDetail", "HostActivity", "Profile", "Paywall", "Settings"]
    static let royaleAliases: Set<String> = ["royalehub", "hub", "lobby", "countdown", "battle", "results", "challengedetail", "battlehistory", "royalehistory"]

    /// Native screens that use the system navigation bar; older screens draw their own header.
    static let systemBar: Set<String> = ["RoyaleHub", "Crew", "Profile", "Buddy", "MealCapture", "Reel", "Progress", "History", "Gallery", "DayDetail", "SessionLog", "Nutrition"]

    static var all: [String] { Array(onboardingScreens) + Array(foodScreens) + Array(socialScreens) }

    static func canonical(_ raw: String) -> String {
        let cleaned = raw.replacingOccurrences(of: ".dc.html", with: "", options: .caseInsensitive)
        if royaleAliases.contains(cleaned.lowercased()) { return "RoyaleHub" }
        let lower = cleaned.lowercased()
        if ["activitydetail", "hostactivity"].contains(lower) { return "Discover" }
        if ["crewfeed", "crewchat", "members", "memberprofile", "leaderboard", "sessionplan", "pact", "createcrew"].contains(lower) { return "Crew" }
        if ["settings", "paywall"].contains(lower) { return "Profile" }
        if lower == "meal" { return "MealCapture" }
        if lower == "joincrew" { return "Crew" }
        if lower == "calibrate" { return "Setup" }
        return all.first { $0.caseInsensitiveCompare(cleaned) == .orderedSame } ?? cleaned
    }

    static func tab(forRoot route: String) -> ShowupTab? {
        ShowupTab.allCases.first { $0.rootRoute == route }
    }
}

// MARK: - Router

@MainActor
final class ShowupRouter: ObservableObject {
    enum Phase { case launching, flow(String), tabs }

    @Published var phase: Phase = .launching
    @Published var tab: ShowupTab = .today
    @Published var paths: [ShowupTab: [String]] = [:]
    @Published var modalRoute: String?
    @Published var modalPath: [String] = []

    func path(for tab: ShowupTab) -> Binding<[String]> {
        Binding(get: { self.paths[tab] ?? [] }, set: { self.paths[tab] = $0 })
    }

    var modalPresented: Binding<Bool> {
        Binding(get: { self.modalRoute != nil }, set: { if !$0 { self.closeModal() } })
    }

    func go(_ raw: String) {
        let route = ShowupRoutes.canonical(raw)

        if ShowupRoutes.flow.contains(route) {
            closeModal()
            phase = .flow(route)
            return
        }

        if let target = ShowupRoutes.tab(forRoot: route) {
            closeModal()
            if case .tabs = phase {} else { phase = .tabs }
            tab = target
            paths[target] = []
            return
        }

        if case .tabs = phase {} else { phase = .tabs }

        if ShowupRoutes.modal.contains(route) {
            if modalRoute == nil {
                modalPath = []
                modalRoute = route
            } else {
                push(route, onto: &modalPath, root: modalRoute)
            }
            return
        }

        // Any other screen: push inside the open full-screen flow, or the current tab.
        if modalRoute != nil {
            push(route, onto: &modalPath, root: modalRoute)
        } else {
            var stack = paths[tab] ?? []
            push(route, onto: &stack, root: tab.rootRoute)
            paths[tab] = stack
        }
    }

    func closeModal() {
        modalRoute = nil
        modalPath = []
    }

    /// Going to a screen that is already in the stack pops back to it instead of stacking a copy.
    private func push(_ route: String, onto stack: inout [String], root: String?) {
        if route == root { stack.removeAll(); return }
        if let index = stack.lastIndex(of: route) {
            stack.removeSubrange((index + 1)...)
        } else {
            stack.append(route)
        }
    }
}

// MARK: - Root view

struct ShowupRootView: View {
    @StateObject private var router = ShowupRouter()
    @StateObject private var cameraModel = ShowupCameraModel()
    @State private var alertMessage = ""
    @State private var signedInEmail: String?

    var body: some View {
        Group {
            switch router.phase {
            case .launching:
                ShowupLaunchView()
            case .flow(let route):
                screen(route)
                    .transition(.opacity)
            case .tabs:
                tabs
            }
        }
        .animation(.snappy(duration: 0.25), value: phaseKey)
        .alert("Showup", isPresented: Binding(get: { !alertMessage.isEmpty }, set: { if !$0 { alertMessage = "" } })) {
            Button("OK", role: .cancel) { alertMessage = "" }
        } message: { Text(alertMessage) }
        .task { await watchSession() }
    }

    private var phaseKey: String {
        switch router.phase {
        case .launching: "launching"
        case .flow(let route): "flow-\(route)"
        case .tabs: "tabs"
        }
    }

    private var tabs: some View {
        TabView(selection: $router.tab) {
            ForEach(ShowupTab.allCases) { tab in
                NavigationStack(path: router.path(for: tab)) {
                    root(for: tab)
                        .navigationDestination(for: String.self) { route in page(route) }
                }
                .tabItem { Label(tab.title, systemImage: tab.symbol) }
                .tag(tab)
            }
        }
        .tint(ShowupStyle.ink)
        .environment(\.showupNativeShell, true)
        .sensoryFeedback(.selection, trigger: router.tab)
        .fullScreenCover(isPresented: router.modalPresented) {
            NavigationStack(path: $router.modalPath) {
                page(router.modalRoute ?? "Camera")
                    .navigationDestination(for: String.self) { route in page(route) }
            }
            .environment(\.showupNativeShell, true)
        }
    }

    @ViewBuilder
    private func page(_ route: String) -> some View {
        if ShowupRoutes.systemBar.contains(route) {
            screen(route)
        } else {
            screen(route).toolbar(.hidden, for: .navigationBar)
        }
    }

    @ViewBuilder
    private func root(for tab: ShowupTab) -> some View {
        if tab == .today {
            TodayNativeView(navigate: router.go)
        } else if tab == .royale {
            RoyaleHomeView(cameraModel: cameraModel)
        } else if tab == .discover {
            DiscoverNativeView(navigate: router.go).toolbar(.hidden, for: .navigationBar)
        } else if tab == .crew {
            CrewNativeView(navigate: router.go)
        } else if tab == .profile {
            ProfileNativeView(navigate: router.go, email: signedInEmail, onSignOut: handleSignOut)
        } else {
            screen(tab.rootRoute).toolbar(.hidden, for: .navigationBar)
        }
    }

    @ViewBuilder
    private func screen(_ route: String) -> some View {
        if route == "Onboarding" || route == "SignIn" {
            AuthNativeView { isNew in
                if isNew {
                    router.go("Setup")
                } else if let user = (try? ShowupSupabaseService.client())?.auth.currentSession?.user {
                    signedInEmail = user.email
                    Task { await routeSignedIn(userID: user.id) }
                }
            }
        } else if route == "Setup" {
            SetupNativeView {
                router.tab = .today
                router.go("Main")
            }
        } else if route == "RoyaleHub" {
            RoyaleHomeView(cameraModel: cameraModel)
        } else if route == "Main" {
            TodayNativeView(navigate: router.go)
        } else if route == "Buddy" {
            BuddyChatNativeView(navigate: router.go)
        } else if route == "MealCapture" {
            MealCaptureNativeView(navigate: router.go)
        } else if route == "Reel" {
            ReelNativeView(navigate: router.go)
        } else if ["Progress", "History", "Gallery", "DayDetail", "SessionLog", "WeeklyRecap", "Compare"].contains(route) {
            JourneyNativeView(navigate: router.go)
        } else if route == "Nutrition" {
            MealsHistoryNativeView(navigate: router.go)
        } else if route == "Discover" {
            DiscoverNativeView(navigate: router.go)
        } else if route == "Crew" {
            CrewNativeView(navigate: router.go)
        } else if route == "Profile" {
            ProfileNativeView(navigate: router.go, email: signedInEmail, onSignOut: handleSignOut)
        } else if ShowupRoutes.onboardingScreens.contains(route) {
            OnboardingCheckinScreenView(
                screen: route,
                navigate: router.go,
                toast: show,
                onAuth: handleAuth,
                onSaveSetup: saveSetup,
                cameraModel: cameraModel
            )
        } else if ShowupRoutes.foodScreens.contains(route) {
            FoodProgressView(screen: route, navigate: router.go, toast: show)
        } else {
            SocialProfileViews(screenID: route, navigate: router.go, toast: show, userEmail: signedInEmail, onSignOut: handleSignOut)
        }
    }

    // MARK: Session

    private func watchSession() async {
        guard let client = try? ShowupSupabaseService.client() else {
            router.phase = .flow("Onboarding")
            return
        }
        for await (event, session) in client.auth.authStateChanges {
            signedInEmail = session?.user.email
            switch event {
            case .initialSession:
                if let session { await routeSignedIn(userID: session.user.id) } else { router.phase = .flow("Onboarding") }
            case .signedOut:
                router.closeModal()
                router.paths = [:]
                router.phase = .flow("Onboarding")
            default:
                break
            }
        }
    }

    /// New accounts finish setup first; everyone else lands on Today.
    private func routeSignedIn(userID: UUID) async {
        struct Row: Decodable { let onboarded_at: String? }
        let row = try? await (ShowupSupabaseService.client()
            .from("profiles").select("onboarded_at").eq("id", value: userID).single().execute().value as Row)
        if row?.onboarded_at == nil {
            router.phase = .flow("Setup")
        } else {
            router.tab = .today
            router.phase = .tabs
        }
    }

    private func show(_ message: String) { alertMessage = message }

    private func handleAuth(_ values: [String: String]) {
        let method = values["provider"] ?? "email"
        guard method == "email" else {
            show("Sign in with \(method.capitalized) is not set up yet. Use your email for now.")
            return
        }
        guard let email = values["email"]?.trimmingCharacters(in: .whitespaces), !email.isEmpty,
              let password = values["password"], !password.isEmpty else {
            show("Enter your email and password to continue.")
            return
        }
        let creating = values["intent"] == "signup"
        Task { @MainActor in
            do {
                if creating {
                    let response = try await ShowupSupabaseService.signUp(email: email, password: password)
                    guard let session = response.session else {
                        show("Check your email to confirm your account, then sign in.")
                        return
                    }
                    signedInEmail = session.user.email
                    router.go("Setup")
                } else {
                    let session = try await ShowupSupabaseService.signIn(email: email, password: password)
                    signedInEmail = session.user.email
                    await routeSignedIn(userID: session.user.id)
                }
            } catch {
                show(friendlyAuthError(error))
            }
        }
    }

    private func friendlyAuthError(_ error: Error) -> String {
        let text = error.localizedDescription.lowercased()
        if text.contains("invalid login") || text.contains("invalid_credentials") { return "That email and password don't match. Try again." }
        if text.contains("already registered") || text.contains("already exists") { return "That email already has an account. Sign in instead." }
        if text.contains("password") && text.contains("6") { return "Use a password with at least 6 characters." }
        if text.contains("network") || text.contains("offline") { return "You seem to be offline. Check your connection and try again." }
        return error.localizedDescription
    }

    private func saveSetup(_ values: [String: String]) async throws {
        for (key, value) in values { UserDefaults.standard.set(value, forKey: "showup.setup.\(key)") }
        let client = try ShowupSupabaseService.client()
        guard let user = client.auth.currentSession?.user else { return }
        try await ShowupSupabaseService.saveOnboardingPreferences(values)
        struct Update: Encodable { let onboarded_at: String }
        try await client.from("profiles")
            .update(Update(onboarded_at: ISO8601DateFormatter().string(from: .now)))
            .eq("id", value: user.id)
            .execute()
    }

    private func handleSignOut() {
        Task { @MainActor in
            do { try await ShowupSupabaseService.signOut() } catch { show(error.localizedDescription) }
        }
    }
}

private struct ShowupLaunchView: View {
    var body: some View {
        ZStack {
            ShowupStyle.ink.ignoresSafeArea()
            VStack(spacing: 14) {
                Text("Showup").font(ShowupType.title(40)).foregroundStyle(.white)
                ProgressView().tint(.white)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Showup is loading")
    }
}
