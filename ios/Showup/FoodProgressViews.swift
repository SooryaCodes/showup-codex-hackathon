import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

private enum FPStyle {
    static let ink = Color(red: 10/255, green: 10/255, blue: 10/255)
    static let muted = Color(red: 107/255, green: 107/255, blue: 107/255)
    static let softMuted = Color(red: 154/255, green: 154/255, blue: 154/255)
    static let line = Color(red: 232/255, green: 232/255, blue: 230/255)
    static let surface = Color(red: 244/255, green: 244/255, blue: 243/255)
    static let violet = Color(red: 91/255, green: 59/255, blue: 1)
    static let darkSurface = Color(red: 28/255, green: 28/255, blue: 28/255)
}

private enum FPFont {
    static func title(_ size: CGFloat) -> Font { .custom("InterTight-SemiBold", size: size, relativeTo: .title) }
    static func body(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let name = weight == .semibold ? "Inter-SemiBold" : weight == .medium ? "Inter-Medium" : "Inter-Regular"
        return .custom(name, size: size, relativeTo: .body)
    }
}

private struct FPMealItem: Identifiable {
    let name: String
    let image: String
    var protein: Int
    var id: String { name }
}

private struct FPMemory: Identifiable {
    let id = UUID()
    var name: String
    var value: String
}

private struct FPHistoryEntry: Identifiable {
    var title: String
    var detail: String
    var route: String
    var id: String { title + detail }
}

/// A standalone router for Flow 4 (Food & Buddy) and Flow 5 (Personal progress).
/// The host app owns route changes and any toast presentation.
struct FoodProgressView: View {
    let screen: String
    let navigate: (String) -> Void
    let toast: (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.showupNativeShell) private var nativeShell
    @State private var mealItems = [
        FPMealItem(name: "Chicken", image: "meal_chicken", protein: 21),
        FPMealItem(name: "Rice", image: "meal_rice", protein: 4),
        FPMealItem(name: "Egg", image: "meal_egg", protein: 6),
        FPMealItem(name: "Salad", image: "meal_salad", protein: 1)
    ]
    @State private var mealLogged = false
    @State private var isSavingMeal = false
    @State private var captureMode = "Photo"
    @State private var flashOn = false
    @State private var memories = [
        FPMemory(name: "Weekly split", value: "Push · Pull · Legs · MMA ×3 · Run"),
        FPMemory(name: "Protein target", value: "130 g a day"),
        FPMemory(name: "Injuries", value: "None right now"),
        FPMemory(name: "Prefers to train", value: "Evenings, 6–8 PM"),
        FPMemory(name: "Food", value: "Vegetarian on Mon and Thu")
    ]
    @State private var memoryTone = "Chill"
    @State private var newMemory = ""
    @State private var morningReminder = "7:30 AM"
    @State private var proteinReminder = "4:00 PM"
    @State private var buddyInput = ""
    @State private var buddySent: [String] = []
    @State private var slipReason = ""
    @State private var slipAccepted = false
    @State private var historyFilter = "Workouts"
    @State private var historyMonth = 0
    @State private var sessionEditing = false
    @State private var sessionNotes = "Bench moved fast. Left shoulder a bit tight on OHP, keep 35 next week."
    @State private var galleryFilter = "All"
    @State private var reelPlaying = true
    @State private var reelTime = 13.0
    @State private var reelTrack = true
    @State private var journeyCheckIns: [ShowupJourneyDay] = []
    @State private var mealHistory: [ShowupMealHistory] = []
    @State private var workoutHistory: [ShowupWorkoutHistory] = []
    @State private var journeyLoading = false
    @State private var compareSlider = 0.5
    @State private var compareFromDate = ""
    @State private var compareToDate = ""
    @AppStorage("showup.selectedJourneyDate") private var selectedJourneyDate = ""

    private var route: String { screen.replacingOccurrences(of: ".dc.html", with: "", options: .caseInsensitive).lowercased() }

    private func logCurrentMeal() {
        guard !isSavingMeal, !mealLogged else { return }
        isSavingMeal = true
        let source = captureMode == "Photo" ? "photo" : "manual"
        let notes = captureMode == "Describe" ? buddyInput.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        let items = mealItems.map {
            ShowupMealItemInput(name: $0.name, proteinG: Double($0.protein))
        }

        Task {
            do {
                let synced = try await ShowupDataService.logMeal(
                    mealType: "lunch",
                    notes: notes.isEmpty ? nil : notes,
                    source: source,
                    items: items
                )
                await MainActor.run {
                    isSavingMeal = false
                    mealLogged = true
                    toast(synced ? "Lunch saved to your account" : "Sample lunch · sign in to sync")
                    navigate("Nutrition")
                }
            } catch {
                await MainActor.run {
                    isSavingMeal = false
                    toast("Meal not saved · \(error.localizedDescription)")
                }
            }
        }
    }

    var body: some View {
        Group {
            switch route {
            case "mealcapture": mealCapture
            case "meal": meal
            case "nutrition": nutrition
            case "buddy": buddy
            case "buddymemory": buddyMemory
            case "slipradar": slipRadar
            case "progress": progress
            case "history": history
            case "sessionlog": sessionLog
            case "gallery": gallery
            case "daydetail": dayDetail
            case "compare": compare
            case "reel": reel
            case "weeklyrecap": weeklyRecap
            default: unknownScreen
            }
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: route)
        .preferredColorScheme(.light)
        .task(id: route) { await loadRemoteHistory() }
    }

    private func loadRemoteHistory() async {
        do {
            switch route {
            case "gallery", "daydetail", "compare":
                journeyLoading = true
                journeyCheckIns = try await ShowupDataService.fetchJourneyDays()
                if route == "daydetail" {
                    async let meals = ShowupDataService.fetchMealHistory()
                    async let workouts = ShowupDataService.fetchWorkoutHistory()
                    mealHistory = try await meals
                    workoutHistory = try await workouts
                }
                journeyLoading = false
                if compareFromDate.isEmpty, let first = photoJourneyDays.first { compareFromDate = first.checkInDate }
                if compareToDate.isEmpty, let last = photoJourneyDays.last { compareToDate = last.checkInDate }
            case "history":
                async let meals = ShowupDataService.fetchMealHistory()
                async let workouts = ShowupDataService.fetchWorkoutHistory()
                mealHistory = try await meals
                workoutHistory = try await workouts
            default: break
            }
        } catch {
            journeyLoading = false
            toast("Could not load your saved history · \(error.localizedDescription)")
        }
    }

    private var photoJourneyDays: [ShowupJourneyDay] {
        let grouped = Dictionary(grouping: journeyCheckIns.filter { $0.photoPath?.isEmpty == false }, by: \.checkInDate)
        return grouped.values.compactMap(\.first).sorted { $0.checkInDate < $1.checkInDate }
    }

    private var mealDayGroups: [(String, [ShowupMealHistory])] {
        let grouped = Dictionary(grouping: mealHistory, by: \.localDate)
        return grouped.keys.sorted(by: >).map { ($0, grouped[$0] ?? []) }
    }

    private var proteinTargetGrams: Int {
        Int(UserDefaults.standard.string(forKey: "showup.setup.protein_target_g") ?? "130") ?? 130
    }

    private func dayNumber(for day: ShowupJourneyDay) -> Int {
        (photoJourneyDays.firstIndex(where: { $0.id == day.id }) ?? 0) + 1
    }

