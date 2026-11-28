import Foundation

/// 云端拼音词典客户端；所有失败都在内部消化，调用方只会拿到候选数组。
public actor CloudDictionaryClient {
    private let endpointURL: URL?
    private let session: URLSession

    public init(endpointURL: String? = nil, session: URLSession = .shared) {
        let trimmed = endpointURL?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.endpointURL = trimmed.flatMap { $0.isEmpty ? nil : URL(string: $0) }
        self.session = session
    }

    public init(endpoint: URL, session: URLSession = .shared) {
        self.endpointURL = endpoint
        self.session = session
    }

    public func candidates(for pinyin: String) async -> [String] {
        guard let endpointURL, !pinyin.isEmpty else { return [] }

        var components = URLComponents(url: endpointURL, resolvingAgainstBaseURL: false)
        var queryItems = components?.queryItems ?? []
        queryItems.append(URLQueryItem(name: "pinyin", value: pinyin))
        components?.queryItems = queryItems
        guard let url = components?.url else { return [] }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else { return [] }

        let decoder = JSONDecoder()
        if let envelope = try? decoder.decode(CandidateEnvelope.self, from: data),
           let candidates = envelope.candidates {
            return candidates
        }
        if let candidates = try? decoder.decode([String].self, from: data) {
            return candidates
        }
        return []
    }

    private struct CandidateEnvelope: Decodable {
        let candidates: [String]?
    }
}
