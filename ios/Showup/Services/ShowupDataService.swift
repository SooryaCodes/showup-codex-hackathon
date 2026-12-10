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

    /// Returns false when there is no signed-in Supabase session, allowing the demo
    /// screens to continue without writing sample data to the database.
    @discardableResult
    static func upsertWorkoutCheckIn(mood: Int, energy: Int, note: String) async throws -> Bool {
        let client = try ShowupSupabaseService.client()
        guard try await authenticatedUserID(client) != nil else { return false }

        let params = WorkoutCheckInParams(
            checkInDate: localDateString(from: Date()),
            checkInType: "workout",
            mood: Int16(min(max(mood, 1), 5)),
            energy: Int16(min(max(energy, 1), 5)),
            note: String(note.prefix(2_000))
        )

        // Use the authenticated-only database RPC: its conflict update does not
        // need to mutate user_id, which is intentionally immutable to clients.
        try await client.rpc("upsert_daily_checkin", params: params).execute()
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
        guard let userID = try await authenticatedUserID(client) else { return false }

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

    private static func authenticatedUserID(_ client: SupabaseClient) async throws -> UUID? {
        guard client.auth.currentSession != nil else { return nil }
        return try await client.auth.session.user.id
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