    private func displayDate(_ value: String) -> String {
        let parser = DateFormatter()
        parser.locale = Locale(identifier: "en_US_POSIX")
        parser.dateFormat = "yyyy-MM-dd"
        guard let date = parser.date(from: String(value.prefix(10))) else { return value }
        return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    @ViewBuilder
    private func journeyImage(_ day: ShowupJourneyDay) -> some View {
        let fallbackAsset = day.bundledPhotoAssetName
        if let url = day.photoURL {
            AsyncImage(url: url, transaction: Transaction(), content: { phase in
                if let image = phase.image { image.resizable().scaledToFill() }
                else if let fallbackAsset { Image(fallbackAsset).resizable().scaledToFill() }
                else { unavailableJourneyPhoto }
            })
        } else if let fallbackAsset {
            Image(fallbackAsset).resizable().scaledToFill()
        } else {
            unavailableJourneyPhoto
        }
    }

    private var unavailableJourneyPhoto: some View {
        VStack(spacing: 7) {
            Image(systemName: "photo").font(.system(size: 22, weight: .medium))
            Text("Photo unavailable").font(FPFont.body(11, weight: .medium))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(FPStyle.surface)
        .foregroundStyle(FPStyle.muted)
    }

    private func page<Content: View>(dark: Bool = false, tabs: Bool = false, @ViewBuilder content: () -> Content) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12, content: content)
                .padding(.horizontal, 20)
                .padding(.top, 5)
                .padding(.bottom, tabs && !nativeShell ? 92 : 24)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity, alignment: .top)
        }
        .background(dark ? FPStyle.ink : Color.white)
        .foregroundStyle(dark ? Color.white : FPStyle.ink)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if tabs && !nativeShell {
                FPTabBar(navigate: navigate)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 5)
                    .background(LinearGradient(colors: [dark ? FPStyle.ink.opacity(0) : Color.white.opacity(0), dark ? FPStyle.ink : .white], startPoint: .top, endPoint: .bottom))
            }
        }
    }

    private var mealCapture: some View {
        ZStack {
            FPStyle.ink.ignoresSafeArea()
            VStack(spacing: 16) {
                FPHeader(title: "Log a meal", caption: "Lunch · 1:40 PM", dark: true, back: { navigate("Main") }, actionSymbol: "bolt", action: { flashOn.toggle() })
                    .padding(.horizontal, 20)
                GeometryReader { geo in
                    ZStack(alignment: .bottom) {
                        Image("meal").resizable().scaledToFill().frame(width: geo.size.width, height: geo.size.height).clipped().brightness(flashOn ? 0.1 : 0)
                        FPScanCorners().stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round)).padding(34)
                        Rectangle().fill(FPStyle.violet).frame(height: 2).padding(.horizontal, 40).offset(y: -geo.size.height * 0.49)
                        HStack(spacing: 8) {
                            Circle().fill(FPStyle.violet).frame(width: 7, height: 7)
                            Text(captureMode == "Barcode" ? "Line up the barcode in frame" : captureMode == "Describe" ? "Describe what is on your plate" : "Hold steady — reading your plate")
                                .font(FPFont.body(12, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 9).background(.black.opacity(0.74), in: Capsule()).padding(.bottom, 18)
                        if captureMode == "Describe" {
                            TextField("e.g. chicken, rice and greens", text: $buddyInput)
                                .font(FPFont.body(13)).padding(.horizontal, 14).frame(height: 44)
                                .background(.black.opacity(0.72), in: Capsule()).overlay(Capsule().stroke(.white.opacity(0.45)))
                                .padding(.horizontal, 16).padding(.top, 18).frame(maxHeight: .infinity, alignment: .top)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
                }
                .frame(height: min(420, UIScreen.main.bounds.height * 0.5))
                HStack(spacing: 8) {
                    ForEach(["Photo", "Barcode", "Describe"], id: \.self) { item in
                        Button { captureMode = item } label: {
                            Text(item).font(FPFont.body(13, weight: captureMode == item ? .semibold : .regular))
                                .foregroundStyle(captureMode == item ? FPStyle.ink : Color(hex: 0xBDBDBD))
                                .padding(.horizontal, 14).frame(height: 32)
                                .background(captureMode == item ? Color.white : FPStyle.darkSurface, in: Capsule())
                        }.buttonStyle(.plain)
                    }
                }
                HStack {
                    Button { navigate("Meal") } label: {
                        VStack(spacing: 4) { Image("meal_chicken").resizable().scaledToFill().frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 14)); Text("Breakfast").font(FPFont.body(11)).foregroundStyle(FPStyle.softMuted) }
                    }.buttonStyle(.plain)
                    Spacer()
                    Button {
                        if captureMode == "Describe" && buddyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { toast("Describe your meal first") }
                        else { navigate("Meal") }
                    } label: {
                        Circle().fill(.white).frame(width: 64, height: 64).padding(5).overlay(Circle().stroke(.white, lineWidth: 4))
                    }.buttonStyle(.plain).accessibilityLabel("Capture meal")
                    Spacer()
                    Button { toast("Choose a meal photo") } label: {
                        VStack(spacing: 4) { Image(systemName: "photo").font(.system(size: 20, weight: .regular)).foregroundStyle(.white).frame(width: 48, height: 48).background(FPStyle.darkSurface, in: Circle()); Text("Library").font(FPFont.body(11)).foregroundStyle(FPStyle.softMuted) }
                    }.buttonStyle(.plain)
                }.padding(.horizontal, 22)
                Text("AI estimates protein per item. You can edit every number.").font(FPFont.body(12)).foregroundStyle(Color(hex: 0x8E8E8E)).multilineTextAlignment(.center).frame(maxWidth: 300)
                    .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            }
            .padding(.top, 5).padding(.bottom, 18)
        }
    }

    private var meal: some View {
        let protein = mealItems.reduce(0) { $0 + $1.protein }
        let total = 84 + protein
        return page(tabs: true) {
            FPHeader(title: "Lunch", caption: "Today, 1:40 PM", back: { navigate("Main") }, actionSymbol: "camera", action: { navigate("MealCapture") })
            ZStack(alignment: .topLeading) {
                Image("meal").resizable().scaledToFill().frame(height: 262).clipped()
                Text("+\(protein) g protein").font(FPFont.title(13)).padding(.horizontal, 12).padding(.vertical, 7).background(FPStyle.ink, in: Capsule()).padding(14)
                VStack {
                    HStack { FPFoodTag("Chicken"); Spacer(); FPFoodTag("Rice") }
                    Spacer()
                    HStack { Spacer(); FPFoodTag("Egg") }
                    Spacer()
                    HStack { Spacer(); FPFoodTag("Salad") }
                }.padding(14).padding(.top, 42).padding(.bottom, 20)
            }
            .frame(height: 262).clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            HStack(alignment: .firstTextBaseline) {
                Text("Breakdown").font(FPFont.title(20))
                Spacer()
                Button(sessionEditing ? "Done editing" : "AI estimate · tap to edit") { sessionEditing.toggle() }
                    .font(FPFont.body(12)).foregroundStyle(FPStyle.muted)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach($mealItems) { $item in
                    VStack(spacing: 6) {
                        Image(item.image).resizable().scaledToFill().frame(width: 48, height: 48).clipShape(Circle())
                        if sessionEditing {
                            Stepper(value: $item.protein, in: 0...100) { Text("\(item.protein) g").font(FPFont.title(15)).monospacedDigit() }.labelsHidden().frame(height: 22)
                            Text("\(item.protein) g").font(FPFont.title(15)).monospacedDigit()
                        } else { Text("\(item.protein) g").font(FPFont.title(18)) }
                        HStack(spacing: 4) { if item.name == "Chicken" { Circle().fill(FPStyle.violet).frame(width: 6, height: 6) }; Text(item.name).font(FPFont.body(11)).foregroundStyle(FPStyle.muted).lineLimit(1) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 126).padding(.horizontal, 3).padding(.vertical, 10)
                    .background(FPStyle.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
            }
            VStack(spacing: 12) {
                HStack(alignment: .firstTextBaseline) { Text("\(total) / 130 g today").font(FPFont.title(17)); Spacer(); Text("\(max(130 - total, 0)) g to go").font(FPFont.body(12)).foregroundStyle(FPStyle.softMuted) }
                GeometryReader { geometry in ZStack(alignment: .leading) { Capsule().fill(Color(hex: 0x2A2A2A)); Capsule().fill(FPStyle.violet).frame(width: geometry.size.width * min(CGFloat(total) / 130, 1)) } }.frame(height: 6)
                HStack(spacing: 10) {
                    Text("Buddy: one scoop after push closes the day.").font(FPFont.body(12)).foregroundStyle(FPStyle.softMuted).frame(maxWidth: .infinity, alignment: .leading)
                    Button(action: logCurrentMeal) { Text(isSavingMeal ? "Saving…" : mealLogged ? "Logged" : "Log meal").font(FPFont.body(13, weight: .semibold)).foregroundStyle(FPStyle.ink).padding(.horizontal, 17).frame(height: 44).background(.white, in: Capsule()) }
                        .disabled(isSavingMeal || mealLogged)
                }
            }.padding(16).background(FPStyle.ink, in: RoundedRectangle(cornerRadius: 24, style: .continuous)).foregroundStyle(.white)
            if mealLogged { Label("Logged", systemImage: "checkmark.circle.fill").font(FPFont.body(12, weight: .semibold)).foregroundStyle(FPStyle.violet) }
        }
    }

    private var nutrition: some View {
        page {
            FPHeader(title: "Food", caption: "Today · 10 Dec", back: { navigate("Main") }, actionSymbol: "slider.horizontal.3", action: { toast("Daily protein target · 130 g") })
            HStack(spacing: 16) {
                FPProteinRing(value: 116, target: 130)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Protein today").font(FPFont.body(12)).foregroundStyle(FPStyle.softMuted)
                    (Text("116").font(FPFont.title(38)) + Text(" / 130 g").font(FPFont.body(15, weight: .medium)).foregroundColor(FPStyle.softMuted))
                    Text("1,840 kcal · 3 meals").font(FPFont.body(13)).foregroundStyle(FPStyle.softMuted)
                }
            }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(FPStyle.ink, in: RoundedRectangle(cornerRadius: 26, style: .continuous)).foregroundStyle(.white)
            VStack(spacing: 12) {
                FPNutritionRow(title: "Breakfast", time: "8:10 AM", detail: "Oats, whey, banana", protein: "34 g", icon: "cup.and.saucer", navigate: { navigate("Meal") })
                FPNutritionRow(title: "Lunch", time: "1:40 PM", detail: "Chicken, rice, egg, salad", protein: "32 g", image: "meal", navigate: { navigate("Meal") })
                FPNutritionRow(title: "Snack", time: "5:00 PM", detail: "Greek yogurt", protein: "18 g", icon: "cup.and.saucer", navigate: { navigate("Meal") })
                FPNutritionRow(title: "Dinner", time: "pending", detail: "14 g left to hit 130", protein: "", icon: "plus", navigate: { navigate("MealCapture") })
            }
            VStack(alignment: .leading, spacing: 12) {
                HStack { Text("This week").font(FPFont.title(15)); Spacer(); Text("4 of 7 days hit").font(FPFont.body(12)).foregroundStyle(FPStyle.muted) }
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(Array(zip(["F", "S", "S", "M", "T", "W", "T"], [0.72, 0.86, 0.56, 0.88, 1.0, 0.68, 0.18]).enumerated()), id: \.offset) { index, item in
                        VStack(spacing: 6) { GeometryReader { geo in VStack { Spacer(); RoundedRectangle(cornerRadius: 4).fill(index == 6 ? FPStyle.violet : FPStyle.ink).frame(height: max(4, geo.size.height * item.1)) } }.frame(height: 54); Text(item.0).font(FPFont.body(10)).foregroundStyle(FPStyle.muted) }.frame(maxWidth: .infinity)
                    }
                }.frame(height: 72)
            }.padding(14).background(FPStyle.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            FPActionButton("Scan a meal", symbol: "camera") { navigate("MealCapture") }.padding(.top, 4)
        }
    }

    private var buddy: some View {
        page(tabs: true) {
            HStack(spacing: 10) {
                FPIconButton(symbol: "chevron.left", label: "Back") { navigate("Main") }
                VStack(alignment: .leading, spacing: 2) { Text("Buddy").font(FPFont.title(17)); Label("Knows your plan, meals and crew", systemImage: "circle.fill").font(FPFont.body(11)).foregroundStyle(FPStyle.muted).labelStyle(FPDotLabelStyle()) }
                Spacer(minLength: 4)
                FPIconButton(symbol: "ellipsis", label: "What Buddy knows") { navigate("BuddyMemory") }
            }
            Text("Today, 5:12 PM").font(FPFont.body(11)).foregroundStyle(FPStyle.muted).frame(maxWidth: .infinity).padding(.top, 4)
            VStack(alignment: .leading, spacing: 10) {
                FPBubble("Push at 6:30 and Rahul's in. Want me to log lunch and set this week's crew challenge?")
                FPBubble("Yes. Lunch is the photo, challenge is push-ups", user: true)
                HStack {
                    VStack(alignment: .leading, spacing: 2) { Text("Meal logged").font(FPFont.body(12)).foregroundStyle(FPStyle.softMuted); Text("+32 g").font(FPFont.title(22)); Text("116 of 130 g today").font(FPFont.body(12)).foregroundStyle(FPStyle.softMuted) }
                    Spacer(); Image("icon_shaker").resizable().scaledToFit().frame(width: 58, height: 58)
                }.padding(14).frame(maxWidth: 300).background(FPStyle.ink, in: RoundedRectangle(cornerRadius: 20, style: .continuous)).foregroundStyle(.white)
                Button { navigate("ChallengeDetail") } label: {
                    VStack(alignment: .leading, spacing: 7) {
                        Label("Challenge created", systemImage: "bolt.fill").font(FPFont.body(11)).foregroundStyle(FPStyle.muted)
                        Text("100 push-ups this week").font(FPFont.title(17)).foregroundStyle(FPStyle.ink)
                        Text("Gym Bros · camera-counted · ends Sun").font(FPFont.body(11)).foregroundStyle(FPStyle.muted)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(12).overlay(RoundedRectangle(cornerRadius: 20).stroke(FPStyle.line))
                }.buttonStyle(.plain)
                FPBubble("Done. Bench felt heavy last week, so start at 60 kg and build.")
                ForEach(Array(buddySent.enumerated()), id: \.offset) { _, message in
                    FPBubble(message, user: true)
                    FPBubble("I'll work that into your plan.")
                }
            }
            HStack(spacing: 8) {
                Button { navigate("DayCard") } label: { Text("Make my Day Card").font(FPFont.body(12, weight: .medium)).padding(.horizontal, 14).frame(height: 36).background(FPStyle.surface, in: Capsule()) }
                Button { sendBuddy("Find a run on Sunday") } label: { Text("Find a run on Sunday").font(FPFont.body(12, weight: .medium)).padding(.horizontal, 14).frame(height: 36).background(FPStyle.surface, in: Capsule()) }
            }.buttonStyle(.plain).padding(.top, 2)
            HStack(spacing: 5) {
                TextField("Message Buddy", text: $buddyInput).font(FPFont.body(14)).padding(.leading, 14).frame(height: 46)
                Button { toast("Voice notes are ready") } label: { Image(systemName: "mic").frame(width: 40, height: 40) }.foregroundStyle(FPStyle.muted)
                Button { sendBuddy(buddyInput) } label: { Image(systemName: "arrow.up").font(.system(size: 17, weight: .semibold)).foregroundStyle(.white).frame(width: 40, height: 40).background(FPStyle.ink, in: Circle()) }.padding(.trailing, 3)
            }.overlay(Capsule().stroke(FPStyle.line)).padding(.top, 2)
        }
    }

    private func sendBuddy(_ text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        buddySent.append(clean); buddyInput = ""; toast("Message sent to Buddy")
    }

    private var buddyMemory: some View {
        page {
            FPHeader(title: "What Buddy knows", caption: "You can edit or forget any of it", back: { navigate("Buddy") })
            VStack(spacing: 0) {
                ForEach($memories) { $memory in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) { Text(memory.name).font(FPFont.body(14, weight: .medium)); Text(memory.value).font(FPFont.body(12)).foregroundStyle(FPStyle.muted) }
                        Spacer(minLength: 8)
                        Button("Forget") { memories.removeAll { $0.id == memory.id }; toast("Memory forgotten") }.font(FPFont.body(12)).foregroundStyle(FPStyle.muted)
                    }.frame(minHeight: 70).overlay(alignment: .bottom) { Rectangle().fill(FPStyle.line).frame(height: 1) }
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Buddy's tone").font(FPFont.title(17)).padding(.top, 5)
                HStack(spacing: 8) {
                    ForEach([("Chill", "Gentle nudges"), ("Coach", "Direct, fair"), ("Savage", "Roasts you")], id: \.0) { item in
                        Button { memoryTone = item.0 } label: {
                            VStack(alignment: .leading, spacing: 3) { Text(item.0).font(FPFont.body(12, weight: .semibold)); Text(item.1).font(FPFont.body(9)).foregroundStyle(FPStyle.muted).lineLimit(1) }
                                .frame(maxWidth: .infinity, minHeight: 55, alignment: .leading).padding(.horizontal, 9)
                                .background(memoryTone == item.0 ? FPStyle.surface : .white, in: RoundedRectangle(cornerRadius: 15))
                                .overlay(RoundedRectangle(cornerRadius: 15).stroke(memoryTone == item.0 ? FPStyle.ink : FPStyle.line))
                        }.buttonStyle(.plain)
                    }
                }
            }
            VStack(spacing: 0) {
                FPReminderRow(title: "Morning plan", subtitle: "Daily reminder", value: $morningReminder)
                FPReminderRow(title: "Protein check", subtitle: "Training days", value: $proteinReminder)
                Button { navigate("SlipRadar") } label: { HStack { VStack(alignment: .leading, spacing: 3) { Text("Slip radar").font(FPFont.body(14, weight: .medium)); Text("Get ahead of missed sessions").font(FPFont.body(12)).foregroundStyle(FPStyle.muted) }; Spacer(); Image(systemName: "chevron.right").font(.system(size: 14, weight: .medium)).foregroundStyle(FPStyle.muted) }.frame(height: 60) }.buttonStyle(.plain).overlay(alignment: .bottom) { Rectangle().fill(FPStyle.line).frame(height: 1) }
            }
            HStack(spacing: 8) {
                TextField("Tell Buddy something new", text: $newMemory).font(FPFont.body(13)).padding(.leading, 14).frame(height: 46)
                Button {
                    let value = newMemory.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !value.isEmpty else { return }
                    memories.append(FPMemory(name: "New memory", value: value)); newMemory = ""; toast("Buddy will remember that")
                } label: { Image(systemName: "plus").foregroundStyle(.white).frame(width: 40, height: 40).background(FPStyle.ink, in: Circle()) }.padding(.trailing, 3)
            }.overlay(Capsule().stroke(FPStyle.line))
        }
    }

    private var slipRadar: some View {
        page {
            FPHeader(title: "Buddy", caption: "Noticed something", back: { navigate("Buddy") })
            ZStack(alignment: .topTrailing) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("Slip radar").font(FPFont.body(12)).foregroundStyle(Color(hex: 0xBDBDBD))
                    Text("You've missed 2 MMA sessions").font(FPFont.title(25)).lineSpacing(-2).fixedSize(horizontal: false, vertical: true).padding(.trailing, 38)
                    Text("Thu and Fri are empty. No guilt. Tell me what's up and I'll adjust the week.").font(FPFont.body(12)).foregroundStyle(Color(hex: 0xBDBDBD)).lineSpacing(2)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image("icon_heart").resizable().scaledToFit().frame(width: 54, height: 54).offset(x: 3, y: -18)
            }.padding(18).background(FPStyle.ink, in: RoundedRectangle(cornerRadius: 25, style: .continuous)).foregroundStyle(.white)
            VStack(alignment: .leading, spacing: 10) {
                Text("What's getting in the way?").font(FPFont.title(17))
                HStack(spacing: 8) { ForEach(["Busy", "Sore", "Low energy", "Travel"], id: \.self) { item in
                    Button { slipReason = item } label: { Text(item).font(FPFont.body(12, weight: .medium)).padding(.horizontal, 12).frame(height: 36).background(slipReason == item ? FPStyle.ink : .white, in: Capsule()).foregroundStyle(slipReason == item ? .white : FPStyle.ink).overlay(Capsule().stroke(slipReason == item ? FPStyle.ink : FPStyle.line)) }.buttonStyle(.plain)
                } }
            }.padding(.top, 3)
            VStack(alignment: .leading, spacing: 3) {
                Text("Buddy's plan").font(FPFont.title(17)).padding(.bottom, 5)
                FPPlanRow(number: 1, title: "Swap Thu to a 20-min home session", detail: "Shadowbox 3 × 3 min, 60 camera-counted burpees")
                FPPlanRow(number: 2, title: "Move Fri MMA to Sat 7 AM", detail: "Ameen trains then too. I'll ask him.")
                FPPlanRow(number: 3, title: "Streak stays alive", detail: "Home sessions count when the camera verifies reps")
            }
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Button("Talk it through") { navigate("Buddy") }.font(FPFont.body(13, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 52).background(.white, in: Capsule()).overlay(Capsule().stroke(FPStyle.line))
                Button { slipAccepted = true; toast(slipReason.isEmpty ? "Plan accepted" : "Plan updated for \(slipReason.lowercased())") } label: { Label(slipAccepted ? "Plan accepted" : "Accept plan", systemImage: slipAccepted ? "checkmark" : "") }.font(FPFont.body(13, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 52).background(FPStyle.ink, in: Capsule()).foregroundStyle(.white)
            }
        }
    }

    private var progress: some View {
        page(tabs: true) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) { Text("Season 1 · Cut to 72 kg").font(FPFont.body(12)).foregroundStyle(FPStyle.muted); Text("Journey").font(FPFont.title(29)) }
                Spacer()
                Label("Level 4", systemImage: "sparkles").font(FPFont.body(11, weight: .semibold)).padding(.horizontal, 11).frame(height: 34).background(FPStyle.ink, in: Capsule()).foregroundStyle(.white)
            }
            HStack(spacing: 8) {
                FPTextPill("Streak history", symbol: "flame.fill") { navigate("History") }
                FPTextPill("Day Cards", symbol: "square.grid.2x2") { navigate("Gallery") }
            }
            GeometryReader { geo in
                ZStack(alignment: .bottomLeading) {
                    Image("map").resizable().scaledToFill().frame(width: geo.size.width, height: geo.size.height).clipped()
                    FPMilestoneDot("7").position(x: geo.size.width * 0.18, y: geo.size.height * 0.76)
                    FPMilestoneDot("14").position(x: geo.size.width * 0.5, y: geo.size.height * 0.3)
                    FPMilestoneDot("23").position(x: geo.size.width * 0.77, y: geo.size.height * 0.19)
                    FPMilestoneDot("30", locked: true).position(x: geo.size.width * 0.89, y: geo.size.height * 0.08)
                    Text("You · Day 23").font(FPFont.body(11, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 7).background(FPStyle.ink, in: Capsule()).foregroundStyle(.white).padding(14)
                }.clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            .frame(height: 340)
            Button { navigate("Gallery") } label: {
                HStack { VStack(alignment: .leading, spacing: 4) { Text("7 days to the chest").font(FPFont.title(17)); Text("Unlocks a new Day Card style").font(FPFont.body(12)).foregroundStyle(Color(hex: 0xBDBDBD)) }; Spacer(); Image("icon_chest").resizable().scaledToFit().frame(width: 58, height: 58) }
                    .padding(13).background(FPStyle.ink, in: RoundedRectangle(cornerRadius: 20, style: .continuous)).foregroundStyle(.white)
            }.buttonStyle(.plain)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach([("First week", "icon_bolt"), ("Early bird", "icon_clock"), ("100 km", "icon_shoe"), ("Month one", "icon_medal")], id: \.0) { item in
                    VStack(spacing: 4) { Image(item.1).resizable().scaledToFit().frame(width: 38, height: 38); Text(item.0).font(FPFont.body(9)).foregroundStyle(FPStyle.muted).lineLimit(1).minimumScaleFactor(0.8) }
                        .frame(maxWidth: .infinity, minHeight: 70).background(FPStyle.surface, in: RoundedRectangle(cornerRadius: 16))
                }
            }
        }
    }

    private var history: some View {
        let month = historyMonth == 0 ? "December 2026" : historyMonth < 0 ? "November 2026" : "January 2027"
        let entries: [FPHistoryEntry]
        if historyFilter == "Workouts" {
            entries = [
                FPHistoryEntry(title: "Push day · 58 min", detail: "Thu 10 Dec · Day Card + 27 reps verified", route: "SessionLog"),
                FPHistoryEntry(title: "Legs · 64 min", detail: "Wed 9 Dec · Squat 90 kg × 5", route: "SessionLog"),
                FPHistoryEntry(title: "Pull · 52 min", detail: "Tue 8 Dec · Battle won vs Rahul", route: "SessionLog")
            ]
        } else if historyFilter == "Meals" {
            entries = mealHistory.map { meal in FPHistoryEntry(
                title: "\(meal.mealType.capitalized) · \(meal.proteinGrams) g protein",
                detail: "\(displayDate(meal.localDate)) · \(meal.itemSummary.isEmpty ? "Meal logged" : meal.itemSummary) · \(meal.calories) kcal",
                route: "Meal"
            ) }
        } else {
            entries = [
                FPHistoryEntry(title: "Squat sprint · 44 reps", detail: "Thu 10 Dec · 1st place vs Rahul", route: "Results"),
                FPHistoryEntry(title: "Push-ups · 31 reps", detail: "Mon 7 Dec · 1st place", route: "Results"),
                FPHistoryEntry(title: "Burpees · 19 reps", detail: "Sat 5 Dec · 3rd place", route: "Results")
            ]
        }
        let count = historyMonth == 0 ? 31 : 30
        let blanks = historyMonth == 0 ? 2 : historyMonth < 0 ? 6 : 4
        return page {
            FPHeader(title: "History", caption: month, back: { navigate("Profile") }, actionSymbol: "calendar") { historyMonth = historyMonth == 1 ? -1 : historyMonth + 1 }
            HStack(spacing: 20) {
                Image("icon_flame").resizable().scaledToFit().frame(width: 54, height: 58)
                VStack(alignment: .leading, spacing: 3) { Text("Current streak").font(FPFont.body(11)).foregroundStyle(Color(hex: 0xBDBDBD)); (Text("23").font(FPFont.title(34)) + Text(" days").font(FPFont.body(12)).foregroundColor(Color(hex: 0xBDBDBD))) }
                Rectangle().fill(Color(hex: 0x444444)).frame(width: 1, height: 44)
                VStack(alignment: .leading, spacing: 3) { Text("Best streak").font(FPFont.body(11)).foregroundStyle(Color(hex: 0xBDBDBD)); (Text("31").font(FPFont.title(34)) + Text(" days").font(FPFont.body(12)).foregroundColor(Color(hex: 0xBDBDBD))) }
                Spacer(minLength: 0)
            }.padding(14).background(FPStyle.ink, in: RoundedRectangle(cornerRadius: 22, style: .continuous)).foregroundStyle(.white)
            HStack(spacing: 8) { ForEach(["Workouts", "Meals", "Reps"], id: \.self) { item in
                Button { historyFilter = item } label: { Text(item).font(FPFont.body(12, weight: .medium)).padding(.horizontal, 14).frame(height: 36).background(historyFilter == item ? FPStyle.ink : .white, in: Capsule()).foregroundStyle(historyFilter == item ? .white : FPStyle.ink).overlay(Capsule().stroke(historyFilter == item ? FPStyle.ink : FPStyle.line)) }.buttonStyle(.plain)
            } }
            VStack(spacing: 8) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 7), spacing: 4) {
                    ForEach(Array(zip(0..<7, ["M", "T", "W", "T", "F", "S", "S"])), id: \.0) { _, day in Text(day).font(FPFont.body(10)).foregroundStyle(FPStyle.muted).frame(maxWidth: .infinity).frame(height: 23) }
                    ForEach(0..<(blanks + count), id: \.self) { cell in
                        if cell < blanks { Color.clear.frame(height: 29) }
                        else {
                            let day = cell - blanks + 1
                            Text("\(day)").font(FPFont.body(10, weight: day == 10 && historyMonth == 0 ? .semibold : .regular))
                                .foregroundStyle(day == 10 && historyMonth == 0 ? .white : day <= 9 && historyMonth == 0 ? .white : Color(hex: 0xB0B0B0))
                                .frame(maxWidth: .infinity).frame(height: 29)
                                .background(day == 10 && historyMonth == 0 ? FPStyle.violet : day <= 9 && historyMonth == 0 ? FPStyle.ink : .clear, in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                HStack(spacing: 15) { FPLegend("Showed up", color: FPStyle.ink); FPLegend("Missed", color: FPStyle.line); FPLegend("Today", color: FPStyle.violet); Spacer(minLength: 0) }
            }.padding(12).overlay(RoundedRectangle(cornerRadius: 20).stroke(FPStyle.line))
            if historyFilter == "Meals" {
                if mealDayGroups.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Meals by day").font(FPFont.body(14, weight: .semibold))
                        Text("Daily calories and macros will appear after you log a meal.").font(FPFont.body(12)).foregroundStyle(FPStyle.muted)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(14).background(FPStyle.surface, in: RoundedRectangle(cornerRadius: 18))
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Meals by day").font(FPFont.title(16))
                        ForEach(Array(mealDayGroups.enumerated()), id: \.offset) { _, group in
                            let protein = group.1.reduce(0) { $0 + $1.proteinGrams }
                            let calories = group.1.reduce(0) { $0 + $1.calories }
                            VStack(alignment: .leading, spacing: 6) {
                                HStack { Text(displayDate(group.0)).font(FPFont.body(12, weight: .semibold)); Spacer(); Text("\(protein) / \(proteinTargetGrams) g protein").font(FPFont.body(11)).foregroundStyle(FPStyle.muted) }
                                GeometryReader { geometry in ZStack(alignment: .leading) { Capsule().fill(FPStyle.line); Capsule().fill(FPStyle.violet).frame(width: geometry.size.width * min(CGFloat(protein) / CGFloat(max(proteinTargetGrams, 1)), 1)) } }.frame(height: 5)
                                Text("\(group.1.count) meals · \(calories) kcal").font(FPFont.body(10)).foregroundStyle(FPStyle.muted)
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(14).background(FPStyle.surface, in: RoundedRectangle(cornerRadius: 18))
                }
            }
            if entries.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("No meals saved yet").font(FPFont.body(14, weight: .semibold))
                    Text("Meals you log will appear here grouped by day.").font(FPFont.body(12)).foregroundStyle(FPStyle.muted)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(16).background(FPStyle.surface, in: RoundedRectangle(cornerRadius: 18))
            } else {
                VStack(spacing: 0) { ForEach(entries) { entry in
                    Button { navigate(entry.route) } label: {
                    HStack { VStack(alignment: .leading, spacing: 3) { Text(entry.title).font(FPFont.body(13, weight: .medium)); Text(entry.detail).font(FPFont.body(10)).foregroundStyle(FPStyle.muted).lineLimit(1) }; Spacer(minLength: 8); Image(systemName: "chevron.right").font(.system(size: 13, weight: .medium)) }
                        .frame(minHeight: 56).overlay(alignment: .bottom) { Rectangle().fill(FPStyle.line).frame(height: 1) }
                    }.buttonStyle(.plain)
                } }
            }
        }
    }

    private var sessionLog: some View {
        let exercises = [("Bench press", "4 × 5", "62.5 kg", true), ("Overhead press", "3 × 8", "35 kg", false), ("Incline DB press", "3 × 10", "22 kg", false), ("Dips", "3 × 12", "Bodyweight", false), ("Triceps pushdown", "3 × 12", "27 kg", false)]
        return page {
            FPHeader(title: "Push day", caption: "Thu 10 Dec · Iron Den", back: { navigate("History") }, actionSymbol: sessionEditing ? "checkmark" : "pencil") { sessionEditing.toggle(); if !sessionEditing { toast("Session updated") } }
            HStack(spacing: 0) {
                FPMetric(title: "Duration", value: "58", unit: "min")
                Rectangle().fill(Color(hex: 0x383838)).frame(width: 1, height: 42)
                FPMetric(title: "Volume", value: "6.4", unit: "t")
                Rectangle().fill(Color(hex: 0x383838)).frame(width: 1, height: 42)
                FPMetric(title: "Sets", value: "16", unit: "")
            }.padding(12).background(FPStyle.ink, in: RoundedRectangle(cornerRadius: 20)).foregroundStyle(.white)
            Label("27 dips counted by camera · form 92%", systemImage: "viewfinder").font(FPFont.body(10)).foregroundStyle(FPStyle.muted).padding(.horizontal, 12).frame(height: 36).background(FPStyle.surface, in: Capsule())
            VStack(spacing: 0) { ForEach(exercises, id: \.0) { exercise in
                HStack {
                    VStack(alignment: .leading, spacing: 3) { HStack(spacing: 5) { Text(exercise.0).font(FPFont.body(12, weight: .medium)); if exercise.3 { Text("PR").font(FPFont.body(8, weight: .semibold)).foregroundStyle(FPStyle.violet).padding(.horizontal, 4).padding(.vertical, 2).background(Color(hex: 0xEEEAFE), in: Capsule()) } }; Text(exercise.1).font(FPFont.body(10)).foregroundStyle(FPStyle.muted) }
                    Spacer(); Text(exercise.2).font(FPFont.body(11, weight: .semibold))
                }.frame(height: 57).overlay(alignment: .bottom) { Rectangle().fill(FPStyle.line).frame(height: 1) }
            } }
            VStack(alignment: .leading, spacing: 5) {
                Text("Notes").font(FPFont.body(11, weight: .semibold))
                if sessionEditing { TextEditor(text: $sessionNotes).font(FPFont.body(11)).frame(minHeight: 66).scrollContentBackground(.hidden) }
                else { Text(sessionNotes).font(FPFont.body(11)).foregroundStyle(FPStyle.muted).lineSpacing(2) }
            }.padding(12).background(FPStyle.surface, in: RoundedRectangle(cornerRadius: 17))
            Spacer(minLength: 0)
            FPActionButton("View Day Card") { navigate("DayCard") }
        }
    }

    private var gallery: some View {
        let visible = photoJourneyDays.filter { day in
            switch galleryFilter {
            case "With weight": day.weightKg != nil
            case "With notes": !(day.caption ?? day.note ?? "").isEmpty
            default: true
            }
        }
        return page {
            FPHeader(title: "Journey", caption: "\(photoJourneyDays.count) progress photos", back: { navigate("Progress") }, actionSymbol: "square.split.2x1") { navigate("Compare") }
            HStack(spacing: 8) { ForEach(["All", "With weight", "With notes"], id: \.self) { item in
                Button { galleryFilter = item } label: { Text(item).font(FPFont.body(12, weight: .medium)).padding(.horizontal, 14).frame(height: 36).background(galleryFilter == item ? FPStyle.ink : .white, in: Capsule()).foregroundStyle(galleryFilter == item ? .white : FPStyle.ink).overlay(Capsule().stroke(galleryFilter == item ? FPStyle.ink : FPStyle.line)) }.buttonStyle(.plain)
            } }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(visible) { day in
                    Button {
                        selectedJourneyDate = day.checkInDate
                        navigate("DayDetail")
                    } label: {
                        ZStack(alignment: .topLeading) {
                            journeyImage(day).frame(height: 142).clipped()
                            VStack(alignment: .leading) {
                                Text("Day \(dayNumber(for: day))").font(FPFont.body(10, weight: .semibold)).padding(.horizontal, 7).padding(.vertical, 5).background(FPStyle.ink, in: Capsule()).foregroundStyle(.white)
                                Spacer()
                                Text(displayDate(day.checkInDate)).font(FPFont.body(9, weight: .semibold)).padding(.horizontal, 7).padding(.vertical, 5).background(.white, in: Capsule()).foregroundStyle(FPStyle.ink)
                            }.padding(7)
                        }.frame(height: 142).clipShape(RoundedRectangle(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).stroke(FPStyle.line))
                    }.buttonStyle(.plain)
                }
            }
            if photoJourneyDays.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    if journeyLoading { ProgressView().tint(FPStyle.violet) }
                    Text(journeyLoading ? "Loading your photos" : "Your photo journey starts with a check-in").font(FPFont.body(15, weight: .semibold))
                    Text("Each saved check-in will appear here with its workout, meals, note and weight.").font(FPFont.body(12)).foregroundStyle(FPStyle.muted)
                    if !journeyLoading { FPActionButton("Check in today", symbol: "camera") { navigate("Camera") }.padding(.top, 4) }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(16).background(FPStyle.surface, in: RoundedRectangle(cornerRadius: 20))
            }
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) { Text("Compare two days").font(FPFont.title(18)); Text("Move the slider to see your change").font(FPFont.body(11)).foregroundStyle(FPStyle.softMuted) }
                Spacer(minLength: 0)
                Button("Compare") { navigate("Compare") }.font(FPFont.body(12, weight: .semibold)).padding(.horizontal, 15).frame(height: 44).background(.white, in: Capsule()).foregroundStyle(FPStyle.ink)
            }.padding(14).background(FPStyle.ink, in: RoundedRectangle(cornerRadius: 22)).foregroundStyle(.white)
        }
    }

    private var dayDetail: some View {
        let day = journeyCheckIns.first { $0.checkInDate == selectedJourneyDate }
        let workout = workoutHistory.first { $0.localDate == selectedJourneyDate }
        let meals = mealHistory.filter { $0.localDate == selectedJourneyDate }
        return page {
            FPHeader(
                title: day.map { "Day \(dayNumber(for: $0))" } ?? "Day detail",
                caption: day.map { displayDate($0.checkInDate) } ?? displayDate(selectedJourneyDate),
                back: { navigate("Gallery") },
                actionSymbol: "square.split.2x1"
            ) {
                if let day {
                    compareFromDate = day.checkInDate
                    compareToDate = photoJourneyDays.last?.checkInDate ?? day.checkInDate
                }
                navigate("Compare")
            }
            if let day {
                journeyImage(day).frame(height: 370).clipShape(RoundedRectangle(cornerRadius: 24))
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(day.caption?.isEmpty == false ? day.caption! : day.note?.isEmpty == false ? day.note! : "Progress check-in").font(FPFont.title(19))
                        Text(displayDate(day.checkInDate)).font(FPFont.body(12)).foregroundStyle(FPStyle.muted)
                    }
                    Spacer()
                    if let weight = day.weightKg { Text(String(format: "%.1f kg", weight)).font(FPFont.title(16)) }
                }.padding(14).background(FPStyle.surface, in: RoundedRectangle(cornerRadius: 18))
                VStack(alignment: .leading, spacing: 10) {
                    Text("Workout").font(FPFont.title(16))
                    if let workout {
                        Text(workout.activity).font(FPFont.body(14, weight: .semibold))
                        Text(workout.durationSeconds.map { "\($0 / 60) min" } ?? "Workout check-in").font(FPFont.body(12)).foregroundStyle(FPStyle.muted)
                        if let note = workout.notes, !note.isEmpty { Text(note).font(FPFont.body(12)).foregroundStyle(FPStyle.muted) }
                    } else { Text("No workout session was linked to this check-in.").font(FPFont.body(12)).foregroundStyle(FPStyle.muted) }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(14).background(FPStyle.surface, in: RoundedRectangle(cornerRadius: 18))
                VStack(alignment: .leading, spacing: 10) {
                    Text("Meals").font(FPFont.title(16))
                    if meals.isEmpty { Text("No meals saved for this day.").font(FPFont.body(12)).foregroundStyle(FPStyle.muted) }
                    ForEach(meals) { meal in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 3) { Text(meal.mealType.capitalized).font(FPFont.body(13, weight: .semibold)); Text(meal.itemSummary.isEmpty ? "Meal logged" : meal.itemSummary).font(FPFont.body(11)).foregroundStyle(FPStyle.muted) }
                            Spacer(); Text("\(meal.proteinGrams) g protein").font(FPFont.body(11, weight: .semibold))
                        }.padding(.vertical, 5)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(14).background(FPStyle.surface, in: RoundedRectangle(cornerRadius: 18))
            } else if !journeyLoading {
                Text("This day has no saved progress photo yet.").font(FPFont.body(13)).foregroundStyle(FPStyle.muted).frame(maxWidth: .infinity, alignment: .leading).padding(16).background(FPStyle.surface, in: RoundedRectangle(cornerRadius: 18))
            }
        }
    }

    private var compare: some View {
        let before = photoJourneyDays.first { $0.checkInDate == compareFromDate }
        let after = photoJourneyDays.first { $0.checkInDate == compareToDate }
        return page {
            FPHeader(title: "Compare days", caption: "Slide to reveal your progress", back: { navigate("Gallery") })
            if let before, let after, before.id != after.id {
                HStack(spacing: 8) {
                    Menu { ForEach(photoJourneyDays) { day in Button("Day \(dayNumber(for: day)) · \(displayDate(day.checkInDate))") { compareFromDate = day.checkInDate } } } label: {
                        Label("Day \(dayNumber(for: before))", systemImage: "calendar").font(FPFont.body(12, weight: .semibold)).lineLimit(1).padding(.horizontal, 12).frame(maxWidth: .infinity).frame(height: 40).background(FPStyle.surface, in: Capsule())
                    }
                    Menu { ForEach(photoJourneyDays) { day in Button("Day \(dayNumber(for: day)) · \(displayDate(day.checkInDate))") { compareToDate = day.checkInDate } } } label: {
                        Label("Day \(dayNumber(for: after))", systemImage: "calendar").font(FPFont.body(12, weight: .semibold)).lineLimit(1).padding(.horizontal, 12).frame(maxWidth: .infinity).frame(height: 40).background(FPStyle.surface, in: Capsule())
                    }
                }
                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        journeyImage(before).frame(width: geometry.size.width, height: geometry.size.height).clipped()
                        journeyImage(after).frame(width: geometry.size.width * compareSlider, height: geometry.size.height).clipped()
                        Rectangle().fill(.white).frame(width: 2).offset(x: geometry.size.width * compareSlider - 1)
                        Circle().fill(.white).frame(width: 38, height: 38).overlay(Image(systemName: "arrow.left.and.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(FPStyle.ink)).offset(x: max(0, min(geometry.size.width - 38, geometry.size.width * compareSlider - 19)))
                    }
                }.frame(height: 430).clipShape(RoundedRectangle(cornerRadius: 24))
                HStack { Text(displayDate(before.checkInDate)); Spacer(); Text(displayDate(after.checkInDate)) }.font(FPFont.body(11, weight: .semibold)).foregroundStyle(FPStyle.muted)
                Slider(value: $compareSlider, in: 0...1).tint(FPStyle.violet).accessibilityLabel("Compare photo slider")
            } else if journeyLoading {
                ProgressView("Loading your photos").tint(FPStyle.violet).frame(maxWidth: .infinity).padding(40)
            } else {
                VStack(alignment: .leading, spacing: 7) {
                    Text("Two saved photos are needed").font(FPFont.body(15, weight: .semibold))
                    Text("Save progress photos on separate days to compare them here.").font(FPFont.body(12)).foregroundStyle(FPStyle.muted)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(16).background(FPStyle.surface, in: RoundedRectangle(cornerRadius: 18))
            }
        }
    }

    private var reel: some View {
        page(dark: true) {
            FPHeader(title: "Progress reel", caption: "Day 1 → Day 23", dark: true, back: { navigate("Gallery") }, actionSymbol: "ellipsis") { toast("Progress reel · 23 days") }
            ZStack {
                Image("bg_violet").resizable().scaledToFill()
                Image("athlete_cutout").resizable().scaledToFit().frame(width: 260, height: 360).frame(maxHeight: .infinity, alignment: .bottom)
                VStack(alignment: .leading, spacing: -2) { Text("DAY"); Text("18") }.font(FPFont.title(56)).tracking(-1.7).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(16)
                Text("5 Dec · Legs").font(FPFont.body(11, weight: .semibold)).padding(.horizontal, 9).padding(.vertical, 5).background(.white, in: RoundedRectangle(cornerRadius: 10)).foregroundStyle(FPStyle.ink).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing).padding(16)
                Button {
                    if reelTime >= 18 { reelTime = 0 }
                    reelPlaying.toggle()
                } label: { Image(systemName: reelPlaying ? "pause.fill" : "play.fill").font(.system(size: 20, weight: .semibold)).foregroundStyle(.white).frame(width: 64, height: 64).background(.black.opacity(0.56), in: Circle()) }.buttonStyle(.plain).accessibilityLabel(reelPlaying ? "Pause" : "Play")
            }.frame(height: 470).clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous)).task(id: reelPlaying) {
                while reelPlaying && reelTime < 18 {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    if !Task.isCancelled { reelTime += 1 }
                }
                if reelTime >= 18 { reelPlaying = false }
            }
            VStack(spacing: 8) {
                Slider(value: $reelTime, in: 0...18, step: 1) { editing in if editing { reelPlaying = false } }.tint(.white)
                HStack(spacing: 3) { ForEach(0..<23, id: \.self) { index in Capsule().fill(Double(index) < reelTime / 18 * 23 ? .white : Color(hex: 0x3A3A3A)).frame(height: index % 5 == 4 ? 14 : 8) } }.frame(height: 14, alignment: .bottom)
                HStack { Text("Day 1"); Spacer(); Text(String(format: "0:%02d / 0:18", Int(reelTime))).foregroundStyle(.white).fontWeight(.semibold); Spacer(); Text("Day 23") }.font(FPFont.body(11)).foregroundStyle(FPStyle.softMuted)
            }
            Button { reelTrack.toggle() } label: { Label("Track: Lift off · 0:18\(reelTrack ? "" : " · muted")", systemImage: reelTrack ? "music.note" : "speaker.slash").font(FPFont.body(11, weight: .medium)).padding(.horizontal, 12).frame(height: 34).overlay(Capsule().stroke(Color(hex: 0x333333))).foregroundStyle(.white) }.buttonStyle(.plain).frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Button { share(title: "My Showup progress reel", message: "Day 1 → Day 23 · Showup") } label: { Text("Share to story").font(FPFont.body(14, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 52).background(.white, in: Capsule()).foregroundStyle(FPStyle.ink) }
                FPIconButton(symbol: "square.and.arrow.down", label: "Export video", dark: true) { toast("Reel export prepared") }
            }
        }
    }

    private var weeklyRecap: some View {
        page {
            FPHeader(title: "Week 49", caption: "7 – 13 Dec", back: { navigate("Main") }, actionSymbol: "square.and.arrow.up") { share(title: "Showup · Week 49", message: "Best week this season — 6 of 7 days showed up.") }
            ZStack(alignment: .topTrailing) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Your week").font(FPFont.body(11)).foregroundStyle(FPStyle.softMuted)
                    Text("Best week\nthis season").font(FPFont.title(30)).lineSpacing(-2)
                    Text("You showed up 6 of 7 days and beat Rahul twice.").font(FPFont.body(12)).foregroundStyle(Color(hex: 0xBDBDBD))
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image("icon_trophy").resizable().scaledToFit().frame(width: 72, height: 76).offset(x: 5, y: -12)
            }.padding(18).background(FPStyle.ink, in: RoundedRectangle(cornerRadius: 28, style: .continuous)).foregroundStyle(.white)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach([("Sessions", "6", "/7"), ("Protein days", "5", "/7"), ("Reps counted", "842", ""), ("Battles won", "2", "/3")], id: \.0) { item in
                    VStack(alignment: .leading, spacing: 3) { Text(item.0).font(FPFont.body(11)).foregroundStyle(FPStyle.muted); (Text(item.1).font(FPFont.title(30)) + Text(item.2).font(FPFont.body(13, weight: .medium)).foregroundColor(FPStyle.muted)) }.frame(maxWidth: .infinity, minHeight: 72, alignment: .leading).padding(.horizontal, 14).background(FPStyle.surface, in: RoundedRectangle(cornerRadius: 20))
                }
            }
            Button { navigate("Gallery") } label: {
                HStack(spacing: 12) {
                    ZStack(alignment: .bottom) { Image("bg_pink").resizable().scaledToFill(); Image("athlete_cutout").resizable().scaledToFit().frame(width: 60, height: 80) }.frame(width: 74, height: 96).clipShape(RoundedRectangle(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 3) { Text("Day Card of the week").font(FPFont.body(11)).foregroundStyle(FPStyle.muted); Text("Day 23 · Bench PR").font(FPFont.body(13, weight: .semibold)); Text("14 reactions from Gym Bros").font(FPFont.body(11)).foregroundStyle(FPStyle.muted) }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .medium)).foregroundStyle(FPStyle.muted)
                }.padding(9).overlay(RoundedRectangle(cornerRadius: 22).stroke(FPStyle.line))
            }.buttonStyle(.plain)
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "sparkle").font(.system(size: 14)).foregroundStyle(.white).frame(width: 32, height: 32).background(FPStyle.ink, in: Circle())
                Text("Protein slipped on Mon and Wed. Next week I'll remind you at 4 PM on training days.").font(FPFont.body(12)).lineSpacing(2).padding(10).frame(maxWidth: .infinity, alignment: .leading).background(FPStyle.surface, in: UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 18, bottomTrailingRadius: 18, topTrailingRadius: 18))
            }
            Spacer(minLength: 0)
            FPActionButton("Share recap with crew") { share(title: "Showup · Week 49", message: "Best week this season — 6 of 7 days showed up.") }
        }
    }

    private var unknownScreen: some View {
        page {
            VStack(spacing: 10) { Text("Showup").font(FPFont.title(28)); Text("Screen not found").font(FPFont.body(13)).foregroundStyle(FPStyle.muted); Button("Open your journey") { navigate("Progress") }.buttonStyle(.borderedProminent).tint(FPStyle.ink) }.frame(maxWidth: .infinity, minHeight: 400)
        }
    }

    private func share(title: String, message: String) {
        #if canImport(UIKit)
        let controller = UIActivityViewController(activityItems: [message], applicationActivities: nil)
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let root = scene.windows.first?.rootViewController else { toast("\(title) ready to share"); return }
        var presenter = root
        while let presented = presenter.presentedViewController { presenter = presented }
        controller.popoverPresentationController?.sourceView = presenter.view
        controller.popoverPresentationController?.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.maxY - 40, width: 0, height: 0)
        presenter.present(controller, animated: true)
        #else
        toast("\(title) ready to share")
        #endif
    }
}

