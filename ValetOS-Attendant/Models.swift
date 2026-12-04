import SwiftUI
import Observation

// MARK: - Domain types (spec sections 6 and 9)

struct Vehicle {
    var plate: String
    var region: String
    var make: String
    var model: String
    var color: String

    var title: String { "\(color) \(make) \(model)" }
    var plateLine: String { "\(region) \(plate)" }

    static let sample = Vehicle(plate: "ABC123", region: "NH", make: "Honda", model: "Accord", color: "Black")
}

struct Customer {
    var name: String
    var phone: String

    static let sample = Customer(name: "Alex Customer", phone: "(555) 555-0123")
}

/// Operational status. Kept separate from payment status (spec principle 2).
enum OperationalStatus {
    case none, checkedIn, awaitingParking, parked
    case retrievalRequested, retrieving, readyForPickup, completed

    var chip: ChipSpec {
        switch self {
        case .none: return ChipSpec(text: "No ticket", icon: "ticket", tone: .gray)
        case .checkedIn: return ChipSpec(text: "Checked in", icon: "checkmark", tone: .blue)
        case .awaitingParking: return ChipSpec(text: "Awaiting parking", icon: "clock", tone: .amber)
        case .parked: return ChipSpec(text: "Parked", icon: "checkmark.circle", tone: .green)
        case .retrievalRequested: return ChipSpec(text: "Retrieval requested", icon: "arrow.down.to.line", tone: .blue)
        case .retrieving: return ChipSpec(text: "Retrieving", icon: "arrow.right", tone: .amber)
        case .readyForPickup: return ChipSpec(text: "Ready for pickup", icon: "checkmark.circle", tone: .green)
        case .completed: return ChipSpec(text: "Completed", icon: "flag.checkered", tone: .gray)
        }
    }
}

enum PaymentStatus {
    case unpaid, paid

    var chip: ChipSpec {
        switch self {
        case .unpaid: return ChipSpec(text: "Unpaid", icon: "creditcard", tone: .amber)
        case .paid: return ChipSpec(text: "Paid", icon: "checkmark", tone: .green)
        }
    }
}

enum PaymentMethod: String {
    case cash = "cash"
    case cardTerminal = "card terminal"
    case digital = "digital payment"
}

struct ActivityEntry: Identifiable {
    let id = UUID()
    let text: String
    let date: Date
}

// MARK: - Navigation

enum Route: Hashable {
    case checkIn, confirmation, parking, queue, task, handoff
}

@Observable
final class Router {
    var path: [Route] = []

    func push(_ route: Route) {
        path.append(route)
    }

    func popToRoot() {
        path.removeAll()
    }
}

// MARK: - Shared session

/// The attendant's current demo session.
///
/// Two modes:
/// - Live: `settings.isLive` is true (a token is configured). Check-in, parking, the queue, accept,
///   and the "simulate customer request" button call the real API. Local state mirrors the result.
/// - Offline demo: no token. Everything stays on the device with sample data.
///
/// Still local in both modes (the API endpoints don't exist yet): mark retrieving, mark ready,
/// payment recording, and handoff.
@Observable
final class SessionStore {
    var status: OperationalStatus = .none
    var payment: PaymentStatus = .unpaid
    var paymentMethod: PaymentMethod?
    var vehicle = Vehicle.sample
    var customer = Customer.sample
    var notes = ""
    var label: String?
    var retrievalAccepted = false
    var activity: [ActivityEntry] = []

    // Server connection
    var settings = ServerSettings()
    var sessionId: String?
    var ticketToken: String?
    var locationId: String?
    var activeRequestId: String?
    var serverQueue: [RetrievalRequestDTO] = []

    static let sampleTicketNumber = "V-2026-001234"
    var ticketNumber = SessionStore.sampleTicketNumber
    let amountDue = "$18.00"
    let requirePaymentBeforeHandoff = true
    let takenLabels: Set<String> = ["A-03", "A-04", "A-07", "A-09"]
    let allLabels: [String] = (1...12).map { String(format: "A-%02d", $0) }

    var isLive: Bool { settings.isLive }

    var hasActiveSession: Bool {
        status != .none && status != .completed
    }

    private var api: APIClient {
        APIClient(baseURL: settings.baseURL, token: settings.token)
    }

    // MARK: Check in (POST /sessions)

