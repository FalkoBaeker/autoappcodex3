//
//  AutoAppApp.swift
//  AutoApp
//
//  Created by Falko Baeker on 15.09.25.
//

import SwiftUI

@main
struct AutoAppApp: App {
    @StateObject private var store = DataStore()
    
    init() {
        Self.setupAppearance()
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(store)
        }
    }
    
    private static func setupAppearance() {
        let bg = UIColor(Color(hex: "121A23"))
        let unselected = UIColor(white: 0.85, alpha: 0.9)
        let selected = UIColor(Color(hex: "3B82F6"))

        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = bg

        // Stacked (iPhone), Inline & Compact Inline (iPad)
        [appearance.stackedLayoutAppearance,
         appearance.inlineLayoutAppearance,
         appearance.compactInlineLayoutAppearance].forEach { layout in
            layout.normal.iconColor = unselected
            layout.normal.titleTextAttributes = [.foregroundColor: unselected]
            layout.selected.iconColor = selected
            layout.selected.titleTextAttributes = [.foregroundColor: selected]
        }

        let tabBar = UITabBar.appearance()
        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance
        tabBar.unselectedItemTintColor = unselected
        tabBar.tintColor = selected
    }
}
