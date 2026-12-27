//
//  SwiftChatApp.swift
//  SwiftChat
//
//  Created on 03/25/26.
//  Copyright © 2026 Sacha Servan-Schreiber. All rights reserved.
//

import SwiftUI
import UserNotifications

@main
struct SwiftChatApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        MainActor.assumeIsolated {
            UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
            // Ask for camera and mic up front, then keep audio alive in background.
            PermissionPrimer.requestEssentialsIfNeeded()
            // Lets Makima send the answer when it finishes with the app closed.
            NotificationService.requestAuthorization()
            ResponseWatcher.shared.reconnect()
            Inbox.shared.start()
            NotificationService.removeLegacyAgendaReminders()
            // A call that crashed can leave its notification behind.
            Task { await CallControls.endActivities() }
            BackgroundAudioController.shared.refresh()
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
