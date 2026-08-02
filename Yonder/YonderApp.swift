//
//  YonderApp.swift
//  Yonder — Provenance
//
//  Created by Muhamad Azis on 08/01/26.
//

import SwiftUI

@main
struct YonderApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(model)
        }
    }
}