@ViewBuilder
func foodProgressRoute(screen: String, navigate: @escaping (String) -> Void, toast: @escaping (String) -> Void = { _ in }) -> some View {
    FoodProgressView(screen: screen, navigate: navigate, toast: toast)
}

private struct FPHeader: View {
    var title: String
    var caption: String?
    var dark = false
    var back: () -> Void
    var actionSymbol: String? = nil
    var action: () -> Void = {}
    var body: some View {
        HStack(spacing: 12) {
            Button(action: back) { Image(systemName: "chevron.left").font(.system(size: 17, weight: .medium)).frame(width: 44, height: 44).background(dark ? FPStyle.darkSurface : FPStyle.surface, in: Circle()).overlay(Circle().stroke(dark ? Color(hex: 0x333333) : .clear)) }.buttonStyle(.plain).accessibilityLabel("Back")
            Spacer(minLength: 0)
            VStack(spacing: 1) { Text(title).font(FPFont.title(17)); if let caption { Text(caption).font(FPFont.body(11)).foregroundStyle(dark ? FPStyle.softMuted : FPStyle.muted) } }
                .multilineTextAlignment(.center).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
            if let actionSymbol {
                Button(action: action) { Image(systemName: actionSymbol).font(.system(size: 17, weight: .regular)).frame(width: 44, height: 44).background(dark ? FPStyle.darkSurface : FPStyle.surface, in: Circle()).overlay(Circle().stroke(dark ? Color(hex: 0x333333) : .clear)) }.buttonStyle(.plain).accessibilityLabel(actionSymbol == "calendar" ? "Pick month" : "More options")
            } else { Color.clear.frame(width: 44, height: 44) }
        }.frame(height: 44).foregroundStyle(dark ? .white : FPStyle.ink)
    }
}

