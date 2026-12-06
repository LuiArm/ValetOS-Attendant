import SwiftUI
import CoreImage.CIFilterBuiltins

/// A-07 Ticket confirmation
struct TicketConfirmationView: View {
    @Environment(SessionStore.self) private var store
    @Environment(Router.self) private var router
    @State private var copied = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                VStack(spacing: 10) {
                    Image(systemName: "checkmark")
                        .font(.title.weight(.bold))
                        .foregroundStyle(Tone.green.fg)
                        .frame(width: 56, height: 56)
                        .background(Tone.green.bg, in: Circle())
                        .accessibilityHidden(true)
                    Text("Ticket issued").font(.title2.weight(.bold)).foregroundStyle(Color.brandNavy)
                    Text("\(store.vehicle.title) · \(store.vehicle.plateLine)")
                        .font(.subheadline)
                        .foregroundStyle(Color.inkSecondary)
                }
                .padding(.top, 8)

                VStack(spacing: 14) {
                    Text("Ticket number").font(.footnote.weight(.semibold)).foregroundStyle(Color.inkSecondary)
                    Text(store.ticketNumber)
                        .font(.title.weight(.bold))
                        .foregroundStyle(Color.brandNavy)
                    QRCodeView(
                        payload: store.ticketUrl ?? "valetos://ticket/\(store.ticketNumber)",
                        name: store.ticketNumber
                    )
                        .frame(width: 168, height: 168)
                    Text("Show this code or read the ticket number to the customer.")
                        .font(.footnote)
                        .foregroundStyle(Color.inkSecondary)
                        .multilineTextAlignment(.center)

                    // Live mode only. Handy when the customer's phone can't scan (and in the simulator,
                    // which has no camera): copy the link, then paste it into the Customer app.
                    if let url = store.ticketUrl {
                        HStack(spacing: 10) {
                            Button {
                                UIPasteboard.general.string = url
                                copied = true
                            } label: {
                                Label(copied ? "Copied" : "Copy ticket link", systemImage: copied ? "checkmark" : "doc.on.doc")
                            }
                            .buttonStyle(SecondaryButtonStyle())
                            ShareLink(item: url) {
                                Label("Share", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(SecondaryButtonStyle())
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .card(padding: 20)

                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "checkmark")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Tone.green.fg)
                        .frame(width: 32, height: 32)
                        .background(Tone.green.bg, in: Circle())
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("SMS ticket link sent").font(.subheadline.weight(.semibold))
                        Text("Delivered to \(store.customer.phone). The ticket stays valid even if the text doesn't arrive.")
                            .font(.footnote)
                            .foregroundStyle(Color.inkSecondary)
                    }
                    Spacer(minLength: 0)
                }
                .card()
            }
            .padding(20)
        }
        .background(Color.appBackground)
        .navigationBarBackButtonHidden(true)
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                Button("Assign parking label") { router.push(.parking) }
                    .buttonStyle(PrimaryButtonStyle())
                Button("Park later") { router.popToRoot() }
                    .buttonStyle(SecondaryButtonStyle())
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .background(Color.white.ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) { Divider() }
        }
    }
}

/// Renders a QR code with CoreImage. In live mode the payload is the customer's real ticket link
/// (secure and revocable, spec principle 6). Offline demo mode uses a placeholder.
struct QRCodeView: View {
    let payload: String
    let name: String

    var body: some View {
        if let image = makeImage() {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .accessibilityLabel("QR code for ticket \(name)")
        }
    }

    private func makeImage() -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(payload.utf8)
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)) else {
            return nil
        }
        let context = CIContext()
        guard let cgImage = context.createCGImage(output, from: output.extent) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}
