import SwiftUI

struct RootTabView: View {
    private enum Tab: Hashable { case reports, home, settings }
    @State private var selection: Tab = .home

    var body: some View {
        TabView(selection: $selection) {
            // Links: Reports
            NavigationStack { ReportsView() }
                .tabItem { Label("Reports", systemImage: "doc.text.fill") }
                .tag(Tab.reports)

            // Mitte: Home
            NavigationStack { HomeView() }
                .tabItem { Label("Home", systemImage: "house.fill") }
                .tag(Tab.home)

            // Rechts: Settings
            NavigationStack { SettingsView() }
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(Tab.settings)
        }
        .tint(Color(hex: "3B82F6"))
        .toolbarBackground(Color(hex: "121A23"), for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }
}

struct RootTabView_Previews: PreviewProvider {
    static var previews: some View {
        RootTabView()
            .environmentObject(DataStore())
    }
}
