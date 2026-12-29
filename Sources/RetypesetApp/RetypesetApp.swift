// Copyright (c) 2026 Aulenor LLC. All rights reserved.

import SwiftUI

@main
struct RetypesetApp: App {
    @State private var state = RetypesetState()

    var body: some Scene {
        WindowGroup("Retypeset") {
            MainStudioView(state: state)
                .frame(minWidth: 880, minHeight: 580)
                .tint(Color(red: 0.06, green: 0.46, blue: 0.43))
        }
        .defaultSize(width: 1220, height: 780)
    }
}
