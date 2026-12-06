import Foundation
import Observation
import SwiftUI

// MARK: - Server settings

/// Where the app talks to. With no token the app runs in offline demo mode (local sample data).
@Observable
final class ServerSettings {
    var baseURL: String
    var token: String

    init() {
        baseURL = UserDefaults.standard.string(forKey: "valetos.baseURL") ?? "http://localhost:3000"
        token = UserDefaults.standard.string(forKey: "valetos.token") ?? ""
    }

    var isLive: Bool {
        !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func apply(baseURL: String, token: String) {
        self.baseURL = baseURL
        self.token = token
        UserDefaults.standard.set(baseURL, forKey: "valetos.baseURL")
        UserDefaults.standard.set(token, forKey: "valetos.token")
    }
}

// MARK: - Errors

enum APIError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        }
    }
}

// MARK: - Response types (match the NestJS API under /api/v1)

struct MeDTO: Decodable {
    struct UserPart: Decodable { let email: String }
    struct OrgPart: Decodable { let name: String }
    let user: UserPart
    let organization: OrgPart
}

struct LocationDTO: Decodable {
    let id: String
    let name: String
}

struct CheckInResponse: Decodable {
    let sessionId: String
    let ticketNumber: String
    let ticketUrl: String
}

struct ParkResponse: Decodable {
    let label: String
}

struct CustomerRequestResponse: Decodable {
    let requestId: String
}

struct PaymentResponse: Decodable {
    let paymentId: String
    let amountMinor: Int
    let currency: String
    let paymentStatus: String
}

struct RetrievalRequestDTO: Decodable, Identifiable {
    struct SessionPart: Decodable {
        struct VehiclePart: Decodable {
            let plate: String
            let plateRegion: String?
            let make: String
            let model: String
            let color: String
        }
        struct CustomerPart: Decodable { let name: String }
        struct TicketPart: Decodable { let publicNumber: String }
        struct AssignmentPart: Decodable {
            struct LabelPart: Decodable { let label: String }
            let label: LabelPart
        }

        let vehicle: VehiclePart
        let customer: CustomerPart?
        let ticket: TicketPart?
        let assignments: [AssignmentPart]?
    }

    let id: String
    let sessionId: String
    let locationId: String
    let status: String // PENDING, ACCEPTED, READY, ...
    let session: SessionPart

    var vehicleTitle: String {
        "\(session.vehicle.color) \(session.vehicle.make) \(session.vehicle.model)"
    }
    var ticketNumber: String { session.ticket?.publicNumber ?? "—" }
    var labelName: String { session.assignments?.first?.label.label ?? "—" }
}

// MARK: - Client

struct APIClient {
    let baseURL: String
    let token: String

    // Attendant endpoints (bearer token)

    func me() async throws -> MeDTO {
        try decode(await send("GET", "/me"))
    }

    func locations() async throws -> [LocationDTO] {
        try decode(await send("GET", "/locations"))
    }

    func checkIn(locationId: String, customer: Customer, vehicle: Vehicle, notes: String) async throws -> CheckInResponse {
        struct Body: Encodable {
            struct C: Encodable { let name: String; let phone: String? }
            struct V: Encodable {
                let plate: String
                let plateRegion: String?
                let make: String
                let model: String
                let color: String
            }
            let locationId: String
            let customer: C
            let vehicle: V
            let notes: String?
        }
        let body = Body(
            locationId: locationId,
            customer: .init(name: customer.name, phone: customer.phone.nilIfBlank),
            vehicle: .init(
                plate: vehicle.plate,
                plateRegion: vehicle.region.nilIfBlank,
                make: vehicle.make,
                model: vehicle.model,
                color: vehicle.color
            ),
            notes: notes.nilIfBlank
        )
        return try decode(await send("POST", "/sessions", body: try JSONEncoder().encode(body)))
    }

