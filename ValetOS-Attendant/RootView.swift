import SwiftUI

struct RootView: View {
    @State private var store = SessionStore()
    @State private var router = Router()

    var body: some View {
        NavigationStack(path: $router.path) {
            DashboardView()
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .checkIn: CheckInView()
                    case .confirmation: TicketConfirmationView()
                    case .parking: ParkingLabelView()
                    case .queue: QueueView()
                    case .task: RetrievalTaskView()
                    case .handoff: HandoffView()
                    }
                }
        }
        .tint(Color.brandTeal)
        .environment(store)
        .environment(router)
    }
}
