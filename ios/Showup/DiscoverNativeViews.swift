import SwiftUI
import MapKit
import CoreLocation
import Supabase

// MARK: - Data

struct ShowupActivity: Decodable, Identifiable, Equatable {
    struct Participant: Decodable, Equatable { let user_id: UUID; let status: String? }

    let id: UUID
    let host_id: UUID
    let host_label: String?
    let title: String
    let category: String
    let starts_at: String
    let location_name: String?
    let area: String?
    let spots: Int
    let fee_inr: Int
    let description: String?
    let latitude: Double?
    let longitude: Double?
    let activity_participants: [Participant]?

    var start: Date { RoyaleService.date(starts_at) ?? .now }
    var going: Int { (activity_participants ?? []).filter { $0.status == nil || $0.status == "going" }.count }
    var spotsLeft: Int { max(0, spots - going) }
    func isGoing(_ user: UUID?) -> Bool { user.map { id in (activity_participants ?? []).contains { $0.user_id == id } } ?? false }
    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
    var place: String { location_name ?? area ?? "Place to be confirmed" }

    var color: Color {
        switch category {
        case "Runs": ShowupStyle.violet
        case "Combat": ShowupStyle.ink
        case "Turf": .green
        case "Gym": .red
        case "Yoga": .orange
        default: ShowupStyle.violet
        }
    }

    /// Bundled cover art for each activity type.
    var coverAsset: String {
        switch category {
        case "Combat": "CoverCombat"
        case "Turf": "CoverTurf"
        case "Gym": "CoverGym"
        case "Yoga": "CoverYoga"
        default: "CoverRuns"
        }
    }

    var symbol: String {
        switch category {
        case "Runs": "figure.run"
        case "Combat": "figure.martial.arts"
        case "Turf": "soccerball"
        case "Gym": "dumbbell"
        case "Yoga": "figure.yoga"
        default: "mappin"
        }
    }
}

enum ActivityService {
    static let categories = ["Runs", "Combat", "Turf", "Gym", "Yoga"]

    static var userID: UUID? { (try? ShowupSupabaseService.client())?.auth.currentSession?.user.id }

    static func upcoming() async throws -> [ShowupActivity] {
        try await ShowupSupabaseService.client()
            .from("activities")
            .select("id,host_id,host_label,title,category,starts_at,location_name,area,spots,fee_inr,description,latitude,longitude,activity_participants(user_id,status)")
            .gte("starts_at", value: ISO8601DateFormatter().string(from: .now.addingTimeInterval(-3600)))
            .order("starts_at")
            .limit(50)
            .execute().value
    }

    static func join(_ activity: ShowupActivity) async throws {
        guard let user = userID else { throw RoyaleError.generic("Sign in to join activities.") }
        struct Row: Encodable { let activity_id: UUID; let user_id: UUID }
        do {
            try await ShowupSupabaseService.client().from("activity_participants").insert(Row(activity_id: activity.id, user_id: user)).execute()
        } catch where error.localizedDescription.contains("duplicate") {}
    }

    static func leave(_ activity: ShowupActivity) async throws {
        guard let user = userID else { return }
        try await ShowupSupabaseService.client().from("activity_participants").delete()
            .eq("activity_id", value: activity.id).eq("user_id", value: user).execute()
    }

    struct NewActivity: Encodable {
        let host_id: UUID
        let title: String
        let category: String
        let starts_at: String
        let location_name: String?
        let spots: Int
        let fee_inr: Int
        let visibility: String
        var crew_id: UUID? = nil
        let description: String?
        let latitude: Double?
        let longitude: Double?
    }

    static func myCrewID() async -> UUID? {
        guard let user = userID else { return nil }
        struct Row: Decodable { let crew_id: UUID }
        let rows = try? await (ShowupSupabaseService.client().from("crew_members").select("crew_id").eq("user_id", value: user).limit(1).execute().value as [Row])
        return rows?.first?.crew_id
    }

    static func host(_ draft: NewActivity) async throws {
        var draft = draft
        if draft.visibility == "crew" {
            guard let crew = await myCrewID() else { throw RoyaleError.generic("Join a crew first to post a crew-only activity.") }
            draft.crew_id = crew
        }
        struct Created: Decodable { let id: UUID }
        let created: Created = try await ShowupSupabaseService.client().from("activities").insert(draft).select("id").single().execute().value
        struct Row: Encodable { let activity_id: UUID; let user_id: UUID }
        try? await ShowupSupabaseService.client().from("activity_participants").insert(Row(activity_id: created.id, user_id: draft.host_id)).execute()
    }
}