    func park(sessionId: String, label: String) async throws -> ParkResponse {
        struct Body: Encodable { let label: String }
        return try decode(
            await send("POST", "/sessions/\(sessionId)/parking-assignment", body: try JSONEncoder().encode(Body(label: label)))
        )
    }

    func retrievalQueue() async throws -> [RetrievalRequestDTO] {
        try decode(await send("GET", "/retrieval-requests"))
    }

    func accept(requestId: String) async throws -> RetrievalRequestDTO {
        try decode(await send("POST", "/retrieval-requests/\(requestId)/accept"))
    }

    func startRetrieval(requestId: String) async throws {
        _ = try await send("POST", "/retrieval-requests/\(requestId)/start")
    }

    func markReady(requestId: String) async throws {
        _ = try await send("POST", "/retrieval-requests/\(requestId)/ready")
    }

    /// The amount is decided by the server from the location's rate; the app never sends one.
    /// `idempotencyKey` stays the same for retries, so a double tap cannot record two payments.
    func recordPayment(sessionId: String, method: PaymentMethod, idempotencyKey: String) async throws -> PaymentResponse {
        struct Body: Encodable {
            let sessionId: String
            let method: String
            let idempotencyKey: String
        }
        let body = Body(sessionId: sessionId, method: method.apiValue, idempotencyKey: idempotencyKey)
        return try decode(await send("POST", "/payments/offline", body: try JSONEncoder().encode(body)))
    }

    func handoff(sessionId: String, verification: String) async throws {
        struct Body: Encodable { let verification: String }
        _ = try await send(
            "POST", "/sessions/\(sessionId)/handoff",
            body: try JSONEncoder().encode(Body(verification: verification))
        )
    }

    // Public customer endpoint (no bearer token). The demo button uses this to stand in for the
    // customer's phone, using the ticket token from the check-in response.

    func customerRequestRetrieval(ticketToken: String) async throws -> CustomerRequestResponse {
        try decode(await send("POST", "/public/tickets/\(ticketToken)/retrieval-requests", authorized: false))
    }

    // MARK: Plumbing

    private func send(_ method: String, _ path: String, body: Data? = nil, authorized: Bool = true) async throws -> Data {
        var base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        guard let url = URL(string: base + "/api/v1" + path) else {
            throw APIError.message("The server address isn't a valid URL.")
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 15
        if authorized {
            request.setValue("Bearer \(token.trimmingCharacters(in: .whitespacesAndNewlines))", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw APIError.message("Couldn't reach the server at \(base). Is the API running and the address correct?")
        }

        guard let http = response as? HTTPURLResponse else {
            throw APIError.message("Unexpected response from the server.")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.message(Self.serverMessage(data, status: http.statusCode))
        }
        return data
    }

    private func decode<T: Decodable>(_ data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.message("The server's response wasn't what the app expected.")
        }
    }

    private static func serverMessage(_ data: Data, status: Int) -> String {
        if status == 401 {
            return "The server rejected the token. Mint a new one and update it in Server settings."
        }
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let text = object["message"] as? String, !text.isEmpty { return text }
            if let list = object["message"] as? [String], !list.isEmpty { return list.joined(separator: "\n") }
        }
        if status == 403 { return "You don't have permission to do that." }
        return "The server returned an error (\(status))."
    }
}

private extension String {
    var nilIfBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

// MARK: - Running async actions from buttons

/// Runs one async action at a time, tracks progress, and captures an error message for an alert.
@Observable
final class ActionRunner {
    var isWorking = false
    var errorMessage: String?

    @MainActor
    func run(_ work: @MainActor () async throws -> Void) async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await work()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

extension View {
    /// Shows the runner's error (if any) in an alert.
    func errorAlert(_ runner: ActionRunner) -> some View {
        alert(
            "Couldn't complete that",
            isPresented: Binding(
                get: { runner.errorMessage != nil },
                set: { if !$0 { runner.errorMessage = nil } }
            ),
            actions: { Button("OK", role: .cancel) {} },
            message: { Text(runner.errorMessage ?? "") }
        )
    }
}
