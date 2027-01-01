class CariKart {
  final String id;
  final String uuid;
  final String kod;
  final String unvan;
  final String grup; // 'Müşteri', 'Tedarikçi'
  final String yetkili;
  final String telefon;
  final String cepTelefon;
  final String eposta;
  final String ulke;
  final String sehir;
  final String ilce;
  final String vergiNo;
  final String tcNo;
  final String vergiDairesi;
  final String adres;
  final String sevkAdresi;
  final String iban;
  final int vadeGunu;
  final String odemePlani;
  final double riskLimiti;
  final double acilisBakiye;
  final String aciklama;
  final double bakiye;
  final double borc;
  final double alacak;

  String get il => sehir;
  String get cariKod => kod;
  Map<String, dynamic> toMap() => toJson();

  CariKart({
    required this.id,
    required this.uuid,
    required this.kod,
    required this.unvan,
    this.grup = 'Müşteri',
    this.yetkili = '',
    this.telefon = '',
    this.cepTelefon = '',
    this.eposta = '',
    this.ulke = 'Türkiye',
    this.sehir = '',
    this.ilce = '',
    this.vergiNo = '',
    this.tcNo = '',
    this.vergiDairesi = '',
    this.adres = '',
    this.sevkAdresi = '',
    this.iban = '',
    this.vadeGunu = 0,
    this.odemePlani = 'Peşin',
    this.riskLimiti = 0.0,
    this.acilisBakiye = 0.0,
    this.aciklama = '',
    this.bakiye = 0.0,
    this.borc = 0.0,
    this.alacak = 0.0,
  });

  factory CariKart.fromJson(Map<String, dynamic> json) {
    return CariKart(
      id: json['id']?.toString() ?? '',
      uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
      kod: json['kod'] ?? json['cari_kodu'] ?? '',
      unvan: json['unvan'] ?? json['cari_unvani'] ?? json['ad'] ?? '',
      grup: json['grup'] ?? json['cari_tipi'] ?? 'Müşteri',
      yetkili: json['yetkili'] ?? '',
      telefon: json['telefon'] ?? '',
      cepTelefon: json['cep_telefon'] ?? json['gsm'] ?? '',
      eposta: json['eposta'] ?? json['email'] ?? '',
      ulke: json['ulke'] ?? 'Türkiye',
      sehir: json['sehir'] ?? json['il'] ?? '',
      ilce: json['ilce'] ?? '',
      vergiNo: json['vergi_no'] ?? '',
      tcNo: json['tc_no'] ?? json['tckn'] ?? '',
      vergiDairesi: json['vergi_dairesi'] ?? '',
      adres: json['adres'] ?? '',
      sevkAdresi: json['sevk_adresi'] ?? '',
      iban: json['iban'] ?? '',
      vadeGunu: (json['vade_gunu'] as num?)?.toInt() ?? 0,
      odemePlani: json['odeme_plani'] ?? 'Peşin',
      riskLimiti: (json['kredi_limiti'] as num?)?.toDouble() ??
          (json['risk_limiti'] as num?)?.toDouble() ??
          0.0,
      acilisBakiye: (json['acilis_bakiye'] as num?)?.toDouble() ??
          (json['acilis_bakiyesi'] as num?)?.toDouble() ??
          0.0,
      aciklama: json['aciklama'] ?? json['notlar'] ?? '',
      bakiye: (json['bakiye'] as num?)?.toDouble() ?? 0.0,
      borc: (json['borc'] as num?)?.toDouble() ?? 0.0,
      alacak: (json['alacak'] as num?)?.toDouble() ?? 0.0,
    );
  }

  String get gsm => cepTelefon;
  double get krediLimiti => riskLimiti;
  String get bakiyeTuru => bakiye >= 0 ? 'B' : 'A';

  Map<String, dynamic> toJson() => {
        'uuid': uuid,
        'kod': kod,
        'unvan': unvan,
        'grup': grup,
        'yetkili': yetkili,
        'telefon': telefon,
        'gsm': cepTelefon,
        'cep_telefon': cepTelefon,
        'eposta': eposta,
        'ulke': ulke,
        'sehir': sehir,
        'ilce': ilce,
        'vergi_no': vergiNo,
        'tc_no': tcNo,
        'vergi_dairesi': vergiDairesi,
        'adres': adres,
        'sevk_adresi': sevkAdresi,
        'iban': iban,
        'vade_gunu': vadeGunu,
        'odeme_plani': odemePlani,
        'kredi_limiti': riskLimiti,
        'risk_limiti': riskLimiti,
        'aciklama': aciklama,
        'bakiye': bakiye,
      };
}

class CariHareket {
  final String id;
  final String uuid;
  final String cariId;
  final String cariUuid;
  final String cariUnvan;
  final DateTime tarih;
  final String islemTuru; // 'Fatura Satış', 'Fatura Alış', 'Tahsilat', 'Ödeme', 'Borç Dekontu', 'Alacak Dekontu'
  final String evrakNo;
  final double borc;
  final double alacak;
  final double bakiye;
  final String aciklama;

  DateTime? get vadeTarihi => tarih;

  CariHareket({
    required this.id,
    required this.uuid,
    required this.cariId,
    String? cariUuid,
    this.cariUnvan = '',
    required this.tarih,
    required this.islemTuru,
    this.evrakNo = '',
    this.borc = 0.0,
    this.alacak = 0.0,
    this.bakiye = 0.0,
    this.aciklama = '',
  }) : cariUuid = (cariUuid != null && cariUuid.isNotEmpty)
            ? cariUuid
            : (int.tryParse(cariId) == null ? cariId : '');

  factory CariHareket.fromJson(Map<String, dynamic> json) {
    return CariHareket(
      id: json['id']?.toString() ?? '',
      uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
      cariId: json['cari_id']?.toString() ?? '',
      cariUuid: json['cari_uuid']?.toString() ?? '',
      cariUnvan: json['cari_unvan'] ?? '',
      tarih: json['tarih'] != null
          ? DateTime.tryParse(json['tarih'].toString()) ?? DateTime.now()
          : DateTime.now(),
      islemTuru: json['islem_turu'] ?? json['tur'] ?? 'Hareket',
      evrakNo: json['evrak_no'] ?? json['belge_no'] ?? '',
      borc: (json['borc'] as num?)?.toDouble() ?? 0.0,
      alacak: (json['alacak'] as num?)?.toDouble() ?? 0.0,
      bakiye: (json['bakiye'] as num?)?.toDouble() ?? 0.0,
      aciklama: json['aciklama'] ?? '',
    );
  }
}

class StokKart {
  final String id;
  final String uuid;
  final String kod;
  final String ad;
  final String kategori;
  final String birim;
  final String barkod;
  final double ortalamaAlisFiyati;
  final double ortalamaSatisFiyati;
  final double alisFiyati;
  final double satisFiyati;
  final int kdvOrani;
  final double miktar;
  final double kritikSeviye;
  final double acilisBakiye;
  final String aciklama;

  double get stokMiktari => miktar;
  String get stokKodu => kod;
  String get stokAdi => ad;
  Map<String, dynamic> toMap() => toJson();

  StokKart({
    required this.id,
    required this.uuid,
    required this.kod,
    required this.ad,
    this.kategori = 'Genel',
    this.birim = 'Adet',
    this.barkod = '',
    this.ortalamaAlisFiyati = 0.0,
    this.ortalamaSatisFiyati = 0.0,
    this.alisFiyati = 0.0,
    this.satisFiyati = 0.0,
    this.kdvOrani = 20,
    this.miktar = 0.0,
    this.kritikSeviye = 5.0,
    this.acilisBakiye = 0.0,
    this.aciklama = '',
  });

