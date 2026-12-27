import SwiftUI

public struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var supabaseService = SupabaseService.shared
    @ObservedObject var authService = AuthService.shared
    @ObservedObject var lockService = BiometricLockService.shared
    @ObservedObject var updateService = AppUpdateService.shared
    @ObservedObject var notificationRouter = NotificationRouter.shared
    @AppStorage("ui_scale_factor") private var uiScaleFactor: Double = 1.0

    private var mappedDynamicTypeSize: DynamicTypeSize {
        if uiScaleFactor <= 0.88 { return .small }
        if uiScaleFactor >= 1.18 { return .xxLarge }
        if uiScaleFactor >= 1.08 { return .large }
        return .medium
    }
    
    @State private var toastMessage: String? = nil
    @State private var toastWorkItem: DispatchWorkItem? = nil
    
    public init() {}
    
    public var body: some View {
        ZStack {
            Group {
                if !supabaseService.isConfigured {
                    SupabaseSetupView()
                } else if !authService.isAuthenticated {
                    LoginView()
                } else if lockService.isLocked {
                    LockView()
                } else {
                    MainTabView()
                        .environmentObject(notificationRouter)
                }
            }
            .dynamicTypeSize(mappedDynamicTypeSize)
            
            // App Switcher Privacy Blur Overlay (OWASP MASVS-STORAGE / Privacy Protection)
            if scenePhase == .inactive || scenePhase == .background {
                ZStack {
                    Color(hex: "080A0C").ignoresSafeArea()
                    VStack(spacing: 14) {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 48))
                            .foregroundColor(AppTheme.primary)
                        Text("ERMAY MUHASEBE")
                            .font(.system(size: 16, weight: .black))
                            .tracking(2)
                            .foregroundColor(.white)
                    }
                }
                .transition(.opacity)
                .zIndex(999)
            }
            
            // Global Error / Info Toast Banner
            if let msg = toastMessage {
                VStack {
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                        Text(msg)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                            .multilineTextAlignment(.leading)
                        Spacer()
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                toastMessage = nil
                            }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.white.opacity(0.8))
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .background(Color(hex: "EF4444").opacity(0.95))
                    .cornerRadius(14)
                    .shadow(color: .black.opacity(0.4), radius: 10, x: 0, y: 4)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    
                    Spacer()
                }
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(1000)
            }
        }
        .preferredColorScheme(.dark)
        .onReceive(NotificationCenter.default.publisher(for: .userToastNotification)) { notification in
            if let message = notification.userInfo?["message"] as? String, !message.isEmpty {
                let title = (notification.userInfo?["title"] as? String) ?? "Sistem Bildirimi"
                let tur = (notification.userInfo?["tur"] as? String) ?? "TEHLIKE"
                NotificationManager.shared.addNotification(baslik: title, mesaj: message, tur: tur)
                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                    toastMessage = message
                }
                toastWorkItem?.cancel()
                let work = DispatchWorkItem {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        toastMessage = nil
                    }
                }
                toastWorkItem = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 4.0, execute: work)
            }
        }
        .onChange(of: scenePhase) { newPhase in
            if newPhase == .background {
                BiometricLockService.shared.lockIfNeeded()
            } else if newPhase == .active {
                Task {
                    await NotificationManager.shared.refreshAuthorizationStatus()
                }
                if supabaseService.isConfigured && authService.isAuthenticated {
                    SupabaseService.shared.connectRealtime()
                    Task {
                        await DataStore.shared.loadAll(force: false)
                    }
                }
            }
        }
        .onChange(of: supabaseService.isConfigured) { configured in
            if configured {
                SupabaseService.shared.startRealtimeListener()
                Task { await DataStore.shared.syncAll() }
            }
        }
        .onChange(of: authService.isAuthenticated) { authenticated in
            if authenticated && supabaseService.isConfigured {
                SupabaseService.shared.startRealtimeListener()
                Task {
                    _ = await NotificationManager.shared.requestLockScreenAuthorizationIfNeeded()
                    await DataStore.shared.syncAll()
                    await AppUpdateService.shared.checkForUpdates(manual: false)
                }
            }
        }
        .onAppear {
            NetworkMonitor.shared.start()
            Task {
                await NotificationManager.shared.refreshAuthorizationStatus()
            }
            if supabaseService.isConfigured {
                SupabaseService.shared.startRealtimeListener()
                if authService.isAuthenticated {
                    Task {
                        _ = await NotificationManager.shared.requestLockScreenAuthorizationIfNeeded()
                        await DataStore.shared.syncAll()
                        await AppUpdateService.shared.checkForUpdates(manual: false)
                    }
                }
            }
        }
        .sheet(isPresented: $updateService.showUpdateModal) {
            if let rel = updateService.availableRelease {
                AppUpdateSheetView(release: rel)
                    .interactiveDismissDisabled(rel.isMandatory)
            }
        }
    }
}

private struct AppUpdateSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var updateService = AppUpdateService.shared
    let release: AppReleaseInfo

    var body: some View {
        ZStack {
            Color(hex: "080A0C").ignoresSafeArea()
            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(Color(hex: "10B981").opacity(0.15))
                        .frame(width: 72, height: 72)
                    Image(systemName: "arrow.down.app.fill")
                        .font(.system(size: 34))
                        .foregroundColor(Color(hex: "10B981"))
                }

                VStack(spacing: 6) {
                    Text(release.isMandatory ? "Zorunlu Güncelleme" : "Yeni Güncelleme Mevcut")
                        .font(.system(size: 20, weight: .black))
                        .foregroundColor(.white)
                    Text("v\(updateService.currentVersion) → v\(release.version) • \(release.formattedSize)")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(Color(hex: "10B981"))
                }

                ScrollView {
                    Text(release.releaseNotes.isEmpty ? "Performans iyileştirmeleri ve hata düzeltmeleri." : release.releaseNotes)
                        .font(.system(size: 13))
                        .foregroundColor(Color(hex: "E2E8F0"))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(Color(hex: "121216"))
                        .cornerRadius(12)
                }
                .frame(maxHeight: 180)

                if !updateService.statusMessage.isEmpty {
                    Text(updateService.statusMessage)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Color(hex: "60A5FA"))
                        .multilineTextAlignment(.center)
                }

                Button {
                    Task {
                        await updateService.startOTAInstall(for: release)
                    }
                } label: {
                    HStack(spacing: 8) {
                        if updateService.isDownloading {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: "icloud.and.arrow.down.fill")
                        }
                        Text(updateService.isDownloading ? "İndiriliyor..." : "Kablosuz Güncelle (Şimdi Kur)")
                    }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color(hex: "10B981"))
                    .cornerRadius(12)
                }
                .disabled(updateService.isDownloading)

                if !release.isMandatory {
                    Button {
                        dismiss()
                    } label: {
                        Text("Daha Sonra Hatırlat")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Color(hex: "94A3B8"))
                            .padding(.vertical, 8)
                    }
                }
            }
            .padding(24)
        }
        .preferredColorScheme(.dark)
    }
}
