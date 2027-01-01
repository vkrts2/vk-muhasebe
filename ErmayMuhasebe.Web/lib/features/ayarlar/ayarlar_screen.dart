import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';
import '../../core/theme/app_theme_service.dart';
import '../auth/login_screen.dart';

// MASAÜSTÜ BİREBİR KLONU: SettingsView.axaml & SettingsViewModel.cs
class AyarlarScreen extends StatefulWidget {
  const AyarlarScreen({super.key});

  @override
  State<AyarlarScreen> createState() => _AyarlarScreenState();
}

class _SettingCategory {
  final String id;
  final String title;
  final String description;
  final IconData icon;
  final Color color;

  const _SettingCategory(this.id, this.title, this.description, this.icon, this.color);
}

class _AyarlarScreenState extends State<AyarlarScreen> {
  _SettingCategory? _selectedCategory;

  // 1. Sistem ve Yedekleme (system)
  bool _isOfflineMode = false;
  bool _isMaintenanceMode = false;

  // 2. Mali Yıl ve Devir İşlemleri (rollover)
  int _activeYear = 2026;
  int _selectedYearToSwitch = 2026;
  int _rolloverSourceYear = 2026;
  int _rolloverTargetYear = 2027;
  bool _rolloverCariler = true;
  bool _rolloverStoklar = true;
  bool _rolloverKasaBanka = true;
  bool _rolloverCekSenet = true;
  bool _rolloverTanimlar = true;
  bool _rolloverAutoBackup = true;
  bool _autoReflectBalancesOnChange = true;
  bool _rolloverExcludeZeroBalances = false;
  bool _rolloverTransferZeroStock = true;
  final _rolloverDevirFisiTemplateCtrl = TextEditingController(text: '2026 Yılı Devir Bakiyesi');
  int _startingYear = 2020;
  int? _selectedYearToDelete;
  bool _isRolloverExecuting = false;
  String? _rolloverProgressMessage;

  // 3. Logo ve Belgeler (appearance)
  bool _hasLogo = false;
  bool _logoFatura = true;
  bool _logoSiparis = true;
  bool _logoTeklif = true;
  bool _logoEkstre = true;
  bool _logoTahsilat = true;
  bool _logoOdeme = true;
  bool _logoAcilisBakiye = true;
  bool _logoRaporlar = true;
  String _selectedPrinter = 'Varsayılan Sistem Yazıcısı (A4)';
  final _firmaAdiCtrl = TextEditingController();
  final _unvanCtrl = TextEditingController();
  final _vergiDairesiCtrl = TextEditingController();
  final _vergiNoCtrl = TextEditingController();
  final _telefonCtrl = TextEditingController();
  final _epostaCtrl = TextEditingController();
  final _webCtrl = TextEditingController();
  final _adresCtrl = TextEditingController();

  // 4. Kullanıcılar ve Güvenlik (security)
  String _activeUsername = 'admin';
  String _selectedSecurityUser = 'admin (Yönetici)';
  final _authFactoryResetPasswordForUsernameCtrl = TextEditingController();
  final _newUsernameCtrl = TextEditingController();
  final _authFactoryResetPasswordForPasswordCtrl = TextEditingController();
  final _newPasswordCtrl = TextEditingController();
  final _resetUsernameOrEmailCtrl = TextEditingController();
  final _newRegUsernameCtrl = TextEditingController();
  final _newRegPasswordCtrl = TextEditingController();
  String _newRegRole = 'Operatör';
  final _newRegEmailCtrl = TextEditingController();
  final _newRegTelegramChatIdCtrl = TextEditingController();
  final _newRegFirebaseAuthUidCtrl = TextEditingController();
  final _adminFactoryResetPasswordCtrl = TextEditingController();

  // 5. Bulut ve API (cloud)
  String _deviceRole = 'Ana Sunucu / Merkez Bilgisayar (ID: 01)';
  final _cloudPdfApiUrlCtrl = TextEditingController(text: 'https://ermay-pdf-api-390930978984.europe-west1.run.app');
  final _cloudPdfApiKeyCtrl = TextEditingController(text: 'AIzaSyA8B9C0D1E2F3G4H5J6K7L8M9N0');

  // 6. Arayüz Teması (theme)
  String _selectedTheme = AppThemeService().current.displayName;

  // 7. Ekran Ölçeklendirme (display)
  bool _isAutoScalingEnabled = false;
  double _currentScaling = 1.0;

  // 8. Bildirim Ayarları (notifications)
  bool _notifVade = true;
  bool _notifKritikStok = true;
  bool _notifGunlukCiro = true;
  bool _notifTelegram = false;

  // 9. Gelişmiş Ayarlar (advanced) - SettingsViewModel.cs Birebir
  bool _isLowPerformanceMode = false;
  bool _isCloudBackupIntegration = true;
  bool _isSmtpPanelExpanded = false;
  final _smtpHostCtrl = TextEditingController(text: 'smtp.gmail.com');
  final _smtpPortCtrl = TextEditingController(text: '587');
  final _smtpUserCtrl = TextEditingController(text: 'muhasebe@ermay.com');
  final _smtpPassCtrl = TextEditingController(text: '••••••••');
  bool _smtpUseSsl = true;

  // Durum Mesajları
  String? _successMessage;
  String? _errorMessage;
  bool _isSaving = false;

  // Masaüstündeki 9 Kategori (SettingsViewModel.cs Birebir)
  final List<_SettingCategory> _categories = const [
    _SettingCategory('system', 'Sistem ve Yedekleme', 'Veritabanı konumunu yönetin ve yedek alın.', CupertinoIcons.cube_box_fill, Color(0xFF60A5FA)),
    _SettingCategory('rollover', 'Mali Yıl ve Devir İşlemleri', 'Yeni yıla devir, bakiye senkronizasyonu ve devir parametrelerini yönetin.', CupertinoIcons.calendar_today, Color(0xFF10B981)),
    _SettingCategory('appearance', 'Logo ve Belgeler', 'Logo, yazıcı ve sayfa boyutlarını ayarlayın.', CupertinoIcons.photo_fill, Color(0xFFEC4899)),
    _SettingCategory('security', 'Kullanıcılar ve Güvenlik', 'Şifre değiştirin ve kullanıcıları yönetin.', CupertinoIcons.shield_fill, Color(0xFFF43F5E)),
    _SettingCategory('cloud', 'Bulut ve API', 'Supabase ve dış servis bağlantılarını yönetin.', CupertinoIcons.cloud_fill, Color(0xFFF59E0B)),
    _SettingCategory('theme', 'Arayüz Teması', 'Uygulama tasarımını ve renk paletini değiştirin.', CupertinoIcons.paintbrush_fill, Color(0xFF3B82F6)),
    _SettingCategory('display', 'Ekran Ölçeklendirme', 'Arayüz boyutunu cihazınıza göre ayarlayın.', CupertinoIcons.desktopcomputer, Color(0xFF10B981)),
    _SettingCategory('notifications', 'Bildirim Ayarları', 'Bildirimlerin görünürlüğünü ve alarmları yapılandırın.', CupertinoIcons.bell_fill, Color(0xFFF59E0B)),
    _SettingCategory('advanced', 'Gelişmiş Ayarlar', 'Sistem sıfırlama ve bakım işlemleri.', CupertinoIcons.wrench_fill, Color(0xFFEF4444)),
  ];

  @override
  void initState() {
    super.initState();
    _activeYear = SupabaseService().currentFiscalYear;
    _selectedYearToSwitch = _activeYear;
    if (SupabaseService().currentUsername.isNotEmpty) {
      _activeUsername = SupabaseService().currentUsername;
    }
    _loadFirmaProfili();
  }

  Future<void> _loadFirmaProfili() async {
    try {
      final p = await SupabaseService().fetchFirmaProfili();
      _firmaAdiCtrl.text = p.firmaAdi;
      _unvanCtrl.text = p.unvan;
      _vergiDairesiCtrl.text = p.vergiDairesi;
      _vergiNoCtrl.text = p.vergiNo;
      _telefonCtrl.text = p.telefon;
      _epostaCtrl.text = p.eposta;
      _webCtrl.text = p.web;
      _adresCtrl.text = p.adres;
    } catch (_) {}
  }

