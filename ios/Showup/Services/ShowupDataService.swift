import Foundation
import Supabase

struct ShowupMealItemInput {
    let name: String
    var quantity: Double = 1
    var unit: String = "serving"
    var calories: Double? = nil
    var proteinG: Double? = nil
    var carbsG: Double? = nil
    var fatG: Double? = nil
    var fiberG: Double? = nil
}

struct ShowupDailyQuote: Decodable, Equatable {
    let quote: String
    let author: String?
}

struct ShowupJourneyDay: Decodable, Identifiable, Equatable {
    let id: UUID
    let checkInDate: String
    let checkInType: String
    let photoPath: String?
    let weightKg: Double?
    let caption: String?
    let note: String?
    let photoURL: URL?

    enum CodingKeys: String, CodingKey {
        case id, checkInDate = "check_in_date", checkInType = "check_in_type"
        case photoPath = "photo_path", weightKg = "weight_kg", caption, note
        case photoURL = "photo_url"
    }

    var bundledPhotoAssetName: String? {
        let source = photoPath ?? photoURL?.path ?? ""
        switch URL(fileURLWithPath: source).lastPathComponent.lowercased() {
        case "selfie.jpg": return "DemoProgressSelfie"
        case "hero.jpg": return "DemoProgressHero"
        case "lift.jpg": return "DemoProgressLift"
        case "flex.jpg": return "DemoProgressFlex"
        case "user_bench.jpg": return "DemoProgressBench"
        case "user_mirror.jpg": return "DemoProgressMirror"
        default: return nil
        }
    }
}

struct ShowupMealMacro: Decodable, Equatable {
    let name: String
    let calories: Double?
    let proteinG: Double?
    let carbsG: Double?
    let fatG: Double?

    enum CodingKeys: String, CodingKey {
        case name, calories
        case proteinG = "protein_g"
        case carbsG = "carbs_g"
        case fatG = "fat_g"
    }
}

struct ShowupMealHistory: Decodable, Identifiable, Equatable {
    let id: UUID
    let mealType: String
    let eatenAt: String
    let photoPath: String?
    let notes: String?
    let mealItems: [ShowupMealMacro]?

    enum CodingKeys: String, CodingKey {
        case id, mealType = "meal_type", eatenAt = "eaten_at", photoPath = "photo_path", notes
        case mealItems = "meal_items"
    }

    var proteinGrams: Int { Int((mealItems ?? []).compactMap(\.proteinG).reduce(0, +).rounded()) }
    var calories: Int { Int((mealItems ?? []).compactMap(\.calories).reduce(0, +).rounded()) }
    var itemSummary: String { (mealItems ?? []).map(\.name).joined(separator: ", ") }
    var localDate: String { String(eatenAt.prefix(10)) }
}

struct ShowupWorkoutHistory: Decodable, Identifiable, Equatable {
    let id: UUID
    let activity: String
    let startedAt: String
    let durationSeconds: Int?
    let notes: String?

    enum CodingKeys: String, CodingKey {
        case id, activity, startedAt = "started_at", durationSeconds = "duration_seconds", notes
    }

    var localDate: String { String(startedAt.prefix(10)) }
}

private struct RawJourneyDay: Decodable {
    let id: UUID
    let checkInDate: String
    let checkInType: String
    let photoPath: String?
    let weightKg: Double?
    let caption: String?
    let note: String?

    enum CodingKeys: String, CodingKey {
        case id, checkInDate = "check_in_date", checkInType = "check_in_type"
        case photoPath = "photo_path", weightKg = "weight_kg", caption, note
    }
}

enum ShowupDataServiceError: LocalizedError {
    case noMealItems

    var errorDescription: String? {
        switch self {
        case .noMealItems:
            return "Add at least one food item before logging this meal."
        }
    }
}

/// Writes user-owned daily data through the app's publishable-key Supabase client.
/// Row access remains governed by the authenticated session and database RLS.
enum ShowupDataService {
    static func fetchDailyQuote(for date: Date = Date()) async throws -> ShowupDailyQuote? {
        let dayOfYear = Calendar(identifier: .gregorian).ordinality(of: .day, in: .year, for: date) ?? 1
        let client = try ShowupSupabaseService.client()
        let rows: [ShowupDailyQuote] = try await client
            .from("daily_quotes")
            .select("quote,author")
            .eq("day_of_year", value: dayOfYear)
            .limit(1)
            .execute()
            .value
        return rows.first
    }

