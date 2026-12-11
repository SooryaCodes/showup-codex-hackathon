import Supabase
import SwiftUI

// MARK: - Data

struct JourneyCheckIn: Decodable, Identifiable, Equatable {
    let check_in_date: String
    let photo_path: String?
    let weight_kg: Double?
    let caption: String?
    let note: String?
    var id: String { check_in_date }
    var date: Date { JourneyService.dayFormatter.date(from: check_in_date) ?? .now }
}

struct JourneyMealItem: Decodable, Equatable {
    let name: String
    let quantity: Double?
    let unit: String?
    let calories: Double?
    let protein_g: Double?

    var portion: String? {
        guard let quantity, quantity > 0 else { return nil }
        let amount = quantity.rounded() == quantity ? String(Int(quantity)) : quantity.formatted(.number.precision(.fractionLength(1)))
        return [amount, unit].compactMap { $0 }.joined(separator: " ")
    }

    /// "4 g protein · 1 cup · 205 kcal"
    var summary: String {
        var parts = ["\(Int((protein_g ?? 0).rounded())) g protein"]
        if let portion { parts.append(portion) }
        if let calories, calories > 0 { parts.append("\(Int(calories.rounded())) kcal") }
        return parts.joined(separator: " · ")
    }
}

struct JourneyMeal: Decodable, Identifiable, Equatable {
    let id: UUID
    let meal_type: String?
    let eaten_at: String
    let photo_path: String?
    let notes: String?
    let meal_items: [JourneyMealItem]?

    var date: Date { RoyaleService.date(eaten_at) ?? .now }
    var items: [JourneyMealItem] { meal_items ?? [] }
    var protein: Int { Int(items.reduce(0) { $0 + ($1.protein_g ?? 0) }.rounded()) }
    var calories: Int { Int(items.reduce(0) { $0 + ($1.calories ?? 0) }.rounded()) }
    var title: String {
        if let notes, !notes.isEmpty { return notes }
        if !items.isEmpty { return items.prefix(3).map(\.name).joined(separator: ", ") }
        return (meal_type ?? "Meal").capitalized
    }
}

/// A run of consecutive check-in days.
struct StreakRun: Identifiable {
    let start: Date
    let end: Date
    let days: Int
    var id: Date { start }
}

enum JourneyService {
    static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func checkIns() async throws -> [JourneyCheckIn] {
        guard let user = ActivityService.userID else { return [] }
        return try await ShowupSupabaseService.client().from("check_ins")
            .select("check_in_date,photo_path,weight_kg,caption,note")
            .eq("user_id", value: user)
            .order("check_in_date", ascending: false)
            .limit(400)
            .execute().value
    }

    static func meals(limit: Int = 200) async throws -> [JourneyMeal] {
        guard let user = ActivityService.userID else { return [] }
        return try await ShowupSupabaseService.client().from("meals")
            .select("id,meal_type,eaten_at,photo_path,notes,meal_items(name,quantity,unit,calories,protein_g)")
            .eq("user_id", value: user)
            .order("eaten_at", ascending: false)
            .limit(limit)
            .execute().value
    }

    static func runs(_ checkIns: [JourneyCheckIn]) -> [StreakRun] {
        let calendar = Calendar.current
        let days = Array(Set(checkIns.map { calendar.startOfDay(for: $0.date) })).sorted()
        var runs: [StreakRun] = []
        var start: Date?
        var previous: Date?
        var count = 0
        for day in days {
            if let previous, let next = calendar.date(byAdding: .day, value: 1, to: previous), calendar.isDate(next, inSameDayAs: day) {
                count += 1
            } else {
                if let start, let previous { runs.append(StreakRun(start: start, end: previous, days: count)) }
                start = day
                count = 1
            }
            previous = day
        }
        if let start, let previous { runs.append(StreakRun(start: start, end: previous, days: count)) }
        return runs.sorted { $0.end > $1.end }
    }
}

// MARK: - Journey

struct JourneyNativeView: View {
    let navigate: (String) -> Void

    @State private var checkIns: [JourneyCheckIn] = []
    @State private var meals: [JourneyMeal] = []
    @State private var signed: [String: URL] = [:]
    @State private var loading = true
    @State private var error: String?
    @State private var selected: JourneyCheckIn?
    @State private var showingStreaks = false