private struct FPIconButton: View {
    var symbol: String
    var label: String
    var dark = false
    var action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: symbol).font(.system(size: 17, weight: .regular)).frame(width: 44, height: 44).background(dark ? FPStyle.darkSurface : FPStyle.surface, in: Circle()).overlay(Circle().stroke(dark ? Color(hex: 0x333333) : .clear)) }.buttonStyle(.plain).foregroundStyle(dark ? .white : FPStyle.ink).accessibilityLabel(label)
    }
}

private struct FPActionButton: View {
    var title: String
    var symbol: String?
    var action: () -> Void
    init(_ title: String, symbol: String? = nil, action: @escaping () -> Void) { self.title = title; self.symbol = symbol; self.action = action }
    var body: some View { Button(action: action) { HStack(spacing: 8) { if let symbol { Image(systemName: symbol) }; Text(title) }.font(FPFont.body(14, weight: .semibold)).frame(maxWidth: .infinity).frame(height: 52).background(FPStyle.ink, in: Capsule()).foregroundStyle(.white) }.buttonStyle(.plain) }
}

private struct FPFoodTag: View {
    var title: String
    init(_ title: String) { self.title = title }
    var body: some View { Text(title).font(FPFont.body(11, weight: .semibold)).padding(.horizontal, 10).padding(.vertical, 5).background(.white, in: Capsule()).foregroundStyle(FPStyle.ink) }
}

