// Copyright (c) 2026 Aulenor LLC. All rights reserved.

import SwiftUI

@main
struct RetypesetMobileApp: App {
    @State private var state = MobileRetypesetState()

    private let brandAccent = Color(red: 0.06, green: 0.46, blue: 0.43)

    var body: some Scene {
        WindowGroup {
            MobileStudioView(state: state)
                .tint(brandAccent)
                .onOpenURL { url in
                    state.openPDF(from: url)
                }
        }
    }
}
