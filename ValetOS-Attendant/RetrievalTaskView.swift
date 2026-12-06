import SwiftUI

/// A-11 Retrieval task details + A-12 Ready for pickup
struct RetrievalTaskView: View {
    @Environment(SessionStore.self) private var store
    @Environment(Router.self) private var router
    @State private var runner = ActionRunner()

    private var chip: ChipSpec {
        if store.status == .retrievalRequested {
            return ChipSpec(text: "Accepted by you", icon: "checkmark", tone: .blue)
        }
        return store.status.chip
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                labelCard

                VStack(spacing: 0) {
                    InfoRow(label: "Vehicle", value: store.vehicle.title)
                    Divider()
                    InfoRow(label: "Plate", value: store.vehicle.plateLine)
                    Divider()
                    InfoRow(label: "Ticket", value: store.ticketNumber)
                    Divider()
                    InfoRow(label: "Customer", value: store.customer.name)
                }
                .padding(.horizontal, 16)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.hairline))

                if !store.notes.isEmpty {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "exclamationmark.triangle")
                            .foregroundStyle(Tone.amber.fg)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Check-in note").font(.subheadline.weight(.semibold))
                            Text(store.notes).font(.subheadline)
                        }
                        .foregroundStyle(Color(hex: 0x5C3300))
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .background(Color(hex: 0xFFF8E8), in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(hex: 0xF0D9A5)))
                }

                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle("Activity")
                    ForEach(store.activity.suffix(5)) { entry in
                        HStack {
                            Text(entry.text)
                            Spacer()
                            Text(entry.date, style: .time).foregroundStyle(Color.inkSecondary)
                        }
                        .font(.subheadline)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(padding: 16)
            }
            .padding(20)
        }
        .background(Color.appBackground)
        .navigationTitle("Retrieval task")
        .navigationBarTitleDisplayMode(.inline)
        .errorAlert(runner)
        .safeAreaInset(edge: .bottom) {
            actionButton
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 8)
                .background(Color.white.ignoresSafeArea(edges: .bottom))
                .overlay(alignment: .top) { Divider() }
        }
    }

    private var labelCard: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Parking label")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color(hex: 0xB8C4D8))
                Text(store.label ?? "—")
                    .font(.system(size: 44, weight: .bold))
                    .foregroundStyle(.white)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 8) {
                StatusChip(chip)
                Text("Elm Street Garage")
                    .font(.footnote)
                    .foregroundStyle(Color(hex: 0xD5DDEA))
            }
        }
        .padding(20)
        .background(Color.brandNavy, in: RoundedRectangle(cornerRadius: 18))
    }

    @ViewBuilder
    private var actionButton: some View {
        switch store.status {
        case .retrievalRequested:
            Button {
                Task { await runner.run { try await store.markRetrieving() } }
            } label: {
                if runner.isWorking { ProgressView().tint(.white) } else { Text("Mark retrieving") }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(runner.isWorking)
        case .retrieving:
            Button {
                Task { await runner.run { try await store.markReady() } }
            } label: {
                if runner.isWorking { ProgressView().tint(.white) } else { Text("Mark ready for pickup") }
            }
            .buttonStyle(PrimaryButtonStyle(fill: .brandTeal))
            .disabled(runner.isWorking)
        case .readyForPickup:
            Button("Continue to handoff") { router.push(.handoff) }
                .buttonStyle(PrimaryButtonStyle())
        default:
            Button("No active retrieval") {}
                .buttonStyle(PrimaryButtonStyle())
                .disabled(true)
        }
    }
}
