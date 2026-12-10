import Foundation
import Supabase

struct ShowupCrewSnapshot {
    let crew: SPCrewRecord?
    let role: String?
    let inviteCode: String?
}

enum ShowupCrewServiceError: LocalizedError {
    case signInRequired
    case invalidCrewName

    var errorDescription: String? {
        switch self {
        case .signInRequired:
            return "Sign in to create or join a saved crew."
        case .invalidCrewName:
            return "Choose a crew name between 1 and 80 characters."
        }
    }
}

/// Authenticated crew operations. Membership creation is restricted to the
/// database's join_crew RPC; row access otherwise remains governed by RLS.
enum ShowupCrewService {
    static func loadMyCrew() async throws -> ShowupCrewSnapshot {
        let client = try ShowupSupabaseService.client()
        guard client.auth.currentSession != nil else {
            return ShowupCrewSnapshot(crew: nil, role: nil, inviteCode: nil)
        }
        let userID = try await signedInUserID(client)
        let memberships: [SPCrewMemberRecord] = try await client
            .from("crew_members")
            .select("crew_id,role")
            .eq("user_id", value: userID.uuidString)
            .order("joined_at", ascending: false)
            .limit(1)
            .execute()
            .value
        guard let membership = memberships.first else {
            return ShowupCrewSnapshot(crew: nil, role: nil, inviteCode: nil)
        }

        let crew = try await loadCrew(id: membership.crew_id, client: client)
        let inviteCode: String?
        if membership.role == "owner" || membership.role == "admin" {
            inviteCode = try await activeInviteCode(for: crew.id, client: client)
        } else {
            inviteCode = nil
        }
        return ShowupCrewSnapshot(crew: crew, role: membership.role, inviteCode: inviteCode)
    }

    static func createCrew(named name: String) async throws -> SPCrewRecord {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...80).contains(cleanName.count) else {
            throw ShowupCrewServiceError.invalidCrewName
        }
        let client = try ShowupSupabaseService.client()
        let userID = try await signedInUserID(client)
        let crew = CrewInsert(ownerID: userID, name: cleanName, slug: slug(for: cleanName))
        let created: SPCrewRecord = try await client
            .from("crews")
            .insert(crew)
            .select("id,name,slug")
            .single()
            .execute()
            .value
        return created
    }

    static func inviteCode(for crewID: UUID) async throws -> String {
        let client = try ShowupSupabaseService.client()
        let userID = try await signedInUserID(client)
        if let existing = try await activeInviteCode(for: crewID, client: client) {
            return existing
        }

        let invite = CrewInviteInsert(crewID: crewID, createdBy: userID)
        let created: SPCrewInviteCode = try await client
            .from("crew_invites")
            .insert(invite)
            .select("code")
            .single()
            .execute()
            .value
        return created.code
    }

    static func joinCrew(code: String) async throws -> SPCrewRecord {
        let client = try ShowupSupabaseService.client()
        _ = try await signedInUserID(client)
        let normalized = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let crewID: UUID = try await client
            .rpc("join_crew", params: JoinCrewParams(inviteCode: normalized))
            .execute()
            .value
        let crew = try await loadCrew(id: crewID, client: client)
        return crew
    }

    private static func signedInUserID(_ client: SupabaseClient) async throws -> UUID {
        guard client.auth.currentSession != nil else {
            throw ShowupCrewServiceError.signInRequired
        }
        return try await client.auth.session.user.id
    }

    private static func loadCrew(id: UUID, client: SupabaseClient) async throws -> SPCrewRecord {
        try await client
            .from("crews")
            .select("id,name,slug")
            .eq("id", value: id.uuidString)
            .single()
            .execute()
            .value
    }

    private static func activeInviteCode(for crewID: UUID, client: SupabaseClient) async throws -> String? {
        let invites: [SPCrewInviteRecord] = try await client
            .from("crew_invites")
            .select("code,expires_at,revoked_at,uses_count,max_uses")
            .eq("crew_id", value: crewID.uuidString)
            .order("created_at", ascending: false)
            .limit(25)
            .execute()
            .value
        let now = Date()
        return invites.first(where: {
            $0.revoked_at == nil && $0.uses_count < $0.max_uses
                && (parseDate($0.expires_at) ?? .distantPast) > now
        })?.code
    }

    private static func parseDate(_ value: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: value) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: value)
    }

    private static func slug(for name: String) -> String {
        let normalized = name
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
        let base = normalized.replacingOccurrences(
            of: "[^a-z0-9]+",
            with: "-",
            options: .regularExpression
        )
        let safeBase = String(base.prefix(39)).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return "\(safeBase.isEmpty ? "crew" : safeBase)-\(UUID().uuidString.prefix(6).lowercased())"
    }
}

private struct CrewInsert: Encodable {
    let ownerID: UUID
    let name: String
    let slug: String

    enum CodingKeys: String, CodingKey {
        case ownerID = "owner_id"
        case name
        case slug
    }
}

private struct CrewInviteInsert: Encodable {
    let crewID: UUID
    let createdBy: UUID

    enum CodingKeys: String, CodingKey {
        case crewID = "crew_id"
        case createdBy = "created_by"
    }
}

private struct SPCrewInviteCode: Decodable {
    let code: String
}

private struct JoinCrewParams: Encodable {
    let inviteCode: String

    enum CodingKeys: String, CodingKey {
        case inviteCode = "p_invite_code"
    }
}
