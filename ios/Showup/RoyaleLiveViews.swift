import SwiftUI
import AVFoundation
import CoreImage.CIFilterBuiltins
import Supabase

// MARK: - Data

struct RoyaleRoom: Decodable, Equatable {
    struct Player: Decodable, Equatable, Identifiable {
        let id: UUID
        let display_name: String
        let reps: Int
        let form_score: Int?
        let is_host: Bool
    }

    let id: UUID
    let code: String
    let owner_player_id: UUID?
    let viewer_player_id: UUID?
    let exercise: String
    let duration_seconds: Int
    let status: String
    let starts_at: String?
    let ends_at: String?
    let server_now: String
    let players: [Player]

    var startsAt: Date? { RoyaleService.date(starts_at) }
    var endsAt: Date? { RoyaleService.date(ends_at) }
    var isHost: Bool { viewer_player_id != nil && viewer_player_id == owner_player_id }
}

enum RoyaleError: LocalizedError {
    case notFound, full, generic(String)
    var errorDescription: String? {
        switch self {
        case .notFound: "We couldn't find that battle. Check the four-letter code."
        case .full: "That battle is full or has already started."
        case .generic(let message): message
        }
    }
}

enum RoyaleService {
    static let exercises = ["Squats", "Push-ups"]

    static func date(_ value: String?) -> Date? {
        guard let value else { return nil }
        let precise = ISO8601DateFormatter()
        precise.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = precise.date(from: value) { return date }
        return ISO8601DateFormatter().date(from: value)
    }

    /// Each phone gets its own secret for each battle so it can act as its player.
    static func token(for code: String) -> String {
        let key = "showup.royale.token.\(code.uppercased())"
        if let saved = UserDefaults.standard.string(forKey: key) { return saved }
        let fresh = UUID().uuidString + UUID().uuidString
        UserDefaults.standard.set(fresh, forKey: key)
        return fresh
    }

    private static func save(token: String, code: String) {
        UserDefaults.standard.set(token, forKey: "showup.royale.token.\(code.uppercased())")
    }

    static func create(exercise: String, name: String) async throws -> String {
        struct Params: Encodable { let p_exercise: String; let p_display_name: String; let p_duration_seconds: Int; let p_guest_token: String }
        struct Row: Decodable { let battle_id: UUID; let join_code: String }
        let token = UUID().uuidString + UUID().uuidString
        let rows: [Row] = try await ShowupSupabaseService.client()
            .rpc("create_royale_guest_battle", params: Params(p_exercise: exercise, p_display_name: name, p_duration_seconds: 60, p_guest_token: token))
            .execute().value
        guard let row = rows.first else { throw RoyaleError.generic("Could not open a battle. Try again.") }
        save(token: token, code: row.join_code)
        return row.join_code
    }

    static func join(code: String, name: String) async throws {
        struct Params: Encodable { let p_code: String; let p_display_name: String; let p_guest_token: String }
        do {
            try await ShowupSupabaseService.client()
                .rpc("join_royale_battle", params: Params(p_code: code, p_display_name: name, p_guest_token: token(for: code)))
                .execute()
        } catch {
            let text = error.localizedDescription.lowercased()
            if text.contains("not found") || text.contains("invalid") { throw RoyaleError.notFound }
            if text.contains("full") || text.contains("started") || text.contains("closed") { throw RoyaleError.full }
            throw error
        }
    }

    static func room(code: String) async throws -> RoyaleRoom? {
        struct Params: Encodable { let p_code: String; let p_guest_token: String }
        return try await ShowupSupabaseService.client()
            .rpc("get_battle_room", params: Params(p_code: code, p_guest_token: token(for: code)))
            .execute().value
    }

    private struct BattleParams: Encodable { let p_battle_id: UUID; let p_guest_token: String }

    static func start(_ room: RoyaleRoom) async throws {
        try await ShowupSupabaseService.client().rpc("start_battle", params: BattleParams(p_battle_id: room.id, p_guest_token: token(for: room.code))).execute()
    }