  factory StokKart.fromJson(Map<String, dynamic> json) {
    return StokKart(
      id: json['id']?.toString() ?? '',
      uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
      kod: json['kod'] ?? json['stok_kodu'] ?? '',
      ad: json['ad'] ?? json['stok_adi'] ?? '',
      kategori: json['kategori'] ?? json['grup'] ?? 'Genel',
      birim: json['birim'] ?? 'Adet',
      barkod: json['barkod'] ?? '',
      ortalamaAlisFiyati: (json['ortalama_alis_fiyati'] as num?)?.toDouble() ??
          (json['alis_fiyati'] as num?)?.toDouble() ??
          0.0,
      ortalamaSatisFiyati: (json['ortalama_satis_fiyati'] as num?)?.toDouble() ??
          (json['satis_fiyati'] as num?)?.toDouble() ??
          0.0,
      alisFiyati: (json['alis_fiyati'] as num?)?.toDouble() ?? 0.0,
      satisFiyati: (json['satis_fiyati'] as num?)?.toDouble() ?? 0.0,
      kdvOrani: (json['kdv_orani'] as num?)?.toInt() ?? 20,
      miktar: (json['stok_miktari'] as num?)?.toDouble() ??
          (json['miktar'] as num?)?.toDouble() ??
          0.0,
      kritikSeviye: (json['kritik_seviye'] as num?)?.toDouble() ?? 5.0,
      acilisBakiye: (json['acilis_bakiye'] as num?)?.toDouble() ?? 0.0,
      aciklama: json['aciklama'] ?? json['notlar'] ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
        'uuid': uuid,
        'kod': kod,
        'ad': ad,
        'kategori': kategori,
        'birim': birim,
        'barkod': barkod,
        'alis_fiyati': alisFiyati,
        'satis_fiyati': satisFiyati,
        'kdv_orani': kdvOrani,
        'stok_miktari': miktar,
        'kritik_seviye': kritikSeviye,
        'aciklama': aciklama,
      };
}

class StokHareket {
  final String id;
  final String uuid;
  final String stokId;
  final String stokUuid;
  final String stokKodu;
  final String stokAdi;
  final DateTime tarih;
  final String evrakNo;
  final String hareketTuru; // 'GİRİŞ' veya 'ÇIKIŞ'
  final double miktar;
  final String birim;
  final double birimFiyat;
  final double toplamTutar;
  final String aciklama;

  double get giren =>
      hareketTuru.toUpperCase().contains('GİR') || hareketTuru.toUpperCase().contains('GIR')
          ? miktar
          : 0.0;
  double get cikan =>
      hareketTuru.toUpperCase().contains('ÇIK') || hareketTuru.toUpperCase().contains('CIK')
          ? miktar
          : 0.0;
  String get islemTuru => hareketTuru;
  double get kalanMiktar => miktar;

  StokHareket({
    required this.id,
    required this.uuid,
    required this.stokId,
    String? stokUuid,
    this.stokKodu = '',
    this.stokAdi = '',
    required this.tarih,
    this.evrakNo = '',
    required this.hareketTuru,
    required this.miktar,
    this.birim = 'Adet',
    this.birimFiyat = 0.0,
    required this.toplamTutar,
    this.aciklama = '',
  }) : stokUuid = (stokUuid != null && stokUuid.isNotEmpty)
            ? stokUuid
            : (int.tryParse(stokId) == null ? stokId : '');

  factory StokHareket.fromJson(Map<String, dynamic> json) {
    final g = (json['giren'] as num?)?.toDouble() ?? 0.0;
    final c = (json['cikan'] as num?)?.toDouble() ?? 0.0;
    final rawTur = (json['hareket_turu'] ?? json['islem_turu'] ?? json['tur'] ?? '').toString();
    final inferredTur = rawTur.isNotEmpty
        ? rawTur
        : (c > 0 && g == 0 ? 'ÇIKIŞ' : 'GİRİŞ');
    return StokHareket(
      id: json['id']?.toString() ?? '',
      uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
      stokId: json['stok_id']?.toString() ?? '',
      stokUuid: json['stok_uuid']?.toString() ?? '',
      stokKodu: json['stok_kodu'] ?? '',
      stokAdi: json['stok_adi'] ?? '',
      tarih: json['tarih'] != null
          ? DateTime.tryParse(json['tarih'].toString()) ?? DateTime.now()
          : DateTime.now(),
      evrakNo: json['evrak_no'] ?? json['fatura_no'] ?? '',
      hareketTuru: inferredTur,
      miktar: (json['miktar'] as num?)?.toDouble() ?? (g > 0 ? g : (c > 0 ? c : 1.0)),
      birim: json['birim'] ?? 'Adet',
      birimFiyat: (json['birim_fiyat'] as num?)?.toDouble() ??
          (json['fiyat'] as num?)?.toDouble() ??
          0.0,
      toplamTutar: (json['toplam_tutar'] as num?)?.toDouble() ?? 0.0,
      aciklama: json['aciklama'] ?? '',
    );
  }
}

class Fatura {
  final String id;
  final String uuid;
  final String faturaNo;
  final String tur; // 'Satış', 'Alış', 'Satış İade', 'Alış İade'
  final DateTime tarih;
  final DateTime? vadeTarihi;
  final String cariId;
  final String cariUuid;
  final String cariUnvan;
  final double araToplam;
  final double kdvToplam;
  final double genelToplam;
  final String aciklama;
  final String durum;
  final List<FaturaDetay> detaylar;
  final String odemeSekli;
  final String kasaId;
  final String bankaId;
  final String baglantiEvrakNo;
  final int maliYil;

  final double iskontoToplam;
  final double tevkifatToplam;
  final double odenecekTutar;
  final double odenen;
  final double? kalanTutar;
  final bool isKapali;
  final String odemeDurumu;
  final String faturaTipi;

  String get turu => tur;
  double get kalan {
    if (isKapali) return 0.0;
    if (kalanTutar != null) return kalanTutar! < 0 ? 0.0 : kalanTutar!;
    final rem = genelToplam - odenen;
    return rem < 0 ? 0.0 : rem;
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'uuid': uuid,
        'fatura_no': faturaNo,
        'tur': tur,
        'fatura_turu': tur,
        'fatura_tipi': faturaTipi.isNotEmpty ? faturaTipi : tur,
        'tarih': tarih.toIso8601String(),
        'vade_tarihi': vadeTarihi?.toIso8601String(),
        'cari_id': cariId,
        'cari_uuid': cariUuid,
        'cari_unvan': cariUnvan,
        'ara_toplam': araToplam,
        'kdv_toplam': kdvToplam,
        'genel_toplam': genelToplam,
        'odenen': odenen,
        'kalan_tutar': kalan,
        'is_kapali': isKapali,
        'odeme_durumu': odemeDurumu,
        'aciklama': aciklama,
        'durum': durum,
        'odeme_sekli': odemeSekli,
        'mali_yil': maliYil,
      };
  Map<String, dynamic> toJson() => toMap();

  Fatura({
    required this.id,
    required this.uuid,
    required this.faturaNo,
    required this.tur,
    required this.tarih,
    this.vadeTarihi,
    this.cariId = '',
    this.cariUuid = '',
    this.cariUnvan = '',
    this.araToplam = 0.0,
    this.kdvToplam = 0.0,
    required this.genelToplam,
    this.iskontoToplam = 0.0,
    this.tevkifatToplam = 0.0,
    double? odenecekTutar,
    double? odenen,
    this.kalanTutar,
    bool? isKapali,
    String? odemeDurumu,
    String? faturaTipi,
    this.aciklama = '',
    this.durum = 'Onaylandı',
    this.detaylar = const [],
    this.odemeSekli = 'Açık Hesap',
    this.kasaId = '',
    this.bankaId = '',
    this.baglantiEvrakNo = '',
    this.maliYil = 2026,
  })  : odenecekTutar = odenecekTutar ?? genelToplam,
        isKapali = isKapali ??
            (odemeSekli == 'Nakit' ||
                odemeSekli == 'Kredi Kartı' ||
                odemeSekli == 'Banka Havalesi'),
        odenen = odenen ??
            ((isKapali == true ||
                    odemeSekli == 'Nakit' ||
                    odemeSekli == 'Kredi Kartı' ||
                    odemeSekli == 'Banka Havalesi')
                ? genelToplam
                : 0.0),
        odemeDurumu = odemeDurumu ??
            ((isKapali == true ||
                    odemeSekli == 'Nakit' ||
                    odemeSekli == 'Kredi Kartı' ||
                    odemeSekli == 'Banka Havalesi')
                ? 'Kapalı'
                : 'Açık'),
        faturaTipi = faturaTipi ?? tur;

