import AppKit
import SwiftUI
import PokerCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            NSApplication.shared.windows.first?.makeKeyAndOrderFront(nil)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct PokerTrainerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var viewModel = TableViewModel()

    var body: some Scene {
        WindowGroup("Poker Trainer VN — $5/$10 (1,000$ = 20k)") {
            MainWindowView(vm: viewModel)
                .frame(minWidth: 1220, minHeight: 760)
        }
        .defaultSize(width: 1460, height: 900)
        .commands {
            CommandMenu("Bàn Poker") {
                Button("Chia ván mới") {
                    viewModel.startNewHand()
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("Rebuy +$1,000 (+20k VND)") {
                    viewModel.rebuyHero()
                }
                .keyboardShortcut("r", modifiers: .command)

                Divider()

                Button("Đổi chế độ AI Hướng dẫn / Thi đấu") {
                    var updated = viewModel.config
                    updated.coachMode = (updated.coachMode == .guidedLive) ? .examMode : .guidedLive
                    viewModel.applyUpdatedConfig(updated)
                }
                .keyboardShortcut("g", modifiers: .command)

                Button("Cài đặt...") {
                    viewModel.showSettingsSheet = true
                }
                .keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}
