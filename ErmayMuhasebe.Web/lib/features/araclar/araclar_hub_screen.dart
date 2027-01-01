import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'belge_arsiv_view.dart';
import 'butce_planlama_view.dart';
import 'cari_birlestirme_view.dart';
import 'doviz_otomasyon_view.dart';
import 'gecikme_faizi_view.dart';
import 'musteri_limitleri_view.dart';
import 'portfoy_crm_view.dart';
import 'risk_puanlayici_view.dart';
import 'sistem_sagligi_view.dart';
import 'toplu_fiyat_guncelleme_view.dart';
import 'urun_birlestirme_view.dart';
import 'veri_temizlik_sihirbazi_view.dart';

// MASAÜSTÜ BİREBİR KLONU: ToolsView.axaml & ToolsViewModel.cs & Tüm Araç Görünümleri
class AraclarHubScreen extends StatefulWidget {
  const AraclarHubScreen({super.key});

  @override
  State<AraclarHubScreen> createState() => _AraclarHubScreenState();
}

class _DesktopToolDef {
  final String id;
  final String title;
  final String description;
  final IconData icon;
  final Color color;

  const _DesktopToolDef({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.color,
  });
}

class _AraclarHubScreenState extends State<AraclarHubScreen> {
  _DesktopToolDef? _selectedTool;

  // ToolsViewModel.cs listesi ve ilgili masaüstü araçlarının tam listesi
  final List<_DesktopToolDef> _tools = const [
    _DesktopToolDef(
      id: 'saglik',
      title: 'Sistem Sağlığı ve Bakımı',
      description: 'Sistem durumu izleme, temizlik ve yedekleme.',
      icon: CupertinoIcons.waveform_path_ecg,
      color: Color(0xFF10B981),
    ),
    _DesktopToolDef(
      id: 'arsiv',
      title: 'Belge Arşivleme',
      description: 'Dijital evrak saklama.',
      icon: CupertinoIcons.folder_fill,
      color: Color(0xFF8B5CF6),
    ),
    _DesktopToolDef(
      id: 'doviz',
      title: 'Döviz Kurları & Otomasyon',
      description: 'Canlı kur ekranı ve otomatik çekme ayarları.',
      icon: CupertinoIcons.money_dollar_circle_fill,
      color: Color(0xFFF59E0B),
    ),
    _DesktopToolDef(
      id: 'cari_birlestir',
      title: 'Cari Birleştirme',
      description: 'Mükerrer cari kartları birleştir.',
      icon: CupertinoIcons.person_2_fill,
      color: Color(0xFF3B82F6),
    ),
    _DesktopToolDef(
      id: 'urun_birlestir',
      title: 'Ürün Birleştirme',
      description: 'Mükerrer kartları birleştir.',
      icon: CupertinoIcons.square_stack_3d_up_fill,
      color: Color(0xFFEC4899),
    ),
    _DesktopToolDef(
      id: 'faiz',
      title: 'Gecikme Faizi',
      description: 'Faiz hesaplama aracı.',
      icon: CupertinoIcons.percent,
      color: Color(0xFFEF4444),
    ),
    _DesktopToolDef(
      id: 'risk',
      title: 'Risk Puanlayıcı',
      description: 'Ödeme analizi paneli.',
      icon: CupertinoIcons.shield_lefthalf_fill,
      color: Color(0xFFF59E0B),
    ),
    _DesktopToolDef(
      id: 'fiyat',
      title: 'Toplu Fiyat Güncelleme',
      description: 'Tüm ürünlere toplu zam/indirim.',
      icon: CupertinoIcons.tag_fill,
      color: Color(0xFF10B981),
    ),
    _DesktopToolDef(
      id: 'limit',
      title: 'Limit Yönetimi',
      description: 'Risk ve kredi limitleri.',
      icon: CupertinoIcons.lock_shield_fill,
      color: Color(0xFFEF4444),
    ),
    _DesktopToolDef(
      id: 'butce',
      title: 'Bütçe Planlama Merkezi',
      description: 'Yıllık, aylık ve haftalık hedef yönetimi.',
      icon: CupertinoIcons.chart_bar_square_fill,
      color: Color(0xFF60A5FA),
    ),
    _DesktopToolDef(
      id: 'portfoy',
      title: 'Portföy Listesi',
      description: 'Varlık yönetimi paneli.',
      icon: CupertinoIcons.briefcase_fill,
      color: Color(0xFF8B5CF6),
    ),
    _DesktopToolDef(
      id: 'veri_temizlik',
      title: 'Veri Temizlik Sihirbazı',
      description: 'Gereksiz geçici kayıtlar ve sistem optimizasyonu.',
      icon: CupertinoIcons.sparkles,
      color: Color(0xFF14B8A6),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    if (_selectedTool != null) {
      return _buildToolDetailView(_selectedTool!);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final screenWidth = constraints.maxWidth;
        final cardWidth = screenWidth > 440 ? 370.0 : (screenWidth - 48.0);
        final isNarrow = screenWidth < 600;

        return Container(
          color: const Color(0xFF0D1117), // BackgroundBrush
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header Section (ToolsView.axaml Row 0 Birebir)
              if (!isNarrow)
                Row(
                  children: [
                    Container(
                      width: 55,
                      height: 55,
                      decoration: BoxDecoration(
                        color: const Color(0xFF60A5FA).withOpacity(0.15),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(CupertinoIcons.wrench, color: Color(0xFF60A5FA), size: 28),
                    ),
                    const SizedBox(width: 20),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Text(
                          'Araçlar ve Modüller',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 30,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'İşletmenizin dijital dönüşümünde size yardımcı olacak interaktif araçlar.',
                          style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 15),
                        ),
                      ],
                    ),
                  ],
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: const Color(0xFF60A5FA).withOpacity(0.15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(CupertinoIcons.wrench, color: Color(0xFF60A5FA), size: 22),
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'Araçlar ve Modüller',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'İşletmenizin dijital dönüşümünde size yardımcı olacak interaktif araçlar.',
                      style: TextStyle(color: Color(0xFF9CA3AF), fontSize: 13),
                    ),
                  ],
                ),
              const SizedBox(height: 24),

              // Tools Grid (WrapPanel Width: 370, Height: 220, Responsive)
              Expanded(
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: _tools.map((t) => _buildToolCard(t, cardWidth)).toList(),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // Masaüstü ToolsView.axaml DataTemplate Kartı Birebir (Width: 370, Height: 220, CornerRadius: 20)
  Widget _buildToolCard(_DesktopToolDef t, [double width = 370.0]) {
    return InkWell(
      onTap: () => setState(() => _selectedTool = t),
      borderRadius: BorderRadius.circular(20),
      hoverColor: Colors.transparent,
      splashColor: Colors.transparent,
      child: Container(
        width: width,
        height: 220,
        margin: const EdgeInsets.only(bottom: 10, right: 10),
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: const Color(0xFF161B22), // DynamicResource PanelBrush
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: const Color(0xFF30363D), // DynamicResource BorderColor
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.2),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Top Row: Icon Box (48x48) + "AKTİF" Badge
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: t.color.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(t.icon, color: t.color, size: 24),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF059669), Color(0xFF10B981)],
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'AKTİF',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ],
            ),