    static func activate(_ room: RoyaleRoom) async {
        _ = try? await ShowupSupabaseService.client().rpc("activate_battle", params: BattleParams(p_battle_id: room.id, p_guest_token: token(for: room.code))).execute()
    }

    static func finish(_ room: RoyaleRoom) async {
        _ = try? await ShowupSupabaseService.client().rpc("finish_battle", params: BattleParams(p_battle_id: room.id, p_guest_token: token(for: room.code))).execute()
    }

    static func recordRep(_ room: RoyaleRoom) async {
        struct Params: Encodable { let p_battle_id: UUID; let p_event_id: UUID; let p_guest_token: String }
        _ = try? await ShowupSupabaseService.client()
            .rpc("record_battle_rep", params: Params(p_battle_id: room.id, p_event_id: UUID(), p_guest_token: token(for: room.code)))
            .execute()
    }

    static func myName() async -> String {
        guard let client = try? ShowupSupabaseService.client(), let user = client.auth.currentSession?.user else { return "" }
        struct Row: Decodable { let display_name: String? }
        let row = try? await (client.from("profiles").select("display_name").eq("id", value: user.id).single().execute().value as Row)
        return row?.display_name ?? user.email?.components(separatedBy: "@").first ?? ""
    }

    static func inviteURL(code: String) -> URL {
        let base = (Bundle.main.object(forInfoDictionaryKey: "SHOWUP_WEB_BASE_URL") as? String).flatMap(URL.init(string:)) ?? URL(string: "https://showup.zevora.io")!
        return base.appending(path: "join").appending(path: code)
    }
}

// MARK: - Home

struct RoyaleHomeView: View {
    @ObservedObject var cameraModel: ShowupCameraModel
    @State private var name = ""
    @State private var exercise = RoyaleService.exercises[0]
    @State private var code = ""
    @State private var busy = false
    @State private var error: String?
    @State private var openRoom: String?
    @FocusState private var focused: Field?
    private enum Field { case name, code }

