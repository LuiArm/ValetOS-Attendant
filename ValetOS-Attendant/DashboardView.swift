import SwiftUI

/// A-03 Operations dashboard
struct DashboardView: View {
    @Environment(SessionStore.self) private var store
    @State private var query = ""
    @State private var showServer = false

    private var isAwaitingParking: Bool {
        store.status == .awaitingParking || store.status == .checkedIn
    }

    private var activeCount: Int { 41 + (store.hasActiveSession ? 1 : 0) }
    private var awaitingCount: Int { 1 + (isAwaitingParking ? 1 : 0) }
    private var retrievalCount: Int { 2 + (store.status == .retrievalRequested ? 1 : 0) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                connectionChip

                NavigationLink(value: Route.checkIn) {
                    Label("Check In Vehicle", systemImage: "plus")
                }
                .buttonStyle(PrimaryButtonStyle())

                searchField
                statTiles

                if store.status == .completed {
                    completedBanner
                }

                awaitingSection
                retrievalSection
            }
            .padding(20)
        }
        .background(Color.appBackground)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showServer) {
            ServerSettingsView()
        }
    }

    // MARK: Sections

    private var header: some View {
        HStack {
            Menu {
                Button("Elm Street Garage") {}
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "mappin.and.ellipse").foregroundStyle(Color.brandTeal)
                    Text("Elm Street Garage").fontWeight(.semibold)
                    Image(systemName: "chevron.down").font(.caption)
                }
                .foregroundStyle(Color.brandNavy)
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.fieldBorder))
            }
            .accessibilityLabel("Change location. Current location Elm Street Garage")

            Spacer()

            Text("JR")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Color.brandNavy, in: Circle())
                .accessibilityLabel("Signed in as Jordan R.")
        }
    }

    /// Tap to open Server settings. Green means check-in, parking and the queue use the real API.
    private var connectionChip: some View {
        Button {
            showServer = true
        } label: {
            HStack(spacing: 8) {
                StatusChip(
                    store.isLive
                        ? ChipSpec(text: "Live server", icon: "antenna.radiowaves.left.and.right", tone: .green)
                        : ChipSpec(text: "Offline demo", icon: "wifi.slash", tone: .gray)
                )
                Text("Server settings")
                    .font(.footnote)
                    .foregroundStyle(Color.inkSecondary)
                Spacer()
            }
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(store.isLive ? "Connected to live server. Open server settings." : "Offline demo mode. Open server settings.")
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.inkSecondary)
            TextField("Search ticket or plate", text: $query)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 52)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.fieldBorder))
    }

    private var statTiles: some View {
        HStack(spacing: 10) {
            statTile(value: activeCount, label: "Active vehicles")
            statTile(value: awaitingCount, label: "Awaiting parking")
            statTile(value: retrievalCount, label: "Retrievals")
        }
    }

    private func statTile(value: Int, label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(value)")
                .font(.title.weight(.bold))
                .foregroundStyle(Color.brandNavy)
            Text(label)
                .font(.caption)
                .foregroundStyle(Color.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 12)
        .accessibilityElement(children: .combine)
    }

    private var completedBanner: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Handoff complete for \(store.vehicle.title)", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Tone.green.fg)
            Button("Reset demo") { store.reset() }
                .buttonStyle(SecondaryButtonStyle())
        }
        .card()
    }

    private var awaitingSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Awaiting parking")
            if isAwaitingParking {
                NavigationLink(value: Route.parking) {
                    VehicleRow(
                        title: store.vehicle.title,
                        subtitle: "\(store.ticketNumber) · \(store.vehicle.plateLine)",
                        chip: ChipSpec(text: "Just now", icon: "clock", tone: .amber)
                    )
                }
                .buttonStyle(.plain)
            }
            VehicleRow(
                title: "Silver Subaru Outback",
                subtitle: "V-2026-001233 · NH XYZ789",
                chip: ChipSpec(text: "6 min", icon: "clock", tone: .amber)
            )
        }
    }

    private var retrievalSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Retrieval requests")
            if store.status == .retrievalRequested {
                NavigationLink(value: Route.queue) {
                    VehicleRow(
                        title: store.vehicle.title,
                        subtitle: "\(store.label ?? "—") · requested just now",
                        chip: ChipSpec(text: "Waiting", icon: "arrow.down.to.line", tone: .blue)
                    )
                }
                .buttonStyle(.plain)
            }
            NavigationLink(value: Route.queue) {
                VehicleRow(
                    title: "Blue Toyota RAV4",
                    subtitle: "Level-2-08 · requested 4 min ago",
                    chip: ChipSpec(text: "Waiting", icon: "arrow.down.to.line", tone: .blue)
                )
            }
            .buttonStyle(.plain)
            NavigationLink(value: Route.queue) {
                VehicleRow(
                    title: "Gray Ford F-150",
                    subtitle: "A-04 · claimed by Sam R.",
                    chip: ChipSpec(text: "Claimed", icon: "checkmark", tone: .gray)
                )
            }
            .buttonStyle(.plain)
        }
    }
}
