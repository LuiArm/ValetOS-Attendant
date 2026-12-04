import SwiftUI

/// A-04 Vehicle check-in form + A-05 Condition photos
struct CheckInView: View {
    @Environment(SessionStore.self) private var store
    @Environment(Router.self) private var router

    @State private var name = "Alex Customer"
    @State private var phone = "(555) 555-0123"
    @State private var plate = "ABC123"
    @State private var region = "NH"
    @State private var make = "Honda"
    @State private var model = "Accord"
    @State private var color = "Black"
    @State private var notes = "Customer reports existing scratch on rear bumper"
    @State private var captured: Set<PhotoAngle> = [.front, .rear]
    @State private var runner = ActionRunner()

    enum PhotoAngle: String, CaseIterable, Identifiable {
        case front = "Front"
        case rear = "Rear"
        case driver = "Driver side"
        case passenger = "Passenger side"

        var id: String { rawValue }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                customerSection
                vehicleSection
                photoSection
                notesSection
            }
            .padding(20)
        }
        .background(Color.appBackground)
        .navigationTitle("Check in vehicle")
        .navigationBarTitleDisplayMode(.inline)
        .errorAlert(runner)
        .safeAreaInset(edge: .bottom) {
            Button {
                save()
            } label: {
                if runner.isWorking {
                    ProgressView().tint(.white)
                } else {
                    Text("Save and issue ticket")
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

    // MARK: Sections

    private var customerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("Customer")
            LabeledField(title: "Name", text: $name)
            LabeledField(title: "Mobile phone", text: $phone, keyboard: .phonePad, capitalization: .never)
        }
    }

    private var vehicleSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("Vehicle")
            HStack(spacing: 12) {
                LabeledField(title: "Plate", text: $plate, capitalization: .characters)
                LabeledField(title: "Region", text: $region, capitalization: .characters)
                    .frame(width: 96)
            }
            HStack(spacing: 12) {
                LabeledField(title: "Make", text: $make)
                LabeledField(title: "Model", text: $model)
            }
            LabeledField(title: "Color", text: $color)
        }
    }

    private var photoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionTitle("Condition photos")
                Spacer()
                Text("\(captured.count) of \(PhotoAngle.allCases.count) taken")
                    .font(.footnote)
                    .foregroundStyle(Color.inkSecondary)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                ForEach(PhotoAngle.allCases) { angle in
                    photoTile(angle)
                }
            }
        }
    }

    private func photoTile(_ angle: PhotoAngle) -> some View {
        let isCaptured = captured.contains(angle)
        return Button {
            // Prototype: tapping toggles a captured state. Replace with camera capture later.
            if isCaptured { captured.remove(angle) } else { captured.insert(angle) }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: isCaptured ? "checkmark" : "camera")
                    .font(.title3.weight(.semibold))
                Text(isCaptured ? "\(angle.rawValue) captured" : angle.rawValue)
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(isCaptured ? Color(hex: 0x0B5F56) : Color.brandNavy)
            .frame(maxWidth: .infinity, minHeight: 92)
            .background(isCaptured ? Color.tealTint : Color.white, in: RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(
                        isCaptured ? Color.brandTeal : Color.inkSecondary,
                        style: StrokeStyle(lineWidth: 1.5, dash: isCaptured ? [] : [6])
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isCaptured ? "\(angle.rawValue) photo captured. Tap to retake." : "Capture \(angle.rawValue) photo")
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("Damage notes")
            TextEditor(text: $notes)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(minHeight: 96)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.fieldBorder))
                .accessibilityLabel("Damage notes")
        }
    }

    // MARK: Actions

    /// Live mode: POST /sessions. The ticket exists as soon as the server answers, whether or not
    /// the SMS reaches the customer (the confirmation screen always offers the QR code).
    private func save() {
        Task {
            await runner.run {
                try await store.checkIn(
                    customer: Customer(name: name, phone: phone),
                    vehicle: Vehicle(plate: plate, region: region, make: make, model: model, color: color),
                    notes: notes
                )
                router.push(.confirmation)
            }
        }
    }
}
