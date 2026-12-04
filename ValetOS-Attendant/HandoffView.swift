import SwiftUI

/// A-13 Payment recording + A-14 Handoff confirmation
struct HandoffView: View {
    @Environment(SessionStore.self) private var store
    @Environment(Router.self) private var router
    @State private var verification: Verification?

    enum Verification: String, CaseIterable, Identifiable {
        case qr = "Scanned ticket QR code"
        case number = "Ticket number matches"
        case photoID = "Photo ID checked"

        var id: String { rawValue }
    }

    private var paymentSatisfied: Bool {
        store.payment == .paid || !store.requirePaymentBeforeHandoff
    }

    private var canConfirm: Bool {
        verification != nil && paymentSatisfied
    }

    private var blockedReason: String {
        switch (verification == nil, paymentSatisfied) {
        case (true, false): return "Verify the customer and record payment first."
        case (true, true): return "Verify the customer first."
        case (false, false): return "Record payment first."
        case (false, true): return ""
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VehicleRow(
                    title: store.vehicle.title,
                    subtitle: "\(store.ticketNumber) · \(store.vehicle.plateLine)",
                    chip: store.status.chip
                )
                verifySection
                paymentSection
            }
            .padding(20)
        }
        .background(Color.appBackground)
        .navigationTitle("Handoff")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Button("Confirm handoff") {
                    store.completeHandoff()
                    router.popToRoot()
                }
                .buttonStyle(PrimaryButtonStyle(fill: .brandTeal))
                .disabled(!canConfirm)

                if !canConfirm {
                    Text(blockedReason)
                        .font(.footnote)
                        .foregroundStyle(Color.inkSecondary)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .background(Color.white.ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) { Divider() }
        }
    }

    // MARK: Sections

    private var verifySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle("1. Verify the customer")
            ForEach(Verification.allCases) { option in
                verifyRow(option)
            }
        }
    }

    private func verifyRow(_ option: Verification) -> some View {
        let isSelected = verification == option
        return Button {
            verification = option
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.brandTeal : Color.inkSecondary)
                Text(option.rawValue)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isSelected ? Color(hex: 0x0B5F56) : Color.brandNavy)
                Spacer()
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 56)
            .background(isSelected ? Color.tealTint : Color.white, in: RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(isSelected ? Color.brandTeal : Color.fieldBorder, lineWidth: isSelected ? 2 : 1.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var paymentSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle("2. Payment")

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Amount due").font(.footnote).foregroundStyle(Color.inkSecondary)
                    Text(store.amountDue).font(.title2.weight(.bold)).foregroundStyle(Color.brandNavy)
                }
                Spacer()
                StatusChip(store.payment.chip)
            }
            .card(padding: 16)

            if store.payment == .unpaid {
                HStack(spacing: 10) {
                    Button("Record cash") { store.recordPayment(.cash) }
                        .buttonStyle(SecondaryButtonStyle())
                    Button("Record card terminal") { store.recordPayment(.cardTerminal) }
                        .buttonStyle(SecondaryButtonStyle())
                }
                if store.requirePaymentBeforeHandoff {
                    Text("This location requires payment before handoff.")
                        .font(.footnote)
                        .foregroundStyle(Color.inkSecondary)
                }
            } else if let method = store.paymentMethod {
                Text("\(store.amountDue) recorded as \(method.rawValue) by Jordan R.")
                    .font(.subheadline)
                    .foregroundStyle(Tone.green.fg)
            }
        }
    }
}