private struct FPProteinRing: View {
    var value: Double
    var target: Double
    var body: some View {
        ZStack { Circle().stroke(Color(hex: 0x2A2A2A), lineWidth: 10); Circle().trim(from: 0, to: value / target).stroke(FPStyle.violet, style: StrokeStyle(lineWidth: 10, lineCap: .round)).rotationEffect(.degrees(-90)) }.frame(width: 96, height: 96).accessibilityLabel("\(Int(value)) of \(Int(target)) grams protein")
    }
}

private struct FPNutritionRow: View {
    var title: String
    var time: String
    var detail: String
    var protein: String
    var image: String? = nil
    var icon: String? = nil
    var navigate: () -> Void
    var body: some View {
        Button(action: navigate) {
            HStack(spacing: 12) {
                if let image { Image(image).resizable().scaledToFill().frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 14)) }
                else { Image(systemName: icon ?? "fork.knife").font(.system(size: 18)).frame(width: 48, height: 48).background(FPStyle.surface, in: RoundedRectangle(cornerRadius: 14)) }
                VStack(alignment: .leading, spacing: 2) { (Text(title).font(FPFont.body(13, weight: .medium)) + Text(" · \(time)").font(FPFont.body(10)).foregroundColor(FPStyle.muted)); Text(detail).font(FPFont.body(11)).foregroundStyle(FPStyle.muted).lineLimit(1) }
                Spacer(minLength: 4)
                Text(protein).font(FPFont.title(15))
            }.foregroundStyle(FPStyle.ink)
        }.buttonStyle(.plain)
    }
}

