import SwiftUI
import Supabase

struct MyProgress: Decodable, Equatable {
    let points: Int
    let level: Int
    let level_floor: Int
    let next_level: Int
    let today_checked_in: Bool
    let today_photo: Bool
    let today_meals: Int
    let today_protein: Int
    let protein_target: Int
    let today_moved: Bool
    let today_points: Int
}

/// Today tab: everything here comes from the signed-in person's own data.
struct TodayNativeView: View {
    let navigate: (String) -> Void

    @State private var profile: MyProfile?
    @State private var stats: MyStats?
    @State private var weekDays: Set<String> = []
    @State private var proteinToday = 0
    @State private var caloriesToday = 0
    @State private var crew: CrewNativeService.Bundle?
    @State private var quote: ShowupDailyQuote?
    @State private var progress: MyProgress?
    @State private var loaded = false

    private static let dayKey: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private var weekStart: Date {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        return calendar.dateInterval(of: .weekOfYear, for: .now)?.start ?? Calendar.current.startOfDay(for: .now)
    }

    private var weekDates: [Date] { (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: weekStart) } }
    private var checkedInToday: Bool { weekDays.contains(Self.dayKey.string(from: .now)) }
    private var proteinGoal: Int { profile?.protein_target_g ?? 120 }
    private var sessionGoal: Int { profile?.days_per_week ?? 4 }
    private var firstName: String { (profile?.display_name ?? "").split(separator: " ").first.map(String.init) ?? "" }

    private var greeting: String {
        switch Calendar.current.component(.hour, from: .now) {
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        case 17..<22: "Good evening"
        default: "Late night"
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                streakCard
                if let progress { checklist(progress) }
                HStack(spacing: 12) {
                    metric(title: "Protein", value: "\(proteinToday)", suffix: " / \(proteinGoal) g",
                           note: proteinToday >= proteinGoal ? "Goal reached" : "\(max(0, proteinGoal - proteinToday)) g to go",
                           progress: Double(proteinToday) / Double(max(proteinGoal, 1)), accent: true, route: "MealCapture")
                    metric(title: "This week", value: "\(weekDays.count)", suffix: " / \(sessionGoal)",
                           note: weekDays.count >= sessionGoal ? "Week done" : "workouts",
                           progress: Double(weekDays.count) / Double(max(sessionGoal, 1)), accent: false, route: "Progress")
                }
                quickActions
                crewCard
                royaleCard
                if let quote { quoteCard(quote) }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .background(Color.white)
        .redacted(reason: loaded ? [] : .placeholder)
        .task { await load() }
        .refreshable { await load() }
    }

    private var header: some View {
        HStack(spacing: 12) {
            AsyncImage(url: showupAvatarURL((profile?.id.uuidString ?? "me").lowercased())) { $0.resizable().scaledToFill() } placeholder: { ShowupStyle.surface }
                .frame(width: 46, height: 46).clipShape(Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))).font(.footnote).foregroundStyle(ShowupStyle.muted)
                Text(firstName.isEmpty ? greeting : "\(greeting), \(firstName)").font(ShowupType.title(22))
            }
            Spacer()
        }
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
    }

    private var streakCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Current streak").font(.footnote).foregroundStyle(.white.opacity(0.6))
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(stats?.streak ?? 0)").font(ShowupType.title(60)).contentTransition(.numericText())
                        Text((stats?.streak ?? 0) == 1 ? "day" : "days").font(.title3.weight(.medium)).foregroundStyle(.white.opacity(0.6))
                    }
                }
                Spacer()
                Image("icon_flame").resizable().scaledToFit().frame(width: 84, height: 90).accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Current streak \(stats?.streak ?? 0) days")

            HStack {
                ForEach(weekDates, id: \.self) { day in
                    let key = Self.dayKey.string(from: day)
                    let done = weekDays.contains(key)
                    let isToday = Calendar.current.isDateInToday(day)
                    VStack(spacing: 6) {
                        Text(day.formatted(.dateTime.weekday(.narrow))).font(.caption2).foregroundStyle(.white.opacity(0.55))
                        Circle()
                            .fill(done ? ShowupStyle.violet : Color.white.opacity(0.12))
                            .overlay(Circle().stroke(isToday ? Color.white : .clear, lineWidth: 2))
                            .overlay { if done { Image(systemName: "checkmark").font(.caption2.weight(.bold)) } }
                            .frame(width: 30, height: 30)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(day.formatted(.dateTime.weekday(.wide))), \(done ? "checked in" : "no check-in")")
                }
            }

            Button { navigate("Camera") } label: {
                HStack(spacing: 12) {
                    Image(systemName: checkedInToday ? "checkmark" : "camera.fill").font(.headline)
                        .frame(width: 44, height: 44).background(.white, in: Circle()).foregroundStyle(ShowupStyle.ink)
                    Text(checkedInToday ? "Checked in today · make a Day Card" : "Check in for today").font(.headline)
                    Spacer()
                    Image(systemName: "chevron.right").font(.subheadline.weight(.semibold)).opacity(0.6)
                }
                .padding(6).padding(.trailing, 12)
                .background(Color.white.opacity(0.1), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .foregroundStyle(.white)
        .background(ShowupStyle.ink, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }

    private func checklist(_ p: MyProgress) -> some View {
        let items: [(String, String, Bool, String)] = [
            ("Check in for today", "+10 points, +5 with a photo", p.today_checked_in, "Camera"),
            (p.today_meals > 0 ? "Meals logged · \(p.today_meals)" : "Log a meal", "+5 points each", p.today_meals > 0, p.today_meals > 0 ? "Nutrition" : "MealCapture"),
            ("Protein \(p.today_protein) / \(p.protein_target) g", "+10 points when you hit it", p.today_protein >= p.protein_target, "MealCapture"),
            ("Move: a battle or a counted set", "+15 points a battle", p.today_moved, "RoyaleHub"),
        ]
        let done = items.filter(\.2).count
        let span = max(1, p.next_level - p.level_floor)
        let fraction = min(1, max(0, Double(p.points - p.level_floor) / Double(span)))
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Today · \(done) of \(items.count) done").font(.footnote).foregroundStyle(ShowupStyle.muted)
                    Text(done == items.count ? "All done. See you tomorrow." : "Your daily checklist").font(ShowupType.title(19))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text("Lv \(p.level)").font(.headline)
                    Text("+\(p.today_points) today").font(.caption2)
                }
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Color(hex: 0xECE8FF), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .foregroundStyle(ShowupStyle.violet)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Level \(p.level), \(p.today_points) points today")
            }
            ProgressView(value: fraction).tint(ShowupStyle.violet)
                .accessibilityLabel("Progress to level \(p.level + 1)")
            Text("\(p.points) points · \(p.next_level - p.points) to level \(p.level + 1)").font(.caption).foregroundStyle(ShowupStyle.muted)
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    Button { navigate(item.3) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: item.2 ? "checkmark.square.fill" : "square")
                                .font(.title3)
                                .foregroundStyle(item.2 ? ShowupStyle.violet : Color(hex: 0xC4C4C1))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.0).font(.subheadline.weight(.semibold))
                                    .strikethrough(item.2, color: Color(hex: 0xC4C4C1))
                                    .foregroundStyle(item.2 ? ShowupStyle.muted : ShowupStyle.ink)
                                Text(item.1).font(.caption).foregroundStyle(ShowupStyle.muted)
                            }
                            Spacer()
                            if !item.2 { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary) }
                        }
                        .frame(minHeight: 52)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(item.2 ? "Done" : "Not done")
                    if index < items.count - 1 { Divider() }
                }
            }
        }
        .padding(16)
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(ShowupStyle.line))
    }

    private func metric(title: String, value: String, suffix: String, note: String, progress: Double, accent: Bool, route: String) -> some View {
        Button { navigate(route) } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.subheadline.weight(.semibold))
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(value).font(ShowupType.title(30))
                    Text(suffix).font(.subheadline).foregroundStyle(ShowupStyle.muted)
                }
                ProgressView(value: min(max(progress, 0), 1)).tint(accent ? ShowupStyle.violet : ShowupStyle.ink)
                Text(note).font(.caption).foregroundStyle(ShowupStyle.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .foregroundStyle(ShowupStyle.ink)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private var quickActions: some View {
        HStack(spacing: 10) {
            action("Log a meal", "fork.knife", "MealCapture")
            action("Ask Buddy", "sparkles", "Buddy")
            action("Journey", "photo.stack", "Progress")
        }
    }

    private func action(_ title: String, _ symbol: String, _ route: String) -> some View {
        Button { navigate(route) } label: {
            VStack(spacing: 8) {
                Image(systemName: symbol).font(.title3)
                Text(title).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 76)
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(ShowupStyle.line))
            .foregroundStyle(ShowupStyle.ink)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var crewCard: some View {
        Button { navigate("Crew") } label: {
            HStack(spacing: 12) {
                if let crew {
                    HStack(spacing: -10) {
                        ForEach(crew.members.prefix(4)) { member in
                            AsyncImage(url: showupAvatarURL(member.user_id.uuidString.lowercased())) { $0.resizable().scaledToFill() } placeholder: { ShowupStyle.surface }
                                .frame(width: 34, height: 34).clipShape(Circle()).overlay(Circle().stroke(.white, lineWidth: 2))
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(crew.crew.name).font(.headline)
                        let done = crew.members.filter { $0.checked_in_today == true }.count
                        Text("\(done) of \(crew.members.count) checked in today").font(.subheadline).foregroundStyle(ShowupStyle.muted)
                    }
                } else {
                    Image("EmptyCrew").resizable().scaledToFit().frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Find your crew").font(.headline)
                        Text("Start one or join with a code").font(.subheadline).foregroundStyle(ShowupStyle.muted)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").font(.subheadline.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(14)
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(ShowupStyle.line))
            .foregroundStyle(ShowupStyle.ink)
        }
        .buttonStyle(.plain)
    }

    private var royaleCard: some View {
        Button { navigate("RoyaleHub") } label: {
            HStack(spacing: 12) {
                Image(systemName: "bolt.fill").font(.headline).frame(width: 44, height: 44).background(ShowupStyle.violet, in: Circle()).foregroundStyle(.white)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Rep Royale").font(.headline)
                    Text("Battle your crew live · the camera counts reps").font(.subheadline).foregroundStyle(ShowupStyle.muted)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.subheadline.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(14)
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(ShowupStyle.line))
            .foregroundStyle(ShowupStyle.ink)
        }
        .buttonStyle(.plain)
    }

    private func quoteCard(_ quote: ShowupDailyQuote) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Today's note").font(.caption.weight(.semibold)).textCase(.uppercase).foregroundStyle(ShowupStyle.muted)
            Text("“\(quote.quote)”").font(ShowupType.title(18)).fixedSize(horizontal: false, vertical: true)
            if let author = quote.author { Text(author).font(.footnote).foregroundStyle(ShowupStyle.muted) }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ShowupStyle.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func load() async {
        guard let client = try? ShowupSupabaseService.client(), let user = ActivityService.userID else { loaded = true; return }
        struct Day: Decodable { let check_in_date: String }
        struct Item: Decodable { let protein_g: Double?; let calories: Double? }
        struct Meal: Decodable { let meal_items: [Item]? }
        let startOfDay = ISO8601DateFormatter().string(from: Calendar.current.startOfDay(for: .now))

        async let p = CrewNativeService.profile()
        async let s = CrewNativeService.stats()
        async let days = try? (client.from("check_ins").select("check_in_date").eq("user_id", value: user)
            .gte("check_in_date", value: Self.dayKey.string(from: weekStart)).execute().value as [Day])
        async let meals = try? (client.from("meals").select("meal_items(protein_g,calories)").eq("user_id", value: user)
            .gte("eaten_at", value: startOfDay).execute().value as [Meal])
        async let c = try? CrewNativeService.load()
        async let q = try? ShowupDataService.fetchDailyQuote()
        struct TZ: Encodable { let p_tz: String }
        async let prog = try? (client.rpc("my_progress", params: TZ(p_tz: TimeZone.current.identifier)).execute().value as [MyProgress])

        let (profileValue, statsValue, dayRows, mealRows, crewValue, quoteValue) = await (p, s, days, meals, c, q)
        let progressValue = await prog
        withAnimation(.snappy) {
            profile = profileValue
            stats = statsValue
            weekDays = Set((dayRows ?? []).map(\.check_in_date))
            let items = (mealRows ?? []).flatMap { $0.meal_items ?? [] }
            proteinToday = Int(items.compactMap(\.protein_g).reduce(0, +).rounded())
            caloriesToday = Int(items.compactMap(\.calories).reduce(0, +).rounded())
            crew = crewValue ?? nil
            quote = quoteValue ?? nil
            progress = progressValue?.first
            loaded = true
        }
    }
}
