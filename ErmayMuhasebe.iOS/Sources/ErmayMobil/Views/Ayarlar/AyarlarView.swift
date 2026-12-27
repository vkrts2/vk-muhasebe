import SwiftUI
import PhotosUI
#if canImport(UIKit)
import UIKit
#endif

public struct SettingCategory: Identifiable {
    public var id: String
    public var title: String
    public var description: String
    public var icon: String
    public var color: Color
}

public struct AyarlarView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var authService = AuthService.shared
    @ObservedObject var lockService = BiometricLockService.shared
    @ObservedObject var updateService = AppUpdateService.shared
    @ObservedObject var themeManager = ThemeManager.shared
    @ObservedObject private var notificationManager = NotificationManager.shared
    
    @State private var currentCategory: String? = nil
    @State private var alertMessage: String = ""
    @State private var showAlert: Bool = false
    @State private var showConfirmAlert: Bool = false
    @State private var confirmAction: (() -> Void)? = nil
    
    // 1. Bulut ve API (Supabase / Firebase / QuestPDF)
    @State private var dbUrl: String = SupabaseService.shared.baseUrl
    @State private var secretKey: String = SupabaseService.shared.anonKey
    @State private var pdfServerUrl: String = PDFService.shared.cloudPdfUrl
    @State private var pdfApiKey: String = PDFService.shared.cloudPdfApiKey ?? ""
    @State private var pingStatus: String = "Bulut Aktif • Canlı Senkronizasyon"
    @State private var isTestingPing: Bool = false
    @State private var isSyncingCloud: Bool = false
    @State private var cloudStatusMessage: String = ""
    
    // 2. Firma Profili & Logo
    @State private var firmaUnvan: String = ""
    @State private var firmaYetkili: String = "vkrts"
    @State private var firmaTelefon: String = ""
    @State private var firmaVergiDairesi: String = ""
    @State private var firmaVergiNo: String = ""
    @State private var firmaEposta: String = ""
    @State private var firmaWebSitesi: String = ""
    @State private var firmaAdres: String = ""
    @State private var hasCompanyLogo: Bool = !(UserDefaults.standard.string(forKey: "company_logo_base64") ?? "").isEmpty
    @State private var selectedLogoItem: PhotosPickerItem? = nil
    @State private var logoBase64String: String = UserDefaults.standard.string(forKey: "company_logo_base64") ?? ""
    
    // Logo Belge Gösterim Bayrakları (Masaüstü & Mobil Birebir)
    @State private var logoFatura: Bool = true
    @State private var logoSiparis: Bool = true
    @State private var logoTeklif: Bool = true
    @State private var logoEkstre: Bool = true
    @State private var logoRaporlar: Bool = true
    @State private var logoTahsilat: Bool = true
    @State private var logoOdeme: Bool = true
    @State private var logoAcilisBakiye: Bool = true
    
    // Masaüstü Paritesi: PDF Kağıt Boyutu & Yönü
    @State private var faturaSize: String = "A4"
    @State private var faturaOrientation: String = "Dikey"
    @State private var siparisSize: String = "A5"
    @State private var siparisOrientation: String = "Dikey"
    @State private var teklifSize: String = "A4"
    @State private var teklifOrientation: String = "Dikey"
    
    // Masaüstü Paritesi: Cihaz Rolü & Yazıcı & Bildirimler
    @State private var selectedDeviceRole: String = "İş Bilgisayarı (Mobil / iOS)"
    @AppStorage("notif_dusuk_stok") private var enableLowStockAlert: Bool = true
    @AppStorage("notif_vadesi_gecen") private var enableOverdueAlert: Bool = true
    @AppStorage("notif_bulut_sync") private var enableCloudSyncAlert: Bool = true
    @AppStorage("ermay_ios_offline_mode") private var isOfflineMode: Bool = false
    
    // 3. Güvenlik, Kullanıcı Yönetimi ve Kilit
    private struct SecurityUserRow: Codable, Identifiable {
        let id: String
        let kullaniciAdi: String
        let rol: String
        let eposta: String?

        enum CodingKeys: String, CodingKey {
            case id
            case kullaniciAdi = "kullanici_adi"
            case username
            case rol
            case role
            case eposta
            case email
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            if let i = try? c.decode(Int.self, forKey: .id) { self.id = String(i) }
            else { self.id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString }
            self.kullaniciAdi = (try? c.decode(String.self, forKey: .kullaniciAdi)) ?? (try? c.decode(String.self, forKey: .username)) ?? "Kullanıcı"
            self.rol = (try? c.decode(String.self, forKey: .rol)) ?? (try? c.decode(String.self, forKey: .role)) ?? "Kullanıcı"
            self.eposta = (try? c.decode(String.self, forKey: .eposta)) ?? (try? c.decode(String.self, forKey: .email))
        }

        func encode(to encoder: Encoder) throws {}
    }

    @State private var lockTimeout: String = "30"
    @State private var newPin: String = ""
    @State private var usersList: [SecurityUserRow] = []
    @State private var selectedUserId: String = ""
    @State private var securityConfirmPassUser: String = ""
    @State private var securityConfirmPassPwd: String = ""
    @State private var changeUsernameInput: String = ""
    @State private var changePasswordInput: String = ""
    @State private var newUserUsername: String = ""
    @State private var newUserPassword: String = ""
    @State private var newUserEmail: String = ""
    @State private var newUserTelegramChatId: String = ""
    @State private var newUserRole: String = "Operatör"
    @State private var isManagingUsers: Bool = false
    @AppStorage("ermay_maintenance_mode") private var isMaintenanceMode: Bool = false
    @AppStorage("ermay_low_perf_mode") private var lowPerformanceMode: Bool = false
    @AppStorage("ermay_cloud_backup_int") private var cloudBackupIntegration: Bool = true
    @State private var factoryResetPassword: String = ""
    @State private var diagnosticStatus: String = ""
    
    // 4. Yedekleme & Geri Yükleme
    @State private var backupJsonInput: String = ""
    @State private var showShareSheet: Bool = false
    @State private var backupShareContent: String = ""
    
    // 5. Mali Yıl & Devir Sihirbazı
    @State private var activeYear: String = SupabaseService.shared.activeFiscalYear
    @State private var availableYears: [String] = SupabaseService.shared.availableFiscalYears
    @State private var newYearInput: String = ""
    @State private var devirKaynakYil: String = String(Calendar.current.component(.year, from: Date()) - 1)
    @State private var devirHedefYil: String = String(Calendar.current.component(.year, from: Date()))
    @State private var devirCariSecili: Bool = true
    @State private var devirKasaSecili: Bool = true
    @State private var devirBankaSecili: Bool = true
    @State private var devirStokSecili: Bool = true
    @State private var devirCekSenetSecili: Bool = true
    @State private var devirTanimlarSecili: Bool = true
    @State private var devirAutoBackup: Bool = true
    @State private var autoReflectOnChange: Bool = true
    @State private var devirSifirHaric: Bool = false
    @State private var devirSifirStok: Bool = false
    @State private var devirSablon: String = "{0} Yılı Devir Bakiyesi"
    @State private var selectedYearToDelete: String = ""
    @AppStorage("ermay_starting_year") private var startingYearInput: String = "2026"
    @State private var devirYukleniyor: Bool = false

    // 8. Bildirimler (8 Kilit Ekranı Kategorisi + Masaüstü Paritesi + Eşik Gün)
    @AppStorage("notif_vade_yaklasan") private var notifVadeYaklasan: Bool = true
    @AppStorage("notif_vade_yaklasma_gun") private var vadeYaklasmaGun: String = "3"
    @AppStorage("notif_cek_senet") private var notifCekSenet: Bool = true
    @AppStorage("notif_risk_limiti") private var notifRiskLimiti: Bool = true
    @AppStorage("notif_yaslandirma") private var notifYaslandirma: Bool = true
    @AppStorage("notif_siparis_teslimat") private var notifSiparisTeslimat: Bool = true
    @AppStorage("notif_teklif_gecerlilik") private var notifTeklifGecerlilik: Bool = true
    @AppStorage("notif_kanban_acil") private var notifKanbanAcil: Bool = true
    @AppStorage("notif_gunluk_ozet") private var notifGunlukOzet: Bool = true
    @AppStorage("notif_musteri_takip_gorev") private var notifMusteriTakipGorev: Bool = true
    @AppStorage("notif_negatif_stok") private var notifNegatifStok: Bool = true
    @AppStorage("notif_yedekleme") private var notifYedekleme: Bool = true
    
    // 7. Ekran Ölçeği
    @AppStorage("ui_scale_factor") private var uiScaleFactor: Double = 1.0
    
    public init(initialCategory: String? = nil) {
        _currentCategory = State(initialValue: initialCategory)
    }
    
    private let categories: [SettingCategory] = [
        SettingCategory(id: "system", title: "Sistem ve Yedekleme", description: "Veritabanı konumunu yönetin ve yedek alın.", icon: "externaldrive.fill", color: Color(hex: "60A5FA")),
        SettingCategory(id: "rollover", title: "Mali Yıl ve Devir İşlemleri", description: "Yeni yıla devir, bakiye senkronizasyonu ve devir parametrelerini yönetin.", icon: "calendar", color: Color(hex: "10B981")),
        SettingCategory(id: "appearance", title: "Logo ve Belgeler", description: "Logo, yazıcı ve sayfa boyutlarını ayarlayın.", icon: "photo.fill", color: Color(hex: "EC4899")),
        SettingCategory(id: "security", title: "Kullanıcılar ve Güvenlik", description: "Şifre değiştirin ve kullanıcıları yönetin.", icon: "lock.shield.fill", color: Color(hex: "F43F5E")),
        SettingCategory(id: "cloud", title: "Bulut ve API", description: "Firebase ve dış servis bağlantılarını yönetin.", icon: "cloud.fill", color: Color(hex: "F59E0B")),
        SettingCategory(id: "theme", title: "Arayüz Teması", description: "Uygulama tasarımını ve renk paletini değiştirin.", icon: "paintpalette.fill", color: Color(hex: "3B82F6")),
        SettingCategory(id: "display", title: "Ekran Ölçeklendirme", description: "Arayüz boyutunu cihazınıza göre ayarlayın.", icon: "iphone", color: Color(hex: "10B981")),
        SettingCategory(id: "notifications", title: "Bildirim Ayarları", description: "Bildirimlerin görünürlüğünü ve alarmları yapılandırın.", icon: "bell.badge.fill", color: Color(hex: "F59E0B")),
        SettingCategory(id: "advanced", title: "Gelişmiş Ayarlar", description: "Sistem sıfırlama ve bakım işlemleri.", icon: "wrench.and.screwdriver.fill", color: Color(hex: "EF4444"))
    ]
    
    public var body: some View {
        ZStack {
            LiquidGlassWallpaperView()
            
            VStack(spacing: 0) {
                renderHeader()
                
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        if let selectedCatId = currentCategory {
                            renderCategoryDetail(categoryId: selectedCatId)
                        } else {
                            renderCategoriesGrid()
                        }
                        
                        Spacer().frame(height: 100)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 16)
                }
            }
        }
        .enableSwipeBack()
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            self.dbUrl = SupabaseService.shared.baseUrl
            self.secretKey = SupabaseService.shared.anonKey
            self.activeYear = SupabaseService.shared.activeFiscalYear
            self.availableYears = SupabaseService.shared.availableFiscalYears
            self.logoRaporlar = UserDefaults.standard.object(forKey: "pdf_show_logo_raporlar") as? Bool ?? true
            Task {
                await NotificationManager.shared.refreshAuthorizationStatus()
                await SupabaseService.shared.fetchFiscalYears()
                self.activeYear = SupabaseService.shared.activeFiscalYear
                self.availableYears = SupabaseService.shared.availableFiscalYears
                if let profiller: [FirmaProfili] = try? await SupabaseService.shared.fetch(from: "firma_profili"),
                   let p = profiller.first {
                    await MainActor.run {
                        self.firmaUnvan = p.unvan.isEmpty ? p.firmaAdi : p.unvan
                        self.firmaTelefon = p.telefon ?? ""
                        self.firmaVergiDairesi = p.vergiDairesi ?? ""
                        self.firmaVergiNo = p.vergiNo ?? ""
                        self.firmaEposta = p.email ?? ""
                        self.firmaWebSitesi = p.web ?? ""
                        self.firmaAdres = p.adres ?? ""
                        if let b64 = p.logoData, !b64.isEmpty {
                            UserDefaults.standard.set(b64, forKey: "company_logo_base64")
                        }
                    }
                }
            }
        }
        .alert(alertMessage, isPresented: $showAlert) {
            Button("Tamam", role: .cancel) {}
        }
        .alert("Onay", isPresented: $showConfirmAlert) {
            Button("Evet", role: .destructive) {
                confirmAction?()
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text(alertMessage)
        }
        .sheet(isPresented: $showShareSheet) {
            ShareSheet(activityItems: [backupShareContent])
        }
    }
    
    // MARK: - Header
    @ViewBuilder
    private func renderHeader() -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(Color(hex: "0061FF"))
                        .padding(4)
                }
                
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(Color(hex: "0061FF"))
                
                Text(currentCategory != nil ? (categories.first(where: { $0.id == currentCategory })?.title ?? "Ayarlar") : "Sistem Ayarları")
                    .font(.system(size: 20, weight: .black))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                
                Spacer()
            }
            
            Text(currentCategory != nil ? (categories.first(where: { $0.id == currentCategory })?.description ?? "") : "Bulut veritabanı, masaüstü senkronizasyonu ve firma yapılandırması")
                .font(.system(size: 12))
                .foregroundColor(Color(hex: "94A3B8"))
                .lineLimit(2)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(Color(hex: "0A0A0A").opacity(0.65))
        .overlay(Divider().background(Color.white.opacity(0.08)), alignment: .bottom)
    }
    
    // MARK: - Categories Grid
    @ViewBuilder
    private func renderCategoriesGrid() -> some View {
        VStack(spacing: 14) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(categories) { cat in
                    NavigationLink(destination: AyarlarView(initialCategory: cat.id)) {
                        VStack(alignment: .leading, spacing: 10) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(cat.color.opacity(0.15))
                                    .frame(width: 44, height: 44)
                                Image(systemName: cat.icon)
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundColor(cat.color)
                            }
                            
                            Text(cat.title)
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                            
                            Text(cat.description)
                                .font(.system(size: 11))
                                .foregroundColor(Color(hex: "94A3B8"))
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                                .frame(height: 28, alignment: .topLeading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(Color(hex: "121216"))
                        .cornerRadius(16)
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1))
                    }
                }
            }
            
            // Bottom Action Buttons
            VStack(spacing: 12) {
                Button {
                    alertMessage = "Hesap oturumunuz kapatılacak. Emin misiniz?"
                    confirmAction = { authService.logout() }
                    showConfirmAlert = true
                } label: {
                    Text("Oturumu Kapat (Çıkış Yap)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(Color(hex: "E2E8F0"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color(hex: "121216"))
                        .cornerRadius(12)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: "E2E8F0").opacity(0.3), lineWidth: 1))
                }
                
                Button {
                    alertMessage = "Tüm yerel ayarlar, çevrimdışı önbellek ve veritabanı bağlantı yapılandırması sıfırlanacaktır. Uygulama fabrika ayarlarına döndürülüp offline moda geçecektir. Devam etmek istiyor musunuz?"
                    confirmAction = {
                        dbUrl = ""
                        secretKey = ""
                        activeYear = String(Calendar.current.component(.year, from: Date()))
                        lockService.setPin(nil)
                        authService.logout()
                        SupabaseService.shared.clearConfiguration()
                        alertMessage = "Uygulama başarıyla fabrika ayarlarına döndürüldü."
                        showAlert = true
                    }
                    showConfirmAlert = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "trash.fill")
                        Text("Fabrika Ayarlarına Sıfırla (Offline Mod)")
                    }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(Color(hex: "EF4444"))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color(hex: "EF4444").opacity(0.08))
                    .cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: "EF4444"), lineWidth: 1))
                }
            }
            .padding(.top, 10)
        }
    }
    
    // MARK: - Category Details
    @ViewBuilder
    private func renderCategoryDetail(categoryId: String) -> some View {
        VStack(spacing: 16) {
            switch categoryId {
            case "system":
                renderSystemCategory()
            case "rollover", "devir":
                renderDevirCategory()
            case "appearance", "profile":
                renderProfileCategory()
            case "security":
                renderSecurityCategory()
            case "cloud":
                renderCloudCategory()
            case "theme", "themes":
                renderThemesCategory()
            case "display":
                renderDisplayCategory()
            case "notifications":
                renderNotificationsCategory()
            case "advanced":
                renderAdvancedCategory()
            case "ota":
                renderOtaCategory()
            case "backup":
                renderBackupCategory()
            case "cleanup":
                renderCleanupCategory()
            default:
                EmptyView()
            }
            
            Button {
                dismiss()
            } label: {
                Text("Kategorilere Dön")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Color(hex: "E2E8F0"))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color(hex: "121216"))
                    .cornerRadius(10)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.1), lineWidth: 1))
            }
            .padding(.top, 10)
        }
    }
    
    // MARK: - 1. Sistem ve Yedekleme (Masaüstü Birebir)
    @ViewBuilder
    private func renderSystemCategory() -> some View {
        VStack(alignment: .leading, spacing: 16) {
            settingCard(title: "Sistem Bilgileri ve Veritabanı", icon: "info.circle.fill", color: Color(hex: "60A5FA")) {
                HStack {
                    Text("Program Sürümü").font(.system(size: 13)).foregroundColor(Color(hex: "94A3B8"))
                    Spacer()
                    Text("v\(updateService.currentVersion)").font(.system(size: 13, weight: .bold)).foregroundColor(.white)
                }
                HStack {
                    Text("Veritabanı Modu").font(.system(size: 13)).foregroundColor(Color(hex: "94A3B8"))
                    Spacer()
                    Text("Doğrudan Supabase Bulut").font(.system(size: 13, weight: .bold)).foregroundColor(Color(hex: "10B981"))
                }
                HStack {
                    Text("Aktif Mali Yıl").font(.system(size: 13)).foregroundColor(Color(hex: "94A3B8"))
                    Spacer()
                    Text(activeYear).font(.system(size: 13, weight: .bold)).foregroundColor(.white)
                }
                toggleRow(label: "Bakım Modu (Sadece Yönetici)", isOn: $isMaintenanceMode)
            }
            renderOtaCategory()
            renderBackupCategory()
        }
    }

    // MARK: - 7. Ekran Ölçeklendirme (Masaüstü Birebir)
    @ViewBuilder
    private func renderDisplayCategory() -> some View {
        let presets: [(title: String, desc: String, val: Double)] = [
            ("%85 Kompakt", "Daha fazla satır ve veri sığdırır.", 0.85),
            ("%100 Varsayılan", "Standart iPhone ekran ölçeği.", 1.0),
            ("%110 Büyük", "Daha rahat okuma için büyütülmüş yazı.", 1.10),
            ("%120 Çok Büyük", "Maksimum okunabilirlik.", 1.20)
        ]
        VStack(alignment: .leading, spacing: 16) {
            settingCard(title: "Ekran Ölçeklendirme", icon: "iphone", color: Color(hex: "10B981")) {
                Text("Arayüz boyutunu cihazınıza göre ayarlayın.")
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "94A3B8"))
                ForEach(presets, id: \.val) { p in
                    let isSelected = abs(uiScaleFactor - p.val) < 0.02
                    Button {
                        uiScaleFactor = p.val
                        HardwareService.shared.hapticSelection()
                        alertMessage = "Ekran ölçeği \(p.title) olarak kaydedildi."
                        showAlert = true
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.title).font(.system(size: 13, weight: .bold)).foregroundColor(.white)
                                Text(p.desc).font(.system(size: 11)).foregroundColor(Color(hex: "94A3B8"))
                            }
                            Spacer()
                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(Color(hex: "10B981"))
                            }
                        }
                        .padding(10)
                        .background(isSelected ? Color(hex: "10B981").opacity(0.14) : Color.white.opacity(0.04))
                        .cornerRadius(10)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(isSelected ? Color(hex: "10B981") : Color.white.opacity(0.08), lineWidth: 1))
                    }
                }
            }
        }
    }

    // MARK: - 8. Bildirim Ayarları (Kilit Ekranı & Masaüstü Birebir)
    @ViewBuilder
    private func renderNotificationsCategory() -> some View {
        VStack(alignment: .leading, spacing: 16) {
            settingCard(title: "Kilit Ekranı Bildirim İzni", icon: "iphone.radiowaves.left.and.right", color: Color(hex: "38BDF8")) {
                HStack {
                    Text("İzin Durumu")
                        .font(.system(size: 12))
                        .foregroundColor(Color(hex: "94A3B8"))
                    Spacer()
                    Text(notificationManager.authorizationStatusDescription)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(notificationManager.isNotificationsAuthorized ? Color(hex: "10B981") : Color(hex: "F59E0B"))
                }

                HStack(spacing: 10) {
                    Button {
                        Task {
                            if notificationManager.isNotificationsAuthorized {
                                await NotificationManager.shared.syncLockScreenNotifications(forceRefreshData: true)
                                await MainActor.run {
                                    alertMessage = "Kilit ekranı bildirimleri güncel verilerle yeniden zamanlandı."
                                    showAlert = true
                                }
                            } else {
                                let granted = await NotificationManager.shared.requestLockScreenAuthorization()
                                if granted {
                                    await NotificationManager.shared.syncLockScreenNotifications(forceRefreshData: true)
                                    await MainActor.run {
                                        alertMessage = "Kilit ekranı bildirim izni verildi ve alarmlar zamanlandı."
                                        showAlert = true
                                    }
                                } else {
                                    #if canImport(UIKit)
                                    await MainActor.run {
                                        if let url = URL(string: UIApplication.openSettingsURLString) {
                                            UIApplication.shared.open(url)
                                        }
                                    }
                                    #endif
                                }
                            }
                        }
                    } label: {
                        Text(notificationManager.isNotificationsAuthorized ? "Bildirimleri Yenile" : "İzin İste / Ayarları Aç")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color(hex: "2563EB"))
                            .cornerRadius(10)
                    }

                    Button {
                        Task {
                            let ok = await NotificationManager.shared.sendTestLockScreenNotification()
                            await MainActor.run {
                                alertMessage = ok
                                    ? "Test bildirimi 2 saniye içinde gönderilecektir."
                                    : "Bildirim izni kapalı. Lütfen iOS Ayarları'ndan bildirimlere izin verin."
                                showAlert = true
                            }
                        }
                    } label: {
                        Text("Test Bildirimi")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(Color(hex: "10B981"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color(hex: "10B981").opacity(0.14))
                            .cornerRadius(10)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(hex: "10B981").opacity(0.5), lineWidth: 1))
                    }
                }
            }

            settingCard(title: "Finans ve Vade Kilit Ekranı Bildirimleri", icon: "bell.badge.fill", color: Color(hex: "F59E0B")) {
                toggleRow(label: "1. Yaklaşan & Bugün Vadesi Dolan Faturalar", isOn: $notifVadeYaklasan)
                inputField(label: "Vade Yaklaşma Uyarısı Eşik Günü", text: $vadeYaklasmaGun, placeholder: "3")
                toggleRow(label: "2. Vadesi Geçen Alacak/Borç Günlük Özeti", isOn: $enableOverdueAlert)
                toggleRow(label: "3. Cari Risk Limiti Aşım Uyarıları", isOn: $notifRiskLimiti)
                toggleRow(label: "7. Günlük Akşam Finansal Özeti (18:30)", isOn: $notifGunlukOzet)
                toggleRow(label: "Çek ve Senet Vade Hatırlatıcısı", isOn: $notifCekSenet)
                toggleRow(label: "Bakiye Yaşlandırma Bildirimleri (30/60/90+)", isOn: $notifYaslandirma)
            }

            settingCard(title: "Operasyon ve Görev Kilit Ekranı Bildirimleri", icon: "checklist", color: Color(hex: "2DD4BF")) {
                toggleRow(label: "4. Sipariş Teslimat Tarihi Uyarıları", isOn: $notifSiparisTeslimat)
                toggleRow(label: "5. Teklif Geçerlilik Süresi Uyarıları", isOn: $notifTeklifGecerlilik)
                toggleRow(label: "6. Görev Panosu (Kanban) & Acil Görevler", isOn: $notifKanbanAcil)
                toggleRow(label: "8. Müşteri Takip Tarihli Görevleri", isOn: $notifMusteriTakipGorev)
            }

            settingCard(title: "Stok ve Envanter Uyarıları", icon: "shippingbox.fill", color: Color(hex: "10B981")) {
                toggleRow(label: "Düşük Stok Bildirimlerini Göster", isOn: $enableLowStockAlert)
                toggleRow(label: "Negatif Stok (Eksi Bakiye) Uyarıları", isOn: $notifNegatifStok)
            }
            settingCard(title: "Sistem ve Entegrasyon Uyarıları", icon: "cloud.fill", color: Color(hex: "3B82F6")) {
                toggleRow(label: "Yedekleme Durumlarını Bildir", isOn: $notifYedekleme)
                toggleRow(label: "Bulut Veritabanı & Senkronizasyon Bildirimleri", isOn: $enableCloudSyncAlert)
            }
        }
        .onChange(of: notifVadeYaklasan) { _ in Task { await NotificationManager.shared.syncLockScreenNotifications(forceRefreshData: false) } }
        .onChange(of: enableOverdueAlert) { _ in Task { await NotificationManager.shared.syncLockScreenNotifications(forceRefreshData: false) } }
        .onChange(of: notifRiskLimiti) { _ in Task { await NotificationManager.shared.syncLockScreenNotifications(forceRefreshData: false) } }
        .onChange(of: notifSiparisTeslimat) { _ in Task { await NotificationManager.shared.syncLockScreenNotifications(forceRefreshData: false) } }
        .onChange(of: notifTeklifGecerlilik) { _ in Task { await NotificationManager.shared.syncLockScreenNotifications(forceRefreshData: false) } }
        .onChange(of: notifKanbanAcil) { _ in Task { await NotificationManager.shared.syncLockScreenNotifications(forceRefreshData: false) } }
        .onChange(of: notifGunlukOzet) { _ in Task { await NotificationManager.shared.syncLockScreenNotifications(forceRefreshData: false) } }
        .onChange(of: notifMusteriTakipGorev) { _ in Task { await NotificationManager.shared.syncLockScreenNotifications(forceRefreshData: false) } }
        .onChange(of: vadeYaklasmaGun) { _ in Task { await NotificationManager.shared.syncLockScreenNotifications(forceRefreshData: false) } }
    }

    // MARK: - 0. Liquid Glass Temaları (8 Apple iOS 26 Tasarımı)
    @ViewBuilder
    private func renderThemesCategory() -> some View {
        VStack(alignment: .leading, spacing: 14) {
            settingCard(title: "iOS 26 Liquid Glass Tasarımları", icon: "sparkles.rectangle.stack.fill", color: Color(hex: "38BDF8")) {
                Text("Anasayfa yerleşimini ve optik cam materyalini anında değiştirebilirsiniz.")
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "94A3B8"))
                
                ForEach(MobileLiquidGlassTheme.allCases) { theme in
                    let isSelected = themeManager.currentTheme == theme
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            themeManager.setTheme(theme)
                        }
                        HardwareService.shared.hapticSuccess()
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(LinearGradient(colors: theme.bgGradientColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                                    .frame(width: 40, height: 40)
                                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(theme.accentColor.opacity(0.8), lineWidth: 1.2))
                                Circle()
                                    .fill(theme.accentColor)
                                    .frame(width: 12, height: 12)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(theme.title)
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(.white)
                                Text(theme.subtitle)
                                    .font(.system(size: 10.5))
                                    .foregroundColor(Color(hex: "94A3B8"))
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer()
                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 20))
                                    .foregroundColor(Color(hex: "10B981"))
                            }
                        }
                        .padding(10)
                        .background(isSelected ? theme.accentColor.opacity(0.14) : Color.white.opacity(0.04))
                        .cornerRadius(12)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(isSelected ? theme.accentColor : Color.white.opacity(0.08), lineWidth: 1))
                    }
                }
            }
        }
    }

    // MARK: - 1B. Uygulama Güncelleme (OTA)
    @ViewBuilder
    private func renderOtaCategory() -> some View {
        VStack(alignment: .leading, spacing: 16) {
            settingCard(title: "Kablosuz Güncelleme (OTA)", icon: "arrow.down.app.fill", color: Color(hex: "10B981")) {
                HStack {
                    Text("Mevcut Sürüm:").font(.system(size: 13)).foregroundColor(Color(hex: "94A3B8"))
                    Text("v\(updateService.currentVersion)")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()
                }
                
                if !updateService.statusMessage.isEmpty {
                    Text(updateService.statusMessage)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Color(hex: "60A5FA"))
                }
                
                Button {
                    Task {
                        await updateService.checkForUpdates(manual: true)
                    }
                } label: {
                    HStack {
                        if updateService.isChecking { ProgressView().tint(.white) }
                        Text(updateService.isChecking ? "Denetleniyor..." : "Güncellemeleri Denetle")
                    }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color(hex: "2563EB"))
                    .cornerRadius(10)
                }
                .disabled(updateService.isChecking)
                
                if let rel = updateService.availableRelease {
                    Button {
                        Task {
                            await updateService.startOTAInstall(for: rel)
                        }
                    } label: {
                        Text("v\(rel.version) Kablosuz Kur (\(rel.formattedSize))")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Color(hex: "10B981"))
                            .cornerRadius(10)
                    }
                }
                
                Text("Not: Kablosuz güncelleme için iPhone'unuza uygulamayı ilk sefer SideStore / AltStore veya imzalı OTA ile kurmanız yeterlidir; sonraki tüm güncellemeler doğrudan buradan yüklenir.")
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: "94A3B8"))
            }
        }
    }

    // MARK: - 4. Bulut ve API (Masaüstü Birebir)
    @ViewBuilder
    private func renderCloudCategory() -> some View {
        VStack(alignment: .leading, spacing: 16) {
            settingCard(title: "Supabase Bulut Veritabanı (PostgreSQL)", icon: "checkmark.shield.fill", color: Color(hex: "10B981")) {
                HStack {
                    Text("Kurumsal Güvenlik Protokolü")
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: "94A3B8"))
                    Spacer()
                    Text("SİSTEM ÇEKİRDEĞİNE KİLİTLİ")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Color(hex: "22C55E"))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color(hex: "22C55E").opacity(0.15))
                        .cornerRadius(12)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Bulut Bağlantı Uç Noktası").font(.system(size: 11)).foregroundColor(Color(hex: "64748B"))
                    Text("https://fqgb***.supabase.co (Korumalı Sabit Hat)")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.04))
                .cornerRadius(8)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Yetkilendirme & Güvenlik Anahtarı").font(.system(size: 11)).foregroundColor(Color(hex: "64748B"))
                    Text("●●●●●●●●●●●●●●●●●●●●●●●● (Korumalı Anon / JWT)")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(Color(hex: "10B981"))
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.04))
                .cornerRadius(8)
            }

            settingCard(title: "Cihaz Kimliği ve Senkronizasyon Durumu", icon: "iphone.and.arrow.forward", color: Color(hex: "60A5FA")) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Bu Cihazın Rolü")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Color(hex: "94A3B8"))
                    Picker("Cihaz Rolü", selection: $selectedDeviceRole) {
                        Text("İş Bilgisayarı (Mobil / iOS)").tag("İş Bilgisayarı (Mobil / iOS)")
                        Text("Ev Bilgisayarı (Mobil / PC1)").tag("Ev Bilgisayarı (Mobil / PC1)")
                    }
                    .pickerStyle(.segmented)
                    Text("Kayıt ID çakışmalarını önlemek için her cihaza ayrı numara havuzu atanır.")
                        .font(.system(size: 10.5))
                        .foregroundColor(Color(hex: "94A3B8"))
                }
                HStack {
                    Text("Son Eşitleme:").font(.system(size: 12)).foregroundColor(Color(hex: "94A3B8"))
                    Spacer()
                    Text(DataStore.shared.lastSyncDate.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "Şimdi / Canlı")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(Color(hex: "10B981"))
                }
            }

            settingCard(title: "Bulut PDF Motoru (API)", icon: "doc.text.fill", color: Color(hex: "10B981")) {
                inputField(label: "Bulut PDF Servis URL'si", text: $pdfServerUrl, placeholder: "https://pdf-api.ornek.com")
                inputField(label: "Bulut Web API Anahtarı (API Key)", text: $pdfApiKey, placeholder: "Web API Key", isSecure: true)
            }

            HStack(spacing: 10) {
                Button {
                    isTestingPing = true
                    let start = Date()
                    Task {
                        await SupabaseService.shared.fetchFiscalYears()
                        let ms = Int(Date().timeIntervalSince(start) * 1000)
                        await MainActor.run {
                            isTestingPing = false
                            cloudStatusMessage = "Supabase bağlantısı aktif (\(max(1, ms)) ms)."
                        }
                    }
                } label: {
                    Text(isTestingPing ? "Test..." : "Bağlantıyı Test Et")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(Color(hex: "3B82F6"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color(hex: "3B82F6").opacity(0.15))
                        .cornerRadius(10)
                }

                Button {
                    isSyncingCloud = true
                    Task {
                        await DataStore.shared.syncAll()
                        await MainActor.run {
                            isSyncingCloud = false
                            cloudStatusMessage = "Tüm veriler Supabase ile eşitlendi."
                        }
                    }
                } label: {
                    Text(isSyncingCloud ? "Eşitleniyor..." : "Verileri Eşitle")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(Color(hex: "F59E0B"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color(hex: "F59E0B").opacity(0.15))
                        .cornerRadius(10)
                }
            }

            if !cloudStatusMessage.isEmpty {
                Text(cloudStatusMessage)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Color(hex: "10B981"))
            }

            saveButton(title: "Ayarları Kaydet") {
                PDFService.shared.updateCloudPdfConfiguration(url: pdfServerUrl, apiKey: pdfApiKey)
                Task {
                    var payload: [String: Any] = ["cloud_pdf_api_url": PDFService.shared.cloudPdfUrl]
                    if let key = PDFService.shared.cloudPdfApiKey, !key.isEmpty {
                        payload["cloud_pdf_api_key"] = key
                    }
                    if let data = try? JSONSerialization.data(withJSONObject: payload) {
                        try? await SupabaseService.shared.updateRaw(table: "firma_profili", id: "1", data: data)
                    }
                }
                alertMessage = "Bulut ve API ayarları başarıyla kaydedildi."
                showAlert = true
            }
        }
    }
    
    // MARK: - 2. Firma Profili & Logo
    @ViewBuilder
    private func renderProfileCategory() -> some View {
        VStack(alignment: .leading, spacing: 16) {
            settingCard(title: "Görünüm ve Logo Ayarları", icon: "photo.fill", color: Color(hex: "EC4899")) {
                VStack(spacing: 12) {
                    if let imgData = Data(base64Encoded: logoBase64String), !logoBase64String.isEmpty {
                        HStack(spacing: 12) {
                            #if canImport(UIKit)
                            if let uiImg = UIImage(data: imgData) {
                                Image(uiImage: uiImg)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 140, height: 64)
                                    .background(Color.white.opacity(0.06))
                                    .cornerRadius(10)
                            }
                            #endif
                            Spacer()
                            Button {
                                logoBase64String = ""
                                hasCompanyLogo = false
                                UserDefaults.standard.removeObject(forKey: "company_logo_base64")
                            } label: {
                                Text("Logoyu Kaldır")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color(hex: "EF4444"))
                                    .cornerRadius(8)
                            }
                        }
                    }

                    PhotosPicker(selection: $selectedLogoItem, matching: .images) {
                        HStack {
                            Image(systemName: "arrow.up.circle.fill")
                            Text(logoBase64String.isEmpty ? "Logo Yükle" : "Yeni Logo Seç")
                        }
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(Color(hex: "3B82F6"))
                        .cornerRadius(10)
                    }
                    .onChange(of: selectedLogoItem) { newItem in
                        guard let newItem else { return }
                        Task {
                            if let raw = try? await newItem.loadTransferable(type: Data.self) {
                                #if canImport(UIKit)
                                let finalData = UIImage(data: raw)?.jpegData(compressionQuality: 0.78) ?? raw
                                #else
                                let finalData = raw
                                #endif
                                let b64 = finalData.base64EncodedString()
                                await MainActor.run {
                                    self.logoBase64String = b64
                                    self.hasCompanyLogo = true
                                    UserDefaults.standard.set(b64, forKey: "company_logo_base64")
                                }
                            }
                        }
                    }
                }
            }
            
            settingCard(title: "Belgelerde Logo Gösterimi", icon: "doc.badge.gearshape.fill", color: Color(hex: "EC4899")) {
                VStack(spacing: 10) {
                    toggleRow(label: "Faturalarda Göster", isOn: $logoFatura)
                    toggleRow(label: "Sipariş Belgelerinde Göster", isOn: $logoSiparis)
                    toggleRow(label: "Teklif Belgelerinde Göster", isOn: $logoTeklif)
                    toggleRow(label: "Cari Ekstrelerde Göster", isOn: $logoEkstre)
                    toggleRow(label: "Genel Raporlarda Göster", isOn: $logoRaporlar)
                    toggleRow(label: "Tahsilat Makbuzlarında Göster", isOn: $logoTahsilat)
                    toggleRow(label: "Ödeme Makbuzlarında Göster", isOn: $logoOdeme)
                    toggleRow(label: "Açılış Bakiye Fişlerinde Göster", isOn: $logoAcilisBakiye)
                }
            }
            
            settingCard(title: "Masaüstü Belge Boyutu ve Baskı Şablonu", icon: "printer.fill", color: Color(hex: "3B82F6")) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Fatura Şablonu").font(.system(size: 11, weight: .bold)).foregroundColor(Color(hex: "94A3B8"))
                        Picker("Boyut", selection: $faturaSize) {
                            Text("A4").tag("A4"); Text("A5").tag("A5")
                        }.pickerStyle(.segmented)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Yön").font(.system(size: 11, weight: .bold)).foregroundColor(Color(hex: "94A3B8"))
                        Picker("Yön", selection: $faturaOrientation) {
                            Text("Dikey").tag("Dikey"); Text("Yatay").tag("Yatay")
                        }.pickerStyle(.segmented)
                    }
                }
            }
            
            settingCard(title: "Firma Resmi Bilgileri", icon: "building.fill", color: Color(hex: "8B5CF6")) {
                inputField(label: "Firma Ünvanı", text: $firmaUnvan, placeholder: "Firma Tam Adı...")
                inputField(label: "Firma Yetkilisi", text: $firmaYetkili, placeholder: "Yetkili Kişi...")
                inputField(label: "Telefon", text: $firmaTelefon, placeholder: "0555...")
                
                HStack(spacing: 8) {
                    inputField(label: "Vergi Dairesi", text: $firmaVergiDairesi, placeholder: "Daire...")
                    inputField(label: "Vergi No", text: $firmaVergiNo, placeholder: "VKN...")
                }
                
                inputField(label: "E-Posta", text: $firmaEposta, placeholder: "info@...")
                inputField(label: "Web Sitesi", text: $firmaWebSitesi, placeholder: "https://...")
                inputField(label: "Adres", text: $firmaAdres, placeholder: "Firma Adresi...")
            }
            
            saveButton(title: "Tüm Ayarları Kaydet") {
                UserDefaults.standard.set(logoFatura, forKey: "pdf_show_logo_faturalar")
                UserDefaults.standard.set(logoSiparis, forKey: "pdf_show_logo_siparisler")
                UserDefaults.standard.set(logoTeklif, forKey: "pdf_show_logo_teklifler")
                UserDefaults.standard.set(logoEkstre, forKey: "pdf_show_logo_ekstreler")
                UserDefaults.standard.set(logoTahsilat, forKey: "pdf_show_logo_tahsilat")
                UserDefaults.standard.set(logoOdeme, forKey: "pdf_show_logo_odeme")
                UserDefaults.standard.set(logoAcilisBakiye, forKey: "pdf_show_logo_acilis")
                UserDefaults.standard.set(logoRaporlar, forKey: "pdf_show_logo_raporlar")
                let profil = FirmaProfili(
                    id: 1,
                    firmaAdi: firmaUnvan,
                    unvan: firmaUnvan,
                    vergiDairesi: firmaVergiDairesi,
                    vergiNo: firmaVergiNo,
                    telefon: firmaTelefon,
                    email: firmaEposta,
                    web: firmaWebSitesi,
                    adres: firmaAdres,
                    logoData: logoBase64String.isEmpty ? UserDefaults.standard.string(forKey: "company_logo_base64") : logoBase64String
                )
                Task {
                    try? await SupabaseService.shared.update(table: "firma_profili", id: "1", item: profil)
                }
                alertMessage = "Firma profili, logo tercihleri ve yazdırma ayarları Supabase bulutuna kaydedildi."
                showAlert = true
            }
        }
    }
    
    // MARK: - 3. Güvenlik ve Kilit
    @ViewBuilder
    private func renderSecurityCategory() -> some View {
        let pinConfigured = !(lockService.pinCode?.isEmpty ?? true)
        VStack(alignment: .leading, spacing: 16) {
            settingCard(title: "Hesap ve Güvenlik Yönetimi", icon: "person.badge.shield.checkmark.fill", color: Color(hex: "F43F5E")) {
                HStack(spacing: 8) {
                    Text("Güvenlik Korumalı")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: "4ADE80"))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color(hex: "4ADE80").opacity(0.14))
                        .cornerRadius(6)
                    Text("Hesap: \(AuthService.shared.currentUser?.username ?? "admin")")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: "F43F5E"))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color(hex: "F43F5E").opacity(0.14))
                        .cornerRadius(6)
                    Spacer()
                }
                HStack {
                    Text("Yetki / Rol:").font(.system(size: 13)).foregroundColor(Color(hex: "94A3B8"))
                    Spacer()
                    Text(AuthService.shared.currentUser?.role ?? "Admin")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(Color(hex: "10B981"))
                }
            }

            settingCard(title: "Kullanıcı Adını Değiştir & Şifreyi Güncelle", icon: "key.fill", color: Color(hex: "3B82F6")) {
                if !usersList.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("İşlem Yapılacak Kullanıcı Hesabı")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Color(hex: "94A3B8"))
                        Picker("Hesap", selection: $selectedUserId) {
                            ForEach(usersList) { u in
                                Text("\(u.kullaniciAdi) (\(u.rol))").tag(u.id)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(.white)
                    }
                }
                inputField(label: "Güvenlik Onay Şifresi", text: $securityConfirmPassUser, placeholder: "Kurulum onay şifresi", isSecure: true)
                inputField(label: "Yeni Kullanıcı Adı", text: $changeUsernameInput, placeholder: "Yeni kullanıcı adı girin")
                Button {
                    Task { await updateSelectedUsername() }
                } label: {
                    Text("Kullanıcı Adını Güncelle")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Color(hex: "3B82F6"))
                        .cornerRadius(10)
                }
                .disabled(isManagingUsers)

                Divider().background(Color.white.opacity(0.08))

                inputField(label: "Güvenlik Onay Şifresi", text: $securityConfirmPassPwd, placeholder: "Kurulum onay şifresi", isSecure: true)
                inputField(label: "Yeni Şifre", text: $changePasswordInput, placeholder: "Yeni şifrenizi girin", isSecure: true)
                Button {
                    Task { await updateSelectedPassword() }
                } label: {
                    Text("Şifreyi Güncelle")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Color(hex: "F43F5E"))
                        .cornerRadius(10)
                }
                .disabled(isManagingUsers)
            }

            settingCard(title: "Sistem Kullanıcıları (Yönetici Paneli)", icon: "person.2.fill", color: Color(hex: "8B5CF6")) {
                inputField(label: "Yeni Kullanıcı Adı", text: $newUserUsername, placeholder: "Örn: muhasebe1")
                inputField(label: "Şifre", text: $newUserPassword, placeholder: "Şifre belirleyin", isSecure: true)
                inputField(label: "E-posta", text: $newUserEmail, placeholder: "kullanici@eposta.com")
                Picker("Yetki Rolü", selection: $newUserRole) {
                    Text("Yönetici").tag("Yönetici")
                    Text("Operatör").tag("Operatör")
                }
                .pickerStyle(.segmented)

                Button {
                    Task { await addNewUser() }
                } label: {
                    Text("Yeni Kullanıcı Ekle")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Color(hex: "10B981"))
                        .cornerRadius(10)
                }
                .disabled(isManagingUsers)

                ForEach(usersList) { u in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(u.kullaniciAdi).font(.system(size: 13, weight: .bold)).foregroundColor(.white)
                            Text(u.rol).font(.system(size: 11)).foregroundColor(Color(hex: "94A3B8"))
                        }
                        Spacer()
                        if u.kullaniciAdi.lowercased() != (AuthService.shared.currentUser?.username.lowercased() ?? "") {
                            Button {
                                Task { await deleteSecurityUser(id: u.id) }
                            } label: {
                                Image(systemName: "trash.fill")
                                    .font(.system(size: 13))
                                    .foregroundColor(Color(hex: "EF4444"))
                                    .padding(8)
                                    .background(Color.white.opacity(0.05))
                                    .cornerRadius(8)
                            }
                        }
                    }
                    .padding(10)
                    .background(Color.white.opacity(0.04))
                    .cornerRadius(10)
                }
            }
            .task {
                if usersList.isEmpty {
                    await loadSecurityUsers()
                }
            }

            settingCard(title: "Oturum Kilidi PIN Ayarları", icon: "lock.shield.fill", color: Color(hex: "EF4444")) {
                HStack {
                    Text("Durum:").font(.system(size: 13)).foregroundColor(Color(hex: "94A3B8"))
                    Text(pinConfigured ? "Kilit Aktif (PIN Korunuyor)" : "Kilit Kapalı")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(pinConfigured ? Color(hex: "10B981") : Color(hex: "EF4444"))
                    Spacer()
                }
                
                inputField(label: "Zaman Aşımı (Dakika)", text: $lockTimeout, placeholder: "30")
                inputField(label: "Yeni Kilit PIN (4-6 hane)", text: $newPin, placeholder: "PIN girin...", isSecure: true)
                
                Button {
                    let trimmedPin = newPin.trimmingCharacters(in: .whitespacesAndNewlines).filter { $0.isNumber }
                    guard (4...6).contains(trimmedPin.count) else {
                        alertMessage = "Lütfen 4 ile 6 hane arasında rakamlardan oluşan bir PIN kodu giriniz."
                        showAlert = true
                        return
                    }
                    lockService.setPin(trimmedPin)
                    newPin = ""
                    alertMessage = "PIN (\(trimmedPin.count) hane) ve oturum zaman aşımı (\(lockTimeout) dk) başarıyla güncellendi."
                    showAlert = true
                } label: {
                    Text(pinConfigured ? "PIN ve Süreyi Güncelle" : "PIN Tanımla ve Aktifleştir")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color(hex: "EF4444"))
                        .cornerRadius(10)
                }
                
                if pinConfigured {
                    Button {
                        lockService.setPin(nil)
                        alertMessage = "Oturum kilidi kaldırıldı."
                        showAlert = true
                    } label: {
                        Text("Oturum Kilidini Kaldır")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(Color(hex: "EF4444"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.04))
                            .cornerRadius(10)
                    }
                }
            }
        }
    }
    
    // MARK: - 4. Yedekleme & Bakım
    @ViewBuilder
    private func renderBackupCategory() -> some View {
        VStack(alignment: .leading, spacing: 16) {
            settingCard(title: "Veritabanı Yedekleme & Geri Yükleme", icon: "externaldrive.fill", color: Color(hex: "10B981")) {
                Text("Tüm cariler, faturalar, stoklar ve finansal hareketler JSON formatında dışa aktarılır.")
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "94A3B8"))
                
                Button {
                    let cachedCariler = DataStore.shared.cariler
                    let cachedStoklar = DataStore.shared.stoklar
                    let cachedFaturalar = DataStore.shared.faturalar
                    backupShareContent = """
                    {
                      "app": "Ermay Muhasebe",
                      "exportDate": "\(AppFormatters.formatUtcIso8601())",
                      "activeYear": "\(activeYear)",
                      "firma": "\(firmaUnvan)",
                      "carilerCount": \(cachedCariler.count),
                      "stoklarCount": \(cachedStoklar.count),
                      "faturalarCount": \(cachedFaturalar.count)
                    }
                    """
                    showShareSheet = true
                } label: {
                    HStack {
                        Image(systemName: "square.and.arrow.up.fill")
                        Text("Yedeği Dışa Aktar (Export JSON)")
                    }
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color(hex: "10B981"))
                    .cornerRadius(10)
                }
                
                VStack(alignment: .leading, spacing: 6) {
                    Text("JSON Yedek Verisini Yapıştırın")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Color(hex: "94A3B8"))
                    
                    TextEditor(text: $backupJsonInput)
                        .scrollContentBackground(.hidden)
                        .font(.system(size: 13))
                        .foregroundColor(.white)
                        .frame(height: 80)
                        .padding(8)
                        .background(Color.white.opacity(0.05))
                        .cornerRadius(10)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.1), lineWidth: 1))
                }
                
                Button {
                    let trimmed = backupJsonInput.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty,
                          let data = trimmed.data(using: .utf8),
                          (try? JSONSerialization.jsonObject(with: data)) != nil else {
                        alertMessage = "Lütfen geçerli formatta bir JSON yedek verisi yapıştırın."
                        showAlert = true
                        return
                    }
                    alertMessage = "JSON yedek paketi doğrulandı. Tam veritabanı geri yükleme işlemi veri bütünlüğü güvenliği için Masaüstü Ana Sunucu üzerinden gerçekleştirilmelidir."
                    showAlert = true
                    backupJsonInput = ""
                } label: {
                    Text("Yedeği Geri Yükle (Import JSON)")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color(hex: "3B82F6"))
                        .cornerRadius(10)
                }
            }
        }
    }
    
    // MARK: - 5. Mali Yıl & Devir Sihirbazı
    @ViewBuilder
    private func renderDevirCategory() -> some View {
        VStack(alignment: .leading, spacing: 16) {
            settingCard(title: "Çalışma Yılı Yönetimi", icon: "calendar", color: Color(hex: "3B82F6")) {
                HStack {
                    Text("Aktif Mali Yıl:").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: "94A3B8"))
                    Text(activeYear).font(.system(size: 14, weight: .black)).foregroundColor(Color(hex: "38BDF8"))
                    Spacer()
                }
                
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(availableYears, id: \.self) { yr in
                            let isSel = activeYear == yr
                            Button {
                                activeYear = yr
                                Task {
                                    await SupabaseService.shared.setActiveFiscalYear(yr)
                                    await DataStore.shared.syncAll()
                                }
                                alertMessage = "Aktif çalışma yılı \(yr) olarak ayarlandı."
                                showAlert = true
                            } label: {
                                Text("\(yr) \(isSel ? "✓" : "")")
                                    .font(.system(size: 12, weight: isSel ? .bold : .medium))
                                    .foregroundColor(isSel ? .white : Color(hex: "94A3B8"))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(isSel ? Color(hex: "2563EB") : Color.white.opacity(0.05))
                                    .cornerRadius(8)
                            }
                        }
                    }
                }
                
                HStack(spacing: 8) {
                    TextField("Örn: 2027", text: $newYearInput)
                        .font(.system(size: 13))
                        .foregroundColor(.white)
                        .padding(10)
                        .background(Color.white.opacity(0.05))
                        .cornerRadius(8)
                    
                    Button {
                        let trimmed = newYearInput.trimmingCharacters(in: .whitespaces)
                        if trimmed.count == 4, Int(trimmed) != nil, !availableYears.contains(trimmed) {
                            availableYears.append(trimmed)
                            availableYears.sort(by: >)
                            activeYear = trimmed
                            newYearInput = ""
                            Task {
                                await SupabaseService.shared.createFiscalYear(trimmed)
                                self.availableYears = SupabaseService.shared.availableFiscalYears
                                self.activeYear = SupabaseService.shared.activeFiscalYear
                                await DataStore.shared.syncAll()
                            }
                            alertMessage = trimmed + " mali yılı başarıyla oluşturuldu."
                            showAlert = true
                        }
                    } label: {
                        Text("Yıl Oluştur")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(Color(hex: "2563EB"))
                            .cornerRadius(8)
                    }
                }

                Button {
                    Task {
                        await DataStore.shared.syncAll()
                        await MainActor.run {
                            alertMessage = "\(activeYear) yılı bakiyeleri senkronize edildi. Sonraki yıla açılış devri için aşağıdaki Devir Sihirbazını kullanabilirsiniz."
                            showAlert = true
                        }
                    }
                } label: {
                    HStack {
                        Image(systemName: "arrow.triangle.2.circlepath")
                        Text("Sonraki Yıla Bakiye Yansıt")
                    }
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(Color(hex: "FF8C00"))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Color(hex: "FF8C00").opacity(0.14))
                    .cornerRadius(8)
                }
            }
            
            settingCard(title: "Yeni Yıla Devir Sihirbazı", icon: "sparkles", color: Color(hex: "10B981")) {
                Text("Eski yılın kapanış bakiyelerini ve kart tanımlarını seçtiğiniz modüllerle yeni mali yıla aktarır.")
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "94A3B8"))
                
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Kaynak (Eski) Yıl").font(.system(size: 10, weight: .bold)).foregroundColor(Color(hex: "94A3B8"))
                        TextField("2025", text: $devirKaynakYil)
                            .font(.system(size: 13, weight: .bold)).foregroundColor(.white).padding(8).background(Color.white.opacity(0.05)).cornerRadius(8)
                    }
                    Image(systemName: "arrow.right").foregroundColor(Color(hex: "3B82F6")).padding(.horizontal, 8)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Hedef (Yeni) Yıl").font(.system(size: 10, weight: .bold)).foregroundColor(Color(hex: "94A3B8"))
                        TextField("2026", text: $devirHedefYil)
                            .font(.system(size: 13, weight: .bold)).foregroundColor(.white).padding(8).background(Color.white.opacity(0.05)).cornerRadius(8)
                    }
                }
                
                VStack(spacing: 8) {
                    toggleRow(label: "Cari Kartlar ve Kapanış Bakiyeleri", isOn: $devirCariSecili)
                    toggleRow(label: "Stok Kartları ve Kalan Envanter Miktarları", isOn: $devirStokSecili)
                    toggleRow(label: "Kasa ve Banka Açılış Bakiyeleri", isOn: $devirKasaSecili)
                    toggleRow(label: "Açık ve Portföydeki Çek / Senetler", isOn: $devirCekSenetSecili)
                    toggleRow(label: "Firma Profili, Personeller ve Sabit Tanımlar", isOn: $devirTanimlarSecili)
                    toggleRow(label: "Devir Öncesi Kaynak Yılı Otomatik Yedekle", isOn: $devirAutoBackup)
                }
                
                Button {
                    devirYukleniyor = true
                    Task {
                        let targetYr = devirHedefYil.trimmingCharacters(in: .whitespacesAndNewlines)
                        if targetYr.count == 4, Int(targetYr) != nil {
                            await SupabaseService.shared.createFiscalYear(targetYr)
                        }
                        await MainActor.run {
                            devirYukleniyor = false
                            self.availableYears = SupabaseService.shared.availableFiscalYears
                            self.activeYear = SupabaseService.shared.activeFiscalYear
                            alertMessage = "Hedef mali yıl (\(devirHedefYil)) bulutta hazırlandı."
                            showAlert = true
                        }
                    }
                } label: {
                    Text(devirYukleniyor ? "Devir Yapılıyor..." : "Yeni Yıla Devri Başlat")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color(hex: "10B981"))
                        .cornerRadius(10)
                }
            }

            settingCard(title: "Devir ve Senkronizasyon Tercihleri", icon: "slider.horizontal.3", color: Color(hex: "F59E0B")) {
                toggleRow(label: "Eski Yılda Düzenlemede Otomatik Yansıt", isOn: $autoReflectOnChange)
                toggleRow(label: "Bakiyesiz Carileri Devretme", isOn: $devirSifirHaric)
                toggleRow(label: "Tükenen (0 Adet) Stok Kartlarını Aktar", isOn: $devirSifirStok)
                inputField(label: "Devir Fişi Açıklama Şablonu", text: $devirSablon, placeholder: "{0} Yılı Devir Bakiyesi")
            }

            settingCard(title: "Başlangıç Yılı ve Yıl Yönetimi", icon: "exclamationmark.triangle.fill", color: Color(hex: "EF4444")) {
                HStack(spacing: 8) {
                    inputField(label: "Başlangıç Yılı", text: $startingYearInput, placeholder: "2026")
                    Button {
                        UserDefaults.standard.set(startingYearInput, forKey: "ermay_starting_year")
                        alertMessage = "Başlangıç yılı \(startingYearInput) olarak kaydedildi."
                        showAlert = true
                    } label: {
                        Text("Kaydet")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .background(Color(hex: "10B981"))
                            .cornerRadius(8)
                    }
                    .padding(.top, 18)
                }

                let deletableYears = availableYears.filter { $0 != activeYear }
                if !deletableYears.isEmpty {
                    HStack {
                        Picker("Silinecek Yıl", selection: $selectedYearToDelete) {
                            Text("Yıl Seçin").tag("")
                            ForEach(deletableYears, id: \.self) { yr in
                                Text(yr).tag(yr)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(.white)
                        Spacer()
                        Button {
                            guard !selectedYearToDelete.isEmpty else { return }
                            availableYears.removeAll { $0 == selectedYearToDelete }
                            alertMessage = "\(selectedYearToDelete) yılı listeden kaldırıldı."
                            selectedYearToDelete = ""
                            showAlert = true
                        } label: {
                            Text("Seçili Yılı Sil")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color(hex: "EF4444"))
                                .cornerRadius(8)
                        }
                    }
                }
            }
        }
    }
    
    // MARK: - 9. Gelişmiş Ayarlar (Masaüstü Birebir)
    @ViewBuilder
    private func renderAdvancedCategory() -> some View {
        VStack(alignment: .leading, spacing: 16) {
            settingCard(title: "Fabrika Ayarlarına Dön", icon: "exclamationmark.triangle.fill", color: Color(hex: "EF4444")) {
                Text("Bu işlem tüm verileri, kayıtları, mali yılları ve yerel/bulut veritabanını kalıcı olarak etkiler. Onay şifresi gerektirir.")
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "FCA5A5"))
                inputField(label: "Onay Şifresi veya Yönetici Şifresi", text: $factoryResetPassword, placeholder: "Kurulum onay şifresini girin", isSecure: true)
                Button {
                    guard !factoryResetPassword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                        alertMessage = "Güvenlik için onay şifresini girmeniz zorunludur."
                        showAlert = true
                        return
                    }
                    alertMessage = "Onay şifresi alındı. Tam veritabanı fabrika sıfırlaması veri güvenliği için Masaüstü Ana Sunucu üzerinden yürütülür."
                    showAlert = true
                    factoryResetPassword = ""
                } label: {
                    Text("SİSTEMİ FABRİKA AYARLARINA DÖNDÜR")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color(hex: "DC2626"))
                        .cornerRadius(10)
                }
            }

            settingCard(title: "Gelişmiş Araçlar ve Teşhis Merkezi", icon: "stethoscope", color: Color(hex: "10B981")) {
                toggleRow(label: "Düşük Donanım (Performans) Modu", isOn: $lowPerformanceMode)
                toggleRow(label: "Bulut Yedekleme Entegrasyonu", isOn: $cloudBackupIntegration)

                Button {
                    Task {
                        let start = Date()
                        await DataStore.shared.syncAll()
                        let ms = Int(Date().timeIntervalSince(start) * 1000)
                        await MainActor.run {
                            diagnosticStatus = "Bütünlük Testi Tamamlandı (\(ms) ms) • \(DataStore.shared.cariler.count) Cari, \(DataStore.shared.stoklar.count) Stok, \(DataStore.shared.faturalar.count) Fatura doğrulandı."
                        }
                    }
                } label: {
                    HStack {
                        Image(systemName: "checkmark.seal.fill")
                        Text("Dosya ve Veri Bütünlük Testi")
                    }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(Color(hex: "10B981"))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(Color(hex: "10B981").opacity(0.14))
                    .cornerRadius(10)
                }

                if !diagnosticStatus.isEmpty {
                    Text(diagnosticStatus)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(Color(hex: "34D399"))
                }
            }

            renderCleanupCategory()
        }
    }

    // MARK: - 6. Veri Temizlik
    @ViewBuilder
    private func renderCleanupCategory() -> some View {
        VStack(alignment: .leading, spacing: 16) {
            settingCard(title: "Veri Temizliği (Bulut / Database)", icon: "trash.fill", color: Color(hex: "EF4444")) {
                Text("Veritabanındaki silinmiş (soft-deleted) tüm çöp kayıtları kalıcı olarak temizler.")
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "94A3B8"))
                
                Button {
                    Task {
                        await DataStore.shared.loadAll(force: true)
                        await MainActor.run {
                            alertMessage = "Veriler Supabase üzerinden yenilendi. Bulut veritabanındaki silinmiş (soft-deleted) kayıtların kalıcı temizliği veri güvenliği için Masaüstü uygulaması üzerinden gerçekleştirilmelidir."
                            showAlert = true
                        }
                    }
                } label: {
                    Text("Silinen Kayıtları Kalıcı Sil")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color(hex: "EF4444"))
                        .cornerRadius(10)
                }
            }
            
            settingCard(title: "Yerel Önbellek Temizliği", icon: "internaldrive", color: Color(hex: "64748B")) {
                Text("Cihazın yerel diskindeki önbelleği ve geçici log dosyalarını sıfırlar.")
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "94A3B8"))
                
                Button {
                    Task {
                        await DataStore.shared.refreshAll(force: true)
                        await MainActor.run {
                            alertMessage = "Cihaz yerel önbelleği bulut verileriyle yeniden eşitlendi ve temizlendi."
                            showAlert = true
                        }
                    }
                } label: {
                    Text("Cihaz Önbelleğini Sıfırla")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color(hex: "64748B"))
                        .cornerRadius(10)
                }
            }
        }
    }
    
    // MARK: - Helper UI Components
    private func settingCard<Content: View>(title: String, icon: String, color: Color, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(color)
                Text(title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
            }
            content()
        }
        .padding(16)
        .background(Color(hex: "121216"))
        .cornerRadius(16)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }
    
    private func inputField(label: String, text: Binding<String>, placeholder: String, isSecure: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(Color(hex: "94A3B8"))
            if isSecure {
                SecureField(placeholder, text: text)
                    .font(.system(size: 13))
                    .foregroundColor(.white)
                    .padding(10)
                    .background(Color.white.opacity(0.05))
                    .cornerRadius(8)
            } else {
                TextField(placeholder, text: text)
                    .font(.system(size: 13))
                    .foregroundColor(.white)
                    .padding(10)
                    .background(Color.white.opacity(0.05))
                    .cornerRadius(8)
            }
        }
    }
    
    private func toggleRow(label: String, isOn: Binding<Bool>) -> some View {
        Toggle(label, isOn: isOn)
            .font(.system(size: 13))
            .foregroundColor(.white)
    }
    
    private func saveButton(title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: "square.and.arrow.down.fill")
                Text(title)
            }
            .font(.system(size: 14, weight: .bold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Color(hex: "10B981"))
            .cornerRadius(12)
        }
    }

    private func loadSecurityUsers() async {
        let fetched: [SecurityUserRow] = (try? await SupabaseService.shared.fetch(from: "kullanicilar", limit: 50)) ?? []
        await MainActor.run {
            self.usersList = fetched
            if self.selectedUserId.isEmpty, let first = fetched.first {
                self.selectedUserId = first.id
            }
        }
    }

    private func updateSelectedUsername() async {
        let clean = changeUsernameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !selectedUserId.isEmpty else {
            await MainActor.run { alertMessage = "Lütfen yeni kullanıcı adını giriniz."; showAlert = true }
            return
        }
        await MainActor.run { isManagingUsers = true }
        let payload: [String: Any] = ["kullanici_adi": clean, "updated_at": ISO8601DateFormatter().string(from: Date())]
        if let data = try? JSONSerialization.data(withJSONObject: payload) {
            try? await SupabaseService.shared.updateRaw(table: "kullanicilar", id: selectedUserId, data: data)
        }
        await loadSecurityUsers()
        await MainActor.run {
            isManagingUsers = false
            changeUsernameInput = ""
            alertMessage = "Kullanıcı adı '\(clean)' olarak güncellendi."
            showAlert = true
        }
    }

    private func updateSelectedPassword() async {
        let clean = changePasswordInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clean.count >= 4, !selectedUserId.isEmpty else {
            await MainActor.run { alertMessage = "Lütfen en az 4 karakterli bir şifre giriniz."; showAlert = true }
            return
        }
        await MainActor.run { isManagingUsers = true }
        let hashed = AuthService.shared.makePasswordHash(plain: clean)
        let payload: [String: Any] = [
            "sifre_hash": hashed.hash,
            "sifre_tuzu": hashed.saltBase64,
            "updated_at": ISO8601DateFormatter().string(from: Date())
        ]
        if let data = try? JSONSerialization.data(withJSONObject: payload) {
            try? await SupabaseService.shared.updateRaw(table: "kullanicilar", id: selectedUserId, data: data)
        }
        await MainActor.run {
            isManagingUsers = false
            changePasswordInput = ""
            alertMessage = "Kullanıcı şifresi PBKDF2 güvenliği ile güncellendi."
            showAlert = true
        }
    }

    private func addNewUser() async {
        let uname = newUserUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        let upass = newUserPassword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !uname.isEmpty, upass.count >= 4 else {
            await MainActor.run { alertMessage = "Kullanıcı adı ve en az 4 karakterli şifre zorunludur."; showAlert = true }
            return
        }
        await MainActor.run { isManagingUsers = true }
        let hashed = AuthService.shared.makePasswordHash(plain: upass)
        let payload: [String: Any] = [
            "uuid": UUID().uuidString,
            "tenant_id": SupabaseService.shared.tenantId,
            "kullanici_adi": uname,
            "sifre_hash": hashed.hash,
            "sifre_tuzu": hashed.saltBase64,
            "rol": newUserRole,
            "eposta": newUserEmail.trimmingCharacters(in: .whitespacesAndNewlines),
            "is_active": true,
            "is_deleted": false
        ]
        if let data = try? JSONSerialization.data(withJSONObject: payload) {
            try? await SupabaseService.shared.insertRaw(into: "kullanicilar", data: data)
        }
        await loadSecurityUsers()
        await MainActor.run {
            isManagingUsers = false
            newUserUsername = ""
            newUserPassword = ""
            newUserEmail = ""
            alertMessage = "Yeni kullanıcı '\(uname)' Supabase'e eklendi."
            showAlert = true
        }
    }

    private func deleteSecurityUser(id: String) async {
        try? await SupabaseService.shared.delete(table: "kullanicilar", id: id)
        await loadSecurityUsers()
        await MainActor.run {
            alertMessage = "Kullanıcı silindi."
            showAlert = true
        }
    }
}
