import SwiftUI
import Supabase

// MARK: - Data

struct CrewMemberSummary: Decodable, Identifiable, Equatable {
    let user_id: UUID
    let display_name: String?
    let handle: String?
    let avatar_url: String?
    let role: String?
    let streak: Int?
    let checked_in_today: Bool?
    let week_sessions: Int?
    let week_reps: Int?
    let total_reps: Int?
    let battles_won: Int?
    let battles_played: Int?
    let latest_photo: String?
    let latest_caption: String?
    var id: UUID { user_id }
    var name: String { display_name ?? handle ?? "Crew member" }
}

struct CrewFeedItem: Decodable, Identifiable, Equatable {
    let kind: String
    let item_id: UUID
    let user_id: UUID
    let display_name: String?
    let at: String
    let title: String?
    let detail: String?
    let photo_path: String?
    let value: Int?
    var id: String { "\(kind)-\(item_id)-\(user_id)" }
    var date: Date { RoyaleService.date(at) ?? .now }
}

struct CrewMessage: Decodable, Identifiable, Equatable {
    let id: UUID
    let user_id: UUID?
    let kind: String?
    let body: String
    let created_at: String
    var date: Date { RoyaleService.date(created_at) ?? .now }
}

struct MyStats: Decodable, Equatable {
    let streak: Int?
    let best_streak: Int?
    let check_ins: Int?
    let photo_days: Int?
    let protein_days: Int?
    let verified_reps: Int?
    let battles_played: Int?
    let battles_won: Int?
    let start_weight: Double?
    let current_weight: Double?
}

struct MyProfile: Decodable, Equatable {
    let id: UUID
    let display_name: String?
    let goal: String?
    let days_per_week: Int?
    let protein_target_g: Int?
    let target_weight_kg: Double?
    let is_demo: Bool?
}

/// Shared photo helper: bundled demo photos, otherwise a short-lived signed link to the private bucket.
enum ShowupPhotos {
    static func bundledAsset(for path: String?) -> String? {
        guard let path else { return nil }
        switch URL(fileURLWithPath: path).lastPathComponent.lowercased() {
        case "selfie.jpg": return "DemoProgressSelfie"
        case "hero.jpg": return "DemoProgressHero"
        case "lift.jpg": return "DemoProgressLift"
        case "flex.jpg": return "DemoProgressFlex"
        case "user_bench.jpg": return "DemoProgressBench"
        case "user_mirror.jpg": return "DemoProgressMirror"
        case "meal_chicken.png": return "meal_chicken"
        case "meal_egg.png": return "meal_egg"
        case "meal_rice.png": return "meal_rice"
        case "meal_salad.png": return "meal_salad"
        case "meal.jpg": return "meal"
        default: return nil
        }
    }

    static func signedURLs(_ paths: [String]) async -> [String: URL] {
        let keys = Array(Set(paths.filter { !$0.hasPrefix("/") && !$0.hasPrefix("http") }))
        guard !keys.isEmpty, let client = try? ShowupSupabaseService.client() else { return [:] }
        return await withTaskGroup(of: (String, URL?).self) { group in
            for key in keys {
                group.addTask { (key, try? await client.storage.from("progress").createSignedURL(path: key, expiresIn: 60 * 60 * 6)) }
            }
            var result: [String: URL] = [:]
            for await (key, url) in group { if let url { result[key] = url } }
            return result
        }
    }
}

struct ShowupPhoto: View {
    let path: String?
    let signed: [String: URL]
    var body: some View {
        if let asset = ShowupPhotos.bundledAsset(for: path) {
            Image(asset).resizable().scaledToFill()
        } else if let path, let url = signed[path] ?? (path.hasPrefix("http") ? URL(string: path) : nil) {
            AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { ShowupStyle.surface }
        } else {
            ShowupStyle.surface
        }
    }
}

enum CrewNativeService {
    struct Bundle {
        var crew: SPCrewRecord
        var role: String
        var members: [CrewMemberSummary]
        var feed: [CrewFeedItem]
        var messages: [CrewMessage]
        var signed: [String: URL]
    }