    @MainActor
    func checkIn(customer: Customer, vehicle: Vehicle, notes: String) async throws {
        var newSessionId: String?
        var newToken: String?
        var newNumber = SessionStore.sampleTicketNumber

        if isLive {
            let location = try await resolveLocation()
            let response = try await api.checkIn(locationId: location, customer: customer, vehicle: vehicle, notes: notes)
            newSessionId = response.sessionId
            newNumber = response.ticketNumber
            // The customer's secret is the last path segment of the ticket link.
            newToken = URL(string: response.ticketUrl)?.lastPathComponent
        }

        sessionId = newSessionId
        ticketToken = newToken
        ticketNumber = newNumber
        activeRequestId = nil

        self.customer = customer
        self.vehicle = vehicle
        self.notes = notes
        label = nil
        payment = .unpaid
        paymentMethod = nil
        retrievalAccepted = false
        activity = []
        status = .awaitingParking
        log("Checked in")
    }

    /// The attendant's first assigned location. Cached after the first lookup.
    @MainActor
    private func resolveLocation() async throws -> String {
        if let locationId { return locationId }
        let locations = try await api.locations()
        guard let first = locations.first else {
            throw APIError.message("This attendant isn't assigned to any location yet. Ask a manager to assign one.")
        }
        locationId = first.id
        return first.id
    }

    // MARK: Park (POST /sessions/:id/parking-assignment)

    @MainActor
    func park(label: String) async throws {
        var confirmed = label
        if isLive {
            guard let sessionId else {
                throw APIError.message("Check a vehicle in first.")
            }
            // The database blocks double-occupancy, so a taken label comes back as a clear error.
            confirmed = try await api.park(sessionId: sessionId, label: label).label
        }
        self.label = confirmed
        status = .parked
        log("Parked in \(confirmed)")
    }

    // MARK: Customer request (POST /public/tickets/:token/retrieval-requests)

    /// Demo stand-in for the customer's phone. In production the customer app makes this call.
    @MainActor
    func simulateCustomerRequest() async throws {
        guard status == .parked else { return }
        if isLive {
            guard let ticketToken else {
                throw APIError.message("This vehicle has no ticket token. Check in again while connected to the server.")
            }
            activeRequestId = try await api.customerRequestRetrieval(ticketToken: ticketToken).requestId
            try await refreshQueue()
        }
        retrievalAccepted = false
        status = .retrievalRequested
        log("Retrieval requested")
    }

    // MARK: Queue and accept (GET /retrieval-requests, POST /retrieval-requests/:id/accept)

    @MainActor
    func refreshQueue() async throws {
        guard isLive else { return }
        serverQueue = try await api.retrievalQueue()
    }

    /// Accepts a request from the live queue. If another attendant got there first, the server
    /// answers 409 and the error message says so.
    @MainActor
    func accept(_ request: RetrievalRequestDTO) async throws {
        do {
            let accepted = try await api.accept(requestId: request.id)
            adopt(accepted)
            try? await refreshQueue()
        } catch {
            try? await refreshQueue() // show the queue as it really is now
            throw error
        }
    }

    /// Makes the accepted server request the active local session.
    private func adopt(_ request: RetrievalRequestDTO) {
        let isCurrent = sessionId == request.sessionId
        if !isCurrent {
            sessionId = request.sessionId
            ticketToken = nil
            notes = ""
            payment = .unpaid
            paymentMethod = nil
            activity = []
            customer = Customer(name: request.session.customer?.name ?? "Customer", phone: "")
        }
        let v = request.session.vehicle
        vehicle = Vehicle(plate: v.plate, region: v.plateRegion ?? "", make: v.make, model: v.model, color: v.color)
        ticketNumber = request.ticketNumber
        label = request.labelName == "—" ? nil : request.labelName
        activeRequestId = request.id
        retrievalAccepted = true
        status = .retrievalRequested
        log("Accepted by Jordan R.")
    }

    // MARK: Offline-demo equivalents (no server)

    func requestRetrieval() {
        guard status == .parked else { return }
        retrievalAccepted = false
        status = .retrievalRequested
        log("Retrieval requested")
    }

    func acceptRetrieval() {
        guard status == .retrievalRequested, !retrievalAccepted else { return }
        retrievalAccepted = true
        log("Accepted by Jordan R.")
    }

    // MARK: Local-only steps (server endpoints not built yet)

    func markRetrieving() {
        status = .retrieving
        log("Marked retrieving")
    }

    func markReady() {
        status = .readyForPickup
        log("Ready for pickup, customer notified")
    }

    func recordPayment(_ method: PaymentMethod) {
        paymentMethod = method
        payment = .paid
        log("Payment recorded (\(method.rawValue))")
    }

    func completeHandoff() {
        status = .completed
        log("Handoff confirmed")
    }

    func reset() {
        status = .none
        payment = .unpaid
        paymentMethod = nil
        label = nil
        retrievalAccepted = false
        activity = []
        sessionId = nil
        ticketToken = nil
        activeRequestId = nil
        serverQueue = []
        ticketNumber = SessionStore.sampleTicketNumber
    }

    private func log(_ text: String) {
        activity.append(ActivityEntry(text: text, date: Date()))
    }
}