  factory Fatura.fromJson(Map<String, dynamic> json) {
    final gToplam = (json['genel_toplam'] as num?)?.toDouble() ?? 0.0;
    final odSekli = json['odeme_sekli']?.toString() ?? 'Açık Hesap';
    final rawKapali = json['is_kapali'];
    final bool kapali = rawKapali is bool
        ? rawKapali
        : (rawKapali == 1 ||
            odSekli == 'Nakit' ||
            odSekli == 'Kredi Kartı' ||
            odSekli == 'Banka Havalesi');
    final odenenVal = (json['odenen'] as num?)?.toDouble() ?? (kapali ? gToplam : 0.0);
    final kalanVal = (json['kalan_tutar'] as num?)?.toDouble() ??
        (kapali ? 0.0 : (gToplam - odenenVal));
    final fTur = json['tur'] ?? json['fatura_turu'] ?? json['fatura_tipi'] ?? 'Satış';

    return Fatura(
      id: json['id']?.toString() ?? '',
      uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
      faturaNo: json['fatura_no'] ?? '',
      tur: fTur.toString(),
      faturaTipi: (json['fatura_tipi'] ?? fTur).toString(),
      tarih: json['tarih'] != null
          ? DateTime.tryParse(json['tarih'].toString()) ?? DateTime.now()
          : DateTime.now(),
      vadeTarihi: json['vade_tarihi'] != null
          ? DateTime.tryParse(json['vade_tarihi'].toString())
          : null,
      cariId: json['cari_id']?.toString() ?? '',
      cariUuid: json['cari_uuid']?.toString() ?? '',
      cariUnvan: json['cari_unvan'] ?? json['cari_adi'] ?? '',
      araToplam: (json['ara_toplam'] as num?)?.toDouble() ?? 0.0,
      kdvToplam: (json['kdv_toplam'] as num?)?.toDouble() ?? 0.0,
      genelToplam: gToplam,
      iskontoToplam: (json['iskonto_toplam'] as num?)?.toDouble() ?? 0.0,
      tevkifatToplam: (json['tevkifat_toplam'] as num?)?.toDouble() ?? 0.0,
      odenecekTutar: (json['odenecek_tutar'] as num?)?.toDouble() ?? gToplam,
      odenen: odenenVal,
      kalanTutar: kalanVal,
      isKapali: kapali,
      odemeDurumu: json['odeme_durumu']?.toString() ?? (kapali ? 'Kapalı' : 'Açık'),
      aciklama: json['aciklama'] ?? '',
      durum: json['durum'] ?? 'Onaylandı',
      odemeSekli: odSekli,
      kasaId: json['kasa_id']?.toString() ?? '',
      bankaId: json['banka_id']?.toString() ?? '',
      baglantiEvrakNo: json['baglanti_evrak_no'] ?? '',
      maliYil: (json['mali_yil'] as num?)?.toInt() ?? 2026,
    );
  }
}

class FaturaDetay {
  final String id;
  final String uuid;
  final String stokId;
  final String stokUuid;
  final String stokKodu;
  final String stokAdi;
  final double miktar;
  final String birim;
  final double birimFiyat;
  final int kdvOrani;
  final double kdvTutari;
  final double toplamTutar;

  final double iskontoOrani;
  final double iskontoTutari;
  final double tevkifatOrani;
  final double tevkifatTutari;
  final String tevkifatKodu;

  FaturaDetay({
    required this.id,
    String? uuid,
    required this.stokId,
    this.stokUuid = '',
    this.stokKodu = '',
    required this.stokAdi,
    required this.miktar,
    this.birim = 'Adet',
    required this.birimFiyat,
    this.kdvOrani = 20,
    required this.kdvTutari,
    required this.toplamTutar,
    this.iskontoOrani = 0.0,
    this.iskontoTutari = 0.0,
    this.tevkifatOrani = 0.0,
    this.tevkifatTutari = 0.0,
    this.tevkifatKodu = '',
  }) : uuid = (uuid != null && uuid.isNotEmpty && uuid != '0')
            ? uuid
            : (id.isNotEmpty && id != '0' ? id : '');

  factory FaturaDetay.fromJson(Map<String, dynamic> json) {
    return FaturaDetay(
      id: json['id']?.toString() ?? '',
      uuid: json['uuid']?.toString() ?? '',
      stokId: json['stok_id']?.toString() ?? '',
      stokUuid: json['stok_uuid']?.toString() ?? '',
      stokKodu: json['stok_kodu'] ?? '',
      stokAdi: json['stok_adi'] ?? '',
      miktar: (json['miktar'] as num?)?.toDouble() ?? 1.0,
      birim: json['birim'] ?? 'Adet',
      birimFiyat: (json['birim_fiyat'] as num?)?.toDouble() ?? 0.0,
      kdvOrani: (json['kdv_orani'] as num?)?.toInt() ?? 20,
      kdvTutari: (json['kdv_tutari'] as num?)?.toDouble() ?? 0.0,
      toplamTutar: (json['toplam_tutar'] as num?)?.toDouble() ?? 0.0,
      iskontoOrani: (json['iskonto_orani'] as num?)?.toDouble() ?? 0.0,
      iskontoTutari: (json['iskonto_tutari'] as num?)?.toDouble() ?? 0.0,
      tevkifatOrani: (json['tevkifat_orani'] as num?)?.toDouble() ?? 0.0,
      tevkifatTutari: (json['tevkifat_tutari'] as num?)?.toDouble() ?? 0.0,
      tevkifatKodu: json['tevkifat_kodu']?.toString() ?? '',
    );
  }
}

class KasaBankaHesap {
  final String id;
  final String hesapAdi;
  final String hesapTuru; // 'Kasa' or 'Banka'
  final String hesapNo;
  final double bakiye;
  final String paraBirimi;

  String get iban => hesapNo;
  String get hesapKodu => hesapNo.isNotEmpty ? hesapNo : id;

  KasaBankaHesap({
    required this.id,
    required this.hesapAdi,
    required this.hesapTuru,
    this.hesapNo = '',
    this.bakiye = 0.0,
    this.paraBirimi = 'TL',
  });

  factory KasaBankaHesap.fromJson(Map<String, dynamic> json) {
    return KasaBankaHesap(
      id: json['id']?.toString() ?? '',
      hesapAdi: json['hesap_adi'] ?? json['ad'] ?? '',
      hesapTuru: json['hesap_turu'] ?? json['tur'] ?? 'Kasa',
      hesapNo: json['hesap_no'] ?? json['iban'] ?? '',
      bakiye: (json['bakiye'] as num?)?.toDouble() ?? 0.0,
      paraBirimi: json['para_birimi'] ?? 'TL',
    );
  }
}

class KasaBankaHareket {
  final String id;
  final String uuid;
  final String hesapId;
  final String hesapTuru;
  final DateTime tarih;
  final String evrakNo;
  final String islemTuru;
  final double giren;
  final double cikan;
  final double bakiye;
  final String aciklama;
  final String cariUnvan;
  final double tutar;

  KasaBankaHareket({
    required this.id,
    required this.uuid,
    required this.hesapId,
    required this.hesapTuru,
    required this.tarih,
    this.evrakNo = '',
    required this.islemTuru,
    this.giren = 0.0,
    this.cikan = 0.0,
    this.bakiye = 0.0,
    this.aciklama = '',
    this.cariUnvan = '',
    this.tutar = 0.0,
  });

  factory KasaBankaHareket.fromJson(Map<String, dynamic> json) {
    final g = (json['giren'] as num?)?.toDouble() ??
        (json['yatan'] as num?)?.toDouble() ??
        (json['gelir'] as num?)?.toDouble() ??
        0.0;
    final c = (json['cikan'] as num?)?.toDouble() ??
        (json['ceken'] as num?)?.toDouble() ??
        (json['gider'] as num?)?.toDouble() ??
        0.0;
    final t = (json['tutar'] as num?)?.toDouble() ?? (g > 0 ? g : c);
    return KasaBankaHareket(
      id: json['id']?.toString() ?? '',
      uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
      hesapId: json['hesap_id']?.toString() ??
          json['kasa_id']?.toString() ??
          json['banka_id']?.toString() ??
          '',
      hesapTuru: json['hesap_turu'] ?? (json['banka_id'] != null ? 'Banka' : 'Kasa'),
      tarih: json['tarih'] != null
          ? DateTime.tryParse(json['tarih'].toString()) ?? DateTime.now()
          : DateTime.now(),
      evrakNo: json['evrak_no'] ?? json['belge_no'] ?? '',
      islemTuru: json['islem_turu'] ?? json['tur'] ?? '',
      giren: g,
      cikan: c,
      bakiye: (json['bakiye'] as num?)?.toDouble() ?? 0.0,
      aciklama: json['aciklama'] ?? '',
      cariUnvan: json['cari_unvan'] ?? json['cari_adi'] ?? '',
      tutar: t,
    );
  }
}

class Gorev {
  final String id;
  final String baslik;
  final String aciklama;
  final String durum; // 'Yapılacak', 'Devam Ediyor', 'Tamamlandı'
  final String oncelik; // 'Düşük', 'Normal', 'Yüksek'
  final DateTime? bitisTarihi;

  Gorev({
    required this.id,
    required this.baslik,
    this.aciklama = '',
    this.durum = 'Yapılacak',
    this.oncelik = 'Normal',
    this.bitisTarihi,
  });

  factory Gorev.fromJson(Map<String, dynamic> json) {
    return Gorev(
      id: json['id']?.toString() ?? '',
      baslik: json['baslik'] ?? '',
      aciklama: json['aciklama'] ?? '',
      durum: json['durum'] ?? 'Yapılacak',
      oncelik: json['oncelik'] ?? 'Normal',
      bitisTarihi: json['bitis_tarihi'] != null
          ? DateTime.tryParse(json['bitis_tarihi'].toString())
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'baslik': baslik,
    'aciklama': aciklama,
    'durum': durum,
    'oncelik': oncelik,
    'bitis_tarihi': bitisTarihi?.toIso8601String(),
  };
}

class MusteriTakip {
  final String id;
  final String unvan;
  final String yetkili;
  final String telefon;
  final String sehir;
  final String durum; // 'Aday', 'Görüşüldü', 'Teklif Verildi', 'Müşteri Oldu', 'Kayıp'
  final String notlar;
  final DateTime sonGorusmeTarihi;