    private var runs: [StreakRun] { JourneyService.runs(checkIns) }
    private var currentStreak: Int {
        guard let latest = runs.first else { return 0 }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let gap = calendar.dateComponents([.day], from: latest.end, to: today).day ?? 99
        return gap <= 1 ? latest.days : 0
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if loading && checkIns.isEmpty {
                    ProgressView("Loading your days…").frame(maxWidth: .infinity, minHeight: 300)
                } else if checkIns.isEmpty {
                    ContentUnavailableView {
                        Label("Your first day starts here", systemImage: "photo.stack")
                    } description: {
                        Text("Check in after your next workout. Your photos, weight and meals gather here.")
                    } actions: {
                        Button("Check in now") { navigate("Camera") }.buttonStyle(.borderedProminent)
                    }
                    .frame(minHeight: 360)
                } else {
                    stats
                    Button { navigate("Reel") } label: {
                        HStack {
                            Label("Make my transformation reel", systemImage: "film.stack")
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                        }
                        .font(.headline)
                        .padding(16)
                        .background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    Text("All your days").font(.title3.weight(.semibold))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 10)], spacing: 10) {
                        ForEach(checkIns) { day in
                            Button { selected = day } label: { tile(day) }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Day \(dayNumber(day)), \(day.date.formatted(date: .abbreviated, time: .omitted))")
                        }
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .background(Color.white)
        .navigationTitle("Journey")
        .navigationBarTitleDisplayMode(.large)
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $selected) { day in
            JourneyDayDetail(day: day, number: dayNumber(day), meals: meals.filter { Calendar.current.isDate($0.date, inSameDayAs: day.date) }, signed: signed)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showingStreaks) {
            NavigationStack { StreakHistoryView(runs: runs, current: currentStreak) }
                .presentationDetents([.medium, .large])
        }
        .alert("Journey", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(error ?? "") }
    }

    private var stats: some View {
        HStack(spacing: 10) {
            Button { showingStreaks = true } label: {
                statCard("\(currentStreak)", "Current streak", "flame.fill", showsChevron: true)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows your streak history")
            statCard("\(runs.map(\.days).max() ?? 0)", "Best streak", "star.fill", showsChevron: false)
            statCard("\(checkIns.filter { $0.photo_path != nil }.count)", "Photos", "camera.fill", showsChevron: false)
        }
    }

    private func statCard(_ value: String, _ title: String, _ symbol: String, showsChevron: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: symbol).font(.footnote).foregroundStyle(ShowupStyle.violet)
                Spacer()
                if showsChevron { Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(ShowupStyle.muted) }
            }
            Text(value).font(ShowupType.title(26))
            Text(title).font(.caption).foregroundStyle(ShowupStyle.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func tile(_ day: JourneyCheckIn) -> some View {
        ZStack(alignment: .bottomLeading) {
            if day.photo_path != nil {
                ShowupPhoto(path: day.photo_path, signed: signed)
            } else {
                ShowupStyle.surface.overlay(Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(ShowupStyle.violet))
            }
            LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 0) {
                Text("DAY \(dayNumber(day))").font(.caption.weight(.bold))
                Text(day.date, format: .dateTime.day().month(.abbreviated)).font(.caption2)
            }
            .foregroundStyle(.white)
            .padding(8)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 140)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func dayNumber(_ day: JourneyCheckIn) -> Int {
        guard let first = checkIns.last else { return 1 }
        return (Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: first.date), to: Calendar.current.startOfDay(for: day.date)).day ?? 0) + 1
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            async let c = JourneyService.checkIns()
            async let m = JourneyService.meals()
            let (days, food) = try await (c, m)
            checkIns = days
            meals = food
            signed = await ShowupPhotos.signedURLs(days.compactMap(\.photo_path) + food.compactMap(\.photo_path))
        } catch {
            self.error = "Couldn't load your journey. Pull down to try again."
        }
    }
}