/// Asks for location only when the person taps "Near me", as Apple's guidelines recommend.
@MainActor
final class ShowupLocator: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var location: CLLocation?
    @Published var denied = false
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func request() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .denied, .restricted: denied = true
        default: manager.requestLocation()
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            if status == .authorizedWhenInUse || status == .authorizedAlways { self.manager.requestLocation() }
            if status == .denied { self.denied = true }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let last = locations.last
        Task { @MainActor in self.location = last }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}

// MARK: - Discover

struct DiscoverNativeView: View {
    let navigate: (String) -> Void
    @StateObject private var locator = ShowupLocator()
    @State private var activities: [ShowupActivity] = []
    @State private var loading = true
    @State private var error: String?
    @State private var filter = "All"
    @State private var mode = "Map"
    @State private var selected: ShowupActivity?
    @State private var hosting = false
    @State private var camera: MapCameraPosition = .region(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 10.5276, longitude: 76.2144), span: MKCoordinateSpan(latitudeDelta: 0.08, longitudeDelta: 0.08)))

    private var shown: [ShowupActivity] {
        let list = filter == "All" ? activities : activities.filter { $0.category == filter }
        guard let here = locator.location else { return list }
        return list.sorted { distance($0, from: here) ?? .infinity < distance($1, from: here) ?? .infinity }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            if loading && activities.isEmpty {
                ProgressView("Finding activities…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if mode == "Map" {
                map
            } else {
                list
            }
        }
        .background(Color.white)
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $selected) { activity in
            ActivityDetailSheet(activity: activity, distanceText: distanceText(activity)) { await load() }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $hosting) {
            HostActivitySheet(locator: locator) { await load() }
        }
        .alert("Discover", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(error ?? "") }
        .alert("Location is off", isPresented: $locator.denied) {
            Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } }
            Button("Not now", role: .cancel) {}
        } message: { Text("Turn on location for Showup in Settings to see activities near you.") }
        .onChange(of: locator.location) { _, location in
            guard let location else { return }
            withAnimation { camera = .region(MKCoordinateRegion(center: location.coordinate, span: MKCoordinateSpan(latitudeDelta: 0.1, longitudeDelta: 0.1))) }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(locator.location == nil ? "Coming up near Thrissur" : "Coming up near you").font(.footnote).foregroundStyle(ShowupStyle.muted)
                    Text("Discover").font(ShowupType.title(32))
                }
                Spacer()
                Button { hosting = true } label: {
                    Label("Host", systemImage: "plus").font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16).frame(minHeight: 44)
                        .background(ShowupStyle.ink, in: Capsule()).foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Host an activity")
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(["All"] + ActivityService.categories, id: \.self) { item in
                        Button(item) { withAnimation(.snappy) { filter = item } }
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 16).frame(minHeight: 40)
                            .background(filter == item ? ShowupStyle.ink : .white, in: Capsule())
                            .foregroundStyle(filter == item ? .white : ShowupStyle.ink)
                            .overlay(Capsule().stroke(filter == item ? .clear : ShowupStyle.line))
                            .accessibilityAddTraits(filter == item ? .isSelected : [])
                    }
                }
            }
            Picker("Show as", selection: $mode) {
                Text("Map").tag("Map")
                Text("List").tag("List")
            }
            .pickerStyle(.segmented)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private var map: some View {
        Map(position: $camera, selection: Binding(get: { selected?.id }, set: { id in selected = activities.first { $0.id == id } })) {
            UserAnnotation()
            ForEach(shown.filter { $0.coordinate != nil }) { activity in
                Annotation(activity.title, coordinate: activity.coordinate!, anchor: .bottom) {
                    VStack(spacing: 2) {
                        Image(systemName: activity.symbol)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(activity.color, in: Circle())
                            .overlay(Circle().stroke(.white, lineWidth: 3))
                            .shadow(color: .black.opacity(0.2), radius: 6, y: 3)
                        Text("\(activity.going) going").font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(.white, in: Capsule())
                    }
                    .accessibilityLabel("\(activity.title), \(activity.going) going")
                }
                .tag(activity.id)
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .mapControls {
            MapUserLocationButton()
            MapCompass()
        }
        .overlay(alignment: .bottomLeading) {
            Button { locator.request() } label: {
                Label(locator.location == nil ? "Near me" : "Update", systemImage: "location.fill")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16).frame(minHeight: 44)
                    .background(.regularMaterial, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(16)
        }
        .overlay(alignment: .top) {
            if shown.isEmpty { emptyCard.padding(16) }
        }
    }

    private var list: some View {
        List {
            if shown.isEmpty {
                emptyCard.listRowSeparator(.hidden)
            }
            ForEach(shown) { activity in
                Button { selected = activity } label: { ActivityRow(activity: activity, distance: distanceText(activity)) }
                    .buttonStyle(.plain)
            }
        }
        .listStyle(.plain)
    }

    private var emptyCard: some View {
        VStack(spacing: 6) {
            Image("EmptyCrew").resizable().scaledToFit().frame(width: 110, height: 110).accessibilityHidden(true)
            Text("Nothing coming up here yet").font(.headline)
            Text("Host the first one and your crew will see it.").font(.subheadline).foregroundStyle(ShowupStyle.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func distance(_ activity: ShowupActivity, from here: CLLocation) -> CLLocationDistance? {
        guard let point = activity.coordinate else { return nil }
        return here.distance(from: CLLocation(latitude: point.latitude, longitude: point.longitude))
    }

    private func distanceText(_ activity: ShowupActivity) -> String? {
        guard let here = locator.location, let meters = distance(activity, from: here) else { return nil }
        return Measurement(value: meters / 1000, unit: UnitLength.kilometers).formatted(.measurement(width: .abbreviated, numberFormatStyle: .number.precision(.fractionLength(1))))
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            activities = try await ActivityService.upcoming()
            if let open = selected { selected = activities.first { $0.id == open.id } }
        } catch {
            if activities.isEmpty { self.error = "Could not load activities. Pull down to try again." }
        }
    }
}

private struct ActivityRow: View {
    let activity: ShowupActivity
    let distance: String?

    var body: some View {
        HStack(spacing: 14) {
            VStack(spacing: 2) {
                Text(activity.start.formatted(.dateTime.weekday(.abbreviated))).font(.caption2.weight(.semibold)).foregroundStyle(ShowupStyle.muted).textCase(.uppercase)
                Text(activity.start.formatted(.dateTime.day())).font(ShowupType.title(20))
            }
            .frame(width: 52, height: 52)
            .background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(activity.title).font(.headline).lineLimit(2)
                Text([activity.start.formatted(date: .omitted, time: .shortened), distance, "\(activity.spotsLeft) spots left"].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(ShowupStyle.muted)
            }
            Spacer()
            Image(systemName: activity.symbol).foregroundStyle(activity.color).accessibilityHidden(true)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Detail

struct ActivityDetailSheet: View {
    let activity: ShowupActivity
    let distanceText: String?
    let onChange: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var going: Bool
    @State private var error: String?

    init(activity: ShowupActivity, distanceText: String?, onChange: @escaping () async -> Void) {
        self.activity = activity
        self.distanceText = distanceText
        self.onChange = onChange
        _going = State(initialValue: activity.isGoing(ActivityService.userID))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Image(activity.coverAsset)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 170)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .accessibilityHidden(true)
                    Label(activity.category, systemImage: activity.symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(activity.color)
                    Text(activity.title).font(ShowupType.title(28)).fixedSize(horizontal: false, vertical: true)

                    VStack(spacing: 0) {
                        info("calendar", "When", activity.start.formatted(.dateTime.weekday(.wide).day().month().hour().minute()))
                        Divider()
                        info("mappin.and.ellipse", "Where", [activity.place, distanceText.map { "\($0) away" }].compactMap { $0 }.joined(separator: " · "))
                        Divider()
                        info("person.2", "Spots", "\(activity.going + (going && !activity.isGoing(ActivityService.userID) ? 1 : 0)) going · \(activity.spotsLeft) left")
                        Divider()
                        info("indianrupeesign", "Entry", activity.fee_inr == 0 ? "Free" : "₹\(activity.fee_inr)")
                    }
                    .padding(.horizontal, 14)
                    .background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                    if let description = activity.description, !description.isEmpty {
                        Text(description).font(.body).foregroundStyle(Color(hex: 0x3A3A3A))
                    }
                    if let host = activity.host_label { Text("Hosted by \(host)").font(.footnote).foregroundStyle(ShowupStyle.muted) }

                    if let coordinate = activity.coordinate {
                        Map(initialPosition: .region(MKCoordinateRegion(center: coordinate, span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)))) {
                            Marker(activity.place, systemImage: activity.symbol, coordinate: coordinate).tint(activity.color)
                        }
                        .frame(height: 170)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .allowsHitTesting(false)
                        .accessibilityLabel("Map showing \(activity.place)")
                    }
                }
                .padding(20)
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    if let coordinate = activity.coordinate {
                        Button {
                            let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
                            item.name = activity.place
                            item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault])
                        } label: {
                            Label("Directions", systemImage: "arrow.triangle.turn.up.right.diamond").font(.headline)
                                .padding(.horizontal, 18).frame(minHeight: 54)
                                .overlay(Capsule().stroke(ShowupStyle.line))
                        }
                        .buttonStyle(.plain)
                    }
                    Button(action: toggle) {
                        Group {
                            if busy { ProgressView().tint(.white) } else { Text(going ? "You're going · Leave" : activity.spotsLeft == 0 ? "Full" : "Join") }
                        }
                        .font(.headline).frame(maxWidth: .infinity, minHeight: 54)
                        .background(going ? ShowupStyle.muted : ShowupStyle.ink, in: Capsule())
                        .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .disabled(busy || (!going && activity.spotsLeft == 0))
                    .sensoryFeedback(.success, trigger: going)
                }
                .padding(.horizontal, 20).padding(.vertical, 10)
                .background(.bar)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ShareLink(item: "\(activity.title) — \(activity.start.formatted(date: .abbreviated, time: .shortened)) at \(activity.place). Join me on Showup.") {
                        Image(systemName: "square.and.arrow.up")
                    }
                    .accessibilityLabel("Share activity")
                }
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
            .navigationBarTitleDisplayMode(.inline)
            .alert("Activity", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(error ?? "") }
        }
    }

    private func info(_ symbol: String, _ title: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).frame(width: 22).foregroundStyle(ShowupStyle.muted)
            Text(title).foregroundStyle(ShowupStyle.muted)
            Spacer()
            Text(value).multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
        .frame(minHeight: 48)
        .accessibilityElement(children: .combine)
    }

    private func toggle() {
        busy = true
        Task {
            defer { busy = false }
            do {
                if going { try await ActivityService.leave(activity) } else { try await ActivityService.join(activity) }
                going.toggle()
                await onChange()
            } catch {
                self.error = "Could not update. Check your connection and try again."
            }
        }
    }
}