private struct FPDotLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View { HStack(spacing: 5) { Circle().fill(FPStyle.violet).frame(width: 6, height: 6); configuration.title } }
}

private struct FPBubble: View {
    var message: String
    var user: Bool
    init(_ message: String, user: Bool = false) { self.message = message; self.user = user }
    var body: some View { Text(message).font(FPFont.body(12)).lineSpacing(2).padding(.horizontal, 13).padding(.vertical, 10).frame(maxWidth: 310, alignment: .leading).background(user ? FPStyle.ink : FPStyle.surface, in: UnevenRoundedRectangle(topLeadingRadius: user ? 18 : 4, bottomLeadingRadius: 18, bottomTrailingRadius: user ? 4 : 18, topTrailingRadius: 18)).foregroundStyle(user ? .white : FPStyle.ink).frame(maxWidth: .infinity, alignment: user ? .trailing : .leading) }
}

private struct FPReminderRow: View {
    var title: String
    var subtitle: String
    @Binding var value: String
    var body: some View { HStack { VStack(alignment: .leading, spacing: 3) { Text(title).font(FPFont.body(13, weight: .medium)); Text(subtitle).font(FPFont.body(11)).foregroundStyle(FPStyle.muted) }; Spacer(); TextField("Time", text: $value).font(FPFont.body(12)).multilineTextAlignment(.center).frame(width: 88, height: 36).background(FPStyle.surface, in: RoundedRectangle(cornerRadius: 11)) }.frame(height: 61).overlay(alignment: .bottom) { Rectangle().fill(FPStyle.line).frame(height: 1) } }
}