struct JourneyDayDetail: View {
    let day: JourneyCheckIn
    let number: Int
    let meals: [JourneyMeal]
    let signed: [String: URL]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if day.photo_path != nil {
                        ShowupPhoto(path: day.photo_path, signed: signed)
                            .frame(maxWidth: .infinity).frame(height: 420)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .accessibilityLabel("Check-in photo")
                    }
                    if let caption = day.caption ?? day.note, !caption.isEmpty {
                        Text(caption).font(.body)
                    }
                    if let kg = day.weight_kg, kg > 0 {
                        LabeledContent("Weight", value: "\(kg.formatted(.number.precision(.fractionLength(1)))) kg")
                    }
                    Text("Meals").font(.headline)
                    if meals.isEmpty {
                        Text("No meals logged this day.").font(.subheadline).foregroundStyle(ShowupStyle.muted)
                    } else {
                        ForEach(meals) { meal in MealRow(meal: meal, signed: signed) }
                    }
                }
                .padding(20)
            }
            .navigationTitle("Day \(number) · \(day.date.formatted(.dateTime.day().month(.abbreviated)))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct StreakHistoryView: View {
    let runs: [StreakRun]
    let current: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                LabeledContent("Current streak", value: current == 1 ? "1 day" : "\(current) days")
                LabeledContent("Best streak", value: "\(runs.map(\.days).max() ?? 0) days")
            }
            Section("Streak history") {
                if runs.isEmpty { Text("No check-ins yet.").foregroundStyle(ShowupStyle.muted) }
                ForEach(runs) { run in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(run.days == 1 ? "1 day" : "\(run.days) days").font(.headline)
                            Text("\(run.start.formatted(.dateTime.day().month(.abbreviated))) – \(run.end.formatted(.dateTime.day().month(.abbreviated).year()))").font(.footnote).foregroundStyle(ShowupStyle.muted)
                        }
                        Spacer()
                        Capsule().fill(ShowupStyle.violet).frame(width: CGFloat(min(run.days, 60)) * 2 + 8, height: 8)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .navigationTitle("Streaks")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
    }
}

// MARK: - Meals history

struct MealsHistoryNativeView: View {
    let navigate: (String) -> Void
    @State private var meals: [JourneyMeal] = []
    @State private var signed: [String: URL] = [:]
    @State private var loading = true
    @State private var error: String?
    @State private var selected: JourneyMeal?

    private struct MealDay: Identifiable {
        let day: Date
        let meals: [JourneyMeal]
        var id: Date { day }
    }

    private var days: [MealDay] {
        let grouped = Dictionary(grouping: meals) { Calendar.current.startOfDay(for: $0.date) }
        return grouped.keys.sorted(by: >).map { key in MealDay(day: key, meals: (grouped[key] ?? []).sorted { $0.date > $1.date }) }
    }

    var body: some View {
        List {
            if loading && meals.isEmpty {
                ProgressView("Loading your meals…").frame(maxWidth: .infinity, minHeight: 200)
            } else if meals.isEmpty {
                ContentUnavailableView {
                    Label("No meals yet", systemImage: "fork.knife")
                } description: {
                    Text("Snap your plate and Buddy works out the protein.")
                } actions: {
                    Button("Log a meal") { navigate("MealCapture") }.buttonStyle(.borderedProminent)
                }
            }
            ForEach(days) { group in
                Section {
                    ForEach(group.meals) { meal in
                        Button { selected = meal } label: { MealRow(meal: meal, signed: signed) }
                            .buttonStyle(.plain)
                    }
                } header: {
                    HStack {
                        Text(group.day.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)))
                        Spacer()
                        Text("\(group.meals.reduce(0) { $0 + $1.protein }) g protein")
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Meals")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { navigate("MealCapture") } label: { Label("Log a meal", systemImage: "camera") }
            }
        }
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $selected) { meal in MealDetailSheet(meal: meal, signed: signed) }
        .alert("Meals", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(error ?? "") }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            meals = try await JourneyService.meals()
            signed = await ShowupPhotos.signedURLs(meals.compactMap(\.photo_path))
        } catch {
            self.error = "Couldn't load your meals. Pull down to try again."
        }
    }
}

