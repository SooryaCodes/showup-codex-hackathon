import Foundation
import Supabase

public enum ShowupSupabaseConfigurationError: LocalizedError {
    case missingConfiguration
    case invalidProjectURL
    case privilegedKeyRejected

    public var errorDescription: String? {
        switch self {
        case .missingConfiguration:
            return "Set SHOWUP_SUPABASE_URL and SHOWUP_SUPABASE_PUBLISHABLE_KEY in ShowupSecrets.xcconfig."
        case .invalidProjectURL:
            return "SHOWUP_SUPABASE_URL must be a valid HTTPS Supabase project URL."
        case .privilegedKeyRejected:
            return "Showup only accepts a publishable or legacy anon key in the iOS app."
        }
    }
}

/// Native client for the Showup Supabase project. It deliberately accepts only a
/// publishable/anon key; service-role and secret keys must stay on trusted servers.
public enum ShowupSupabaseService {
    private static let cachedClient: Result<SupabaseClient, ShowupSupabaseConfigurationError> = makeClient()

    public static var isConfigured: Bool {
        if case .success = cachedClient { return true }
        return false
    }

    /// Reuse this client for the lifetime of the app so Auth can persist and refresh sessions.
    public static func client() throws -> SupabaseClient {
        try cachedClient.get()
    }

    public static func signUp(email: String, password: String) async throws -> AuthResponse {
        try await client().auth.signUp(email: email, password: password)
    }

    public static func signIn(email: String, password: String) async throws -> Session {
        try await client().auth.signIn(email: email, password: password)
    }

    public static func signOut() async throws {
        try await client().auth.signOut()
    }

    public static func saveOnboardingPreferences(_ values: [String: String]) async throws {
        let userMetadata = values.mapValues(AnyJSON.string)
        _ = try await client().auth.update(user: UserAttributes(data: userMetadata))
    }

    private static func makeClient() -> Result<SupabaseClient, ShowupSupabaseConfigurationError> {
        guard
            let rawURL = Bundle.main.object(forInfoDictionaryKey: "SHOWUP_SUPABASE_URL") as? String,
            let rawKey = Bundle.main.object(forInfoDictionaryKey: "SHOWUP_SUPABASE_PUBLISHABLE_KEY") as? String,
            !rawURL.isEmpty,
            !rawKey.isEmpty,
            !rawURL.contains("$("),
            !rawKey.contains("$(")
        else {
            return .failure(.missingConfiguration)
        }

        guard
            let url = URL(string: rawURL),
            url.scheme == "https",
            url.host?.hasSuffix(".supabase.co") == true,
            url.path.isEmpty || url.path == "/",
            url.query == nil,
            url.fragment == nil
        else {
            return .failure(.invalidProjectURL)
        }

        let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if key.hasPrefix("sb_secret_") || key.hasPrefix("sb_service_role_") || key.contains("service_role") {
            return .failure(.privilegedKeyRejected)
        }
        if key.hasPrefix("sb_") && !key.hasPrefix("sb_publishable_") {
            return .failure(.privilegedKeyRejected)
        }
        if legacyJWTIsServiceRole(key) {
            return .failure(.privilegedKeyRejected)
        }

        return .success(SupabaseClient(supabaseURL: url, supabaseKey: key))
    }

    private static func legacyJWTIsServiceRole(_ token: String) -> Bool {
        let parts = token.split(separator: ".")
        guard parts.count > 1 else { return false }
        var payload = String(parts[1]).replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = payload.count % 4
        if remainder != 0 { payload += String(repeating: "=", count: 4 - remainder) }
        guard
            let data = Data(base64Encoded: payload),
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return false }
        return object["role"] as? String == "service_role"
    }
}
