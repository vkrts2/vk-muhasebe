import 'package:flutter/cupertino.dart';

class ReportTemplateItem {
  final int id;
  String get kod => 'RPR-$id';
  final String title;
  String get baslik => title;
  final String category;
  String get kategori => category;
  final String description;
  String get aciklama => description;
  final IconData icon;
  final bool requiresCariSelection;
  final bool requiresDateSelection;

  const ReportTemplateItem({
    required this.id,
    required this.title,
    required this.category,
    required this.description,
    required this.icon,
    this.requiresCariSelection = false,
    this.requiresDateSelection = true,
  });
}

class ReportTemplatesData {
  static const List<ReportTemplateItem> allReports = [
    // 1-8: Finans ve Nakit Akışı
    ReportTemplateItem(
      id: 1,
      title: 'Genel Finansal Özet',
      category: 'Finans',
      description:
          'Toplam varlıklar, alacak/borç dengesi ve net nakit mevcudu özeti.',
      icon: CupertinoIcons.chart_pie_fill,
      requiresDateSelection: true,
    ),
    ReportTemplateItem(
      id: 2,
      title: 'Aylık Tahsilat ve Ödeme Analizi',
      category: 'Finans',
      description:
          'Nakit, kredi kartı, çek ve havale türlerine göre aylık nakit akışı.',
      icon: CupertinoIcons.graph_circle_fill,
    ),
    ReportTemplateItem(
      id: 3,
      title: 'Kasa Hareketleri ve Nakit Akışı',
      category: 'Finans',
      description:
          'Nakit kasaların tüm giriş-çıkış ve gün sonu kapanış dökümü.',
      icon: CupertinoIcons.money_dollar_circle_fill,
    ),
    ReportTemplateItem(
      id: 4,
      title: 'Banka & POS Detay Raporu',
      category: 'Finans',
      description:
          'Banka hesap bakiyeleri, POS bloke ve komisyon kesinti icmali.',
      icon: CupertinoIcons.creditcard_fill,
    ),
    ReportTemplateItem(
      id: 5,
      title: 'Çek & Senet Portföy Dökümü',
      category: 'Finans',
      description: 'Portföydeki, tahsil edilen, cirodaki ve karşılıksız çeklerin listesi.',
      icon: CupertinoIcons.tickets_fill,
    ),
    ReportTemplateItem(
      id: 6,
      title: 'Havale / EFT İcmal Tablosu',
      category: 'Finans',
      description:
          'Banka kanalıyla yapılan gelen ve giden transferlerin dökümü.',
      icon: CupertinoIcons.arrow_right_arrow_left_circle_fill,
    ),
    ReportTemplateItem(
      id: 7,
      title: 'Gelir - Gider Tablosu',
      category: 'Finans',
      description:
          'Dönemsel satış gelirleri, maliyetler ve operasyonel net kar/zarar.',
      icon: CupertinoIcons.doc_plaintext,
    ),
    ReportTemplateItem(
      id: 8,
      title: 'Nakit Akış Projeksiyonu',
      category: 'Finans',
      description: 'Gelecek 30, 60 ve 90 günün tahmini nakit ve ödeme dengesi.',
      icon: CupertinoIcons.waveform_path_badge_plus,
    ),

    // 9-13: Cari Hesaplar & Risk
    ReportTemplateItem(
      id: 9,
      title: 'Cari Bakiye Listesi',
      category: 'Cari Hesap',
      description: 'Tüm müşteri ve tedarikçilerin güncel borç, alacak ve net bakiyeleri.',
      icon: CupertinoIcons.person_2_fill,
      requiresDateSelection: false,
    ),
    ReportTemplateItem(
      id: 10,
      title: 'Cari Hesap Ekstresi (Resmi)',
      category: 'Cari Hesap',
      description: 'Seçilen carinin tarih bazlı fatura, ödeme ve bakiye yürütmeli dökümü.',
      icon: CupertinoIcons.doc_text_fill,
      requiresCariSelection: true,
    ),
    ReportTemplateItem(
      id: 11,
      title: 'Vade Yaşlandırma Raporu',
      category: 'Cari Hesap',
      description:
          'Borçların vadelere göre 0-30, 31-60, 61-90 ve 90+ gün dağılımı.',
      icon: CupertinoIcons.calendar_badge_plus,
    ),
    ReportTemplateItem(
      id: 12,
      title: 'Hareketsiz Cariler Raporu',
      category: 'Cari Hesap',
      description: 'Belirlenen süre boyunca hiçbir fatura veya ödemesi olmayan pasif cariler.',
      icon: CupertinoIcons.person_badge_minus,
    ),
    ReportTemplateItem(
      id: 13,
      title: 'Müşteri Risk & Limit Raporu',
      category: 'Cari Hesap',
      description: 'Tanımlı kredi risk limitini aşmış veya limite yaklaşan carilerin listesi.',
      icon: CupertinoIcons.shield_lefthalf_fill,
      requiresDateSelection: false,
    ),

    // 14-18: Stok & Envanter
    ReportTemplateItem(
      id: 14,
      title: 'Stok Envanter & Mevcut Listesi',
      category: 'Stok',
      description: 'Depolardaki güncel stok adetleri, maliyet ve satış değeri toplamları.',
      icon: CupertinoIcons.archivebox_fill,
      requiresDateSelection: false,
    ),
    ReportTemplateItem(
      id: 15,
      title: 'Stok Hareket Dökümü',
      category: 'Stok',
      description:
          'Fatura, irsaliye ve sayım kaynaklı tüm giriş-çıkış hareketleri.',
      icon: CupertinoIcons.arrow_2_squarepath,
    ),
    ReportTemplateItem(
      id: 16,
      title: 'Kritik Stok Seviyesi Raporu',
      category: 'Stok',
      description: 'Tanımlı asgari eşik miktarının altına düşen ve acil sipariş bekleyenler.',
      icon: CupertinoIcons.exclamationmark_triangle_fill,
      requiresDateSelection: false,
    ),
    ReportTemplateItem(
      id: 17,
      title: 'Ölü & Çakışan Stok Raporu',
      category: 'Stok',
      description: 'Uzun süredir satılmayan ölü stoklar ve birleştirilmesi gereken mükerrer kartlar.',
      icon: CupertinoIcons.trash_circle_fill,
      requiresDateSelection: false,
    ),
    ReportTemplateItem(
      id: 18,
      title: 'Stok Devir Hızı Analizi',
      category: 'Stok',
      description:
          'Stokların depoda bekleme süreleri ve yıllık dönüşüm hızları.',
      icon: CupertinoIcons.speedometer,
    ),

    // 19-24: Satış, Karlılık & Stratejik
    ReportTemplateItem(
      id: 19,
      title: 'Satış Faturaları Dökümü',
      category: 'Satış',
      description: 'Belirli tarih aralığında kesilen tüm satış faturaları ve KDV tutarları.',
      icon: CupertinoIcons.doc_chart_fill,
    ),
    ReportTemplateItem(
      id: 20,
      title: 'Alış Faturaları Dökümü',
      category: 'Satış',
      description:
          'Tedarikçilerden alınan alış faturaları ve maliyet kalemleri.',
      icon: CupertinoIcons.cart_fill,
    ),
    ReportTemplateItem(
      id: 21,
      title: 'Ürün Bazlı Kârlılık Raporu',
      category: 'Karlılık',
      description: 'Alış maliyeti ile satış fiyatı kıyaslamalı satır bazlı kâr ve marj analizi.',
      icon: CupertinoIcons.tag_fill,
    ),
    ReportTemplateItem(
      id: 22,
      title: 'Müşteri Kârlılık Analizi',
      category: 'Karlılık',
      description: 'Hangi müşterinin firmaya ne kadar brüt ve net kâr kazandırdığı analizi.',
      icon: CupertinoIcons.star_circle_fill,
    ),
    ReportTemplateItem(
      id: 23,
      title: 'En Çok Satan Ürünler (Top 20)',
      category: 'Satış',
      description:
          'Satış adedi ve oluşturduğu ciroya göre en popüler 20 ürünün dökümü.',
      icon: CupertinoIcons.flame_fill,
    ),
    ReportTemplateItem(
      id: 24,
      title: 'Müşteri ABC Analizi (Pareto)',
      category: 'Stratejik',
      description:
          'Toplam cironun %80’ini oluşturan A sınıfı VIP müşteriler matrisi.',
      icon: CupertinoIcons.square_grid_2x2_fill,
    ),
    ReportTemplateItem(
      id: 25,
      title: 'Kar-Zarar Mukayesesi',
      category: 'Stratejik',
      description: 'Yıllık, aylık ve haftalık bazda gelir, gider ve karlılık mukayesesi.',
      icon: CupertinoIcons.arrow_2_circlepath,
    ),
    ReportTemplateItem(
      id: 26,
      title: 'Vadesi Geçmiş Alacaklar (FIFO)',
      category: 'Cari Hesap',
      description: 'Ödeme süresi geçmiş ve acil tahsilat bekleyen açık hesap alacaklar.',
      icon: CupertinoIcons.alarm_fill,
    ),
    ReportTemplateItem(
      id: 27,
      title: 'Müşteri Kayıp Riski (Churn)',
      category: 'Stratejik',
      description: 'Alım periyodu geciken veya siparişi bırakan pasifleşme riski taşıyan müşteriler.',
      icon: CupertinoIcons.person_badge_minus_fill,
    ),
    ReportTemplateItem(
      id: 28,
      title: 'Fiyat Dalgalanma Raporu',
      category: 'Stratejik',
      description: 'Ürünlerin dönem içi alış-satış fiyat değişimleri ve maliyet trendleri.',
      icon: CupertinoIcons.chart_bar_square_fill,
    ),
    ReportTemplateItem(
      id: 29,
      title: 'Müşteri Yaşam Boyu Değeri (LTV)',
      category: 'Stratejik',
      description: 'Müşteri yaşam boyu toplam ciro ve sipariş sıklığı sadakat analizi.',
      icon: CupertinoIcons.heart_fill,
    ),
    ReportTemplateItem(
      id: 30,
      title: 'Finansal Isı Haritası',
      category: 'Stratejik',
      description: 'Haftanın günleri ve saatlere göre tahsilat ve satış aktivite yoğunluğu.',
      icon: CupertinoIcons.map_fill,
    ),
    ReportTemplateItem(
      id: 31,
      title: 'Tahsilat Süresi (DSO) & Bütçe Hedef',
      category: 'Stratejik',
      description: 'Alacakların ortalama tahsilat süresi (DSO) ve aylık satış bütçesi gerçekleşme oranı.',
      icon: CupertinoIcons.gauge,
    ),
  ];
}