    private var todaysPick: String {
        let day = Calendar.current.ordinality(of: .day, in: .era, for: .now) ?? 0
        return RoyaleService.exercises[day % RoyaleService.exercises.count]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                hero
                challenge
                joinSection
                howItWorks
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.white)
        .navigationTitle("Rep Royale")
        .navigationBarTitleDisplayMode(.large)
        .navigationDestination(item: $openRoom) { code in
            RoyaleRoomView(code: code, cameraModel: cameraModel)
        }
        .alert("Rep Royale", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(error ?? "") }
        .task { if name.isEmpty { name = await RoyaleService.myName() } }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Live · up to 8 players").font(.footnote.weight(.medium)).foregroundStyle(.white.opacity(0.6))
                Text("Battle your crew live").font(ShowupType.title(28)).foregroundStyle(.white)
                Text("Everyone props a phone up. The camera counts every rep.").font(.subheadline).foregroundStyle(.white.opacity(0.7))
            }
            .accessibilityElement(children: .combine)

            VStack(alignment: .leading, spacing: 8) {
                Text("Your name").font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.7))
                TextField("", text: $name, prompt: Text("Your name").foregroundStyle(.white.opacity(0.4)))
                    .textContentType(.nickname)
                    .submitLabel(.done)
                    .focused($focused, equals: .name)
                    .font(.body)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 50)
                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            Picker("Exercise", selection: $exercise) {
                ForEach(RoyaleService.exercises, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.segmented)
            .colorScheme(.dark)

            Button(action: createBattle) {
                HStack(spacing: 8) {
                    if busy { ProgressView().tint(ShowupStyle.ink) } else { Circle().fill(ShowupStyle.violet).frame(width: 8, height: 8) }
                    Text(busy ? "Opening battle…" : "Start a battle")
                }
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(.white, in: Capsule())
                .foregroundStyle(ShowupStyle.ink)
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .sensoryFeedback(.impact, trigger: openRoom)
        }
        .padding(20)
        .background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private var challenge: some View {
        Button {
            exercise = todaysPick
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Today's challenge").font(.footnote).foregroundStyle(ShowupStyle.muted)
                    Text("60 seconds of \(todaysPick.lowercased())").font(.headline).foregroundStyle(ShowupStyle.ink)
                    Text(exercise == todaysPick ? "Selected · most reps wins" : "Tap to use it for your battle").font(.footnote).foregroundStyle(ShowupStyle.muted)
                }
                Spacer()
                Image(systemName: exercise == todaysPick ? "checkmark.circle.fill" : "timer").font(.title2).foregroundStyle(exercise == todaysPick ? ShowupStyle.violet : ShowupStyle.ink)
            }
            .padding(16)
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(ShowupStyle.line))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var joinSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Join a battle").font(.title3.weight(.semibold))
            HStack(spacing: 10) {
                TextField("Code", text: $code)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(.title3.monospaced().weight(.semibold))
                    .focused($focused, equals: .code)
                    .submitLabel(.join)
                    .onSubmit(joinBattle)
                    .onChange(of: code) { _, value in code = String(value.uppercased().filter(\.isLetter).prefix(4)) }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 52)
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(ShowupStyle.line))
                    .accessibilityLabel("Four-letter battle code")
                Button("Join", action: joinBattle)
                    .font(.headline)
                    .padding(.horizontal, 22)
                    .frame(minHeight: 52)
                    .background(code.count == 4 ? ShowupStyle.ink : ShowupStyle.line, in: Capsule())
                    .foregroundStyle(code.count == 4 ? .white : ShowupStyle.muted)
                    .disabled(code.count != 4 || busy)
            }
        }
    }

    private var howItWorks: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Prop your phone about 2 m away so your whole body is in frame.", systemImage: "iphone.gen3")
            Label("Only full reps the camera sees are counted.", systemImage: "figure.strengthtraining.functional")
            Label("Friends without the app can join from the web with the code.", systemImage: "link")
        }
        .font(.subheadline)
        .foregroundStyle(ShowupStyle.muted)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "Showup athlete" : String(trimmed.prefix(24))
    }

    private func createBattle() {
        focused = nil
        busy = true
        Task {
            defer { busy = false }
            do { openRoom = try await RoyaleService.create(exercise: exercise, name: displayName) }
            catch { self.error = (error as? LocalizedError)?.errorDescription ?? "Could not open a battle. Check your connection." }
        }
    }

    private func joinBattle() {
        guard code.count == 4 else { return }
        focused = nil
        busy = true
        let target = code
        Task {
            defer { busy = false }
            do {
                try await RoyaleService.join(code: target, name: displayName)
                openRoom = target
            } catch { self.error = (error as? LocalizedError)?.errorDescription ?? "Could not join that battle." }
        }
    }
}

// MARK: - Room (lobby → countdown → live → results)

struct RoyaleRoomView: View {
    let code: String
    @ObservedObject var cameraModel: ShowupCameraModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var room: RoyaleRoom?
    @State private var serverOffset: TimeInterval = 0
    @State private var now = Date()
    @State private var loadError: String?
    @State private var starting = false
    @State private var activated = false
    @State private var finished = false
    @State private var myReps = 0

    private let ticker = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    private var serverNow: Date { now.addingTimeInterval(serverOffset) }
    private var phase: String {
        guard let room else { return "loading" }
        if room.status == "completed" || finished { return "results" }
        if let starts = room.startsAt, let ends = room.endsAt, room.status == "countdown" || room.status == "live" {
            if serverNow < starts { return "countdown" }
            if serverNow < ends { return "live" }
            return "finishing"
        }
        return "lobby"
    }