  MusteriTakip({
    required this.id,
    required this.unvan,
    this.yetkili = '',
    this.telefon = '',
    this.sehir = '',
    this.durum = 'Aday',
    this.notlar = '',
    required this.sonGorusmeTarihi,
  });

  factory MusteriTakip.fromJson(Map<String, dynamic> json) {
    return MusteriTakip(
      id: json['id']?.toString() ?? '',
      unvan: json['unvan'] ?? json['ad'] ?? '',
      yetkili: json['yetkili'] ?? '',
      telefon: json['telefon'] ?? '',
      sehir: json['sehir'] ?? json['il'] ?? '',
      durum: json['durum'] ?? 'Aday',
      notlar: json['notlar'] ?? json['aciklama'] ?? '',
      sonGorusmeTarihi: json['son_gorusme'] != null
          ? DateTime.tryParse(json['son_gorusme'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
    'unvan': unvan,
    'yetkili': yetkili,
    'telefon': telefon,
    'sehir': sehir,
    'durum': durum,
    'notlar': notlar,
    'son_gorusme': sonGorusmeTarihi.toIso8601String(),
  };
}

class MusteriTakipNot {
  final String id;
  final String uuid;
  final String musteriId;
  final String cariId;
  final String cariUnvan;
  final String baslik;
  final String icerik;
  final String notMetni;
  final String tip;
  final DateTime tarih;
  final String ekleyen;

  MusteriTakipNot({
    required this.id,
    String? uuid,
    String? musteriId,
    String? cariId,
    this.cariUnvan = '',
    String? baslik,
    String? icerik,
    String? notMetni,
    this.tip = 'Genel',
    required this.tarih,
    this.ekleyen = 'Admin',
  })  : uuid = uuid ?? id,
        musteriId = musteriId ?? cariId ?? '',
        cariId = cariId ?? musteriId ?? '',
        baslik = baslik ?? (notMetni != null && notMetni.isNotEmpty ? notMetni.split('\n').first : 'Görüşme Notu'),
        icerik = icerik ?? notMetni ?? '',
        notMetni = notMetni ?? icerik ?? '';

  factory MusteriTakipNot.fromJson(Map<String, dynamic> json) => MusteriTakipNot(
    id: json['id']?.toString() ?? '',
    uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
    musteriId: json['musteri_id']?.toString() ?? json['cari_id']?.toString() ?? '',
    cariId: json['cari_id']?.toString() ?? json['musteri_id']?.toString() ?? '',
    cariUnvan: json['cari_unvan'] ?? '',
    baslik: json['baslik'] ?? 'Görüşme Notu',
    icerik: json['icerik'] ?? json['not_metni'] ?? json['not'] ?? '',
    notMetni: json['not_metni'] ?? json['icerik'] ?? json['not'] ?? '',
    tip: json['tip'] ?? 'Genel',
    tarih: json['tarih'] != null ? DateTime.tryParse(json['tarih'].toString()) ?? DateTime.now() : DateTime.now(),
    ekleyen: json['ekleyen'] ?? 'Admin',
  );

  Map<String, dynamic> toJson() => {
    'uuid': uuid,
    'musteri_id': int.tryParse(musteriId) ?? 0,
    'cari_id': int.tryParse(cariId) ?? 0,
    'cari_unvan': cariUnvan,
    'baslik': baslik,
    'icerik': icerik,
    'not_metni': notMetni,
    'tip': tip,
    'tarih': tarih.toIso8601String(),
    'ekleyen': ekleyen,
  };
}

class SistemBildirim {
  final String id;
  final String baslik;
  final String mesaj;
  final String tip; // 'info', 'warning', 'error', 'success', 'danger'
  final DateTime tarih;
  final int hedefSayfaIndex;
  bool okunduMu;

  SistemBildirim({
    required this.id,
    required this.baslik,
    required this.mesaj,
    this.tip = 'info',
    required this.tarih,
    this.hedefSayfaIndex = 0,
    this.okunduMu = false,
  });
}

class FirmaProfili {
  final String unvan;
  final String vergiNo;
  final String vergiDairesi;
  final String adres;
  final String telefon;
  final String email;
  final String web;
  final String iban;
  final String cloudPdfApiUrl;
  final String cloudPdfApiKey;
  final String factoryResetPassword;

  String get firmaAdi => unvan;
  String get eposta => email;

  FirmaProfili({
    String? unvan,
    String? firmaAdi,
    this.vergiNo = '1234567890',
    this.vergiDairesi = 'Kadıköy',
    this.adres = 'İstanbul / Türkiye',
    this.telefon = '0212 000 00 00',
    String? email,
    String? eposta,
    this.web = 'www.ermay.com',
    this.iban = 'TR00 0000 0000 0000 0000 0000 00',
    this.cloudPdfApiUrl = '',
    this.cloudPdfApiKey = '',
    this.factoryResetPassword = '',
  })  : unvan = unvan ?? firmaAdi ?? 'ERMAY YAZILIM A.Ş.',
        email = email ?? eposta ?? 'info@ermay.com';

  factory FirmaProfili.fromJson(Map<String, dynamic> json) => FirmaProfili(
    unvan: json['unvan'] ?? json['firma_adi'] ?? 'ERMAY YAZILIM A.Ş.',
    vergiNo: json['vergi_no'] ?? '',
    vergiDairesi: json['vergi_dairesi'] ?? '',
    adres: json['adres'] ?? '',
    telefon: json['telefon'] ?? '',
    email: json['email'] ?? json['eposta'] ?? '',
    web: json['web'] ?? '',
    iban: json['iban'] ?? '',
    cloudPdfApiUrl: json['cloud_pdf_api_url']?.toString() ?? '',
    cloudPdfApiKey: json['cloud_pdf_api_key']?.toString() ?? '',
    factoryResetPassword: json['factory_reset_password']?.toString() ?? '',
  );

  Map<String, dynamic> toJson() => {
    'unvan': unvan,
    'vergi_no': vergiNo,
    'vergi_dairesi': vergiDairesi,
    'adres': adres,
    'telefon': telefon,
    'email': email,
    'web': web,
    'iban': iban,
    if (cloudPdfApiUrl.isNotEmpty) 'cloud_pdf_api_url': cloudPdfApiUrl,
    if (cloudPdfApiKey.isNotEmpty) 'cloud_pdf_api_key': cloudPdfApiKey,
  };
}

class Teklif {
  final String id;
  final String uuid;
  final String teklifNo;
  final String tur;
  final String cariId;
  final String cariUuid;
  final String cariUnvan;
  final DateTime tarih;
  final DateTime? gecerlilikTarihi;
  final double araToplam;
  final double kdvToplam;
  final double genelToplam;
  final String durum;
  final String aciklama;
  final String donusenEvrakNo;
  final String donusenEvrakTuru;
  final int maliYil;

  Teklif({
    required this.id,
    required this.uuid,
    required this.teklifNo,
    this.tur = 'Satış',
    this.cariId = '',
    this.cariUuid = '',
    this.cariUnvan = '',
    required this.tarih,
    this.gecerlilikTarihi,
    this.araToplam = 0.0,
    this.kdvToplam = 0.0,
    required this.genelToplam,
    this.durum = 'Bekliyor',
    this.aciklama = '',
    this.donusenEvrakNo = '',
    this.donusenEvrakTuru = '',
    this.maliYil = 2026,
  });

  factory Teklif.fromJson(Map<String, dynamic> json) => Teklif(
    id: json['id']?.toString() ?? '',
    uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
    teklifNo: json['teklif_no'] ?? '',
    tur: json['tur'] ?? 'Satış',
    cariId: json['cari_id']?.toString() ?? '',
    cariUuid: json['cari_uuid']?.toString() ?? '',
    cariUnvan: json['cari_unvan'] ?? '',
    tarih: json['tarih'] != null ? DateTime.tryParse(json['tarih'].toString()) ?? DateTime.now() : DateTime.now(),
    gecerlilikTarihi: json['gecerlilik_tarihi'] != null ? DateTime.tryParse(json['gecerlilik_tarihi'].toString()) : null,
    araToplam: (json['ara_toplam'] as num?)?.toDouble() ?? 0.0,
    kdvToplam: (json['kdv_toplam'] as num?)?.toDouble() ?? 0.0,
    genelToplam: (json['genel_toplam'] as num?)?.toDouble() ?? 0.0,
    durum: json['durum'] ?? 'Bekliyor',
    aciklama: json['aciklama'] ?? '',
    donusenEvrakNo: json['donusen_evrak_no'] ?? '',
    donusenEvrakTuru: json['donusen_evrak_turu'] ?? '',
    maliYil: (json['mali_yil'] as num?)?.toInt() ?? 2026,
  );

  Map<String, dynamic> toJson() => {
    'uuid': uuid,
    'teklif_no': teklifNo,
    'tur': tur,
    'cari_id': int.tryParse(cariId) ?? 0,
    'cari_uuid': cariUuid,
    'cari_unvan': cariUnvan,
    'tarih': tarih.toIso8601String(),
    'gecerlilik_tarihi': gecerlilikTarihi?.toIso8601String(),
    'ara_toplam': araToplam,
    'kdv_toplam': kdvToplam,
    'genel_toplam': genelToplam,
    'durum': durum,
    'aciklama': aciklama,
    'donusen_evrak_no': donusenEvrakNo,
    'donusen_evrak_turu': donusenEvrakTuru,
    'mali_yil': maliYil,
  };
}

class TeklifDetay {
  final String id;
  final String uuid;
  final String stokId;
  final String stokUuid;
  final String stokKodu;
  final String stokAdi;
  final String birim;
  final double miktar;
  final double birimFiyat;
  final int kdvOrani;
  final double kdvTutari;
  final double toplamTutar;

  TeklifDetay({
    required this.id,
    required this.uuid,
    required this.stokId,
    this.stokUuid = '',
    this.stokKodu = '',
    required this.stokAdi,
    this.birim = 'Adet',
    required this.miktar,
    required this.birimFiyat,
    this.kdvOrani = 20,
    required this.kdvTutari,
    required this.toplamTutar,
  });

  factory TeklifDetay.fromJson(Map<String, dynamic> json) => TeklifDetay(
    id: json['id']?.toString() ?? '',
    uuid: json['uuid']?.toString() ?? '',
    stokId: json['stok_id']?.toString() ?? '',
    stokUuid: json['stok_uuid']?.toString() ?? '',
    stokKodu: json['stok_kodu'] ?? '',
    stokAdi: json['stok_adi'] ?? '',
    birim: json['birim'] ?? 'Adet',
    miktar: (json['miktar'] as num?)?.toDouble() ?? 1.0,
    birimFiyat: (json['birim_fiyat'] as num?)?.toDouble() ?? 0.0,
    kdvOrani: (json['kdv_orani'] as num?)?.toInt() ?? 20,
    kdvTutari: (json['kdv_tutari'] as num?)?.toDouble() ?? 0.0,
    toplamTutar: (json['toplam_tutar'] as num?)?.toDouble() ?? 0.0,
  );

  Map<String, dynamic> toJson() => {
    'uuid': uuid,
    'stok_id': int.tryParse(stokId) ?? 0,
    'stok_uuid': stokUuid,
    'stok_kodu': stokKodu,
    'stok_adi': stokAdi,
    'birim': birim,
    'miktar': miktar,
    'birim_fiyat': birimFiyat,
    'kdv_orani': kdvOrani,
    'kdv_tutari': kdvTutari,
    'toplam_tutar': toplamTutar,
  };
}

class Siparis {
  final String id;
  final String uuid;
  final String siparisNo;
  final String tur;
  final String cariId;
  final String cariUuid;
  final String cariUnvan;
  final DateTime tarih;
  final DateTime? teslimTarihi;
  final double araToplam;
  final double kdvToplam;
  final double genelToplam;
  final String durum;
  final String aciklama;
  final String donusenEvrakNo;
  final String donusenEvrakTuru;
  final int maliYil;

  Siparis({
    required this.id,
    required this.uuid,
    required this.siparisNo,
    this.tur = 'Satış',
    this.cariId = '',
    this.cariUuid = '',
    this.cariUnvan = '',
    required this.tarih,
    this.teslimTarihi,
    this.araToplam = 0.0,
    this.kdvToplam = 0.0,
    required this.genelToplam,
    this.durum = 'Bekliyor',
    this.aciklama = '',
    this.donusenEvrakNo = '',
    this.donusenEvrakTuru = '',
    this.maliYil = 2026,
  });

  factory Siparis.fromJson(Map<String, dynamic> json) => Siparis(
    id: json['id']?.toString() ?? '',
    uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
    siparisNo: json['siparis_no'] ?? '',
    tur: json['tur'] ?? 'Satış',
    cariId: json['cari_id']?.toString() ?? '',
    cariUuid: json['cari_uuid']?.toString() ?? '',
    cariUnvan: json['cari_unvan'] ?? '',
    tarih: json['tarih'] != null ? DateTime.tryParse(json['tarih'].toString()) ?? DateTime.now() : DateTime.now(),
    teslimTarihi: json['teslim_tarihi'] != null ? DateTime.tryParse(json['teslim_tarihi'].toString()) : null,
    araToplam: (json['ara_toplam'] as num?)?.toDouble() ?? 0.0,
    kdvToplam: (json['kdv_toplam'] as num?)?.toDouble() ?? 0.0,
    genelToplam: (json['genel_toplam'] as num?)?.toDouble() ?? 0.0,
    durum: json['durum'] ?? 'Bekliyor',
    aciklama: json['aciklama'] ?? '',
    donusenEvrakNo: json['donusen_evrak_no'] ?? '',
    donusenEvrakTuru: json['donusen_evrak_turu'] ?? '',
    maliYil: (json['mali_yil'] as num?)?.toInt() ?? 2026,
  );

  Map<String, dynamic> toJson() => {
    'uuid': uuid,
    'siparis_no': siparisNo,
    'tur': tur,
    'cari_id': int.tryParse(cariId) ?? 0,
    'cari_uuid': cariUuid,
    'cari_unvan': cariUnvan,
    'tarih': tarih.toIso8601String(),
    'teslim_tarihi': teslimTarihi?.toIso8601String(),
    'ara_toplam': araToplam,
    'kdv_toplam': kdvToplam,
    'genel_toplam': genelToplam,
    'durum': durum,
    'aciklama': aciklama,
    'donusen_evrak_no': donusenEvrakNo,
    'donusen_evrak_turu': donusenEvrakTuru,
    'mali_yil': maliYil,
  };
}

class SiparisDetay {
  final String id;
  final String uuid;
  final String stokId;
  final String stokUuid;
  final String stokKodu;
  final String stokAdi;
  final String birim;
  final double miktar;
  final double birimFiyat;
  final int kdvOrani;
  final double kdvTutari;
  final double toplamTutar;

  SiparisDetay({
    required this.id,
    required this.uuid,
    required this.stokId,
    this.stokUuid = '',
    this.stokKodu = '',
    required this.stokAdi,
    this.birim = 'Adet',
    required this.miktar,
    required this.birimFiyat,
    this.kdvOrani = 20,
    required this.kdvTutari,
    required this.toplamTutar,
  });

  factory SiparisDetay.fromJson(Map<String, dynamic> json) => SiparisDetay(
    id: json['id']?.toString() ?? '',
    uuid: json['uuid']?.toString() ?? '',
    stokId: json['stok_id']?.toString() ?? '',
    stokUuid: json['stok_uuid']?.toString() ?? '',
    stokKodu: json['stok_kodu'] ?? '',
    stokAdi: json['stok_adi'] ?? '',
    birim: json['birim'] ?? 'Adet',
    miktar: (json['miktar'] as num?)?.toDouble() ?? 1.0,
    birimFiyat: (json['birim_fiyat'] as num?)?.toDouble() ?? 0.0,
    kdvOrani: (json['kdv_orani'] as num?)?.toInt() ?? 20,
    kdvTutari: (json['kdv_tutari'] as num?)?.toDouble() ?? 0.0,
    toplamTutar: (json['toplam_tutar'] as num?)?.toDouble() ?? 0.0,
  );

  Map<String, dynamic> toJson() => {
    'uuid': uuid,
    'stok_id': int.tryParse(stokId) ?? 0,
    'stok_uuid': stokUuid,
    'stok_kodu': stokKodu,
    'stok_adi': stokAdi,
    'birim': birim,
    'miktar': miktar,
    'birim_fiyat': birimFiyat,
    'kdv_orani': kdvOrani,
    'kdv_tutari': kdvTutari,
    'toplam_tutar': toplamTutar,
  };
}

class CekSenet {
  final String id;
  final String uuid;
  final String evrakTuru;
  final String yon;
  final String portfoyNo;
  final String borclu;
  final String banka;
  final String sube;
  final String hesapNo;
  final String cekNo;
  final DateTime vadeTarihi;
  final double tutar;
  final String durum;
  final String aciklama;
  final String cariId;
  final String cariUnvan;
  final String kesideci;
  final DateTime? girisTarihi;

  String get bankaAdi => banka;
  String get subeAdi => sube;
  String get tur => evrakTuru;
  String get evrakNo => cekNo.isNotEmpty ? cekNo : portfoyNo;
  DateTime get vade => vadeTarihi;

  CekSenet({
    required this.id,
    required this.uuid,
    this.evrakTuru = 'Çek',
    this.yon = 'Alınan',
    this.portfoyNo = '',
    this.borclu = '',
    String? banka,
    String? bankaAdi,
    String? sube,
    String? subeAdi,
    this.hesapNo = '',
    this.cekNo = '',
    required this.vadeTarihi,
    required this.tutar,
    this.durum = 'Portföyde',
    this.aciklama = '',
    this.cariId = '',
    String? cariUnvan,
    String? kesideci,
    this.girisTarihi,
  })  : banka = banka ?? bankaAdi ?? '',
        sube = sube ?? subeAdi ?? '',
        kesideci = kesideci ?? borclu,
        cariUnvan = cariUnvan ?? (kesideci ?? borclu);

  factory CekSenet.fromJson(Map<String, dynamic> json) => CekSenet(
    id: json['id']?.toString() ?? '',
    uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
    evrakTuru: json['evrak_turu'] ?? json['tur'] ?? 'Çek',
    yon: json['yon'] ?? 'Alınan',
    portfoyNo: json['portfoy_no'] ?? '',
    borclu: json['borclu'] ?? '',
    banka: json['banka'] ?? '',
    sube: json['sube'] ?? '',
    hesapNo: json['hesap_no'] ?? '',
    cekNo: json['cek_no'] ?? '',
    vadeTarihi: json['vade_tarihi'] != null ? DateTime.tryParse(json['vade_tarihi'].toString()) ?? DateTime.now() : DateTime.now(),
    tutar: (json['tutar'] as num?)?.toDouble() ?? 0.0,
    durum: json['durum'] ?? 'Portföyde',
    aciklama: json['aciklama'] ?? '',
  );

  Map<String, dynamic> toJson() => {
    'uuid': uuid,
    'evrak_turu': evrakTuru,
    'yon': yon,
    'portfoy_no': portfoyNo,
    'borclu': borclu,
    'banka': banka,
    'sube': sube,
    'hesap_no': hesapNo,
    'cek_no': cekNo,
    'vade_tarihi': vadeTarihi.toIso8601String(),
    'tutar': tutar,
    'durum': durum,
    'aciklama': aciklama,
  };
}

class KrediKartiIslem {
  final String id;
  final String uuid;
  final String kartAdi;
  final String islemTuru;
  final double tutar;
  final DateTime tarih;
  final String aciklama;
  final String bankaId;
  final String bankaAdi;
  final String provizyonKodu;
  final int taksitSayisi;
  final double komisyonOrani;
  final double komisyonTutari;
  final double netTutar;
  final String kartSahibi;
  final String kartNumarasi;

  KrediKartiIslem({
    required this.id,
    required this.uuid,
    String? kartAdi,
    String? islemTuru,
    required this.tutar,
    DateTime? tarih,
    this.aciklama = '',
    this.bankaId = '',
    this.bankaAdi = '',
    this.provizyonKodu = '',
    this.taksitSayisi = 1,
    this.komisyonOrani = 0.0,
    double? komisyonTutari,
    double? netTutar,
    this.kartSahibi = '',
    this.kartNumarasi = '',
  })  : kartAdi = kartAdi ?? 'Kredi Kartı',
        islemTuru = islemTuru ?? 'Tek Çekim',
        tarih = tarih ?? DateTime.now(),
        komisyonTutari = komisyonTutari ?? (tutar * komisyonOrani / 100.0),
        netTutar = netTutar ?? (tutar - (komisyonTutari ?? (tutar * komisyonOrani / 100.0)));

  factory KrediKartiIslem.fromJson(Map<String, dynamic> json) => KrediKartiIslem(
    id: json['id']?.toString() ?? '',
    uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
    kartAdi: json['kart_adi'] ?? '',
    islemTuru: json['islem_turu'] ?? '',
    tutar: (json['tutar'] as num?)?.toDouble() ?? 0.0,
    tarih: json['tarih'] != null ? DateTime.tryParse(json['tarih'].toString()) ?? DateTime.now() : DateTime.now(),
    aciklama: json['aciklama'] ?? '',
  );

  Map<String, dynamic> toJson() => {
    'uuid': uuid,
    'kart_adi': kartAdi,
    'islem_turu': islemTuru,
    'tutar': tutar,
    'tarih': tarih.toIso8601String(),
    'aciklama': aciklama,
  };
}

class VirmanTransfer {
  final String id;
  final String uuid;
  final String kaynakTuru;
  final String kaynakId;
  final String kaynakAdi;
  final String hedefTuru;
  final String hedefId;
  final String hedefAdi;
  final double tutar;
  final String evrakNo;
  final DateTime tarih;
  final String aciklama;

  VirmanTransfer({
    required this.id,
    required this.uuid,
    required this.kaynakTuru,
    required this.kaynakId,
    this.kaynakAdi = '',
    required this.hedefTuru,
    required this.hedefId,
    this.hedefAdi = '',
    required this.tutar,
    this.evrakNo = '',
    required this.tarih,
    this.aciklama = '',
  });

  factory VirmanTransfer.fromJson(Map<String, dynamic> json) => VirmanTransfer(
    id: json['id']?.toString() ?? '',
    uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
    kaynakTuru: json['kaynak_turu'] ?? 'Kasa',
    kaynakId: json['kaynak_id']?.toString() ?? '',
    kaynakAdi: json['kaynak_adi'] ?? '',
    hedefTuru: json['hedef_turu'] ?? 'Banka',
    hedefId: json['hedef_id']?.toString() ?? '',
    hedefAdi: json['hedef_adi'] ?? '',
    tutar: (json['tutar'] as num?)?.toDouble() ?? 0.0,
    evrakNo: json['evrak_no'] ?? '',
    tarih: json['tarih'] != null ? DateTime.tryParse(json['tarih'].toString()) ?? DateTime.now() : DateTime.now(),
    aciklama: json['aciklama'] ?? '',
  );

  Map<String, dynamic> toJson() => {
    'uuid': uuid,
    'kaynak_turu': kaynakTuru,
    'kaynak_id': kaynakId,
    'kaynak_adi': kaynakAdi,
    'hedef_turu': hedefTuru,
    'hedef_id': hedefId,
    'hedef_adi': hedefAdi,
    'tutar': tutar,
    'evrak_no': evrakNo,
    'tarih': tarih.toIso8601String(),
    'aciklama': aciklama,
  };
}

class StokSayim {
  final String id;
  final String uuid;
  final String sayimNo;
  final DateTime tarih;
  final String depo;
  final String durum;
  final String aciklama;

  String get depoAdi => depo;

  StokSayim({
    required this.id,
    required this.uuid,
    String? sayimNo,
    String? sayimKodu,
    required this.tarih,
    String? depo,
    String? depoAdi,
    this.durum = 'Tamamlandı',
    this.aciklama = '',
  })  : sayimNo = sayimNo ?? sayimKodu ?? '',
        depo = depo ?? depoAdi ?? 'Ana Depo';

  factory StokSayim.fromJson(Map<String, dynamic> json) => StokSayim(
    id: json['id']?.toString() ?? '',
    uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
    sayimNo: json['sayim_no'] ?? json['sayim_kodu'] ?? '',
    tarih: json['tarih'] != null ? DateTime.tryParse(json['tarih'].toString()) ?? DateTime.now() : DateTime.now(),
    depo: json['depo'] ?? 'Ana Depo',
    durum: json['durum'] ?? 'Tamamlandı',
    aciklama: json['aciklama'] ?? '',
  );

  Map<String, dynamic> toJson() => {
    'uuid': uuid,
    'sayim_no': sayimNo,
    'tarih': tarih.toIso8601String(),
    'depo': depo,
    'durum': durum,
    'aciklama': aciklama,
  };
}

class StokSayimDetay {
  final String id;
  final String sayimId;
  final String stokId;
  final String stokKodu;
  final String stokAdi;
  final double sistemMiktar;
  final double sayilanMiktar;
  final double fark;
  final String birim;

  double get farkMiktari => fark;
  double get sistemMiktari => sistemMiktar;

  StokSayimDetay({
    required this.id,
    String? sayimId,
    String? sayimUuid,
    required this.stokId,
    this.stokKodu = '',
    required this.stokAdi,
    double? sistemMiktar,
    double? sistemMiktari,
    required this.sayilanMiktar,
    double? fark,
    this.birim = 'Adet',
  })  : sayimId = sayimId ?? sayimUuid ?? '',
        sistemMiktar = sistemMiktar ?? sistemMiktari ?? 0.0,
        fark = fark ?? (sayilanMiktar - (sistemMiktar ?? sistemMiktari ?? 0.0));

  factory StokSayimDetay.fromJson(Map<String, dynamic> json) => StokSayimDetay(
    id: json['id']?.toString() ?? '',
    sayimId: json['sayim_id']?.toString() ?? '',
    stokId: json['stok_id']?.toString() ?? '',
    stokKodu: json['stok_kodu'] ?? '',
    stokAdi: json['stok_adi'] ?? '',
    sistemMiktar: (json['sistem_miktar'] as num?)?.toDouble() ?? 0.0,
    sayilanMiktar: (json['sayilan_miktar'] as num?)?.toDouble() ?? 0.0,
    fark: (json['fark'] as num?)?.toDouble() ?? 0.0,
    birim: json['birim'] ?? 'Adet',
  );
}

class PortfoyMusteri {
  final String id;
  final String uuid;
  final String unvan;
  final String yetkili;
  final String telefon;
  final String email;
  final String temsilci;
  final String asama;
  final double tahminiCiro;
  final DateTime? sonTemas;

  String get adSoyad => yetkili;
  double get tahminiHacim => tahminiCiro;

  DateTime? get tarih => sonTemas;

  PortfoyMusteri({
    required this.id,
    required this.uuid,
    String? unvan,
    String? adSoyad,
    this.yetkili = '',
    this.telefon = '',
    this.email = '',
    this.temsilci = 'Admin',
    this.asama = 'Potansiyel',
    double? tahminiCiro,
    double? tahminiHacim,
    DateTime? sonTemas,
    DateTime? tarih,
  })  : unvan = unvan ?? adSoyad ?? '',
        tahminiCiro = tahminiCiro ?? tahminiHacim ?? 0.0,
        sonTemas = sonTemas ?? tarih;

  factory PortfoyMusteri.fromJson(Map<String, dynamic> json) => PortfoyMusteri(
    id: json['id']?.toString() ?? '',
    uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
    unvan: json['unvan'] ?? json['ad_soyad'] ?? '',
    yetkili: json['yetkili'] ?? json['ad_soyad'] ?? '',
    telefon: json['telefon'] ?? '',
    email: json['email'] ?? json['eposta'] ?? '',
    temsilci: json['temsilci'] ?? 'Admin',
    asama: json['asama'] ?? 'Potansiyel',
    tahminiCiro: (json['tahmini_ciro'] as num?)?.toDouble() ?? (json['tahmini_hacim'] as num?)?.toDouble() ?? 0.0,
    sonTemas: json['son_temas'] != null ? DateTime.tryParse(json['son_temas'].toString()) : null,
  );

  Map<String, dynamic> toJson() => {
    'uuid': uuid,
    'unvan': unvan,
    'yetkili': yetkili,
    'telefon': telefon,
    'email': email,
    'temsilci': temsilci,
    'asama': asama,
    'tahmini_ciro': tahminiCiro,
    'son_temas': sonTemas?.toIso8601String(),
  };
}

class SatisHedefi {
  final String id;
  final String uuid;
  final String donem;
  final double hedefCiro;
  final double gerceklesenCiro;
  final int maliYil;
  final int ay;

  double get hedefTutar => hedefCiro;
  double get gerceklesenTutar => gerceklesenCiro;
  int get yil => maliYil;

  SatisHedefi({
    required this.id,
    String? uuid,
    String? donem,
    double? hedefCiro,
    double? hedefTutar,
    double? gerceklesenCiro,
    double? gerceklesenTutar,
    this.maliYil = 2026,
    this.ay = 1,
  })  : uuid = uuid ?? id,
        donem = donem ?? '$maliYil - $ay. Ay',
        hedefCiro = hedefCiro ?? hedefTutar ?? 0.0,
        gerceklesenCiro = gerceklesenCiro ?? gerceklesenTutar ?? 0.0;

  factory SatisHedefi.fromJson(Map<String, dynamic> json) => SatisHedefi(
    id: json['id']?.toString() ?? '',
    uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
    donem: json['donem'] ?? '',
    hedefCiro: (json['hedef_tutari'] as num?)?.toDouble() ??
        (json['hedef_ciro'] as num?)?.toDouble() ??
        (json['hedef_tutar'] as num?)?.toDouble() ??
        0.0,
    gerceklesenCiro: (json['gerceklesen_ciro'] as num?)?.toDouble() ??
        (json['gerceklesen_tutar'] as num?)?.toDouble() ??
        0.0,
    maliYil: (json['mali_yil'] as num?)?.toInt() ??
        (json['yil'] as num?)?.toInt() ??
        2026,
    ay: (json['ay'] as num?)?.toInt() ?? 1,
  );

  Map<String, dynamic> toJson() => {
    'uuid': uuid,
    'donem': donem,
    'hedef_ciro': hedefCiro,
    'hedef_tutari': hedefCiro,
    'gerceklesen_ciro': gerceklesenCiro,
    'mali_yil': maliYil,
    'yil': maliYil,
    'ay': ay,
  };
}

class HaftalikSatisHedefi {
  final String id;
  final String uuid;
  final int yil;
  final int hafta;
  final double hedefTutari;

  HaftalikSatisHedefi({
    required this.id,
    String? uuid,
    required this.yil,
    required this.hafta,
    required this.hedefTutari,
  }) : uuid = uuid ?? id;

  factory HaftalikSatisHedefi.fromJson(Map<String, dynamic> json) =>
      HaftalikSatisHedefi(
        id: json['id']?.toString() ?? '',
        uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
        yil: (json['yil'] as num?)?.toInt() ??
            (json['mali_yil'] as num?)?.toInt() ??
            2026,
        hafta: (json['hafta'] as num?)?.toInt() ?? 1,
        hedefTutari: (json['hedef_tutari'] as num?)?.toDouble() ??
            (json['hedef_tutar'] as num?)?.toDouble() ??
            (json['hedef_ciro'] as num?)?.toDouble() ??
            0.0,
      );

  Map<String, dynamic> toJson() => {
        'uuid': uuid,
        'yil': yil,
        'hafta': hafta,
        'hedef_tutari': hedefTutari,
      };
}

class DovizKur {
  final String kod;
  final String isim;
  final double alis;
  final double satis;
  final double degisim;
  final double efektifAlis;
  final double efektifSatis;
  final DateTime? tarih;

  String get ad => isim;

  DovizKur({
    required this.kod,
    String? isim,
    String? ad,
    required this.alis,
    required this.satis,
    this.degisim = 0.0,
    this.efektifAlis = 0.0,
    this.efektifSatis = 0.0,
    this.tarih,
  }) : isim = isim ?? ad ?? kod;
}

class EftIslem {
  final String id;
  final String uuid;
  final String bankaId;
  final String bankaAdi;
  final String aliciUnvan;
  final String iban;
  final double tutar;
  final DateTime tarih;
  final String aciklama;
  final String islemYonu; // 'Gelen EFT' veya 'Giden EFT'
  final String karsiTaraf;
  final String dekontNo;

  EftIslem({
    required this.id,
    required this.uuid,
    this.bankaId = '',
    this.bankaAdi = '',
    String? aliciUnvan,
    String? karsiTaraf,
    this.iban = '',
    required this.tutar,
    required this.tarih,
    this.aciklama = '',
    this.islemYonu = 'Giden EFT',
    this.dekontNo = '',
  })  : aliciUnvan = aliciUnvan ?? karsiTaraf ?? '',
        karsiTaraf = karsiTaraf ?? aliciUnvan ?? '';

  factory EftIslem.fromJson(Map<String, dynamic> json) => EftIslem(
    id: json['id']?.toString() ?? '',
    uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
    bankaAdi: json['banka_adi'] ?? '',
    aliciUnvan: json['alici_unvan'] ?? '',
    iban: json['iban'] ?? '',
    tutar: (json['tutar'] as num?)?.toDouble() ?? 0.0,
    tarih: json['tarih'] != null ? DateTime.tryParse(json['tarih'].toString()) ?? DateTime.now() : DateTime.now(),
    aciklama: json['aciklama'] ?? '',
  );

  Map<String, dynamic> toJson() => {
    'uuid': uuid,
    'banka_adi': bankaAdi,
    'alici_unvan': aliciUnvan,
    'iban': iban,
    'tutar': tutar,
    'tarih': tarih.toIso8601String(),
    'aciklama': aciklama,
  };
}

/// Masaüstü ErmayMuhasebe.Shared.Models.PortfoyKart ile Birebir Uyumlu Model
class PortfoyKart {
  final String id;
  final String uuid;
  final String portfoyNo;
  final String firmaIsmi;
  final String cariTipi; // 'Müşteri', 'Tedarikçi'
  final String yetkiliKisi;
  final int vadeGunu;
  final double riskLimiti;
  final String vkn;
  final String vergiDairesi;
  final String gsm;
  final String telefon;
  final String email;
  final String webSitesi;
  final String ulke;
  final String il;
  final String ilce;
  final String adres;
  final String sevkAdresi;
  final String sektor;
  final String aciklama;
  final double acilisBakiyesi;
  final bool riskTakibiYapilsin;
  final bool vadeGecmisteEngelle;
  final bool faturadaRiskKontrolu;
  final DateTime? createdAt;

  PortfoyKart({
    required this.id,
    required this.uuid,
    this.portfoyNo = '',
    required this.firmaIsmi,
    this.cariTipi = 'Müşteri',
    this.yetkiliKisi = '',
    this.vadeGunu = 30,
    this.riskLimiti = 0.0,
    this.vkn = '',
    this.vergiDairesi = '',
    this.gsm = '',
    this.telefon = '',
    this.email = '',
    this.webSitesi = '',
    this.ulke = 'Türkiye',
    this.il = '',
    this.ilce = '',
    this.adres = '',
    this.sevkAdresi = '',
    this.sektor = '',
    this.aciklama = '',
    this.acilisBakiyesi = 0.0,
    this.riskTakibiYapilsin = false,
    this.vadeGecmisteEngelle = false,
    this.faturadaRiskKontrolu = false,
    this.createdAt,
  });

  factory PortfoyKart.fromJson(Map<String, dynamic> json) => PortfoyKart(
        id: json['id']?.toString() ?? '',
        uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
        portfoyNo: json['portfoy_no']?.toString() ?? '',
        firmaIsmi: json['firma_ismi']?.toString() ?? json['unvan']?.toString() ?? '',
        cariTipi: json['cari_tipi']?.toString() ?? 'Müşteri',
        yetkiliKisi: json['yetkili_kisi']?.toString() ?? json['yetkili']?.toString() ?? '',
        vadeGunu: json['vade_gunu'] != null ? int.tryParse(json['vade_gunu'].toString()) ?? 30 : 30,
        riskLimiti: (json['risk_limiti'] as num?)?.toDouble() ?? 0.0,
        vkn: json['vkn']?.toString() ?? json['vergi_no']?.toString() ?? '',
        vergiDairesi: json['vergi_dairesi']?.toString() ?? '',
        gsm: json['gsm']?.toString() ?? json['cep_telefon']?.toString() ?? '',
        telefon: json['telefon']?.toString() ?? '',
        email: json['email']?.toString() ?? json['eposta']?.toString() ?? '',
        webSitesi: json['web_sitesi']?.toString() ?? '',
        ulke: json['ulke']?.toString() ?? 'Türkiye',
        il: json['il']?.toString() ?? json['sehir']?.toString() ?? '',
        ilce: json['ilce']?.toString() ?? '',
        adres: json['adres']?.toString() ?? '',
        sevkAdresi: json['sevk_adresi']?.toString() ?? '',
        sektor: json['sektor']?.toString() ?? '',
        aciklama: json['aciklama']?.toString() ?? '',
        acilisBakiyesi: (json['acilis_bakiyesi'] as num?)?.toDouble() ?? 0.0,
        riskTakibiYapilsin: json['risk_takibi_yapilsin'] == true,
        vadeGecmisteEngelle: json['vade_gecmiste_engelle'] == true,
        faturadaRiskKontrolu: json['faturada_risk_kontrolu'] == true,
        createdAt: json['created_at'] != null ? DateTime.tryParse(json['created_at'].toString()) : null,
      );

  Map<String, dynamic> toJson() => {
        'uuid': uuid,
        'portfoy_no': portfoyNo,
        'firma_ismi': firmaIsmi,
        'cari_tipi': cariTipi,
        'yetkili_kisi': yetkiliKisi,
        'vade_gunu': vadeGunu,
        'risk_limiti': riskLimiti,
        'vkn': vkn,
        'vergi_dairesi': vergiDairesi,
        'gsm': gsm,
        'telefon': telefon,
        'email': email,
        'web_sitesi': webSitesi,
        'ulke': ulke,
        'il': il,
        'ilce': ilce,
        'adres': adres,
        'sevk_adresi': sevkAdresi,
        'sektor': sektor,
        'aciklama': aciklama,
        'acilis_bakiyesi': acilisBakiyesi,
        'risk_takibi_yapilsin': riskTakibiYapilsin,
        'vade_gecmiste_engelle': vadeGecmisteEngelle,
        'faturada_risk_kontrolu': faturadaRiskKontrolu,
      };
}

/// Masaüstü BelgeArsiv Modeli ile Birebir Uyumlu Model (belge_arsiv tablosu)
class BelgeArsiv {
  final String id;
  final String uuid;
  final String ad;
  final String kategori;
  final String tur;
  final String boyut;
  final DateTime tarih;
  final String veri; // Base64 kodlu dosya içeriği
  final String yol;

  BelgeArsiv({
    required this.id,
    required this.uuid,
    required this.ad,
    this.kategori = 'Genel',
    this.tur = 'pdf',
    this.boyut = '0 KB',
    required this.tarih,
    this.veri = '',
    this.yol = '',
  });

  factory BelgeArsiv.fromJson(Map<String, dynamic> json) => BelgeArsiv(
        id: json['id']?.toString() ?? '',
        uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
        ad: json['ad']?.toString() ?? json['belge_adi']?.toString() ?? json['dosya_adi']?.toString() ?? 'Belge',
        kategori: json['kategori']?.toString() ?? 'Genel',
        tur: json['tur']?.toString() ?? json['dosya_tipi']?.toString() ?? json['belge_turu']?.toString() ?? 'pdf',
        boyut: json['boyut']?.toString() ?? '0 KB',
        tarih: json['tarih'] != null
            ? DateTime.tryParse(json['tarih'].toString()) ?? DateTime.now()
            : (json['created_at'] != null
                ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
                : DateTime.now()),
        veri: json['veri']?.toString() ?? '',
        yol: json['yol']?.toString() ?? json['dosya_yolu']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {
        'uuid': uuid,
        'ad': ad,
        'kategori': kategori,
        'tur': tur,
        'boyut': boyut,
        'tarih': tarih.toIso8601String(),
        'veri': veri,
        'yol': yol,
      };
}

/// Masaüstü StokGrupDef (Stok Grupları) Modeli
class StokGrupDef {
  final String id;
  final String uuid;
  final String grupAdi;
  final String? aciklama;
  final int sira;

  StokGrupDef({
    required this.id,
    required this.uuid,
    required this.grupAdi,
    this.aciklama,
    this.sira = 0,
  });

  factory StokGrupDef.fromJson(Map<String, dynamic> json) => StokGrupDef(
        id: json['id']?.toString() ?? '',
        uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
        grupAdi: json['grup_adi'] ?? json['ad'] ?? json['name'] ?? '',
        aciklama: json['aciklama'] ?? json['description'],
        sira: (json['sira'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'uuid': uuid,
        'grup_adi': grupAdi,
        'aciklama': aciklama ?? '',
        'sira': sira,
      };
}

/// Masaüstü Fiyat Listesi Modeli
class FiyatListesiItem {
  final String id;
  final String uuid;
  final String listeAdi; // Toptan, Perakende, Bayi vb.
  final String stokUuid;
  final String stokKodu;
  final String stokAdi;
  final double fiyat;
  final String paraBirimi;
  final int kdvOrani;

  FiyatListesiItem({
    required this.id,
    required this.uuid,
    required this.listeAdi,
    required this.stokUuid,
    required this.stokKodu,
    required this.stokAdi,
    required this.fiyat,
    this.paraBirimi = 'TRY',
    this.kdvOrani = 20,
  });

  factory FiyatListesiItem.fromJson(Map<String, dynamic> json) => FiyatListesiItem(
        id: json['id']?.toString() ?? '',
        uuid: json['uuid']?.toString() ?? json['id']?.toString() ?? '',
        listeAdi: json['liste_adi'] ?? 'Genel Liste',
        stokUuid: json['stok_uuid'] ?? '',
        stokKodu: json['stok_kodu'] ?? '',
        stokAdi: json['stok_adi'] ?? '',
        fiyat: (json['fiyat'] as num?)?.toDouble() ?? 0.0,
        paraBirimi: json['para_birimi'] ?? 'TRY',
        kdvOrani: (json['kdv_orani'] as num?)?.toInt() ?? 20,
      );

  Map<String, dynamic> toJson() => {
        'uuid': uuid,
        'liste_adi': listeAdi,
        'stok_uuid': stokUuid,
        'stok_kodu': stokKodu,
        'stok_adi': stokAdi,
        'fiyat': fiyat,
        'para_birimi': paraBirimi,
        'kdv_orani': kdvOrani,
      };
}

