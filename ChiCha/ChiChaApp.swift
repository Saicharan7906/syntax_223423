//
//  ChiChaApp.swift
//  ChiCha
//
//  Created by Shanmukh Ram on 29/11/25.
//

import SwiftUI

@main
struct ChiChaApp: App {
    let persistenceController = PersistenceController.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
    }
}