struct MealRow: View {
    let meal: JourneyMeal
    let signed: [String: URL]

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if meal.photo_path != nil {
                    ShowupPhoto(path: meal.photo_path, signed: signed)
                } else {
                    ShowupStyle.surface.overlay(Image(systemName: "fork.knife").foregroundStyle(ShowupStyle.muted))
                }
            }
            .frame(width: 64, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(meal.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                Text("\((meal.meal_type ?? "meal").capitalized) · \(meal.date.formatted(date: .omitted, time: .shortened))").font(.caption).foregroundStyle(ShowupStyle.muted)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(meal.protein) g").font(.headline)
                Text("protein").font(.caption2).foregroundStyle(ShowupStyle.muted)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct MealDetailSheet: View {
    let meal: JourneyMeal
    let signed: [String: URL]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if meal.photo_path != nil {
                    ShowupPhoto(path: meal.photo_path, signed: signed)
                        .frame(height: 280).frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .listRowInsets(EdgeInsets())
                        .accessibilityLabel("Meal photo")
                }
                Section {
                    LabeledContent("Protein", value: "\(meal.protein) g")
                    if meal.calories > 0 { LabeledContent("Calories", value: "\(meal.calories) kcal") }
                }
                Section("Items") {
                    if meal.items.isEmpty { Text("No items saved.").foregroundStyle(ShowupStyle.muted) }
                    ForEach(Array(meal.items.enumerated()), id: \.offset) { _, item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name).font(.body.weight(.semibold))
                            Text(item.summary).font(.footnote).foregroundStyle(ShowupStyle.muted)
                        }
                    }
                }
            }
            .navigationTitle(meal.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Crew member sheet

struct CrewMemberSheet: View {
    let member: CrewMemberSummary
    let feed: [CrewFeedItem]
    let signed: [String: URL]
    let isMe: Bool
    let onBattle: () -> Void
    @Environment(\.dismiss) private var dismiss

    private var photos: [CrewFeedItem] { feed.filter { $0.user_id == member.user_id && $0.photo_path != nil } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 14) {
                        AsyncImage(url: showupAvatarURL(member.user_id.uuidString.lowercased())) { $0.resizable().scaledToFill() } placeholder: { ShowupStyle.surface }
                            .frame(width: 72, height: 72).clipShape(Circle())
                        VStack(alignment: .leading, spacing: 3) {
                            Text(isMe ? "You" : member.name).font(ShowupType.title(24))
                            Text(member.checked_in_today == true ? "Checked in today" : "Not checked in yet").font(.subheadline).foregroundStyle(member.checked_in_today == true ? ShowupStyle.violet : ShowupStyle.muted)
                        }
                    }
                    HStack(spacing: 10) {
                        stat("\(member.streak ?? 0)", "day streak")
                        stat("\(member.week_sessions ?? 0)", "this week")
                        stat("\(member.battles_won ?? 0)", "battles won")
                    }
                    if let latest = member.latest_photo ?? photos.first?.photo_path {
                        ShowupPhoto(path: latest, signed: signed)
                            .frame(maxWidth: .infinity).frame(height: 360)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .accessibilityLabel("\(member.name)'s latest check-in photo")
                        if let caption = member.latest_caption, !caption.isEmpty { Text(caption).font(.body) }
                    }
                    if photos.count > 1 {
                        Text("Recent check-ins").font(.headline)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(photos) { item in
                                    ShowupPhoto(path: item.photo_path, signed: signed)
                                        .frame(width: 110, height: 146)
                                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                }
                            }
                        }
                    }
                    if !isMe {
                        Button { dismiss(); onBattle() } label: {
                            Label("Challenge to a battle", systemImage: "bolt.fill").font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .background(ShowupStyle.ink, in: Capsule()).foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(20)
            }
            .navigationTitle(isMe ? "You" : member.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(ShowupType.title(22))
            Text(label).font(.caption).foregroundStyle(ShowupStyle.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// Full-screen viewer for a crew check-in photo.
struct CrewPhotoViewer: View {
    let item: CrewFeedItem
    let signed: [String: URL]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.black.ignoresSafeArea()
            ShowupPhoto(path: item.photo_path, signed: signed)
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            VStack(alignment: .leading, spacing: 4) {
                Spacer()
                Text(item.display_name ?? "Crew member").font(.headline)
                if let title = item.title { Text(title).font(.subheadline) }
                if let detail = item.detail, !detail.isEmpty { Text(detail).font(.footnote).opacity(0.8) }
            }
            .foregroundStyle(.white)
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .foregroundStyle(.white)
            .padding(16)
            .accessibilityLabel("Close")
        }
        .gesture(DragGesture().onEnded { value in if value.translation.height > 80 { dismiss() } })
    }
}
