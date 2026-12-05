import Foundation

public enum ContentRemoteError: Error, Equatable, Sendable {
    case unauthorized
    case forbidden
    case rejected(String)
    case transient(String)
}

/// Server side of admin-managed content: remote recipes, curated foods, photos, and the admin check.
public protocol ContentRemote: Sendable {
    func isAdmin() async throws -> Bool
    func recipeChanges(since: String?) async throws -> [RecipeRow]
    func foodChanges(since: String?) async throws -> [CuratedFood]
    func food(barcode: String) async throws -> CuratedFood?
    func saveRecipe(id: String, doc: JSONValue, photoPath: String?) async throws
    func deleteRecipe(id: String) async throws
    func saveFood(_ food: CuratedFood) async throws
    func deleteFood(id: UUID) async throws
    /// Uploads to the public `recipe-photos` bucket and returns the file name to store in `recipes.photo_path`.
    func uploadPhoto(_ data: Data, recipeId: String, contentType: String) async throws -> String
}

/// PostgREST / Storage client acting as the signed-in user. Every write is decided by RLS (`is_admin()`), never here.
public struct SupabaseContentRemote: ContentRemote {
    public typealias Fetch = @Sendable (URLRequest) async throws -> (Data, URLResponse)
    public typealias AccessToken = @Sendable () async -> String?

    static let pageSize = 500
    private let baseURL: URL
    private let anonKey: String
    private let accessToken: AccessToken
    private let fetch: Fetch

    public init(configuration: SupabaseConfiguration, accessToken: @escaping AccessToken, session: URLSession = .shared) {
        self.init(baseURL: configuration.url, anonKey: configuration.anonKey, accessToken: accessToken) { try await session.data(for: $0) }
    }

    init(baseURL: URL, anonKey: String, accessToken: @escaping AccessToken, fetch: @escaping Fetch) {
        self.baseURL = baseURL
        self.anonKey = anonKey
        self.accessToken = accessToken
        self.fetch = fetch
    }

    public func isAdmin() async throws -> Bool {
        var request = try await request(path: "rest/v1/rpc/is_admin", method: "POST")
        request.httpBody = Data("{}".utf8)
        let data = try await send(request)
        return (try? JSONDecoder().decode(Bool.self, from: data)) ?? false
    }

    public func recipeChanges(since: String?) async throws -> [RecipeRow] {
        try await pages(table: "recipes", since: since)
    }

    public func foodChanges(since: String?) async throws -> [CuratedFood] {
        try await pages(table: "curated_foods", since: since)
    }

    public func food(barcode: String) async throws -> CuratedFood? {
        guard OpenFoodFacts.isValidBarcode(barcode) else { return nil }
        let request = try await request(path: "rest/v1/curated_foods", query: "select=*&barcode=eq.\(barcode)&limit=1", method: "GET")
        let rows = try JSONDecoder().decode([CuratedFood].self, from: try await send(request))
        return rows.first
    }

    public func saveRecipe(id: String, doc: JSONValue, photoPath: String?) async throws {
        var fields: [String: JSONValue] = ["id": .string(id), "doc": doc, "deleted_at": .null]
        if let photoPath { fields["photo_path"] = .string(photoPath) }
        try await upsert(table: "recipes", onConflict: "id", body: [fields])
    }

    public func deleteRecipe(id: String) async throws {
        var request = try await request(path: "rest/v1/recipes", query: "id=eq.\(Self.encode(id))", method: "PATCH")
        request.httpBody = try JSONEncoder().encode(["deleted_at": ISO8601DateFormatter().string(from: Date())])
        _ = try await send(request)
    }

    public func saveFood(_ food: CuratedFood) async throws {
        var copy = food
        copy.updatedAt = nil
        copy.deletedAt = nil
        let data = try JSONEncoder().encode(copy)
        guard case .object(var fields) = try JSONDecoder().decode(JSONValue.self, from: data) else { return }
        fields["updated_at"] = nil
        fields["deleted_at"] = .null
        try await upsert(table: "curated_foods", onConflict: "id", body: [fields])
    }

    public func deleteFood(id: UUID) async throws {
        var request = try await request(path: "rest/v1/curated_foods", query: "id=eq.\(id.uuidString.lowercased())", method: "PATCH")
        request.httpBody = try JSONEncoder().encode(["deleted_at": ISO8601DateFormatter().string(from: Date())])
        _ = try await send(request)
    }

    public func uploadPhoto(_ data: Data, recipeId: String, contentType: String) async throws -> String {
        let ext = contentType == "image/webp" ? "webp" : "jpg"
        let stamp = String(Int(Date().timeIntervalSince1970), radix: 36)
        let name = "\(recipeId)-\(stamp).\(ext)"
        var request = try await request(path: "storage/v1/object/recipe-photos/\(Self.encode(name))", method: "POST")
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        request.setValue("true", forHTTPHeaderField: "x-upsert")
        request.httpBody = data
        _ = try await send(request)
        return name
    }

    // MARK: Plumbing

    static func encode(_ text: String) -> String {
        text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "+&=,()\""))) ?? text
    }

    private func pages<Row: Decodable>(table: String, since: String?) async throws -> [Row] {
        var rows: [Row] = []
        while true {
            var query = "select=*&order=updated_at.asc,id.asc&limit=\(Self.pageSize)&offset=\(rows.count)"
            if let since { query += "&updated_at=gt.\(Self.encode(since))" }
            let request = try await request(path: "rest/v1/\(table)", query: query, method: "GET")
            let page = try JSONDecoder().decode([Row].self, from: try await send(request))
            rows += page
            if page.count < Self.pageSize { return rows }
        }
    }

    private func upsert(table: String, onConflict: String, body: [[String: JSONValue]]) async throws {
        var request = try await request(path: "rest/v1/\(table)", query: "on_conflict=\(onConflict)", method: "POST")
        request.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")
        request.httpBody = try JSONEncoder().encode(body)
        _ = try await send(request)
    }

    private func request(path: String, query: String = "", method: String) async throws -> URLRequest {
        guard let token = await accessToken() else { throw ContentRemoteError.unauthorized }
        guard let url = URL(string: baseURL.absoluteString + "/" + path + (query.isEmpty ? "" : "?" + query)) else {
            throw ContentRemoteError.rejected("bad URL")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30
        return request
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await fetch(request)
        } catch {
            throw ContentRemoteError.transient(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw ContentRemoteError.transient("no HTTP response") }
        switch http.statusCode {
        case 200..<300: return data
        case 401: throw ContentRemoteError.unauthorized
        case 403: throw ContentRemoteError.forbidden
        case 408, 429, 500...: throw ContentRemoteError.transient("HTTP \(http.statusCode)")
        default:
            let message = (try? JSONDecoder().decode([String: JSONValue].self, from: data))?["message"]?.stringValue
            // RLS refusals arrive as 42501 (PostgREST 403 / storage 400+403); treat as forbidden.
            if message?.contains("row-level security") == true || message?.contains("permission denied") == true {
                throw ContentRemoteError.forbidden
            }
            throw ContentRemoteError.rejected(message ?? "HTTP \(http.statusCode)")
        }
    }
}