// MARK: - Host

struct HostActivitySheet: View {
    @ObservedObject var locator: ShowupLocator
    let onCreated: () async -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var category = "Runs"
    @State private var startsAt = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
    @State private var place = ""
    @State private var spots = 10
    @State private var fee = 0
    @State private var crewOnly = false
    @State private var useLocation = true
    @State private var details = ""
    @State private var saving = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title, e.g. Sunday 5K", text: $title)
                    Picker("Type", selection: $category) {
                        ForEach(ActivityService.categories, id: \.self) { Text($0) }
                    }
                    DatePicker("Starts", selection: $startsAt, in: Date.now..., displayedComponents: [.date, .hourAndMinute])
                }
                Section {
                    TextField("Meeting point", text: $place)
                    Toggle("Pin my current location", isOn: $useLocation)
                        .onChange(of: useLocation) { _, on in if on { locator.request() } }
                } header: { Text("Where") } footer: {
                    Text(useLocation ? (locator.location == nil ? "Finding your location…" : "Your activity shows on the map where you are now.") : "It will show in the list but not on the map.")
                }
                Section("People") {
                    Stepper("Spots: \(spots)", value: $spots, in: 2...200)
                    Stepper(fee == 0 ? "Entry: free" : "Entry: ₹\(fee)", value: $fee, in: 0...5000, step: 50)
                    Toggle("Only my crew can see it", isOn: $crewOnly)
                }
                Section("Details") {
                    TextField("What to bring, pace, level…", text: $details, axis: .vertical).lineLimit(3...6)
                }
            }
            .navigationTitle("Host an activity")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if saving { ProgressView() } else {
                        Button("Post", action: post).disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .onAppear { if useLocation { locator.request() } }
            .alert("Host an activity", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: { Text(error ?? "") }
        }
        .interactiveDismissDisabled(saving)
    }

    private func post() {
        guard let user = ActivityService.userID else { error = "Sign in to host an activity."; return }
        saving = true
        let coordinate = useLocation ? locator.location?.coordinate : nil
        let draft = ActivityService.NewActivity(
            host_id: user,
            title: String(title.trimmingCharacters(in: .whitespaces).prefix(120)),
            category: category,
            starts_at: ISO8601DateFormatter().string(from: startsAt),
            location_name: place.isEmpty ? nil : String(place.prefix(160)),
            spots: spots,
            fee_inr: fee,
            visibility: crewOnly ? "crew" : "public",
            description: details.isEmpty ? nil : String(details.prefix(1000)),
            latitude: coordinate?.latitude,
            longitude: coordinate?.longitude
        )
        Task {
            defer { saving = false }
            do {
                try await ActivityService.host(draft)
                await onCreated()
                dismiss()
            } catch let failure as RoyaleError {
                self.error = failure.errorDescription
            } catch {
                self.error = "Could not post it. Check your connection and try again."
            }
        }
    }
}
