import SwiftUI

@main
struct VoiceNodApp: App {
    @StateObject private var model = AppModel.shared
    @StateObject private var store = VoiceNodStore()

    init() { AppModel.shared.link.configure() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(model.link)
                .environmentObject(store)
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
            HandsFreeView().tabItem { Label("Mains libres", systemImage: "headphones") }.tag(AppModel.Tab.sensors)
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