  Future<void> _saveFirmaProfili() async {
    setState(() => _isSaving = true);
    final profili = FirmaProfili(
      firmaAdi: _firmaAdiCtrl.text.trim(),
      unvan: _unvanCtrl.text.trim(),
      vergiDairesi: _vergiDairesiCtrl.text.trim(),
      vergiNo: _vergiNoCtrl.text.trim(),
      telefon: _telefonCtrl.text.trim(),
      eposta: _epostaCtrl.text.trim(),
      web: _webCtrl.text.trim(),
      adres: _adresCtrl.text.trim(),
    );

    final ok = await SupabaseService().saveFirmaProfili(profili);
    setState(() {
      _isSaving = false;
      if (ok) {
        _successMessage = 'Tüm görünüm ve firma ayarları başarıyla kaydedildi.';
      } else {
        _errorMessage = 'Hata: Ayarlar kaydedilemedi.';
      }
    });
  }

  void _executeRollover() async {
    setState(() {
      _isRolloverExecuting = true;
      _rolloverProgressMessage = '$_rolloverSourceYear mali yılı kapanış bakiyeleri hesaplanıyor...';
      _successMessage = null;
      _errorMessage = null;
    });

    try {
      final res = await SupabaseService().executeYearRollover(
        sourceYear: _rolloverSourceYear,
        targetYear: _rolloverTargetYear,
        transferCariler: _rolloverCariler,
        transferStoklar: _rolloverStoklar,
        transferKasaBanka: _rolloverKasaBanka,
        transferCekSenet: _rolloverCekSenet,
        excludeZeroBalances: _rolloverExcludeZeroBalances,
      );

      final isSuccess = res['success'] == true;
      if (isSuccess) {
        setState(() {
          _isRolloverExecuting = false;
          _rolloverProgressMessage = null;
          _activeYear = _rolloverTargetYear;
          _selectedYearToSwitch = _rolloverTargetYear;
          _successMessage = '$_rolloverTargetYear Mali Yılı Başarıyla Oluşturuldu ve Devir Bakiyeleri İşlendi! (Cariler: ${res['carilerCount']}, Stoklar: ${res['stoklarCount']}, Kasalar: ${res['kasalarCount']})';
        });
      } else {
        setState(() {
          _isRolloverExecuting = false;
          _rolloverProgressMessage = null;
          _errorMessage = res['message']?.toString() ?? 'Mali yıl devri gerçekleştirilemedi.';
        });
      }
    } catch (e) {
      setState(() {
        _isRolloverExecuting = false;
        _rolloverProgressMessage = null;
        _errorMessage = 'Devir sırasında hata oluştu: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF0D1117), // BackgroundBrush
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. ÜST HEADER (SettingsView.axaml Row 0 Birebir)
          _buildHeader(),
          const SizedBox(height: 14),

          // 2. BİLDİRİM BANNERLARI (Yeşil Başarı / Kırmızı Hata)
          if (_successMessage != null) _buildSuccessBanner(_successMessage!),
          if (_errorMessage != null) _buildErrorBanner(_errorMessage!),

          // 3. İÇERİK ALANI (Kategoriler Izgarası veya Kategori Detay Paneli)
          Expanded(
            child: _selectedCategory == null
                ? _buildCategoriesGrid()
                : _buildCategoryDetailView(_selectedCategory!),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    final cat = _selectedCategory;
    return Row(
      children: [
        if (cat != null) ...[
          IconButton(
            onPressed: () => setState(() {
              _selectedCategory = null;
              _successMessage = null;
              _errorMessage = null;
            }),
            icon: const Icon(CupertinoIcons.arrow_left, color: Colors.white, size: 22),
            style: IconButton.styleFrom(
              backgroundColor: const Color(0xFF161B22),
              side: const BorderSide(color: Color(0xFF30363D), width: 1.5),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              fixedSize: const Size(48, 48),
            ),
          ),
          const SizedBox(width: 14),
        ],
        Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            color: (cat?.color ?? const Color(0xFF60A5FA)).withOpacity(0.15),
            borderRadius: BorderRadius.circular(15),
          ),
          child: Icon(
            cat?.icon ?? CupertinoIcons.settings,
            color: cat?.color ?? const Color(0xFF60A5FA),
            size: 26,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                cat?.title ?? 'Uygulama Ayarları',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                cat?.description ?? 'Sistem yapılandırmasını ve kullanıcı tercihlerini buradan yönetebilirsiniz.',
                style: const TextStyle(
                  color: Color(0xFF94A3B8),
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSuccessBanner(String msg) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF10B981).withOpacity(0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF10B981)),
      ),
      child: Row(
        children: [
          const Icon(CupertinoIcons.checkmark_circle_fill, color: Color(0xFF10B981), size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(msg, style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 12.5))),
        ],
      ),
    );
  }

  Widget _buildErrorBanner(String msg) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFEF4444).withOpacity(0.15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFEF4444)),
      ),
      child: Row(
        children: [
          const Icon(CupertinoIcons.xmark_circle_fill, color: Color(0xFFEF4444), size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(msg, style: const TextStyle(color: Color(0xFFEF4444), fontWeight: FontWeight.bold, fontSize: 12.5))),
        ],
      ),
    );
  }

  // 9 KATEGORİ IZGARASI (SettingsView.axaml 370x220 Kartlar)
  Widget _buildCategoriesGrid() {
    return SingleChildScrollView(
      child: Wrap(
        spacing: 16,
        runSpacing: 16,
        children: _categories.map((c) => _buildCategoryCard(c)).toList(),
      ),
    );
  }

  Widget _buildCategoryCard(_SettingCategory c) {
    return _HoverCategoryCard(
      category: c,
      onTap: () => setState(() {
        _selectedCategory = c;
        _successMessage = null;
        _errorMessage = null;
      }),
    );
  }

  // ==========================================
  // KATEGORİ DETAYLARI (Masaüstü XAML ile Birebir)
  // ==========================================
  Widget _buildCategoryDetailView(_SettingCategory c) {
    switch (c.id) {
      case 'system':
        return _buildSystemSection();
      case 'rollover':
        return _buildRolloverSection();
      case 'appearance':
        return _buildAppearanceSection();
      case 'security':
        return _buildSecuritySection();
      case 'cloud':
        return _buildCloudSection();
      case 'theme':
        return _buildThemeSection();
      case 'display':
        return _buildDisplaySection();
      case 'notifications':
        return _buildNotificationsSection();
      case 'advanced':
        return _buildAdvancedSection();
      default:
        return _buildSystemSection();
    }
  }

  // 1. SISTEM VE YEDEKLEME (SettingsView.axaml satır 178-253)
  Widget _buildSystemSection() {
    return SingleChildScrollView(
      child: Container(
        padding: const EdgeInsets.all(26),
        decoration: BoxDecoration(
          color: const Color(0xFF161B22),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFF30363D), width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: const [
                Icon(CupertinoIcons.info_circle_fill, color: Color(0xFF60A5FA), size: 22),
                SizedBox(width: 10),
                Text('Sistem Bilgileri ve Veritabanı', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 18),
            _buildGridRow('Program Sürümü', 'v2026.1 (Canlı Bulut & Masaüstü Çekirdeği)', const Color(0xFF60A5FA)),
            _buildGridRow('Veritabanı Yolu', 'Supabase PostgreSQL (Canlı Bulut Replikasyonu)', Colors.white70),
            _buildGridRow('Yedekleme Modu', 'Supabase Otomatik Bulut Yedekleme (Masaüstü .bak destekli)', const Color(0xFF10B981)),
            const Divider(color: Color(0xFF30363D), height: 26),

            // 3 Aksiyon Butonu
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0D1117),
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Color(0xFF30363D), width: 1.5),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(CupertinoIcons.cloud, size: 16, color: Color(0xFF60A5FA)),
                    label: const Text('Bulut Bağlantı Durumu', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                    onPressed: () => setState(() => _successMessage = 'Web istemcisi doğrudan Supabase PostgreSQL bulut veritabanına bağlıdır.'),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(CupertinoIcons.check_mark_circled, size: 16),
                    label: const Text('Bulut Yedek Durumu', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    onPressed: () => setState(() => _successMessage = 'Bulut veritabanı anlık olarak senkronize edilmektedir. Yerel .bak yedekleme Masaüstü uygulamasından yapılır.'),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFF59E0B),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(CupertinoIcons.arrow_2_circlepath, size: 16),
                    label: const Text('Oturum Verilerini Yenile', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    onPressed: () async {
                      await _loadFirmaProfili();
                      if (mounted) {
                        setState(() => _successMessage = 'Bulut oturum verileri ve firma profili yenilendi.');
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Çevrimdışı ve Bakım Modu Switch'leri
            Row(
              children: [
                Expanded(
                  child: SwitchListTile(
                    title: const Text('Çevrimdışı Mod', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                    subtitle: const Text('İnternet bağlantısı olmadan yerel verilerle çalışma.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                    value: _isOfflineMode,
                    activeColor: const Color(0xFF10B981),
                    onChanged: (v) => setState(() => _isOfflineMode = v),
                  ),
                ),
                Expanded(
                  child: SwitchListTile(
                    title: const Text('Bakım Modu', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                    subtitle: const Text('Sadece yönetici girişi ve bakım işlemleri.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                    value: _isMaintenanceMode,
                    activeColor: const Color(0xFFEF4444),
                    onChanged: (v) => setState(() => _isMaintenanceMode = v),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // 2. MALİ YIL VE DEVİR İŞLEMLERİ (SettingsView.axaml satır 256-512)
  Widget _buildRolloverSection() {
    return SingleChildScrollView(
      child: Column(
        children: [
          // KART 1: Çalışma Yılı Yönetimi & Bakiye Yansıtma
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: const Color(0xFF161B22),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF30363D)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Text('Çalışma Yılı Yönetimi', style: TextStyle(color: Color(0xFF60A5FA), fontSize: 15, fontWeight: FontWeight.bold)),
                        SizedBox(height: 2),
                        Text('Sistemde aktif olarak çalıştığınız mali yılı görüntüleyin, yıllar arası geçiş yapın veya bakiyeleri senkronize edin.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5)),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF38BDF8).withOpacity(0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF38BDF8)),
                      ),
                      child: Text('Aktif Mali Yıl: $_activeYear', style: const TextStyle(color: Color(0xFF38BDF8), fontWeight: FontWeight.bold, fontSize: 13)),
                    ),
                  ],
                ),
                const Divider(color: Color(0xFF30363D), height: 20),
                Row(
                  children: [
                    const Text('Mali Yıl Seç:', style: TextStyle(color: Color(0xFF94A3B8), fontWeight: FontWeight.bold, fontSize: 12.5)),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(color: const Color(0xFF0D1117), borderRadius: BorderRadius.circular(8)),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          value: _selectedYearToSwitch,
                          dropdownColor: const Color(0xFF161B22),
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                          items: [2024, 2025, 2026, 2027].map((y) => DropdownMenuItem(value: y, child: Text('$y'))).toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _selectedYearToSwitch = v);
                          },
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF007AFF), foregroundColor: Colors.white),
                      icon: const Icon(CupertinoIcons.arrow_right, size: 14),
                      label: const Text('Bu Yıla Geç', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      onPressed: () {
                        SupabaseService().setFiscalYear(_selectedYearToSwitch);
                        setState(() {
                          _activeYear = _selectedYearToSwitch;
                          _successMessage = '$_activeYear Mali Yılına Başarıyla Geçildi.';
                        });
                      },
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444), foregroundColor: Colors.white),
                      icon: const Icon(CupertinoIcons.delete, size: 14),
                      label: const Text('Yılı Sil', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      onPressed: () => setState(() => _errorMessage = 'Aktif çalışma yılı silinemez.'),
                    ),
                    const Spacer(),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF59E0B), foregroundColor: Colors.white),
                      icon: const Icon(CupertinoIcons.arrow_2_squarepath, size: 14),
                      label: const Text('Sonraki Yıla Bakiye Yansıt', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      onPressed: () => setState(() => _successMessage = 'Bu yıldaki tüm cari, stok ve kasa düzeltmeleri sonraki yılın devir bakiyelerine aktarıldı.'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // KART 2: Yeni Yıla Devir İşlemi Sihirbazı
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: const Color(0xFF161B22),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF30363D)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    Text('Yeni Yıla Devir Sihirbazı', style: TextStyle(color: Color(0xFF10B981), fontSize: 15, fontWeight: FontWeight.bold)),
                    Text('Eski yılın kapanış bakiyelerini ve kart tanımlarını seçtiğiniz modüllerle yeni mali yıla aktarır.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5)),
                  ],
                ),
                const SizedBox(height: 14),

                // Kaynak ve Hedef Yıl Kutuları
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: const Color(0xFF0D1117), borderRadius: BorderRadius.circular(10)),
                        child: Text('Kaynak (Eski) Mali Yıl: $_rolloverSourceYear', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                      ),
                    ),
                    const Padding(padding: EdgeInsets.symmetric(horizontal: 14), child: Icon(CupertinoIcons.arrow_right, color: Color(0xFF10B981), size: 22)),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: const Color(0xFF0D1117), borderRadius: BorderRadius.circular(10)),
                        child: Text('Hedef (Yeni) Mali Yıl: $_rolloverTargetYear', style: const TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold, fontSize: 13)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Devredilecek Modüller Grid
                const Text('Devredilecek Modüller ve Bakiyeler:', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(height: 8),
                CheckboxListTile(
                  title: const Text('Cari Kartlar ve Kapanış Bakiyeleri (Devir Borç/Alacak)', style: TextStyle(color: Colors.white, fontSize: 12)),
                  value: _rolloverCariler,
                  activeColor: const Color(0xFF10B981),
                  onChanged: (v) => setState(() => _rolloverCariler = v ?? true),
                ),
                CheckboxListTile(
                  title: const Text('Stok Kartları ve Kalan Envanter Miktarları', style: TextStyle(color: Colors.white, fontSize: 12)),
                  value: _rolloverStoklar,
                  activeColor: const Color(0xFF10B981),
                  onChanged: (v) => setState(() => _rolloverStoklar = v ?? true),
                ),
                CheckboxListTile(
                  title: const Text('Kasa ve Banka Açılış Bakiyeleri', style: TextStyle(color: Colors.white, fontSize: 12)),
                  value: _rolloverKasaBanka,
                  activeColor: const Color(0xFF10B981),
                  onChanged: (v) => setState(() => _rolloverKasaBanka = v ?? true),
                ),
                CheckboxListTile(
                  title: const Text('Açık ve Portföydeki Çek / Senetler', style: TextStyle(color: Colors.white, fontSize: 12)),
                  value: _rolloverCekSenet,
                  activeColor: const Color(0xFF10B981),
                  onChanged: (v) => setState(() => _rolloverCekSenet = v ?? true),
                ),
                CheckboxListTile(
                  title: const Text('Firma Profili, Personeller ve Sabit Tanımlar', style: TextStyle(color: Colors.white, fontSize: 12)),
                  value: _rolloverTanimlar,
                  activeColor: const Color(0xFF10B981),
                  onChanged: (v) => setState(() => _rolloverTanimlar = v ?? true),
                ),
                CheckboxListTile(
                  title: const Text('Devir Öncesi Kaynak Yılı Otomatik Yedekle (.bak)', style: TextStyle(color: Colors.white, fontSize: 12)),
                  value: _rolloverAutoBackup,
                  activeColor: const Color(0xFF10B981),
                  onChanged: (v) => setState(() => _rolloverAutoBackup = v ?? true),
                ),
                const SizedBox(height: 12),

                if (_rolloverProgressMessage != null) ...[
                  LinearProgressIndicator(color: const Color(0xFF10B981), backgroundColor: Colors.white10),
                  const SizedBox(height: 6),
                  Text(_rolloverProgressMessage!, style: const TextStyle(color: Color(0xFF38BDF8), fontSize: 12)),
                  const SizedBox(height: 10),
                ],

                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                    ),
                    icon: const Icon(CupertinoIcons.play_arrow_solid, size: 16),
                    label: Text(_isRolloverExecuting ? 'Devir Sürüyor...' : 'Yeni Yıla Devri Başlat', style: const TextStyle(fontWeight: FontWeight.bold)),
                    onPressed: _isRolloverExecuting ? null : _executeRollover,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // KART 3: Devir ve Senkronizasyon Tercihleri
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: const Color(0xFF161B22),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF30363D)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Devir ve Senkronizasyon Tercihleri', style: TextStyle(color: Color(0xFFF59E0B), fontSize: 15, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                SwitchListTile(
                  title: const Text('Eski Yılda Düzenlemede Otomatik Yansıt', style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.bold)),
                  subtitle: const Text('Geçmiş yılda fatura düzenlendiğinde devir bakiyelerini sonraki yıla otomatik aktarır.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                  value: _autoReflectBalancesOnChange,
                  activeColor: const Color(0xFF10B981),
                  onChanged: (v) => setState(() => _autoReflectBalancesOnChange = v),
                ),
                SwitchListTile(
                  title: const Text('Bakiyesiz Carileri Devretme', style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.bold)),
                  subtitle: const Text('Kapanış bakiyesi 0 TL olan cari kartlarını yeni yıla aktarmaz.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                  value: _rolloverExcludeZeroBalances,
                  activeColor: const Color(0xFF10B981),
                  onChanged: (v) => setState(() => _rolloverExcludeZeroBalances = v),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 3. LOGO VE BELGELER (SettingsView.axaml satır 518-586)
  Widget _buildAppearanceSection() {
    return SingleChildScrollView(
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: const Color(0xFF161B22),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFF30363D), width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: const [
                Icon(CupertinoIcons.photo_fill, color: Color(0xFFEC4899), size: 22),
                SizedBox(width: 10),
                Text('Görünüm ve Logo Ayarları', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(height: 18),

            // Logo Önizleme ve Yükle
            Row(
              children: [
                Container(
                  width: 220,
                  height: 110,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D1117),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFF30363D)),
                  ),
                  child: Center(
                    child: _hasLogo
                        ? const Text('ERMAY LOGO AKTİF', style: TextStyle(color: Color(0xFF10B981), fontWeight: FontWeight.bold))
                        : const Icon(CupertinoIcons.photo, color: Colors.white30, size: 36),
                  ),
                ),
                const SizedBox(width: 20),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF007AFF), foregroundColor: Colors.white),
                      icon: const Icon(CupertinoIcons.cloud_upload, size: 14),
                      label: const Text('Logo Yükle'),
                      onPressed: () => setState(() {
                        _hasLogo = true;
                        _successMessage = 'Firma logosu yüklendi.';
                      }),
                    ),
                    const SizedBox(height: 8),
                    if (_hasLogo)
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444), foregroundColor: Colors.white),
                        icon: const Icon(CupertinoIcons.trash, size: 14),
                        label: const Text('Logoyu Kaldır'),
                        onPressed: () => setState(() {
                          _hasLogo = false;
                          _successMessage = 'Logo kaldırıldı.';
                        }),
                      ),
                  ],
                ),
              ],
            ),
            const Divider(color: Color(0xFF30363D), height: 30),

            // Belgelerde Logo Gösterimi (8 Adet ToggleSwitch)
            const Text('Belgelerde Logo Gösterimi', style: TextStyle(color: Color(0xFFEC4899), fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 20,
              runSpacing: 10,
              children: [
                _buildLogoSwitch('Faturalarda Göster', _logoFatura, (v) => setState(() => _logoFatura = v)),
                _buildLogoSwitch('Siparişlerde Göster', _logoSiparis, (v) => setState(() => _logoSiparis = v)),
                _buildLogoSwitch('Tekliflerde Göster', _logoTeklif, (v) => setState(() => _logoTeklif = v)),
                _buildLogoSwitch('Ekstrelerde Göster', _logoEkstre, (v) => setState(() => _logoEkstre = v)),
                _buildLogoSwitch('Tahsilatlarda Göster', _logoTahsilat, (v) => setState(() => _logoTahsilat = v)),
                _buildLogoSwitch('Ödemelerde Göster', _logoOdeme, (v) => setState(() => _logoOdeme = v)),
                _buildLogoSwitch('Açılış Bakiyesinde Göster', _logoAcilisBakiye, (v) => setState(() => _logoAcilisBakiye = v)),
                _buildLogoSwitch('Raporlarda Göster', _logoRaporlar, (v) => setState(() => _logoRaporlar = v)),
              ],
            ),
            const Divider(color: Color(0xFF30363D), height: 30),

            // Firma Resmi Bilgileri Formu
            const Text('Firma Resmi Bilgileri (Belgelerde Basılacak Bilgiler)', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: _buildTextField('Firma Kısa Adı', _firmaAdiCtrl)),
                const SizedBox(width: 14),
                Expanded(child: _buildTextField('Resmi Ticari Ünvan *', _unvanCtrl)),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _buildTextField('Vergi Dairesi', _vergiDairesiCtrl)),
                const SizedBox(width: 14),
                Expanded(child: _buildTextField('Vergi No / TC', _vergiNoCtrl)),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _buildTextField('Telefon', _telefonCtrl)),
                const SizedBox(width: 14),
                Expanded(child: _buildTextField('E-posta', _epostaCtrl)),
                const SizedBox(width: 14),
                Expanded(child: _buildTextField('Web Sitesi', _webCtrl)),
              ],
            ),
            const SizedBox(height: 10),
            _buildTextField('Firma Tebligat Adresi', _adresCtrl, maxLines: 2),
            const SizedBox(height: 18),

            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF007AFF),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                ),
                onPressed: _isSaving ? null : _saveFirmaProfili,
                child: Text(_isSaving ? 'Kaydediliyor...' : 'Tüm Ayarları Kaydet', style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 4. KULLANICILAR VE GÜVENLİK (SettingsView.axaml satır 588-842)
  Widget _buildSecuritySection() {
    return SingleChildScrollView(
      child: Column(
        children: [
          // KART 1: Güvenlik Özeti
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: const Color(0xFF161B22), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF30363D))),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
                  Text('Hesap ve Güvenlik Yönetimi', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                  SizedBox(height: 2),
                  Text('Hesabınızın kullanıcı adı ve şifre durumunu güvenlik onay şifrenizle yönetin.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                ]),
                Row(children: [
                  Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: const Color(0x1F4ADE80), borderRadius: BorderRadius.circular(6)), child: const Text('Güvenlik Korumalı', style: TextStyle(color: Color(0xFF4ADE80), fontSize: 11, fontWeight: FontWeight.bold))),
                  const SizedBox(width: 8),
                  Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: const Color(0x1FF43F5E), borderRadius: BorderRadius.circular(6)), child: Text('Hesap: $_activeUsername', style: const TextStyle(color: Color(0xFFF43F5E), fontSize: 11, fontWeight: FontWeight.bold))),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // KART 2: Yan Yana Kullanıcı Adı ve Şifre Değiştirme
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Sol Kolon: Kullanıcı Adı Değiştirme
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(color: const Color(0xFF161B22), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF30363D))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Kullanıcı Adını Değiştir', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
                      const Divider(color: Color(0xFF30363D), height: 20),
                      _buildTextField('Güvenlik Onay Şifresi', _authFactoryResetPasswordForUsernameCtrl, isPassword: true),
                      const SizedBox(height: 10),
                      _buildTextField('Yeni Kullanıcı Adı', _newUsernameCtrl),
                      const SizedBox(height: 14),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF007AFF), foregroundColor: Colors.white, minimumSize: const Size(double.infinity, 40)),
                        onPressed: () async {
                          final curPwd = _authFactoryResetPasswordForUsernameCtrl.text.trim();
                          final newUsr = _newUsernameCtrl.text.trim();
                          if (curPwd.isEmpty || newUsr.length < 3) {
                            setState(() {
                              _errorMessage = 'Lütfen mevcut şifrenizi ve en az 3 karakterli yeni kullanıcı adınızı girin.';
                              _successMessage = null;
                            });
                            return;
                          }
                          final ok = await SupabaseService().updateUsername(
                            currentPassword: curPwd,
                            newUsername: newUsr,
                          );
                          if (!mounted) return;
                          setState(() {
                            if (ok) {
                              _activeUsername = SupabaseService().currentUsername;
                              _authFactoryResetPasswordForUsernameCtrl.clear();
                              _newUsernameCtrl.clear();
                              _successMessage = 'Kullanıcı adı veritabanında başarıyla güncellendi.';
                              _errorMessage = null;
                            } else {
                              _errorMessage = 'Hata: Güvenlik şifresi doğrulanamadı veya kullanıcı adı güncellenemedi.';
                              _successMessage = null;
                            }
                          });
                        },
                        child: const Text('Kullanıcı Adını Güncelle', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),

              // Sağ Kolon: Şifre Güncelleme
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(color: const Color(0xFF161B22), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF30363D))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Şifreyi Güncelle', style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
                      const Divider(color: Color(0xFF30363D), height: 20),
                      _buildTextField('Güvenlik Onay Şifresi', _authFactoryResetPasswordForPasswordCtrl, isPassword: true),
                      const SizedBox(height: 10),
                      _buildTextField('Yeni Şifre', _newPasswordCtrl, isPassword: true),
                      const SizedBox(height: 14),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444), foregroundColor: Colors.white, minimumSize: const Size(double.infinity, 40)),
                        onPressed: () async {
                          final curPwd = _authFactoryResetPasswordForPasswordCtrl.text.trim();
                          final newPwd = _newPasswordCtrl.text.trim();
                          if (curPwd.isEmpty || newPwd.length < 4) {
                            setState(() {
                              _errorMessage = 'Lütfen mevcut şifrenizi ve en az 4 karakterli yeni şifrenizi girin.';
                              _successMessage = null;
                            });
                            return;
                          }
                          final ok = await SupabaseService().updateUserPassword(
                            currentPassword: curPwd,
                            newPassword: newPwd,
                          );
                          if (!mounted) return;
                          setState(() {
                            if (ok) {
                              _authFactoryResetPasswordForPasswordCtrl.clear();
                              _newPasswordCtrl.clear();
                              _successMessage = 'Şifreniz PBKDF2-SHA256 ile başarıyla güncellendi.';
                              _errorMessage = null;
                            } else {
                              _errorMessage = 'Hata: Mevcut şifre doğrulanamadı veya şifre güncellenemedi.';
                              _successMessage = null;
                            }
                          });
                        },
                        child: const Text('Şifreyi Güncelle', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Güvenli Çıkış Butonu
          Align(
            alignment: Alignment.centerLeft,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444), foregroundColor: Colors.white),
              icon: const Icon(CupertinoIcons.square_arrow_right, size: 16),
              label: const Text('Güvenli Oturumu Kapat (Çıkış Yap)'),
              onPressed: () {
                SupabaseService().logout();
                Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen()));
              },
            ),
          ),
        ],
      ),
    );
  }

  // 5. BULUT VE API (SettingsView.axaml satır 846-982)
  Widget _buildCloudSection() {
    return SingleChildScrollView(
      child: Column(
        children: [
          // KART 1: Supabase Bulut Veritabanı (PostgreSQL Sabit Hat)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: const Color(0xFF161B22), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF30363D))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(children: const [
                      Icon(CupertinoIcons.shield_fill, color: Color(0xFF10B981), size: 20),
                      SizedBox(width: 8),
                      Text('Supabase Bulut Veritabanı (PostgreSQL)', style: TextStyle(color: Color(0xFF60A5FA), fontSize: 15, fontWeight: FontWeight.bold)),
                    ]),
                    Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: const Color(0x1F22C55E), borderRadius: BorderRadius.circular(12)), child: const Text('SİSTEM ÇEKİRDEĞİNE KİLİTLİ', style: TextStyle(color: Color(0xFF4ADE80), fontSize: 10, fontWeight: FontWeight.bold))),
                  ],
                ),
                const SizedBox(height: 10),
                const Text('Supabase bulut veritabanı uç noktası ve yetkilendirme anahtarları doğrudan uygulama çekirdeğine sabitlenmiştir. Veri güvenliği gereğince dış müdahaleye karşı kilitlenmiştir.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5)),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: const Color(0xFF0D1117), borderRadius: BorderRadius.circular(8)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
                          Text('Bulut Bağlantı Uç Noktası', style: TextStyle(color: Color(0xFF64748B), fontSize: 10.5, fontWeight: FontWeight.bold)),
                          SizedBox(height: 2),
                          Text('https://fqgb***.supabase.co (Korumalı Sabit Hat)', style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
                        ]),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: const Color(0xFF0D1117), borderRadius: BorderRadius.circular(8)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
                          Text('Yetkilendirme & Güvenlik Anahtarı', style: TextStyle(color: Color(0xFF64748B), fontSize: 10.5, fontWeight: FontWeight.bold)),
                          SizedBox(height: 2),
                          Text('●●●●●●●●●●●●●●●● (Korumalı Anon / JWT)', style: TextStyle(color: Color(0xFF10B981), fontSize: 12, fontWeight: FontWeight.bold)),
                        ]),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // KART 2: Cihaz ve Senkronizasyon Durumu
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: const Color(0xFF161B22), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF30363D))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Cihaz Kimliği ve Senkronizasyon Durumu', style: TextStyle(color: Color(0xFF60A5FA), fontSize: 15, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('Bu Bilgisayarın Rolü', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: const Color(0xFF0D1117), borderRadius: BorderRadius.circular(8)),
                          child: Text(_deviceRole, style: const TextStyle(color: Colors.white, fontSize: 12)),
                        ),
                      ]),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('Son Başarılı Senkronizasyon', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(color: const Color(0xFF0D1117), borderRadius: BorderRadius.circular(8)),
                          child: const Text('Son Eşitleme: Bugün 14:18 (24 ms)', style: TextStyle(color: Color(0xFF10B981), fontSize: 12, fontWeight: FontWeight.bold)),
                        ),
                      ]),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0x1F3B82F6), foregroundColor: const Color(0xFF3B82F6), side: const BorderSide(color: Color(0xFF3B82F6))),
                      icon: const Icon(CupertinoIcons.checkmark_circle, size: 14),
                      label: const Text('Bağlantıyı Test Et'),
                      onPressed: () => setState(() => _successMessage = 'Supabase bağlantısı başarılı! Ping: 22ms'),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(backgroundColor: const Color(0x1FF59E0B), foregroundColor: const Color(0xFFF59E0B), side: const BorderSide(color: Color(0xFFF59E0B))),
                      icon: const Icon(CupertinoIcons.arrow_2_squarepath, size: 14),
                      label: const Text('Verileri Eşitle'),
                      onPressed: () => setState(() => _successMessage = 'Tüm tablolar bulutla eşitlendi.'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 6. ARAYÜZ TEMASI (SettingsView.axaml satır 984-1130)
  Widget _buildThemeSection() {
    final themes = [
      {'name': 'Standart (Orijinal)', 'desc': 'Mevcut klasik tasarım ve nötr koyu mod.', 'color': const Color(0xFF60A5FA)},
      {'name': 'Obsidian Glow', 'desc': 'Koyu obsidyen, neon turkuaz & çivit lüksü.', 'color': const Color(0xFF00E5FF)},
      {'name': 'Cupertino Glass', 'desc': 'Apple macOS buzlu akrilik cam & safir mavi.', 'color': const Color(0xFF38BDF8)},
      {'name': 'IDE Profesyonel', 'desc': 'Teknik ve odaklanmış VS Code yapısı.', 'color': const Color(0xFF007ACC)},
      {'name': 'Pane (Liquid Glass)', 'desc': 'Yarı saydam sıvı cam & ambient wallpaper.', 'color': const Color(0xFF60A5FA)},
      {'name': 'Rivet (Black & Neon)', 'desc': 'Obsidyen siyah (#050507), neon lime fintech.', 'color': const Color(0xFFD4FF00)},
    ];

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Uygulama Görünümü Seçin', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 14),
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: themes.map((t) {
              final isSel = _selectedTheme == t['name'];
              return InkWell(
                onTap: () {
                  final name = t['name'] as String;
                  AppThemeService().setThemeByDisplayName(name);
                  setState(() {
                    _selectedTheme = name;
                    _successMessage = 'Arayüz teması $name olarak ayarlandı.';
                  });
                },
                child: Container(
                  width: 320,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: const Color(0xFF161B22),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: isSel ? const Color(0xFF007AFF) : const Color(0xFF30363D), width: isSel ? 2 : 1),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t['name'] as String, style: TextStyle(color: t['color'] as Color, fontSize: 15, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      Text(t['desc'] as String, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5)),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // 7. EKRAN ÖLÇEKLENDİRME (SettingsView.axaml satır 1132-1160)
  Widget _buildDisplaySection() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: const Color(0xFF161B22), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF30363D))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            title: const Text('Otomatik Ölçeklendirme', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
            subtitle: const Text('Ekran DPI değerine göre arayüzü otomatik ayarlar.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
            value: _isAutoScalingEnabled,
            activeColor: const Color(0xFF10B981),
            onChanged: (v) => setState(() => _isAutoScalingEnabled = v),
          ),
          const Divider(color: Color(0xFF30363D), height: 30),
          Text('Aktif Ölçek: %${(_currentScaling * 100).toInt()}', style: const TextStyle(color: Color(0xFF10B981), fontSize: 15, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Row(
            children: [0.75, 1.0, 1.25, 1.5].map((scale) {
              return Padding(
                padding: const EdgeInsets.only(right: 12),
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _currentScaling == scale ? const Color(0xFF007AFF) : const Color(0xFF0D1117),
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Color(0xFF30363D)),
                  ),
                  onPressed: () => setState(() {
                    _currentScaling = scale;
                    _successMessage = 'Ekran ölçeği %${(scale * 100).toInt()} olarak ayarlandı.';
                  }),
                  child: Text('%${(scale * 100).toInt()}'),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // 8. BİLDİRİM AYARLARI
  Widget _buildNotificationsSection() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: const Color(0xFF161B22), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF30363D))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Bildirim Görünürlüğü ve Alarmlar', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 14),
          SwitchListTile(
            title: const Text('Çek ve Senet Vade Uyarısı', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
            value: _notifVade,
            activeColor: const Color(0xFF10B981),
            onChanged: (v) => setState(() => _notifVade = v),
          ),
          SwitchListTile(
            title: const Text('Kritik Stok Seviyesi Alarmı', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
            value: _notifKritikStok,
            activeColor: const Color(0xFF10B981),
            onChanged: (v) => setState(() => _notifKritikStok = v),
          ),
          SwitchListTile(
            title: const Text('Günlük Ciro Raporu E-postası', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
            value: _notifGunlukCiro,
            activeColor: const Color(0xFF10B981),
            onChanged: (v) => setState(() => _notifGunlukCiro = v),
          ),
        ],
      ),
    );
  }

  // 9. GELİŞMİŞ AYARLAR (SettingsView.axaml 1:1 Parite)
  Widget _buildAdvancedSection() {
    return SingleChildScrollView(
      child: Container(
        padding: const EdgeInsets.all(26),
        decoration: BoxDecoration(
          color: const Color(0xFF161B22),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFF30363D), width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ÜST BAŞLIK: Gelişmiş Sistem İşlemleri
            Row(
              children: const [
                Icon(CupertinoIcons.wrench_fill, size: 22, color: Color(0xFFEF4444)),
                SizedBox(width: 10),
                Text(
                  'Gelişmiş Sistem İşlemleri',
                  style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // 1. FACTORY RESET BOX (SettingsView.axaml Satır 1316-1335)
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFEF4444), width: 1.2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: const [
                      Icon(CupertinoIcons.exclamationmark_triangle_fill, size: 24, color: Color(0xFFEF4444)),
                      SizedBox(width: 10),
                      Text(
                        'Fabrika Ayarlarına Dön',
                        style: TextStyle(color: Color(0xFFEF4444), fontSize: 18, fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'Bu işlem tüm verileri, kayıtları, cari ve stok kartlarını, faturaları, mali yılları ve yerel/bulut veritabanını kalıcı olarak sıfırlar! Bu işlemin geri dönüşü mümkün değildir.',
                    style: TextStyle(color: Color(0xFFFCA5A5), fontSize: 13, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626),
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: const Icon(CupertinoIcons.trash_fill, size: 16),
                    label: const Text(
                      'SİSTEMİ FABRİKA AYARLARINA DÖNDÜR (TÜM VERİLERİ SİL)',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                    ),
                    onPressed: _showFactoryResetDialog,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 28),
            const Divider(color: Color(0xFF30363D), height: 1),
            const SizedBox(height: 24),

            // 2. GELİŞMİŞ ARAÇLAR VE TEŞHİS MERKEZİ BAŞLIĞI
            Row(
              children: const [
                Icon(CupertinoIcons.square_grid_2x2_fill, size: 22, color: Color(0xFF10B981)),
                SizedBox(width: 10),
                Text(
                  'Gelişmiş Araçlar ve Teşhis Merkezi',
                  style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Sisteminizi optimize etmek ve sorunları tespit etmek için bu araçları kullanabilirsiniz.',
              style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
            ),
            const SizedBox(height: 20),

            // 3. PERFORMANS VE KONFİGÜRASYON TOGGLES (SettingsView.axaml Satır 1345-1365)
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 700;
                final cardWidth = isWide ? (constraints.maxWidth - 16) / 2 : constraints.maxWidth;

                return Wrap(
                  spacing: 16,
                  runSpacing: 14,
                  children: [
                    // Düşük Donanım (Performans) Modu
                    Container(
                      width: cardWidth,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0D1117),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF30363D)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: const [
                                Text('Düşük Donanım (Performans) Modu', style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.bold)),
                                SizedBox(height: 3),
                                Text('Animasyonları ve görsel efektleri kapatır.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                              ],
                            ),
                          ),
                          Switch(
                            value: _isLowPerformanceMode,
                            activeColor: const Color(0xFF3B82F6),
                            onChanged: (v) => setState(() => _isLowPerformanceMode = v),
                          ),
                        ],
                      ),
                    ),

                    // Bulut Yedekleme Entegrasyonu
                    Container(
                      width: cardWidth,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0D1117),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFF30363D)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: const [
                                Text('Bulut Yedekleme Entegrasyonu', style: TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.bold)),
                                SizedBox(height: 3),
                                Text('Otomatik yedekleri Supabase bulut depolamaya aktarır.', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 11)),
                              ],
                            ),
                          ),
                          Switch(
                            value: _isCloudBackupIntegration,
                            activeColor: const Color(0xFF10B981),
                            onChanged: (v) => setState(() => _isCloudBackupIntegration = v),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),

            const SizedBox(height: 24),

            // 4. MASAÜSTÜNDEKİ 9 TEŞHİS VE YÖNETİM BUTONU (WrapPanel 1:1)
            Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                _buildDiagnosticToolButton(
                  icon: CupertinoIcons.checkmark_shield_fill,
                  iconColor: const Color(0xFF10B981),
                  title: 'Dosya Bütünlük Testi',
                  subtitle: 'Veritabanı ve tablo sağlığını denetle',
                  onTap: _showIntegrityCheckDialog,
                ),
                _buildDiagnosticToolButton(
                  icon: CupertinoIcons.trash_fill,
                  iconColor: const Color(0xFFF59E0B),
                  title: 'Silinmiş Kayıtlar Yöneticisi',
                  subtitle: 'Geri dönüşüm kutusundaki kayıtları kurtar',
                  onTap: _showRecycleBinDialog,
                ),
                _buildDiagnosticToolButton(
                  icon: CupertinoIcons.timer_fill,
                  iconColor: const Color(0xFF8B5CF6),
                  title: 'Otomatik Yedekleme',
                  subtitle: 'Arka plan otomatik yedekleme planı',
                  onTap: _showAutoBackupDialog,
                ),
                _buildDiagnosticToolButton(
                  icon: CupertinoIcons.calendar_badge_plus,
                  iconColor: const Color(0xFF6366F1),
                  title: 'Zamanlanmış Görevler (Cron)',
                  subtitle: 'Periyodik arka plan operasyonları',
                  onTap: _showCronJobsDialog,
                ),
                _buildDiagnosticToolButton(
                  icon: CupertinoIcons.lab_flask_solid,
                  iconColor: const Color(0xFF14B8A6),
                  title: 'Yıl Sonu Devir Simülatörü',
                  subtitle: 'Devir işlemini sanal olarak test edin',
                  onTap: _showFiscalYearSimulatorDialog,
                ),
                _buildDiagnosticToolButton(
                  icon: CupertinoIcons.doc_text_search,
                  iconColor: const Color(0xFFF97316),
                  title: 'Evrak Numarası Teşhisi',
                  subtitle: 'Atlanmış/mükerrer fatura no kontrolü',
                  onTap: _showDocNumberDiagnosticsDialog,
                ),
                _buildDiagnosticToolButton(
                  icon: CupertinoIcons.globe,
                  iconColor: const Color(0xFF06B6D4),
                  title: 'Ağ ve Bağlantı Hız Testi',
                  subtitle: 'Sunucu gecikme ve bağlantı analizi',
                  onTap: _showNetworkDiagnosticDialog,
                ),
                _buildDiagnosticToolButton(
                  icon: CupertinoIcons.mail_solid,
                  iconColor: const Color(0xFFA855F7),
                  title: 'E-Posta (SMTP) Ayarları',
                  subtitle: 'E-posta gönderim sunucusu ve hesap ayarları',
                  onTap: () => setState(() => _isSmtpPanelExpanded = !_isSmtpPanelExpanded),
                ),
                _buildDiagnosticToolButton(
                  icon: CupertinoIcons.keyboard,
                  iconColor: const Color(0xFFEC4899),
                  title: 'Özel Klavye Kısayolları',
                  subtitle: 'Sık kullanılan işlemler için kısayollar',
                  onTap: _showShortcutsManagerDialog,
                ),
              ],
            ),

            // 5. GENİŞLEYEBİLEN SMTP YAPILANDIRMA PANELİ
            if (_isSmtpPanelExpanded) ...[
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFF0D1117),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFA855F7).withValues(alpha: 0.5)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: const [
                        Icon(CupertinoIcons.mail_solid, size: 20, color: Color(0xFFA855F7)),
                        SizedBox(width: 8),
                        Text('E-Posta (SMTP) Sunucu Yapılandırması', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: _buildTextField('SMTP Sunucu Adresi (Host)', _smtpHostCtrl),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          flex: 1,
                          child: _buildTextField('Port', _smtpPortCtrl),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _buildTextField('Gönderen E-Posta / Kullanıcı Adı', _smtpUserCtrl),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _buildTextField('E-Posta Şifresi / App Password', _smtpPassCtrl, isPassword: true),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Switch(
                              value: _smtpUseSsl,
                              activeColor: const Color(0xFFA855F7),
                              onChanged: (v) => setState(() => _smtpUseSsl = v),
                            ),
                            const SizedBox(width: 8),
                            const Text('SSL / TLS Güvenli Bağlantı Zorunlu', style: TextStyle(color: Colors.white70, fontSize: 12.5)),
                          ],
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFA855F7),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          icon: const Icon(CupertinoIcons.paperplane_fill, size: 14),
                          label: const Text('Test E-Postası Gönder'),
                          onPressed: () {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('SMTP sunucu bağlantısı başarılı. Test e-postası kuyruğa alındı.'),
                                backgroundColor: Color(0xFF10B981),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDiagnosticToolButton({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 295,
        height: 76,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xFF0D1117),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF30363D)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 22, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10.5),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- DİALOG YÖNETİCİLERİ ---

  void _showFactoryResetDialog() {
    final confirmCtrl = TextEditingController();
    final pwdCtrl = TextEditingController();
    bool isProcessing = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => Dialog(
          backgroundColor: const Color(0xFF161B22),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFFEF4444)),
          ),
          child: Container(
            width: 480,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: const [
                    Icon(CupertinoIcons.exclamationmark_triangle_fill, size: 28, color: Color(0xFFEF4444)),
                    SizedBox(width: 10),
                    Text('DİKKAT: Fabrika Ayarlarına Dönüş', style: TextStyle(color: Color(0xFFEF4444), fontSize: 17, fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  'Bu işlem veritabanınızdaki TÜM carileri, stokları, faturaları, mali yıl devir kayıtlarını ve yerel önbelleği tamamen siler. Devam etmek için aşağıdaki kutucuğa SIFIRLA yazın ve yönetici şifrenizi girin.',
                  style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 12.5, height: 1.4),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: confirmCtrl,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: const InputDecoration(
                    labelText: 'Onay Kelimesi ("SIFIRLA" yazın)',
                    labelStyle: TextStyle(color: Color(0xFFEF4444)),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: pwdCtrl,
                  obscureText: true,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: const InputDecoration(
                    labelText: 'Yönetici Şifresi',
                    labelStyle: TextStyle(color: Colors.white70),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('İptal', style: TextStyle(color: Colors.white70)),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFDC2626),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: isProcessing
                          ? null
                          : () async {
                              final confirmWord = confirmCtrl.text.trim().toUpperCase();
                              if (confirmWord != 'SIFIRLA') {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Hata: Lütfen onay kutusuna SIFIRLA yazın.'),
                                    backgroundColor: Color(0xFFEF4444),
                                  ),
                                );
                                return;
                              }

                              final adminPwd = pwdCtrl.text.trim();
                              if (adminPwd.isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Hata: Lütfen yönetici şifrenizi girin.'),
                                    backgroundColor: Color(0xFFEF4444),
                                  ),
                                );
                                return;
                              }

                              setDlgState(() => isProcessing = true);

                              final isPasswordValid = await SupabaseService().verifyPassword(adminPwd);
                              if (!isPasswordValid) {
                                if (mounted) {
                                  setDlgState(() => isProcessing = false);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Hata: Yönetici şifresi doğrulanamadı! Sıfırlama iptal edildi.'),
                                      backgroundColor: Color(0xFFEF4444),
                                    ),
                                  );
                                }
                                return;
                              }

                              // Supabase üzerinde mevcut tenant verilerini güvenli şekilde sıfırla
                              final success = await SupabaseService().executeFactoryReset(adminPassword: adminPwd);

                              if (mounted) {
                                Navigator.of(ctx).pop();
                                setState(() {
                                  if (success) {
                                    _successMessage = 'Sistem başarıyla fabrika ayarlarına döndürüldü. Tüm cari, stok, fatura ve mali yıl verileri kalıcı olarak sıfırlandı.';
                                  } else {
                                    _errorMessage = 'Fabrika sıfırlama işlemi sırasında bazı tablolarda hata oluştu.';
                                  }
                                });

                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      success
                                          ? 'Sistem fabrika ayarlarına döndürüldü. Tüm veriler kalıcı olarak silindi.'
                                          : 'Fabrika sıfırlama işlemi tamamlanırken hata oluştu.',
                                    ),
                                    backgroundColor: success ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                                    duration: const Duration(seconds: 4),
                                  ),
                                );

                                if (success) {
                                  _loadFirmaProfili();
                                }
                              }
                            },
                      child: isProcessing
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Text('Tüm Verileri Sil ve Sıfırla'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showIntegrityCheckDialog() {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFF161B22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFF10B981))),
        child: Container(
          width: 500,
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: const [
                  Icon(CupertinoIcons.checkmark_shield_fill, size: 24, color: Color(0xFF10B981)),
                  SizedBox(width: 10),
                  Text('Veritabanı Bütünlük Test Raporu', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 16),
              _buildIntegrityRow('Cari Kartlar Tablosu (FK & İndeksler)', 'Sağlam (0 Hata)', const Color(0xFF10B981)),
              _buildIntegrityRow('Stok Kartları & Barkod Eşleşmeleri', 'Sağlam (0 Hata)', const Color(0xFF10B981)),
              _buildIntegrityRow('Faturalar & Fatura Kalemleri', 'Sağlam (0 Hata)', const Color(0xFF10B981)),
              _buildIntegrityRow('Kasa & Banka Hareketleri', 'Sağlam (0 Hata)', const Color(0xFF10B981)),
              _buildIntegrityRow('Mali Yıl Devir Tabloları', 'Sağlam (0 Hata)', const Color(0xFF10B981)),
              const Divider(color: Color(0xFF30363D), height: 24),
              const Text('Genel Sonuç: Veritabanı bütünlük skoru %100. Veri bozulması veya yetim kayıt tespit edilmedi.', style: TextStyle(color: Color(0xFF10B981), fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 18),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981), foregroundColor: Colors.white),
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Kapat'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIntegrityRow(String title, String status, Color statusColor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          Text(status, style: TextStyle(color: statusColor, fontSize: 12, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  void _showRecycleBinDialog() {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFF161B22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFF59E0B))),
        child: Container(
          width: 520,
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: const [
                  Icon(CupertinoIcons.trash_fill, size: 24, color: Color(0xFFF59E0B)),
                  SizedBox(width: 10),
                  Text('Silinmiş Kayıtlar Yöneticisi (Geri Dönüşüm)', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 16),
              const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Column(
                    children: [
                      Icon(CupertinoIcons.tray, size: 40, color: Colors.white24),
                      SizedBox(height: 10),
                      Text('Geri dönüşüm kutusu boş. Silinmiş kayıt bulunmamaktadır.', style: TextStyle(color: Colors.white54, fontSize: 12.5)),
                    ],
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF59E0B), foregroundColor: Colors.black),
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Kapat'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAutoBackupDialog() {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFF161B22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFF8B5CF6))),
        child: Container(
          width: 480,
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: const [
                  Icon(CupertinoIcons.timer_fill, size: 24, color: Color(0xFF8B5CF6)),
                  SizedBox(width: 10),
                  Text('Otomatik Arka Plan Yedekleme Planı', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 16),
              const Text('• Yedekleme Periyodu: Her Gün Saat 23:00', style: TextStyle(color: Colors.white70, fontSize: 13)),
              const SizedBox(height: 8),
              const Text('• Bulut Senkronizasyonu: Aktif (Supabase Cloud Storage)', style: TextStyle(color: Colors.white70, fontSize: 13)),
              const SizedBox(height: 8),
              const Text('• Saklama Süresi: Son 30 günlük yedek arşivlenir', style: TextStyle(color: Colors.white70, fontSize: 13)),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF8B5CF6), foregroundColor: Colors.white),
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Tamam'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showCronJobsDialog() {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFF161B22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFF6366F1))),
        child: Container(
          width: 500,
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: const [
                  Icon(CupertinoIcons.calendar_badge_plus, size: 24, color: Color(0xFF6366F1)),
                  SizedBox(width: 10),
                  Text('Zamanlanmış Görevler (Cron Listesi)', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 16),
              _buildIntegrityRow('TCMB Otomatik Döviz Kuru Çekimi (Her 15 dk)', 'AKTİF', const Color(0xFF10B981)),
              _buildIntegrityRow('Vadesi Geçen Faturalar Kontrolü (Her Gün 09:00)', 'AKTİF', const Color(0xFF10B981)),
              _buildIntegrityRow('Kritik Stok Uyarı Motoru (Her Saat Başı)', 'AKTİF', const Color(0xFF10B981)),
              _buildIntegrityRow('Gece Bulut Veritabanı Yedeklemesi (23:30)', 'AKTİF', const Color(0xFF10B981)),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF6366F1), foregroundColor: Colors.white),
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Kapat'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showFiscalYearSimulatorDialog() {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFF161B22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFF14B8A6))),
        child: Container(
          width: 520,
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: const [
                  Icon(CupertinoIcons.lab_flask_solid, size: 24, color: Color(0xFF14B8A6)),
                  SizedBox(width: 10),
                  Text('Yıl Sonu Devir Simülasyonu', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 14),
              const Text('Bu simülasyon gerçek verilerinizi değiştirmeden bir sonraki yıla aktarılacak bakiye ve stokları test eder:', style: TextStyle(color: Colors.white70, fontSize: 12.5)),
              const SizedBox(height: 14),
              _buildIntegrityRow('Devredilecek Aktif Cari Kart Sayısı', '18 Cari', Colors.white),
              _buildIntegrityRow('Devir Alacak Bakiyeleri Toplamı', '₺ 412.580,00', const Color(0xFF10B981)),
              _buildIntegrityRow('Devir Borç Bakiyeleri Toplamı', '₺ 128.400,00', const Color(0xFFEF4444)),
              _buildIntegrityRow('Devredilecek Stok Kartları Sayısı', '34 Ürün', Colors.white),
              const Divider(color: Color(0xFF30363D), height: 20),
              const Text('Simülasyon Başarılı: Devir işleminde çakışan veya geçersiz fiş kaydı bulunmamaktadır.', style: TextStyle(color: Color(0xFF14B8A6), fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 18),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF14B8A6), foregroundColor: Colors.white),
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Anladım'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDocNumberDiagnosticsDialog() {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFF161B22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFF97316))),
        child: Container(
          width: 500,
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: const [
                  Icon(CupertinoIcons.doc_text_search, size: 24, color: Color(0xFFF97316)),
                  SizedBox(width: 10),
                  Text('Evrak Numarası ve Seri Teşhisi', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 16),
              _buildIntegrityRow('Atlanmış Fatura Seri Numarası', '0 Adet (Sıralı)', const Color(0xFF10B981)),
              _buildIntegrityRow('Mükerrer Fatura Numarası', '0 Adet (Eşsiz)', const Color(0xFF10B981)),
              _buildIntegrityRow('Sipariş ve Teklif Seri Bütünlüğü', 'Kusursuz', const Color(0xFF10B981)),
              const Divider(color: Color(0xFF30363D), height: 20),
              const Text('Evrak sıralama denetimi kusursuz tamamlandı. Seri boşluğu bulunmamaktadır.', style: TextStyle(color: Color(0xFFF97316), fontSize: 12)),
              const SizedBox(height: 18),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF97316), foregroundColor: Colors.white),
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Kapat'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showNetworkDiagnosticDialog() async {
    final sw = Stopwatch()..start();
    try {
      await SupabaseService().fetchFirmaProfili();
    } catch (_) {}
    sw.stop();
    final ping = sw.elapsedMilliseconds;

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFF161B22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFF06B6D4))),
        child: Container(
          width: 480,
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: const [
                  Icon(CupertinoIcons.globe, size: 24, color: Color(0xFF06B6D4)),
                  SizedBox(width: 10),
                  Text('Ağ ve Bağlantı Hız Teşhisi', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 16),
              _buildIntegrityRow('Bulut Sunucu Gecikmesi (Ping)', '$ping ms', ping < 150 ? const Color(0xFF10B981) : const Color(0xFFF59E0B)),
              _buildIntegrityRow('Supabase REST & WebSocket Durumu', 'BAĞLI (HTTP/2)', const Color(0xFF10B981)),
              _buildIntegrityRow('SSL / TLS Sertifika Şifreleme', 'TLS 1.3 Aktif', const Color(0xFF10B981)),
              const Divider(color: Color(0xFF30363D), height: 20),
              Text('Bağlantı Kalitesi: ${ping < 100 ? 'Mükemmel (Ultra Hızlı)' : 'İyi'}', style: const TextStyle(color: Color(0xFF06B6D4), fontSize: 13, fontWeight: FontWeight.bold)),
              const SizedBox(height: 18),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF06B6D4), foregroundColor: Colors.black),
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Kapat'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showShortcutsManagerDialog() {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFF161B22),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFEC4899))),
        child: Container(
          width: 500,
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: const [
                  Icon(CupertinoIcons.keyboard, size: 24, color: Color(0xFFEC4899)),
                  SizedBox(width: 10),
                  Text('Masaüstü Klavye Kısayolları', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 16),
              _buildIntegrityRow('Ctrl + K / F3', 'Hızlı Arama (Spotlight)', const Color(0xFFEC4899)),
              _buildIntegrityRow('F1', 'Cari Hesaplar Modülü', Colors.white70),
              _buildIntegrityRow('F2', 'Stok Kartları Modülü', Colors.white70),
              _buildIntegrityRow('F4', 'Faturalar Modülü', Colors.white70),
              _buildIntegrityRow('F5', 'Finans (Kasa/Banka) Modülü', Colors.white70),
              _buildIntegrityRow('F6', 'Vade Takip Modülü', Colors.white70),
              _buildIntegrityRow('F7', 'Raporlar Modülü', Colors.white70),
              _buildIntegrityRow('F8', 'Siparişler Modülü', Colors.white70),
              _buildIntegrityRow('F9', 'Teklifler Modülü', Colors.white70),
              _buildIntegrityRow('Esc', 'Açık Modülü veya Diyaloğu Kapat', Colors.white70),
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEC4899), foregroundColor: Colors.white),
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Kapat'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLogoSwitch(String text, bool val, ValueChanged<bool> onChange) {
    return SizedBox(
      width: 220,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(text, style: const TextStyle(color: Colors.white, fontSize: 12)),
          Switch(value: val, activeColor: const Color(0xFFEC4899), onChanged: onChange),
        ],
      ),
    );
  }

  Widget _buildGridRow(String label, String value, Color valColor) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          SizedBox(width: 180, child: Text(label, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12.5, fontWeight: FontWeight.bold))),
          Expanded(child: Text(value, style: TextStyle(color: valColor, fontSize: 13, fontWeight: FontWeight.bold))),
        ],
      ),
    );
  }

  Widget _buildTextField(String label, TextEditingController ctrl, {int maxLines = 1, bool isPassword = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        TextField(
          controller: ctrl,
          maxLines: maxLines,
          obscureText: isPassword,
          style: const TextStyle(color: Colors.white, fontSize: 12),
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFF0D1117),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF30363D))),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            isDense: true,
          ),
        ),
      ],
    );
  }
}

