import SwiftUI

/// A-06 Parking label assignment
struct ParkingLabelView: View {
    @Environment(SessionStore.self) private var store
    @Environment(Router.self) private var router
    @State private var selected = "A-11"
    @State private var runner = ActionRunner()

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    private var openCount: Int {
        store.allLabels.filter { !store.takenLabels.contains($0) }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VehicleRow(
                    title: store.vehicle.title,
                    subtitle: "\(store.ticketNumber) · \(store.vehicle.plateLine)",
                    chip: store.status.chip
                )

                HStack {
                    SectionTitle("Elm Street Garage · Level 1")
                    Spacer()
                    Text("\(openCount) open")
                        .font(.footnote)
                        .foregroundStyle(Color.inkSecondary)
                }

                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(store.allLabels, id: \.self) { name in
                        labelButton(name)
                    }
                }

                Text("Labels in use are disabled, so one label can only hold one vehicle.")
                    .font(.footnote)
                    .foregroundStyle(Color.inkSecondary)
            }
            .padding(20)
        }
        .background(Color.appBackground)
        .navigationTitle("Assign parking label")
        .navigationBarTitleDisplayMode(.inline)
        .errorAlert(runner)
        .safeAreaInset(edge: .bottom) {
            Button {
                Task {
                    await runner.run {
                        // Live mode: POST /sessions/:id/parking-assignment. A label that is already
                        // occupied comes back as a 409 and shows in the alert; stay here to pick another.
                        try await store.park(label: selected)
                        router.popToRoot()
                    }
                }
            } label: {
                if runner.isWorking {
                    ProgressView().tint(.white)
                } else {
                    Text("Confirm parked in \(selected)")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(runner.isWorking)
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .background(Color.white.ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) { Divider() }
        }
    }

    private func labelButton(_ name: String) -> some View {
        let isTaken = store.takenLabels.contains(name)
        let isSelected = selected == name
        let subtitle = isTaken ? "In use" : (isSelected ? "Selected" : "Open")

        return Button {
            selected = name
        } label: {
            VStack(spacing: 2) {
                Text(name).font(.headline)
                Text(subtitle).font(.caption.weight(.semibold))
            }
            .foregroundStyle(
                isTaken ? Color.inkSecondary : (isSelected ? Color(hex: 0x0B5F56) : Color.brandNavy)
            )
            .frame(maxWidth: .infinity, minHeight: 68)
            .background(
                isTaken ? Color(hex: 0xE8ECF2) : (isSelected ? Color.tealTint : Color.white),
                in: RoundedRectangle(cornerRadius: 14)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(isSelected ? Color.brandTeal : Color.fieldBorder, lineWidth: isSelected ? 2.5 : 1.5)
                    .opacity(isTaken ? 0 : 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isTaken)
        .accessibilityLabel("Label \(name), \(subtitle)")
    }
}