    static func load() async throws -> Bundle? {
        let snapshot = try await ShowupCrewService.loadMyCrew()
        guard let crew = snapshot.crew else { return nil }
        let client = try ShowupSupabaseService.client()
        struct OverviewParams: Encodable { let p_crew_id: UUID }
        struct FeedParams: Encodable { let p_crew_id: UUID; let p_limit: Int }
        async let members: [CrewMemberSummary] = client.rpc("crew_overview", params: OverviewParams(p_crew_id: crew.id)).execute().value
        async let feed: [CrewFeedItem] = client.rpc("crew_feed", params: FeedParams(p_crew_id: crew.id, p_limit: 30)).execute().value
        async let messages: [CrewMessage] = loadMessages(crewID: crew.id)
        let (m, f, msgs) = try await (members, feed, messages)
        let signed = await ShowupPhotos.signedURLs(f.compactMap(\.photo_path) + m.compactMap(\.latest_photo))
        return Bundle(crew: crew, role: snapshot.role ?? "member", members: m, feed: f, messages: msgs, signed: signed)
    }

    static func loadMessages(crewID: UUID) async throws -> [CrewMessage] {
        let rows: [CrewMessage] = try await ShowupSupabaseService.client().from("crew_messages")
            .select("id,user_id,kind,body,created_at")
            .eq("crew_id", value: crewID)
            .order("created_at", ascending: false)
            .limit(100)
            .execute().value
        return rows.reversed()
    }

    static func send(_ text: String, crewID: UUID) async throws {
        guard let user = ActivityService.userID else { return }
        struct Row: Encodable { let crew_id: UUID; let user_id: UUID; let body: String; let kind: String }
        try await ShowupSupabaseService.client().from("crew_messages")
            .insert(Row(crew_id: crewID, user_id: user, body: String(text.prefix(1000)), kind: "text"))
            .execute()
    }

    static func stats() async -> MyStats? {
        let rows = try? await (ShowupSupabaseService.client().rpc("my_stats").execute().value as [MyStats])
        return rows?.first
    }

    static func profile() async -> MyProfile? {
        guard let user = ActivityService.userID else { return nil }
        return try? await (ShowupSupabaseService.client().from("profiles")
            .select("id,display_name,goal,days_per_week,protein_target_g,target_weight_kg,is_demo")
            .eq("id", value: user).single().execute().value as MyProfile)
    }

    static func rename(_ name: String) async throws {
        guard let user = ActivityService.userID else { return }
        struct Update: Encodable { let display_name: String }
        try await ShowupSupabaseService.client().from("profiles").update(Update(display_name: String(name.prefix(40)))).eq("id", value: user).execute()
    }

    /// Removes the person's photos, then their account and everything linked to it.
    static func deleteAccount() async throws {
        let client = try ShowupSupabaseService.client()
        if let user = ActivityService.userID {
            for folder in ["\(user.uuidString.lowercased())", "\(user.uuidString.lowercased())/meals"] {
                if let files = try? await client.storage.from("progress").list(path: folder) {
                    let paths = files.filter { $0.id != nil }.map { "\(folder)/\($0.name)" }
                    if !paths.isEmpty { _ = try? await client.storage.from("progress").remove(paths: paths) }
                }
            }
        }
        try await client.rpc("delete_my_account").execute()
        try? await client.auth.signOut()
    }
}

func showupAvatarURL(_ seed: String) -> URL? {
    URL(string: "https://api.dicebear.com/9.x/notionists/png?seed=\(seed.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "showup")&size=128&backgroundColor=ece8ff&radius=50")
}

// MARK: - Crew

struct CrewNativeView: View {
    let navigate: (String) -> Void
    @State private var bundle: CrewNativeService.Bundle?
    @State private var loading = true
    @State private var section = "Feed"
    @State private var draft = ""
    @State private var sending = false
    @State private var inviteCode: String?
    @State private var prompt: CrewPrompt?
    @State private var promptText = ""
    @State private var error: String?
    @State private var openMember: CrewMemberSummary?
    @State private var openPhoto: CrewFeedItem?
    @FocusState private var typing: Bool