    static func fetchJourneyDays() async throws -> [ShowupJourneyDay] {
        let client = try ShowupSupabaseService.client()
        _ = try await authenticatedUserID(client)
        let rows: [RawJourneyDay] = try await client
            .from("check_ins")
            .select("id,check_in_date,check_in_type,photo_path,weight_kg,caption,note")
            .order("check_in_date", ascending: false)
            .limit(90)
            .execute()
            .value

        var result: [ShowupJourneyDay] = []
        for row in rows {
            let resolvedURL: URL?
            if let path = row.photoPath, !path.isEmpty {
                resolvedURL = try? await resolvePhotoURL(path, bucket: "progress")
            } else {
                resolvedURL = nil
            }
            result.append(ShowupJourneyDay(
                id: row.id,
                checkInDate: row.checkInDate,
                checkInType: row.checkInType,
                photoPath: row.photoPath,
                weightKg: row.weightKg,
                caption: row.caption,
                note: row.note,
                photoURL: resolvedURL
            ))
        }
        return result
    }

    static func fetchMealHistory() async throws -> [ShowupMealHistory] {
        let client = try ShowupSupabaseService.client()
        _ = try await authenticatedUserID(client)
        return try await client
            .from("meals")
            .select("id,meal_type,eaten_at,photo_path,notes,meal_items(name,calories,protein_g,carbs_g,fat_g)")
            .order("eaten_at", ascending: false)
            .limit(100)
            .execute()
            .value
    }

    static func fetchWorkoutHistory() async throws -> [ShowupWorkoutHistory] {
        let client = try ShowupSupabaseService.client()
        _ = try await authenticatedUserID(client)
        return try await client
            .from("workout_sessions")
            .select("id,activity,started_at,duration_seconds,notes")
            .order("started_at", ascending: false)
            .limit(100)
            .execute()
            .value
    }