private struct FPPlanRow: View {
    var number: Int
    var title: String
    var detail: String
    var body: some View { HStack(alignment: .top, spacing: 10) { Text("\(number)").font(FPFont.body(11, weight: .semibold)).frame(width: 26, height: 26).background(FPStyle.ink, in: Circle()).foregroundStyle(.white); VStack(alignment: .leading, spacing: 3) { Text(title).font(FPFont.body(12, weight: .medium)); Text(detail).font(FPFont.body(10)).foregroundStyle(FPStyle.muted).lineSpacing(2) }; Spacer(minLength: 0) }.padding(.vertical, 9).overlay(alignment: .bottom) { Rectangle().fill(FPStyle.line).frame(height: 1) } }
}

private struct FPTextPill: View {
    var title: String
    var symbol: String
    var action: () -> Void
    init(_ title: String, symbol: String, action: @escaping () -> Void) { self.title = title; self.symbol = symbol; self.action = action }
    var body: some View { Button(action: action) { Label(title, systemImage: symbol).font(FPFont.body(11, weight: .medium)).padding(.horizontal, 12).frame(height: 36).background(.white, in: Capsule()).overlay(Capsule().stroke(FPStyle.line)).foregroundStyle(FPStyle.ink) }.buttonStyle(.plain) }
}