    private enum CrewPrompt: Identifiable { case join, create; var id: Self { self } }

    var body: some View {
        Group {
            if loading && bundle == nil {
                ProgressView("Loading your crew…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let bundle {
                crew(bundle)
            } else {
                noCrew
            }
        }
        .background(Color.white)
        .navigationTitle(bundle?.crew.name ?? "Crew")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            if let bundle {
                ToolbarItem(placement: .topBarTrailing) {
                    if let inviteCode {
                        ShareLink(item: "Join my crew \(bundle.crew.name) on Showup with code \(inviteCode)") {
                            Label("Invite", systemImage: "person.badge.plus")
                        }
                    } else {
                        ProgressView()
                    }
                }
            }
        }
        .task { await load() }
        .refreshable { await load() }
        .task(id: section) {
            // Keep the chat fresh while it is open.
            guard section == "Chat" else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4))
                if let crewID = bundle?.crew.id, let fresh = try? await CrewNativeService.loadMessages(crewID: crewID) { bundle?.messages = fresh }
            }
        }
        .alert(prompt == .join ? "Join a crew" : "Start a crew", isPresented: Binding(get: { prompt != nil }, set: { if !$0 { prompt = nil } })) {
            TextField(prompt == .join ? "Invite code" : "Crew name", text: $promptText)
                .textInputAutocapitalization(prompt == .join ? .characters : .words)
            Button("Cancel", role: .cancel) { promptText = "" }
            Button(prompt == .join ? "Join" : "Create") { submitPrompt() }
        } message: {
            Text(prompt == .join ? "Ask a friend for their crew's code." : "Give your crew a name. You can invite people next.")
        }
        .alert("Crew", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(error ?? "") }
        .sheet(item: $openMember) { member in
            CrewMemberSheet(member: member, feed: bundle?.feed ?? [], signed: bundle?.signed ?? [:], isMe: member.user_id == ActivityService.userID) {
                navigate("RoyaleHub")
            }
            .presentationDetents([.large])
        }
        .fullScreenCover(item: $openPhoto) { item in
            CrewPhotoViewer(item: item, signed: bundle?.signed ?? [:])
        }
    }

    private var noCrew: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image("EmptyCrew").resizable().scaledToFit().frame(maxWidth: 220).accessibilityHidden(true)
                Text("Training is easier with a crew").font(ShowupType.title(26)).multilineTextAlignment(.center)
                Text("Crews see each other's check-ins, battle live and keep each other honest.").font(.body).foregroundStyle(ShowupStyle.muted).multilineTextAlignment(.center)
                Button { promptText = ""; prompt = .create } label: {
                    Text("Start a crew").font(.headline).frame(maxWidth: .infinity, minHeight: 54).background(ShowupStyle.ink, in: Capsule()).foregroundStyle(.white)
                }.buttonStyle(.plain)
                Button { promptText = ""; prompt = .join } label: {
                    Text("Join with a code").font(.headline).frame(maxWidth: .infinity, minHeight: 54).overlay(Capsule().stroke(ShowupStyle.line)).foregroundStyle(ShowupStyle.ink)
                }.buttonStyle(.plain)
                Button("Find people near you") { navigate("Discover") }.font(.subheadline.weight(.semibold)).padding(.top, 4)
            }
            .padding(24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
    }

    private func crew(_ bundle: CrewNativeService.Bundle) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                streaks(bundle)
                Picker("Section", selection: $section) {
                    Text("Feed").tag("Feed")
                    Text("Chat").tag("Chat")
                    Text("Members").tag("Members")
                }
                .pickerStyle(.segmented)
                switch section {
                case "Chat": chat(bundle)
                case "Members": members(bundle)
                default: feed(bundle)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            if section == "Chat" { composer(bundle) }
        }
    }

    private func streaks(_ bundle: CrewNativeService.Bundle) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(bundle.members.sorted { ($0.streak ?? 0) > ($1.streak ?? 0) }) { member in
                    VStack(spacing: 6) {
                        AsyncImage(url: showupAvatarURL(member.user_id.uuidString.lowercased())) { $0.resizable().scaledToFill() } placeholder: { ShowupStyle.surface }
                            .frame(width: 58, height: 58)
                            .clipShape(Circle())
                            .overlay(Circle().stroke(member.checked_in_today == true ? ShowupStyle.violet : ShowupStyle.line, lineWidth: 3))
                        Text(member.user_id == ActivityService.userID ? "You" : member.name).font(.caption.weight(.semibold)).lineLimit(1)
                        Label("\(member.streak ?? 0)", systemImage: "flame.fill").font(.caption2.weight(.semibold)).foregroundStyle(member.checked_in_today == true ? ShowupStyle.violet : ShowupStyle.muted)
                    }
                    .frame(width: 70)
                    .contentShape(Rectangle())
                    .onTapGesture { openMember = member }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(member.name), \(member.streak ?? 0) day streak, \(member.checked_in_today == true ? "checked in today" : "not checked in yet")")
                    .accessibilityAddTraits(.isButton)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func feed(_ bundle: CrewNativeService.Bundle) -> some View {
        LazyVStack(alignment: .leading, spacing: 14) {
            if bundle.feed.isEmpty {
                Text("No check-ins yet. Post yours to get things going.").font(.subheadline).foregroundStyle(ShowupStyle.muted).padding(.vertical, 20)
            }
            ForEach(bundle.feed) { item in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        AsyncImage(url: showupAvatarURL(item.user_id.uuidString.lowercased())) { $0.resizable().scaledToFill() } placeholder: { ShowupStyle.surface }
                            .frame(width: 36, height: 36).clipShape(Circle())
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.user_id == ActivityService.userID ? "You" : (item.display_name ?? "Crew member")).font(.subheadline.weight(.semibold))
                            Text(item.date, format: .relative(presentation: .named)).font(.caption).foregroundStyle(ShowupStyle.muted)
                        }
                        Spacer()
                        if item.kind == "checkin", let streak = item.value { Label("Day \(streak)", systemImage: "flame.fill").font(.caption.weight(.semibold)).foregroundStyle(ShowupStyle.violet) }
                        if item.kind == "battle" { Image(systemName: "trophy.fill").foregroundStyle(ShowupStyle.violet) }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { if let m = bundle.members.first(where: { $0.user_id == item.user_id }) { openMember = m } }
                    if item.photo_path != nil {
                        ShowupPhoto(path: item.photo_path, signed: bundle.signed)
                            .frame(height: 260).frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .onTapGesture { openPhoto = item }
                            .accessibilityLabel("Check-in photo")
                            .accessibilityAddTraits(.isButton)
                    }
                    if let title = item.title { Text(title).font(.body) }
                    if let detail = item.detail, !detail.isEmpty { Text(detail).font(.subheadline).foregroundStyle(ShowupStyle.muted) }
                }
                .padding(.vertical, 6)
                Divider()
            }
        }
    }

    private func chat(_ bundle: CrewNativeService.Bundle) -> some View {
        LazyVStack(spacing: 8) {
            if bundle.messages.isEmpty {
                Text("Say hi to your crew.").font(.subheadline).foregroundStyle(ShowupStyle.muted).padding(.vertical, 20)
            }
            ForEach(bundle.messages) { message in
                let mine = message.user_id == ActivityService.userID
                let author = bundle.members.first { $0.user_id == message.user_id }
                HStack {
                    if mine { Spacer(minLength: 48) }
                    VStack(alignment: mine ? .trailing : .leading, spacing: 3) {
                        if !mine { Text(author?.name ?? "Crew member").font(.caption.weight(.semibold)).foregroundStyle(ShowupStyle.muted) }
                        Text(message.body)
                            .font(.body)
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .background(mine ? ShowupStyle.ink : ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .foregroundStyle(mine ? .white : ShowupStyle.ink)
                        Text(message.date, format: .dateTime.hour().minute()).font(.caption2).foregroundStyle(ShowupStyle.muted)
                    }
                    if !mine { Spacer(minLength: 48) }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func composer(_ bundle: CrewNativeService.Bundle) -> some View {
        HStack(spacing: 10) {
            TextField("Message \(bundle.crew.name)", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .focused($typing)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            Button {
                send(bundle)
            } label: {
                Image(systemName: "arrow.up").font(.headline).frame(width: 44, height: 44)
                    .background(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? ShowupStyle.line : ShowupStyle.ink, in: Circle())
                    .foregroundStyle(.white)
            }
            .buttonStyle(.plain)
            .disabled(sending || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel("Send message")
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(.bar)
    }

    private func members(_ bundle: CrewNativeService.Bundle) -> some View {
        VStack(spacing: 0) {
            ForEach(bundle.members) { member in
                HStack(spacing: 12) {
                    AsyncImage(url: showupAvatarURL(member.user_id.uuidString.lowercased())) { $0.resizable().scaledToFill() } placeholder: { ShowupStyle.surface }
                        .frame(width: 44, height: 44).clipShape(Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(member.user_id == ActivityService.userID ? "\(member.name) (you)" : member.name).font(.body.weight(.semibold))
                            if member.role == "owner" { Text("Owner").font(.caption2.weight(.semibold)).padding(.horizontal, 6).padding(.vertical, 2).background(ShowupStyle.surface, in: Capsule()) }
                        }
                        Text("\(member.week_sessions ?? 0) workouts this week · \(member.total_reps ?? 0) reps counted").font(.footnote).foregroundStyle(ShowupStyle.muted)
                    }
                    Spacer()
                    Label("\(member.streak ?? 0)", systemImage: "flame.fill").font(.subheadline.weight(.semibold)).foregroundStyle(member.checked_in_today == true ? ShowupStyle.violet : ShowupStyle.muted)
                }
                .frame(minHeight: 64)
                .contentShape(Rectangle())
                .onTapGesture { openMember = member }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                Divider()
            }
        }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            bundle = try await CrewNativeService.load()
            if let crew = bundle?.crew, inviteCode == nil { inviteCode = try? await ShowupCrewService.inviteCode(for: crew.id) }
        } catch {
            if bundle == nil { self.error = "Could not load your crew. Pull down to try again." }
        }
    }

    private func send(_ bundle: CrewNativeService.Bundle) {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        sending = true
        draft = ""
        Task {
            defer { sending = false }
            do {
                try await CrewNativeService.send(text, crewID: bundle.crew.id)
                self.bundle?.messages = (try? await CrewNativeService.loadMessages(crewID: bundle.crew.id)) ?? self.bundle?.messages ?? []
            } catch {
                draft = text
                self.error = "Message not sent. Check your connection."
            }
        }
    }

    private func submitPrompt() {
        let value = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        let kind = prompt
        promptText = ""
        guard !value.isEmpty else { return }
        Task {
            do {
                if kind == .join { _ = try await ShowupCrewService.joinCrew(code: value) } else { _ = try await ShowupCrewService.createCrew(named: value) }
                await load()
            } catch {
                self.error = kind == .join ? "That code didn't work. Check it with your friend." : "Could not create the crew. Try a different name."
            }
        }
    }
}

// MARK: - Profile

struct ProfileNativeView: View {
    let navigate: (String) -> Void
    let email: String?
    let onSignOut: () -> Void
    @State private var profile: MyProfile?
    @State private var stats: MyStats?
    @State private var renaming = false
    @State private var newName = ""
    @State private var confirmSignOut = false
    @State private var confirmDelete = false
    @State private var deleting = false
    @State private var error: String?

    private var goalText: String {
        switch profile?.goal {
        case "lose_fat": "Losing fat"
        case "build_muscle": "Building muscle"
        case "get_fit": "Getting fitter"
        case "stay_consistent": "Staying consistent"
        default: "Showing up"
        }
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: 16) {
                    AsyncImage(url: showupAvatarURL((profile?.id.uuidString ?? "me").lowercased())) { $0.resizable().scaledToFill() } placeholder: { ShowupStyle.surface }
                        .frame(width: 72, height: 72).clipShape(Circle())
                    VStack(alignment: .leading, spacing: 4) {
                        Text(profile?.display_name ?? "You").font(ShowupType.title(24))
                        Text([goalText, profile?.days_per_week.map { "\($0) workouts a week" }].compactMap { $0 }.joined(separator: " · ")).font(.subheadline).foregroundStyle(ShowupStyle.muted)
                        if let email { Text(email).font(.footnote).foregroundStyle(ShowupStyle.muted) }
                    }
                }
                .padding(.vertical, 6)
                .accessibilityElement(children: .combine)
            }

            Section("Your progress") {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    stat("\(stats?.streak ?? 0)", "Day streak", "flame.fill")
                    stat("\(stats?.best_streak ?? 0)", "Best streak", "star.fill")
                    stat("\(stats?.check_ins ?? 0)", "Check-ins", "camera.fill")
                    stat("\(stats?.protein_days ?? 0)", "Protein goal days", "fork.knife")
                    stat((stats?.verified_reps ?? 0).formatted(), "Reps counted", "figure.strengthtraining.traditional")
                    stat("\(stats?.battles_won ?? 0)/\(stats?.battles_played ?? 0)", "Battles won", "trophy.fill")
                }
                .padding(.vertical, 6)
                if let start = stats?.start_weight, let now = stats?.current_weight {
                    let change = now - start
                    LabeledContent("Weight change", value: "\(change > 0 ? "+" : "")\(change.formatted(.number.precision(.fractionLength(1)))) kg")
                }
            }
            .listRowSeparator(.hidden)

            Section {
                row("Journey", "photo.stack", "Progress")
                row("Transformation reel", "film.stack", "Reel")
                row("Meals", "fork.knife", "Nutrition")
                row("Buddy (AI coach)", "sparkles", "Buddy")
                row("What Buddy knows", "brain.head.profile", "BuddyMemory")
            }

            Section("Account") {
                Button("Change name") { newName = profile?.display_name ?? ""; renaming = true }
                Button("Sign out") { confirmSignOut = true }
                if profile?.is_demo != true {
                    Button("Delete account", role: .destructive) { confirmDelete = true }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Profile")
        .task { await load() }
        .refreshable { await load() }
        .overlay { if deleting { ProgressView("Deleting your account…").padding(24).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16)) } }
        .alert("Change name", isPresented: $renaming) {
            TextField("Name", text: $newName).textContentType(.name)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                Task {
                    do { try await CrewNativeService.rename(newName.trimmingCharacters(in: .whitespaces)); await load() }
                    catch { self.error = "Could not save your name." }
                }
            }
        }
        .confirmationDialog("Sign out of Showup?", isPresented: $confirmSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive, action: onSignOut)
        }
        .confirmationDialog("Delete your account?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete account and all data", role: .destructive, action: deleteAccount)
        } message: {
            Text("This removes your check-ins, photos, meals and battles for good. It can't be undone.")
        }
        .alert("Profile", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(error ?? "") }
    }

    private func stat(_ value: String, _ title: String, _ symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol).font(.footnote).foregroundStyle(ShowupStyle.violet)
            Text(value).font(ShowupType.title(24))
            Text(title).font(.caption).foregroundStyle(ShowupStyle.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func row(_ title: String, _ symbol: String, _ route: String) -> some View {
        Button { navigate(route) } label: {
            HStack {
                Label(title, systemImage: symbol).foregroundStyle(ShowupStyle.ink)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
        }
    }

    private func load() async {
        async let p = CrewNativeService.profile()
        async let s = CrewNativeService.stats()
        (profile, stats) = await (p, s)
    }

    private func deleteAccount() {
        deleting = true
        Task {
            defer { deleting = false }
            do { try await CrewNativeService.deleteAccount() }
            catch { self.error = "Could not delete your account. Check your connection and try again." }
        }
    }
}