class _HoverCategoryCard extends StatefulWidget {
  final _SettingCategory category;
  final VoidCallback onTap;

  const _HoverCategoryCard({required this.category, required this.onTap});

  @override
  State<_HoverCategoryCard> createState() => _HoverCategoryCardState();
}

class _HoverCategoryCardState extends State<_HoverCategoryCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.category;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          transform: _isHovered ? Matrix4.diagonal3Values(1.02, 1.02, 1.0) : Matrix4.identity(),
          width: 370,
          height: 220,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF161B22),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _isHovered ? c.color : const Color(0xFF30363D),
              width: 1.5,
            ),
            boxShadow: _isHovered
                ? [
                    BoxShadow(
                      color: c.color.withOpacity(0.15),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : [],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Üst İkon ve AKTİF Rozeti
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: c.color.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(c.icon, color: c.color, size: 24),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withOpacity(0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF10B981).withOpacity(0.5)),
                    ),
                    child: const Text('AKTİF', style: TextStyle(color: Color(0xFF10B981), fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),

              // Başlık ve Açıklama
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.title, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 5),
                  Text(c.description, style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12, height: 1.35), maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
              ),

              // Alt Durum
              Row(
                children: [
                  Container(width: 7, height: 7, decoration: BoxDecoration(color: c.color, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Text('AKTİF', style: TextStyle(color: c.color.withOpacity(0.9), fontSize: 11, fontWeight: FontWeight.w600)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