    var body: some View {
        ZStack {
            switch phase {
            case "loading": ProgressView("Opening battle…").frame(maxWidth: .infinity, maxHeight: .infinity)
            case "lobby": lobby
            case "results": results
            default: arena
            }
        }
        .navigationTitle(phase == "lobby" ? "Lobby" : phase == "results" ? "Results" : "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(phase == "countdown" || phase == "live" || phase == "finishing" ? .hidden : .visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .persistentSystemOverlays(phase == "live" ? .hidden : .automatic)
        .alert("Rep Royale", isPresented: Binding(get: { loadError != nil }, set: { if !$0 { loadError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(loadError ?? "") }
        .task { await poll() }
        .onReceive(ticker) { now = $0; Task { await advance() } }
        .onChange(of: cameraModel.repCount) { old, new in countReps(from: old, to: new) }
        .onChange(of: phase) { _, value in phaseChanged(value) }
        .onDisappear {
            cameraModel.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .sensoryFeedback(.increase, trigger: myReps)
        .sensoryFeedback(.success, trigger: finished)
    }

    // MARK: Lobby

    private var lobby: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 14) {
                    Text("\(room?.exercise ?? "") · 60 seconds · most reps wins").font(.footnote.weight(.medium)).foregroundStyle(.white.opacity(0.65))
                    RoyaleQRCode(text: RoyaleService.inviteURL(code: code).absoluteString)
                        .frame(width: 150, height: 150)
                        .padding(12)
                        .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    Text("Scan to join, or enter the code").font(.footnote).foregroundStyle(.white.opacity(0.65))
                    Text(code).font(ShowupType.title(44)).tracking(8).foregroundStyle(.white)
                        .accessibilityLabel("Code \(code.map(String.init).joined(separator: " "))")
                    ShareLink(item: RoyaleService.inviteURL(code: code), subject: Text("Join my Rep Royale battle"), message: Text("Join my battle on Showup with code \(code)")) {
                        Label("Invite friends", systemImage: "square.and.arrow.up").font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 18).frame(minHeight: 44)
                            .background(Color.white.opacity(0.12), in: Capsule())
                            .foregroundStyle(.white)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(20)
                .background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 28, style: .continuous))

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Players").font(.title3.weight(.semibold))
                        Spacer()
                        Text("\(room?.players.count ?? 0) of 8").font(.subheadline).foregroundStyle(ShowupStyle.muted)
                    }
                    VStack(spacing: 0) {
                        ForEach(room?.players ?? []) { player in
                            HStack(spacing: 12) {
                                RoyaleAvatar(seed: player.id.uuidString, name: player.display_name)
                                Text(player.id == room?.viewer_player_id ? "\(player.display_name) (you)" : player.display_name).font(.body)
                                Spacer()
                                if player.is_host { Text("Host").font(.caption.weight(.semibold)).padding(.horizontal, 10).padding(.vertical, 5).background(ShowupStyle.ink, in: Capsule()).foregroundStyle(.white) }
                            }
                            .frame(minHeight: 52)
                            Divider()
                        }
                    }
                    .padding(.horizontal, 14)
                    .background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
            }
            .padding(20)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                if room?.isHost == true {
                    Button(action: start) {
                        HStack(spacing: 8) {
                            if starting { ProgressView().tint(.white) } else { Circle().fill(ShowupStyle.violet).frame(width: 8, height: 8) }
                            Text(starting ? "Starting…" : "Start battle")
                        }
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 56)
                        .background(ShowupStyle.ink, in: Capsule()).foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .disabled(starting)
                } else {
                    Label("Waiting for the host to start", systemImage: "hourglass").font(.subheadline).foregroundStyle(ShowupStyle.muted).frame(minHeight: 56)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 10)
            .background(.bar)
        }
    }

    // MARK: Countdown + live

    private var arena: some View {
        ZStack {
            RoyaleCameraPreview(session: cameraModel.session).ignoresSafeArea()
            LinearGradient(colors: [.black.opacity(0.55), .clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()

            if phase == "countdown" {
                VStack(spacing: 6) {
                    Text("Starts in").font(.headline).foregroundStyle(.white.opacity(0.75))
                    Text("\(max(1, Int(ceil((room?.startsAt ?? serverNow).timeIntervalSince(serverNow)))))")
                        .font(ShowupType.title(140)).foregroundStyle(.white)
                        .contentTransition(reduceMotion ? .identity : .numericText(countsDown: true))
                    Label(cameraModel.bodyVisible ? "Whole body in frame" : "Step back so your whole body shows", systemImage: cameraModel.bodyVisible ? "checkmark.circle.fill" : "figure.walk")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16).frame(minHeight: 44)
                        .background(.ultraThinMaterial, in: Capsule())
                        .foregroundStyle(.white)
                }
            } else {
                VStack {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 0) {
                            Label("Live · \(room?.exercise ?? "")", systemImage: "dot.radiowaves.left.and.right").font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.8))
                            Text("\(myReps)").font(ShowupType.title(110)).foregroundStyle(.white)
                                .contentTransition(reduceMotion ? .identity : .numericText())
                                .accessibilityLabel("\(myReps) reps")
                            Text(cameraModel.phaseDescription).font(.subheadline).foregroundStyle(.white.opacity(0.75))
                        }
                        Spacer()
                        Text(timeLeft).font(.title3.monospacedDigit().weight(.semibold)).foregroundStyle(.white)
                            .frame(width: 64, height: 64).background(.ultraThinMaterial, in: Circle())
                            .accessibilityLabel("\(timeLeft) left")
                    }
                    Spacer()
                    leaderboard
                }
                .padding(20)
            }
        }
        .background(Color.black)
    }

    private var timeLeft: String {
        let seconds = max(0, Int(ceil((room?.endsAt ?? serverNow).timeIntervalSince(serverNow))))
        return String(format: "0:%02d", seconds)
    }

    private var leaderboard: some View {
        VStack(spacing: 2) {
            ForEach(Array((room?.players ?? []).prefix(4).enumerated()), id: \.element.id) { index, player in
                let mine = player.id == room?.viewer_player_id
                HStack {
                    Text("\(index + 1)").font(.subheadline.monospacedDigit().weight(.semibold)).frame(width: 24, alignment: .leading)
                    Text(mine ? "You" : player.display_name).font(.subheadline.weight(mine ? .semibold : .regular))
                    Spacer()
                    Text("\(mine ? max(myReps, player.reps) : player.reps)").font(.headline.monospacedDigit())
                }
                .padding(.horizontal, 12).frame(minHeight: 40)
                .background(mine ? ShowupStyle.violet : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .foregroundStyle(.white)
            }
        }
        .padding(10)
        .background(.ultraThinMaterial.opacity(0.9), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .environment(\.colorScheme, .dark)
    }

    // MARK: Results

    private var results: some View {
        let ranked = (room?.players ?? []).sorted { $0.reps > $1.reps }
        let me = ranked.firstIndex { $0.id == room?.viewer_player_id }
        return ScrollView {
            VStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Winner").font(.footnote).foregroundStyle(.white.opacity(0.6))
                    Text(ranked.first.map { $0.id == room?.viewer_player_id ? "You" : $0.display_name } ?? "—").font(ShowupType.title(36)).foregroundStyle(.white)
                    HStack(spacing: 8) {
                        RoyaleMetric(title: "Your reps", value: "\(me.map { ranked[$0].reps } ?? myReps)")
                        RoyaleMetric(title: "Place", value: me.map { "\($0 + 1)" } ?? "—")
                        RoyaleMetric(title: "Players", value: "\(ranked.count)")
                    }
                    Text("Only reps the camera counted are included.").font(.footnote).foregroundStyle(.white.opacity(0.6))
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 28, style: .continuous))

                VStack(spacing: 0) {
                    ForEach(Array(ranked.enumerated()), id: \.element.id) { index, player in
                        HStack(spacing: 12) {
                            Text("\(index + 1)").font(.headline.monospacedDigit()).foregroundStyle(index == 0 ? ShowupStyle.violet : ShowupStyle.muted).frame(width: 24)
                            RoyaleAvatar(seed: player.id.uuidString, name: player.display_name)
                            Text(player.id == room?.viewer_player_id ? "You" : player.display_name)
                            Spacer()
                            Text("\(player.reps)").font(.headline.monospacedDigit())
                        }
                        .frame(minHeight: 52)
                        Divider()
                    }
                }
                .padding(.horizontal, 14)
                .background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            }
            .padding(20)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 10) {
                ShareLink(item: "I did \(myReps) \(room?.exercise.lowercased() ?? "reps") in 60 seconds on Showup Rep Royale 💪") {
                    Label("Share", systemImage: "square.and.arrow.up").font(.headline).frame(minHeight: 54).padding(.horizontal, 20)
                        .overlay(Capsule().stroke(ShowupStyle.line)).foregroundStyle(ShowupStyle.ink)
                }
                Button { dismiss() } label: {
                    Text("Done").font(.headline).frame(maxWidth: .infinity, minHeight: 54)
                        .background(ShowupStyle.ink, in: Capsule()).foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20).padding(.vertical, 10)
            .background(.bar)
        }
    }

    // MARK: Logic

    private func poll() async {
        while !Task.isCancelled {
            do {
                if let fresh = try await RoyaleService.room(code: code) {
                    if let server = RoyaleService.date(fresh.server_now) { serverOffset = server.timeIntervalSinceNow }
                    room = fresh
                } else if room == nil {
                    loadError = RoyaleError.notFound.errorDescription
                    return
                }
            } catch {
                if room == nil { loadError = "Could not load the battle. Check your connection." }
            }
            if phase == "results" && room?.status == "completed" { return }
            try? await Task.sleep(for: .seconds(phase == "live" ? 1 : 1.5))
        }
    }

    private func advance() async {
        guard let room else { return }
        if phase == "live" && !activated && room.status == "countdown" {
            activated = true
            await RoyaleService.activate(room)
        }
        if phase == "finishing" && !finished {
            finished = true
            await RoyaleService.finish(room)
            if let fresh = try? await RoyaleService.room(code: code) { self.room = fresh }
        }
    }

    private func phaseChanged(_ value: String) {
        switch value {
        case "countdown":
            cameraModel.exercise = room?.exercise == "Push-ups" ? .pushUp : .squat
            cameraModel.resetSet()
            cameraModel.start()
            UIApplication.shared.isIdleTimerDisabled = true
        case "live":
            cameraModel.resetSet()
            myReps = 0
        case "results":
            cameraModel.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        default: break
        }
    }

    private func countReps(from old: Int, to new: Int) {
        guard phase == "live", new > old, let room else { return }
        let added = new - old
        myReps += added
        Task { for _ in 0..<added { await RoyaleService.recordRep(room) } }
    }

    private func start() {
        guard let room else { return }
        starting = true
        Task {
            defer { starting = false }
            do {
                try await RoyaleService.start(room)
                if let fresh = try await RoyaleService.room(code: code) { self.room = fresh }
            } catch { loadError = "Only the host can start, and only from the lobby." }
        }
    }
}

// MARK: - Pieces

struct RoyaleAvatar: View {
    let seed: String
    let name: String
    var body: some View {
        AsyncImage(url: URL(string: "https://api.dicebear.com/9.x/notionists/png?seed=\(seed.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "showup")&size=96&backgroundColor=ece8ff&radius=50")) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Text(String(name.prefix(1)).uppercased()).font(.footnote.weight(.semibold)).frame(maxWidth: .infinity, maxHeight: .infinity).background(ShowupStyle.surface)
        }
        .frame(width: 34, height: 34)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

private struct RoyaleMetric: View {
    let title: String
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.white.opacity(0.6))
            Text(value).font(ShowupType.title(26)).foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

struct RoyaleQRCode: View {
    let text: String
    var body: some View {
        if let image = Self.make(text) {
            Image(uiImage: image).interpolation(.none).resizable().scaledToFit()
                .accessibilityLabel("QR code to join this battle")
        } else {
            Color.clear
        }
    }

    private static func make(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cg = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

struct RoyaleCameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}
}
