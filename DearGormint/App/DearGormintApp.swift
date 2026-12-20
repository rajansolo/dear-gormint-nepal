import SwiftUI

@main
struct DearGormintApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

struct RootView: View {
    @StateObject private var store: RideStore
    @StateObject private var session: RideSessionController

    init() {
        let store = RideStore()
        _store = StateObject(wrappedValue: store)
        _session = StateObject(wrappedValue: RideSessionController(store: store))
    }

    var body: some View {
        TabView {
            HomeView(store: store, session: session)
                .tabItem { Label("Home", systemImage: "house") }
            HotspotsView(store: store)
                .tabItem { Label("Hotspots", systemImage: "mappin.and.ellipse") }
            HistoryView(store: store)
                .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }
        }
        .tint(.receiptInk)
        .font(.plex(.body))
        .preferredColorScheme(.light)
        .fullScreenCover(isPresented: recorderPresentation) {
            RecordingView(session: session)
                .interactiveDismissDisabled()
        }
        .alert("Dear Gormint", isPresented: errorPresentation) {
            Button("OK") {
                session.clearError()
            }
        } message: {
            Text(session.errorMessage ?? "Unknown error")
        }
    }

    private var recorderPresentation: Binding<Bool> {
        Binding(
            get: { session.isPresentingRecorder },
            set: { _ in }
        )
    }

    private var errorPresentation: Binding<Bool> {
        Binding(
            get: { session.errorMessage != nil },
            set: { isPresented in
                if !isPresented {
                    session.clearError()
                }
            }
        )
    }
}