private struct FPMilestoneDot: View {
    var text: String
    var locked: Bool
    init(_ text: String, locked: Bool = false) { self.text = text; self.locked = locked }
    var body: some View { Group { if locked { Image(systemName: "lock.fill").font(.system(size: 10, weight: .semibold)) } else { Text(text).font(FPFont.body(11, weight: .semibold)) } }.foregroundStyle(locked ? FPStyle.ink : .white).frame(width: 32, height: 32).background(locked ? Color.white : FPStyle.violet, in: Circle()).overlay(Circle().stroke(.white, lineWidth: 2)).shadow(color: .black.opacity(0.2), radius: 4, y: 2) }
}

private struct FPLegend: View {
    var title: String
    var color: Color
    init(_ title: String, color: Color) { self.title = title; self.color = color }
    var body: some View { HStack(spacing: 4) { Circle().fill(color).frame(width: 7, height: 7); Text(title).font(FPFont.body(9)).foregroundStyle(FPStyle.muted) } }
}

private struct FPMetric: View {
    var title: String
    var value: String
    var unit: String
    var body: some View { VStack(alignment: .leading, spacing: 3) { Text(title).font(FPFont.body(10)).foregroundStyle(FPStyle.softMuted); HStack(alignment: .firstTextBaseline, spacing: 3) { Text(value).font(FPFont.title(22)); if !unit.isEmpty { Text(unit).font(FPFont.body(10)).foregroundStyle(FPStyle.softMuted) } } }.frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 9) }
}

private struct FPTabBar: View {
    var navigate: (String) -> Void
    private let items: [(String, String, String)] = [("Today", "house", "Main"), ("Royale", "bolt", "RoyaleHub"), ("Check in", "plus", "MealCapture"), ("Crew", "person.2", "Crew"), ("Profile", "person.crop.circle", "Profile")]
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                Button { navigate(item.2) } label: {
                    Image(systemName: index == 2 ? "plus" : item.1).font(.system(size: index == 2 ? 19 : 18, weight: .semibold))
                        .foregroundStyle(index == 2 || index == 0 ? .white : .white)
                        .frame(maxWidth: .infinity).frame(height: 48)
                        .background(index == 2 ? FPStyle.violet : index == 0 ? FPStyle.ink : .clear, in: Circle())
                }.buttonStyle(.plain).accessibilityLabel(item.0)
            }
        }.padding(.horizontal, 8).frame(height: 64).background(FPStyle.ink, in: Capsule())
    }
}

private struct FPScanCorners: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let length: CGFloat = 28
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + length)); path.addLine(to: CGPoint(x: rect.minX, y: rect.minY)); path.addLine(to: CGPoint(x: rect.minX + length, y: rect.minY))
        path.move(to: CGPoint(x: rect.maxX - length, y: rect.minY)); path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY)); path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + length))
        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - length)); path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY)); path.addLine(to: CGPoint(x: rect.maxX - length, y: rect.maxY))
        path.move(to: CGPoint(x: rect.minX + length, y: rect.maxY)); path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY)); path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - length))
        return path
    }
}

