import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
#if canImport(UserNotifications)
import UserNotifications
#endif
#if canImport(BackgroundTasks)
import BackgroundTasks
#endif

#if canImport(UIKit)
public final class ErmayAppDelegate: NSObject, UIApplicationDelegate {
    public static let backgroundRefreshTaskIdentifier = "com.ermay.muhasebe.refresh"

    public func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        #if canImport(UserNotifications)
        UNUserNotificationCenter.current().delegate = self
        #endif

        #if canImport(BackgroundTasks)
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: Self.backgroundRefreshTaskIdentifier,
            using: nil
        ) { [weak self] task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            self?.handleAppRefresh(task: refreshTask)
        }
        #endif

        return true
    }

    #if canImport(BackgroundTasks)
    public static func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: backgroundRefreshTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            print("[ErmayAppDelegate] BGTask submit error: \(error)")
        }
    }

    private func handleAppRefresh(task: BGAppRefreshTask) {
        Self.scheduleBackgroundRefresh()

        let operation = Task {
            let configured = await MainActor.run {
                SupabaseService.shared.isConfigured && AuthService.shared.isAuthenticated
            }
            guard configured else {
                task.setTaskCompleted(success: true)
                return
            }
            await DataStore.shared.loadAll(force: true)
            await NotificationManager.shared.syncLockScreenNotifications(forceRefreshData: true)
            task.setTaskCompleted(success: !Task.isCancelled)
        }

        task.expirationHandler = {
            operation.cancel()
        }
    }
    #endif
}

#if canImport(UserNotifications)
extension ErmayAppDelegate: UNUserNotificationCenterDelegate {
    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list, .sound, .badge])
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo
        Task { @MainActor in
            NotificationRouter.shared.handleNotificationUserInfo(userInfo)
            completionHandler()
        }
    }
}
#endif
#endif

@main
public struct ErmayApp: App {
    #if canImport(UIKit)
    @UIApplicationDelegateAdaptor(ErmayAppDelegate.self) private var appDelegate
    #endif
    @Environment(\.scenePhase) private var scenePhase

    public init() {}

    public var body: some Scene {
        WindowGroup {
            RootView()
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .background {
                BiometricLockService.shared.lockIfNeeded()
                #if canImport(UIKit) && canImport(BackgroundTasks)
                ErmayAppDelegate.scheduleBackgroundRefresh()
                #endif
            }
        }
    }
}
