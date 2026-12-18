import Foundation

/// Abstraction over `URLSession` to enable deterministic `URLProtocol` testing.
protocol HTTPClientProtocol: Sendable {
    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

extension HTTPClientProtocol {
    func decode<T: Decodable>(
        _ type: T.Type,
        for request: URLRequest,
        decoder: JSONDecoder = JSONDecoder()
    ) async throws -> T {
        let (data, _) = try await data(for: request)
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw AppError.decodingFailed(error.localizedDescription)
        }
    }
}

/// Production `URLSession`-backed HTTP client.
struct URLSessionHTTPClient: HTTPClientProtocol {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let rawData: Data
        let rawResponse: URLResponse
        do {
            (rawData, rawResponse) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let urlError as URLError where urlError.code == .cancelled {
            throw CancellationError()
        } catch {
            if Task.isCancelled {
                throw CancellationError()
            }
            throw AppError.transport(error.localizedDescription)
        }

        guard let httpResponse = rawResponse as? HTTPURLResponse else {
            throw AppError.invalidResponse
        }

        switch httpResponse.statusCode {
        case 200..<300:
            return (rawData, httpResponse)
        case 401, 403:
            throw AppError.unauthorized
        case 429:
            throw AppError.rateLimited
        default:
            let bodySnippet = String(data: rawData.prefix(256), encoding: .utf8)
            throw AppError.httpStatus(httpResponse.statusCode, bodySnippet)
        }
    }
}
