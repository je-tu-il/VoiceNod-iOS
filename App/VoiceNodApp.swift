import SwiftUI

@main
struct VoiceNodApp: App {
    @StateObject private var model = AppModel.shared

    init() { AppModel.shared.link.configure() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(model.link)
                .onOpenURL { model.handle($0) }
        }
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        TabView(selection: $model.tab) {
            DictateView().tabItem { Label("Dicter", systemImage: "mic") }.tag(AppModel.Tab.dictate)
            NotesView().tabItem { Label("Notes", systemImage: "list.bullet") }.tag(AppModel.Tab.notes)
            ChessView(bridge: model.chess).ignoresSafeArea(edges: .horizontal)
                .tabItem { Label("Échecs", systemImage: "checkerboard.rectangle") }.tag(AppModel.Tab.chess)
            GlassesView().tabItem { Label("Lunettes", systemImage: "eyeglasses") }.tag(AppModel.Tab.glasses)
            SettingsView().tabItem { Label("Réglages", systemImage: "gearshape") }.tag(AppModel.Tab.settings)
        }
        .sheet(item: $model.share) { ShareSheet(items: $0.items) }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ v: UIActivityViewController, context: Context) {}
}