            // Middle: Title + Description
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 5),
                Text(
                  t.description,
                  style: const TextStyle(
                    color: Color(0xFF9CA3AF),
                    fontSize: 12.5,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),

            // Bottom: Colored Dot + Status Text
            Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: t.color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'AKTİF',
                  style: TextStyle(
                    color: t.color.withOpacity(0.9),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // Araç Detay Görünümü ve Geri Dön Butonu
  Widget _buildToolDetailView(_DesktopToolDef t) {
    return Container(
      color: const Color(0xFF0D1117),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Geri Dön Üst Çubuğu
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            decoration: const BoxDecoration(
              color: Color(0xFF161B22),
              border: Border(bottom: BorderSide(color: Color(0xFF30363D))),
            ),
            child: Row(
              children: [
                InkWell(
                  onTap: () => setState(() => _selectedTool = null),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Row(
                      children: const [
                        Icon(CupertinoIcons.arrow_left, size: 16, color: Color(0xFF60A5FA)),
                        SizedBox(width: 6),
                        Text(
                          'Tüm Araçlara Dön',
                          style: TextStyle(
                            color: Color(0xFF60A5FA),
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Container(width: 1, height: 16, color: Colors.white24),
                const SizedBox(width: 16),
                Icon(t.icon, color: t.color, size: 18),
                const SizedBox(width: 8),
                Text(
                  t.title,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ],
            ),
          ),

          // Seçili Aracın Kendi Görünümü
          Expanded(
            child: _buildSpecificToolBody(t.id),
          ),
        ],
      ),
    );
  }

  Widget _buildSpecificToolBody(String id) {
    switch (id) {
      case 'doviz':
        return const DovizOtomasyonView();
      case 'portfoy':
        return const PortfoyCrmView();
      case 'butce':
        return const ButcePlanlamaView();
      case 'limit':
        return const MusteriLimitleriView();
      case 'arsiv':
        return const BelgeArsivView();
      case 'risk':
        return const RiskPuanlayiciView();
      case 'cari_birlestir':
        return const CariBirlestirmeView();
      case 'urun_birlestir':
        return const UrunBirlestirmeView();
      case 'fiyat':
        return const TopluFiyatGuncellemeView();
      case 'saglik':
        return const SistemSagligiView();
      case 'veri_temizlik':
        return const VeriTemizlikSihirbaziView();
      case 'faiz':
        return const GecikmeFaiziView();
      default:
        return const DovizOtomasyonView();
    }
  }
}