    static func resolvePhotoURL(_ path: String, bucket: String) async throws -> URL? {
        let trimmedPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmedPath), ["https", "http"].contains(url.scheme?.lowercased() ?? "") { return url }
        if trimmedPath.hasPrefix("/demo/") {
            guard let baseString = Bundle.main.object(forInfoDictionaryKey: "SHOWUP_WEB_BASE_URL") as? String,
                  let baseURL = URL(string: baseString), ["https", "http"].contains(baseURL.scheme?.lowercased() ?? "") else { return nil }
            return URL(string: trimmedPath, relativeTo: baseURL)?.absoluteURL
        }
        let storagePath = trimmedPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !storagePath.isEmpty else { return nil }
        return try await ShowupSupabaseService.client().storage.from(bucket).createSignedURL(path: storagePath, expiresIn: 3_600)
    }

    /// Returns false when there is no signed-in Supabase session, allowing the demo
    /// screens to continue without writing sample data to the database.
    @discardableResult
    static func upsertWorkoutCheckIn(
        mood: Int,
        energy: Int,
        note: String,
        caption: String,
        weightKg: Double?,
        photoData: Data
    ) async throws -> Bool {
        let client = try ShowupSupabaseService.client()
        guard let userID = try await optionalAuthenticatedUserID(client) else { return false }

        let checkInDate = localDateString(from: Date())
        let params = WorkoutCheckInParams(
            checkInDate: checkInDate,
            checkInType: "workout",
            mood: Int16(min(max(mood, 1), 5)),
            energy: Int16(min(max(energy, 1), 5)),
            note: String(note.prefix(2_000))
        )

        // Use the authenticated-only database RPC: its conflict update does not
        // need to mutate user_id, which is intentionally immutable to clients.
        let checkInID: UUID = try await client.rpc("upsert_daily_checkin", params: params).execute().value

        let storagePath = "\(userID.uuidString.lowercased())/\(checkInDate)/\(UUID().uuidString.lowercased()).jpg"
        try await client.storage.from("progress").upload(
            storagePath,
            data: photoData,
            options: FileOptions(contentType: "image/jpeg")
        )

        let boundedWeight: Double?
        if let weightKg, weightKg > 20, weightKg < 400 {
            boundedWeight = weightKg
        } else {
            boundedWeight = nil
        }
        let metadata = CheckInMediaUpdate(
            photoPath: storagePath,
            weightKg: boundedWeight,
            caption: String(caption.trimmingCharacters(in: .whitespacesAndNewlines).prefix(280))
        )

        do {
            let _: CheckInID = try await client
                .from("check_ins")
                .update(metadata)
                .eq("id", value: checkInID.uuidString)
                .eq("user_id", value: userID.uuidString)
                .select("id")
                .single()
                .execute()
                .value
        } catch {
            _ = try? await client.storage.from("progress").remove(paths: [storagePath])
            throw error
        }
        return true
    }

    /// Inserts a meal and its items. If the second request fails, best-effort
    /// cleanup removes the parent meal so a partial log is not left behind.
    /// Returns false without writing when the user is signed out.
    @discardableResult
    static func logMeal(
        mealType: String,
        notes: String?,
        source: String,
        items: [ShowupMealItemInput]
    ) async throws -> Bool {
        guard !items.isEmpty else { throw ShowupDataServiceError.noMealItems }

        let client = try ShowupSupabaseService.client()
        guard let userID = try await optionalAuthenticatedUserID(client) else { return false }

        let meal = MealInsert(
            userID: userID,
            mealType: mealType,
            eatenAt: ISO8601DateFormatter().string(from: Date()),
            notes: notes,
            source: source
        )
        let createdMeal: MealID = try await client
            .from("meals")
            .insert(meal)
            .select("id")
            .single()
            .execute()
            .value

        let rows = items.map {
            MealItemInsert(
                mealID: createdMeal.id,
                userID: userID,
                name: String($0.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120)),
                quantity: max($0.quantity, 0.01),
                unit: String($0.unit.prefix(32)),
                calories: $0.calories,
                proteinG: $0.proteinG,
                carbsG: $0.carbsG,
                fatG: $0.fatG,
                fiberG: $0.fiberG
            )
        }

        do {
            try await client.from("meal_items").insert(rows).execute()
        } catch {
            try? await client.from("meals")
                .delete()
                .eq("id", value: createdMeal.id.uuidString)
                .eq("user_id", value: userID.uuidString)
                .execute()
            throw error
        }

        return true
    }

    private static func authenticatedUserID(_ client: SupabaseClient) async throws -> UUID {
        return try await client.auth.session.user.id
    }

    private static func optionalAuthenticatedUserID(_ client: SupabaseClient) async throws -> UUID? {
        guard client.auth.currentSession != nil else { return nil }
        return try await authenticatedUserID(client)
    }

    private static func localDateString(from date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 2000, parts.month ?? 1, parts.day ?? 1)
    }
}

private struct WorkoutCheckInParams: Encodable {
    let checkInDate: String
    let checkInType: String
    let mood: Int16
    let energy: Int16
    let note: String

    enum CodingKeys: String, CodingKey {
        case checkInDate = "p_check_in_date"
        case checkInType = "p_check_in_type"
        case mood = "p_mood"
        case energy = "p_energy"
        case note = "p_note"
    }
}

private struct CheckInMediaUpdate: Encodable {
    let photoPath: String
    let weightKg: Double?
    let caption: String

    enum CodingKeys: String, CodingKey {
        case photoPath = "photo_path"
        case weightKg = "weight_kg"
        case caption
    }
}

private struct CheckInID: Decodable {
    let id: UUID
}

private struct MealInsert: Encodable {
    let userID: UUID
    let mealType: String
    let eatenAt: String
    let notes: String?
    let source: String

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case mealType = "meal_type"
        case eatenAt = "eaten_at"
        case notes
        case source
    }
}

private struct MealID: Decodable {
    let id: UUID
}

private struct MealItemInsert: Encodable {
    let mealID: UUID
    let userID: UUID
    let name: String
    let quantity: Double
    let unit: String
    let calories: Double?
    let proteinG: Double?
    let carbsG: Double?
    let fatG: Double?
    let fiberG: Double?

    enum CodingKeys: String, CodingKey {
        case mealID = "meal_id"
        case userID = "user_id"
        case name, quantity, unit, calories
        case proteinG = "protein_g"
        case carbsG = "carbs_g"
        case fatG = "fat_g"
        case fiberG = "fiber_g"
    }
}
