import SwiftUI

/// A-10 Retrieval queue
///
/// Live mode reads the real queue (GET /retrieval-requests) and accepts with the atomic endpoint.
/// Offline demo mode keeps the original local sample cards.
struct QueueView: View {
    @Environment(SessionStore.self) private var store
    @Environment(Router.self) private var router
    @State private var runner = ActionRunner()
    @State private var showConflict = false

    private var hasLiveRequest: Bool {
        let live: [OperationalStatus] = [.retrievalRequested, .retrieving, .readyForPickup]
        return live.contains(store.status)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Oldest requests first. Only one attendant can accept each request.")
                    .font(.subheadline)
                    .foregroundStyle(Color.inkSecondary)

                if store.isLive {
                    liveContent
                } else {
                    offlineContent
                }

                demoControl
            }
            .padding(20)
        }
        .background(Color.appBackground)
        .navigationTitle("Retrieval queue")
        .errorAlert(runner)
        .refreshable {
            await runner.run { try await store.refreshQueue() }
        }
        .task {
            // Load once (showing any error), then keep the queue fresh while this screen is open.
            // SwiftUI cancels this task when the screen goes away, which ends the loop.
            await runner.run { try await store.refreshQueue() }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4))
                if Task.isCancelled { break }
                try? await store.refreshQueue()
            }
        }
        .alert("Already accepted", isPresented: $showConflict) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Sam R. accepted this request first. Only one attendant can accept each request.")
        }
    }

    // MARK: Live (server)

    @ViewBuilder
    private var liveContent: some View {
        if store.serverQueue.isEmpty {
            Text("No open retrieval requests. Pull down to refresh.")
                .font(.footnote)
                .foregroundStyle(Color.inkSecondary)
        }
        ForEach(store.serverQueue) { request in
            liveCard(request)
        }
    }

    private func liveCard(_ request: RetrievalRequestDTO) -> some View {
        let isPending = request.status == "PENDING"
        let isMine = request.sessionId == store.sessionId && store.retrievalAccepted
        let chip: ChipSpec = isPending
            ? ChipSpec(text: "Waiting", icon: "arrow.down.to.line", tone: .blue)
            : (isMine
                ? ChipSpec(text: "Accepted by you", icon: "checkmark", tone: .blue)
                : ChipSpec(text: "Claimed", icon: "checkmark", tone: .gray))

        return requestCard(
            title: request.vehicleTitle,
            subtitle: "\(request.ticketNumber) · \(request.session.vehicle.plateRegion ?? "") \(request.session.vehicle.plate)",
            label: request.labelName,
            chip: chip
        ) {
            if isPending {
                Button {
                    Task {
                        await runner.run {
                            try await store.accept(request)
                            router.push(.task)
                        }
                    }
                } label: {
                    if runner.isWorking { ProgressView().tint(.white) } else { Text("Accept") }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(runner.isWorking)
                .frame(width: 140)
            } else if isMine {
                Button("Open task") { router.push(.task) }
                    .buttonStyle(PrimaryButtonStyle())
                    .frame(width: 140)
            }
        }
    }

    // MARK: Offline demo (local sample data)

    @ViewBuilder
    private var offlineContent: some View {
        requestCard(
            title: "Blue Toyota RAV4",
            subtitle: "V-2026-001176 · requested 4 min ago",
            label: "Level-2-08",
            chip: ChipSpec(text: "Waiting", icon: "arrow.down.to.line", tone: .blue)
        ) {
            // A competing request: shows the atomic-accept rule (the server answers 409 CONFLICT).
            Button("Accept") { showConflict = true }
                .buttonStyle(PrimaryButtonStyle())
                .frame(width: 140)
        }

        if hasLiveRequest {
            requestCard(
                title: store.vehicle.title,
                subtitle: "\(store.ticketNumber) · requested just now",
                label: store.label ?? "—",
                chip: store.retrievalAccepted
                    ? ChipSpec(text: "Accepted by you", icon: "checkmark", tone: .blue)
                    : ChipSpec(text: "Waiting", icon: "arrow.down.to.line", tone: .blue)
            ) {
                if store.retrievalAccepted {
                    Button("Open task") { router.push(.task) }
                        .buttonStyle(PrimaryButtonStyle())
                        .frame(width: 140)
                } else {
                    Button("Accept") {
                        store.acceptRetrieval()
                        router.push(.task)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .frame(width: 140)
                }
            }
        }

        claimedCard
    }

    private var claimedCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Gray Ford F-150")
                        .font(.headline)
                        .foregroundStyle(Color(hex: 0x3E4C63))
                    Text("V-2026-001187 · requested 6 min ago")
                        .font(.footnote)
                        .foregroundStyle(Color.inkSecondary)
                }
                Spacer()
                StatusChip(ChipSpec(text: "Claimed", icon: "checkmark", tone: .gray))
            }
            Text("Accepted by Sam R. · Label A-04")
                .font(.subheadline)
                .foregroundStyle(Color(hex: 0x3E4C63))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(hex: 0xEEF1F6), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.hairline))
    }

    // MARK: Demo control

    /// Fallback for testing without a second device. With the Customer app connected, customers
    /// request their own vehicle and it arrives here through the queue, so this stays out of the way.
    @ViewBuilder
    private var demoControl: some View {
        if store.status == .parked {
            VStack(alignment: .leading, spacing: 10) {
                Text(store.isLive ? "No Customer app running?" : "Demo only")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.inkSecondary)
                Text(store.isLive
                     ? "Customers request their car from the Customer app (scan the ticket QR). To test without it, simulate that request for \(store.vehicle.title)."
                     : "In the real app, this request comes from the customer's phone. Simulate one for \(store.vehicle.title).")
                    .font(.footnote)
                    .foregroundStyle(Color.inkSecondary)
                Button("Simulate customer request") {
                    Task { await runner.run { try await store.simulateCustomerRequest() } }
                }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(runner.isWorking)
            }
        } else if !hasLiveRequest && !store.isLive {
            Text("Check in and park a vehicle to try accepting a request.")
                .font(.footnote)
                .foregroundStyle(Color.inkSecondary)
        }
    }

    // MARK: Shared card

    private func requestCard<Action: View>(
        title: String,
        subtitle: String,
        label: String,
        chip: ChipSpec,
        @ViewBuilder action: () -> Action
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).foregroundStyle(Color.brandNavy)
                    Text(subtitle).font(.footnote).foregroundStyle(Color.inkSecondary)
                }
                Spacer(minLength: 8)
                StatusChip(chip)
            }
            HStack {
                HStack(spacing: 4) {
                    Text("Label").foregroundStyle(Color.inkSecondary)
                    Text(label).fontWeight(.bold).foregroundStyle(Color.brandNavy)
                }
                .font(.subheadline)
                Spacer()
                action()
            }
        }
        .padding(16)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.hairline))
    }
}
