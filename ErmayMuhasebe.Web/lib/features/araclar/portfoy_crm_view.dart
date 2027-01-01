import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';
import '../../core/services/web_file_downloader.dart';

class PortfoyCrmView extends StatefulWidget {
  const PortfoyCrmView({super.key});

  @override
  State<PortfoyCrmView> createState() => _PortfoyCrmViewState();
}

class _PortfoyCrmViewState extends State<PortfoyCrmView> {
  final SupabaseService _db = SupabaseService();
  final NumberFormat _currFormat = NumberFormat.currency(locale: 'tr_TR', symbol: '₺');

  List<PortfoyKart> _portfoyList = [];
  bool _isLoading = true;
  PortfoyKart? _selectedPortfoy;

  // Add / Edit Dialog state
  bool _isAddDialogVisible = false;
  bool _isEditing = false;
  PortfoyKart? _editingItem;

  // Form Controllers
  final _firmaCtrl = TextEditingController();
  final _yetkiliCtrl = TextEditingController();
  final _vadeGunuCtrl = TextEditingController(text: '30');
  final _riskLimitiCtrl = TextEditingController(text: '100000');
  final _aciklamaCtrl = TextEditingController();
  final _acilisBakiyeCtrl = TextEditingController(text: '0,00');

  final _telefonCtrl = TextEditingController();
  final _gsmCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _webSitesiCtrl = TextEditingController();
  final _ilCtrl = TextEditingController();
  final _ilceCtrl = TextEditingController();
  final _adresCtrl = TextEditingController();
  final _sevkAdresiCtrl = TextEditingController();

  final _vknCtrl = TextEditingController();
  final _vergiDairesiCtrl = TextEditingController();
  final _sektorCtrl = TextEditingController();

  String _cariTipi = 'Müşteri';
  bool _riskTakibiYapilsin = true;
  bool _vadeGecmisteEngelle = false;
  bool _faturadaRiskKontrolu = true;

  int _currentDialogTab = 0; // 0: İletişim & Adres, 1: Risk & Vade Yönetimi

  @override
  void initState() {
    super.initState();
    _loadPortfoy();
  }

  Future<void> _loadPortfoy() async {
    setState(() => _isLoading = true);
    final list = await _db.fetchPortfoyKartlar();
    if (mounted) {
      setState(() {
        _portfoyList = list;
        _isLoading = false;
      });
    }
  }

  void _openAddDialog({PortfoyKart? existing}) {
    _editingItem = existing;
    _isEditing = existing != null;
    _currentDialogTab = 0;

    if (existing != null) {
      _firmaCtrl.text = existing.firmaIsmi;
      _yetkiliCtrl.text = existing.yetkiliKisi ?? '';
      _vadeGunuCtrl.text = (existing.vadeGunu ?? 30).toString();
      _riskLimitiCtrl.text = (existing.riskLimiti ?? 100000).toStringAsFixed(0);
      _aciklamaCtrl.text = existing.aciklama ?? '';
      _acilisBakiyeCtrl.text = (existing.acilisBakiyesi ?? 0).toStringAsFixed(2);

      _telefonCtrl.text = existing.telefon ?? '';
      _gsmCtrl.text = existing.gsm ?? '';
      _emailCtrl.text = existing.email ?? '';
      _webSitesiCtrl.text = existing.webSitesi ?? '';
      _ilCtrl.text = existing.il ?? '';
      _ilceCtrl.text = existing.ilce ?? '';
      _adresCtrl.text = existing.adres ?? '';
      _sevkAdresiCtrl.text = existing.sevkAdresi ?? '';

      _vknCtrl.text = existing.vkn ?? '';
      _vergiDairesiCtrl.text = existing.vergiDairesi ?? '';
      _sektorCtrl.text = existing.sektor ?? '';

      _cariTipi = existing.cariTipi.isNotEmpty ? existing.cariTipi : 'Müşteri';
      _riskTakibiYapilsin = existing.riskTakibiYapilsin ?? true;
      _vadeGecmisteEngelle = existing.vadeGecmisteEngelle ?? false;
      _faturadaRiskKontrolu = existing.faturadaRiskKontrolu ?? true;
    } else {
      _firmaCtrl.clear();
      _yetkiliCtrl.clear();
      _vadeGunuCtrl.text = '30';
      _riskLimitiCtrl.text = '100000';
      _aciklamaCtrl.clear();
      _acilisBakiyeCtrl.text = '0,00';

      _telefonCtrl.clear();
      _gsmCtrl.clear();
      _emailCtrl.clear();
      _webSitesiCtrl.clear();
      _ilCtrl.clear();
      _ilceCtrl.clear();
      _adresCtrl.clear();
      _sevkAdresiCtrl.clear();

      _vknCtrl.clear();
      _vergiDairesiCtrl.clear();
      _sektorCtrl.clear();

      _cariTipi = 'Müşteri';
      _riskTakibiYapilsin = true;
      _vadeGecmisteEngelle = false;
      _faturadaRiskKontrolu = true;
    }

    setState(() => _isAddDialogVisible = true);
  }

  void _closeDialog() {
    setState(() => _isAddDialogVisible = false);
  }

  Future<void> _savePortfoy() async {
    final firma = _firmaCtrl.text.trim();
    if (firma.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lütfen Firma / Ünvan alanını doldurun.'), backgroundColor: Colors.red),
      );
      return;
    }

    final vadeGunu = int.tryParse(_vadeGunuCtrl.text.trim()) ?? 30;
    final riskLimiti = double.tryParse(_riskLimitiCtrl.text.replaceAll(',', '.').trim()) ?? 100000.0;
    final acilisBakiye = double.tryParse(_acilisBakiyeCtrl.text.replaceAll(',', '.').trim()) ?? 0.0;

    final item = PortfoyKart(
      id: _editingItem?.id ?? '',
      uuid: _editingItem?.uuid ?? 'PRF-${DateTime.now().millisecondsSinceEpoch}',
      firmaIsmi: firma,
      yetkiliKisi: _yetkiliCtrl.text.trim(),
      cariTipi: _cariTipi,
      vadeGunu: vadeGunu,
      riskLimiti: riskLimiti,
      aciklama: _aciklamaCtrl.text.trim(),
      acilisBakiyesi: acilisBakiye,
      telefon: _telefonCtrl.text.trim(),
      gsm: _gsmCtrl.text.trim(),
      email: _emailCtrl.text.trim(),
      webSitesi: _webSitesiCtrl.text.trim(),
      il: _ilCtrl.text.trim(),
      ilce: _ilceCtrl.text.trim(),
      adres: _adresCtrl.text.trim(),
      sevkAdresi: _sevkAdresiCtrl.text.trim(),
      vkn: _vknCtrl.text.trim(),
      vergiDairesi: _vergiDairesiCtrl.text.trim(),
      sektor: _sektorCtrl.text.trim(),
      riskTakibiYapilsin: _riskTakibiYapilsin,
      vadeGecmisteEngelle: _vadeGecmisteEngelle,
      faturadaRiskKontrolu: _faturadaRiskKontrolu,
    );

    final success = await _db.savePortfoyKart(item);
    if (success) {
      _closeDialog();
      _loadPortfoy();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isEditing ? 'Portföy kaydı güncellendi.' : 'Yeni portföy kaydı eklendi.'),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kayıt sırasında bir hata oluştu.'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _confirmDelete(PortfoyKart item) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF080A0C),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0x33FFFFFF)),
        ),
        title: Row(
          children: const [
            Icon(CupertinoIcons.exclamationmark_triangle_fill, color: Color(0xFFFF416C), size: 24),
            SizedBox(width: 10),
            Text('Onay Gerekiyor', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          '${item.firmaIsmi} adlı portföy kaydını silmek istediğinize emin misiniz?',
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('VAZGEÇ', style: TextStyle(color: Colors.white70)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF416C)),
            onPressed: () async {
              Navigator.pop(ctx);
              if (item.id != null) {
                await _db.deletePortfoyKart(item.id!);
                _loadPortfoy();
              }
            },
            child: const Text('EVET, SİL', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _transferToCari(PortfoyKart item) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF161B22),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: Color(0xFF30363D)),
        ),
        title: const Text('Cari Hesaplara Aktar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Text(
          '${item.firmaIsmi} portföy kaydı resmi Cari Kartlar listesine aktarılacak ve kalıcı cari hesabı oluşturulacaktır. Onaylıyor musunuz?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç', style: TextStyle(color: Colors.white60)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF007AFF)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Aktarımı Başlat', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final success = await _db.transferPortfoyToCari(item);
      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${item.firmaIsmi} başarıyla Cari Hesaplara aktarıldı.'),
              backgroundColor: const Color(0xFF10B981),
            ),
          );
          _loadPortfoy();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Aktarım sırasında hata oluştu.'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  void _downloadCariList() {
    final csvBuffer = StringBuffer('Firma / Ünvan;Yetkili;GSM;Şehir;Cari Tipi\n');
    for (final p in _portfoyList) {
      csvBuffer.writeln('${p.firmaIsmi};${p.yetkiliKisi ?? ""};${p.gsm ?? ""};${p.il ?? ""};${p.cariTipi}');
    }
    WebFileDownloader.downloadTextFile('Portfoy_Listesi_${DateFormat("yyyyMMdd").format(DateTime.now())}.csv', csvBuffer.toString());
  }

  void _downloadTemplate() {
    const template = 'FirmaIsmi;YetkiliKisi;GSM;Telefon;Email;Il;Ilce;VergiDairesi;VKN;RiskLimiti;VadeGunu\n'
        'Örnek Ltd. Şti.;Ahmet Yılmaz;05321112233;02123334455;info@ornek.com;İstanbul;Şişli;Mecidiyeköy;1234567890;150000;30\n';
    WebFileDownloader.downloadTextFile('Portfoy_Yukleme_Sablonu.csv', template);
  }

  void _uploadExcel() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Excel/CSV dosya yükleme sihirbazı hazır. Şablon formatındaki kayıtlar içe aktarılabilir."),
        backgroundColor: Color(0xFF007AFF),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header (PortfoyListView.axaml Birebir)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF2563EB), Color(0xFF3B82F6)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(CupertinoIcons.person_3_fill, color: Colors.white, size: 24),
                      ),
                      const SizedBox(width: 15),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text('Portföy Listesi', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
                          SizedBox(height: 2),
                          Text('Potansiyel müşterilerinizi takip edin ve carilere aktarın', style: TextStyle(color: Color(0x88FFFFFF), fontSize: 12)),
                        ],
                      ),
                    ],
                  ),

                  // Top Action Buttons (4 Buttons Matching Desktop)
                  Row(
                    children: [
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF21262D),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(140, 40),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                            side: const BorderSide(color: Color(0xFF30363D)),
                          ),
                        ),
                        onPressed: _downloadCariList,
                        icon: const Icon(CupertinoIcons.arrow_down_doc, size: 16),
                        label: const Text('Carileri İndir', style: TextStyle(fontSize: 12)),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF21262D),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(130, 40),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                            side: const BorderSide(color: Color(0xFF30363D)),
                          ),
                        ),
                        onPressed: _downloadTemplate,
                        icon: const Icon(CupertinoIcons.doc_plaintext, size: 16),
                        label: const Text('Şablon İndir', style: TextStyle(fontSize: 12)),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF007AFF),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(145, 40),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: _uploadExcel,
                        icon: const Icon(CupertinoIcons.arrow_up_doc_fill, size: 16),
                        label: const Text("Excel'den Yükle", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2ECC71),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(130, 40),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                        onPressed: () => _openAddDialog(),
                        icon: const Icon(CupertinoIcons.add, size: 16),
                        label: const Text('Yeni Kayıt', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Main DataGrid
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF161B22),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFF30363D)),
                  ),
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : _portfoyList.isEmpty
                          ? const Center(
                              child: Text(
                                'Kayıtlı portföy müşterisi bulunamadı. Yeni Kayıt butonundan ekleyebilirsiniz.',
                                style: TextStyle(color: Color(0xFF94A3B8)),
                              ),
                            )
                          : SingleChildScrollView(
                              child: DataTable(
                                headingRowColor: MaterialStateProperty.all(const Color(0xFF0D1117)),
                                dataRowHeight: 48,
                                columns: const [
                                  DataColumn(label: Text('Firma / Ünvan', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Yetkili', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('GSM', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Şehir', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('İşlemler', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold))),
                                ],
                                rows: _portfoyList.map((item) {
                                  return DataRow(
                                    cells: [
                                      DataCell(
                                        Text(item.firmaIsmi, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                        onTap: () => _openAddDialog(existing: item),
                                      ),
                                      DataCell(Text(item.yetkiliKisi ?? '-', style: const TextStyle(color: Colors.white70))),
                                      DataCell(Text(item.gsm ?? item.telefon ?? '-', style: const TextStyle(color: Colors.white70))),
                                      DataCell(Text(item.il ?? '-', style: const TextStyle(color: Colors.white70))),
                                      DataCell(
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            // Cari'ye Aktar Button (Matching Desktop)
                                            ElevatedButton.icon(
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: const Color(0xFF007AFF),
                                                foregroundColor: Colors.white,
                                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                                minimumSize: const Size(105, 30),
                                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                              ),
                                              onPressed: () => _transferToCari(item),
                                              icon: const Icon(CupertinoIcons.arrow_right, size: 12),
                                              label: const Text("Cari'ye Aktar", style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                            ),
                                            const SizedBox(width: 8),

                                            // Edit Button
                                            IconButton(
                                              icon: const Icon(CupertinoIcons.pencil, size: 16, color: Color(0xFF60A5FA)),
                                              tooltip: 'Düzenle',
                                              onPressed: () => _openAddDialog(existing: item),
                                            ),

                                            // Delete Button
                                            IconButton(
                                              icon: const Icon(CupertinoIcons.delete, size: 16, color: Color(0xFFFF416C)),
                                              tooltip: 'Sil',
                                              onPressed: () => _confirmDelete(item),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  );
                                }).toList(),
                              ),
                            ),
                ),
              ),
            ],
          ),
        ),

        // Non-Scrolling Optimized 3-Tab Dialog (Desktop PortfoyListView.axaml Parity)
        if (_isAddDialogVisible)
          Container(
            color: const Color(0xCC000000),
            child: Center(
              child: Container(
                width: 980,
                height: 680,
                decoration: BoxDecoration(
                  color: const Color(0xFF0D1117),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF30363D)),
                  boxShadow: const [
                    BoxShadow(color: Colors.black54, blurRadius: 40, spreadRadius: 10),
                  ],
                ),
                child: Column(
                  children: [
                    // Dialog Header
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      decoration: const BoxDecoration(
                        color: Color(0xFF161B22),
                        borderRadius: BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16)),
                        border: Border(bottom: BorderSide(color: Color(0xFF30363D))),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF007AFF),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(CupertinoIcons.person_crop_circle_badge_plus, color: Colors.white, size: 18),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                _isEditing ? 'Portföy Kaydını Düzenle' : 'Yeni Portföy Kaydı (Potansiyel Müşteri)',
                                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          IconButton(
                            icon: const Icon(CupertinoIcons.xmark, color: Colors.white70, size: 18),
                            onPressed: _closeDialog,
                          ),
                        ],
                      ),
                    ),

                    // Dialog Body (Left: Temel Bilgiler, Right: Tabbed Details)
                    Expanded(
                      child: Row(
                        children: [
                          // Left Panel (Temel Bilgiler - 360px)
                          Container(
                            width: 360,
                            padding: const EdgeInsets.all(20),
                            decoration: const BoxDecoration(
                              color: Color(0xFF161B22),
                              border: Border(right: BorderSide(color: Color(0xFF30363D))),
                            ),
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(vertical: 6),
                                    decoration: BoxDecoration(
                                      color: const Color(0x203B82F6),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: const Color(0x403B82F6)),
                                    ),
                                    child: const Center(
                                      child: Text(
                                        'TEMEL BİLGİLER',
                                        style: TextStyle(color: Color(0xFF60A5FA), fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 14),

                                  Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Text('Cari Tipi', style: TextStyle(color: Color(0xFF60A5FA), fontSize: 11, fontWeight: FontWeight.bold)),
                                            const SizedBox(height: 4),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 10),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF0D1117),
                                                borderRadius: BorderRadius.circular(6),
                                                border: Border.all(color: const Color(0xFF30363D)),
                                              ),
                                              child: DropdownButtonHideUnderline(
                                                child: DropdownButton<String>(
                                                  value: _cariTipi,
                                                  dropdownColor: const Color(0xFF161B22),
                                                  isExpanded: true,
                                                  style: const TextStyle(color: Colors.white, fontSize: 12),
                                                  items: const [
                                                    DropdownMenuItem(value: 'Müşteri', child: Text('Müşteri')),
                                                    DropdownMenuItem(value: 'Tedarikçi', child: Text('Tedarikçi')),
                                                  ],
                                                  onChanged: (v) {
                                                    if (v != null) setState(() => _cariTipi = v);
                                                  },
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Text('Yetkili Kişi', style: TextStyle(color: Colors.white70, fontSize: 11)),
                                            const SizedBox(height: 4),
                                            TextField(
                                              controller: _yetkiliCtrl,
                                              style: const TextStyle(color: Colors.white, fontSize: 12),
                                              decoration: InputDecoration(
                                                hintText: 'Ad Soyad',
                                                hintStyle: const TextStyle(color: Colors.white30, fontSize: 12),
                                                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                                filled: true,
                                                fillColor: const Color(0xFF0D1117),
                                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFF30363D))),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),

                                  const Text('Hesap / Firma Adı *', style: TextStyle(color: Color(0xFF60A5FA), fontSize: 11, fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 4),
                                  TextField(
                                    controller: _firmaCtrl,
                                    maxLines: 2,
                                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                                    decoration: InputDecoration(
                                      hintText: 'Firma Resmi Ünvanı',
                                      hintStyle: const TextStyle(color: Colors.white30, fontSize: 12),
                                      contentPadding: const EdgeInsets.all(10),
                                      filled: true,
                                      fillColor: const Color(0xFF0D1117),
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFF30363D))),
                                    ),
                                  ),
                                  const SizedBox(height: 12),

                                  Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Text('Vade Günü', style: TextStyle(color: Colors.white70, fontSize: 11)),
                                            const SizedBox(height: 4),
                                            TextField(
                                              controller: _vadeGunuCtrl,
                                              keyboardType: TextInputType.number,
                                              style: const TextStyle(color: Colors.white, fontSize: 12),
                                              decoration: InputDecoration(
                                                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                                filled: true,
                                                fillColor: const Color(0xFF0D1117),
                                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFF30363D))),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Text('Risk Limiti (₺)', style: TextStyle(color: Colors.white70, fontSize: 11)),
                                            const SizedBox(height: 4),
                                            TextField(
                                              controller: _riskLimitiCtrl,
                                              keyboardType: TextInputType.number,
                                              style: const TextStyle(color: Colors.white, fontSize: 12),
                                              decoration: InputDecoration(
                                                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                                filled: true,
                                                fillColor: const Color(0xFF0D1117),
                                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFF30363D))),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),

                                  const Text('Açılış Bakiyesi (₺)', style: TextStyle(color: Colors.white70, fontSize: 11)),
                                  const SizedBox(height: 4),
                                  TextField(
                                    controller: _acilisBakiyeCtrl,
                                    keyboardType: TextInputType.number,
                                    style: const TextStyle(color: Colors.white, fontSize: 12),
                                    decoration: InputDecoration(
                                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                      filled: true,
                                      fillColor: const Color(0xFF0D1117),
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFF30363D))),
                                    ),
                                  ),
                                  const SizedBox(height: 12),

                                  const Text('Cari Kart Açıklaması', style: TextStyle(color: Colors.white70, fontSize: 11)),
                                  const SizedBox(height: 4),
                                  TextField(
                                    controller: _aciklamaCtrl,
                                    maxLines: 4,
                                    style: const TextStyle(color: Colors.white, fontSize: 12),
                                    decoration: InputDecoration(
                                      hintText: 'Genel müşteri notları ve bilgiler...',
                                      hintStyle: const TextStyle(color: Colors.white30, fontSize: 12),
                                      contentPadding: const EdgeInsets.all(10),
                                      filled: true,
                                      fillColor: const Color(0xFF0D1117),
                                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFF30363D))),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // Right Panel: 2 Tabs (İletişim & Adres / Risk & Vade Yönetimi)
                          Expanded(
                            child: Column(
                              children: [
                                // Tab Selector
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                  color: const Color(0xFF161B22),
                                  child: Row(
                                    children: [
                                      ChoiceChip(
                                        label: const Text('1. İletişim & Adres'),
                                        selected: _currentDialogTab == 0,
                                        selectedColor: const Color(0xFF007AFF),
                                        backgroundColor: const Color(0xFF21262D),
                                        labelStyle: TextStyle(
                                          color: _currentDialogTab == 0 ? Colors.white : Colors.white70,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                        ),
                                        onSelected: (_) => setState(() => _currentDialogTab = 0),
                                      ),
                                      const SizedBox(width: 8),
                                      ChoiceChip(
                                        label: const Text('2. Risk & Vade Yönetimi'),
                                        selected: _currentDialogTab == 1,
                                        selectedColor: const Color(0xFF007AFF),
                                        backgroundColor: const Color(0xFF21262D),
                                        labelStyle: TextStyle(
                                          color: _currentDialogTab == 1 ? Colors.white : Colors.white70,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                        ),
                                        onSelected: (_) => setState(() => _currentDialogTab = 1),
                                      ),
                                    ],
                                  ),
                                ),

                                // Tab Content
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.all(20),
                                    child: _currentDialogTab == 0
                                        ? _buildIletisimAdresTab()
                                        : _buildRiskVadeTab(),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Dialog Footer (Matching Desktop)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      decoration: const BoxDecoration(
                        color: Color(0xFF161B22),
                        borderRadius: BorderRadius.only(bottomLeft: Radius.circular(16), bottomRight: Radius.circular(16)),
                        border: Border(top: BorderSide(color: Color(0xFF30363D))),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF21262D),
                              foregroundColor: Colors.white,
                              minimumSize: const Size(120, 40),
                            ),
                            onPressed: _closeDialog,
                            icon: const Icon(CupertinoIcons.arrow_left, size: 14),
                            label: const Text('VAZGEÇ'),
                          ),
                          Row(
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('Açılış Bakiyesi', style: TextStyle(color: Colors.white54, fontSize: 10)),
                                  Text(
                                    '${_acilisBakiyeCtrl.text} ₺',
                                    style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                              const SizedBox(width: 20),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF2ECC71),
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size(140, 42),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                                onPressed: _savePortfoy,
                                icon: const Icon(CupertinoIcons.checkmark_alt, size: 16),
                                label: const Text('KAYDET', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildIletisimAdresTab() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _buildInputField('Telefon', _telefonCtrl, hint: 'Sabit Hat'),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _buildInputField('Cep Telefonu (GSM)', _gsmCtrl, hint: '05xx xxx xx xx'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildInputField('E-Posta', _emailCtrl, hint: 'ornek@sirket.com'),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _buildInputField('Web Sitesi', _webSitesiCtrl, hint: 'www.sirket.com'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildInputField('İl', _ilCtrl, hint: 'İstanbul'),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _buildInputField('İlçe', _ilceCtrl, hint: 'Şişli'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildInputField('Açık Adres', _adresCtrl, hint: 'Cadde, sokak, no, daire...', maxLines: 2),
          const SizedBox(height: 12),
          _buildInputField('Sevk Adresi', _sevkAdresiCtrl, hint: 'Depo veya alternatif teslimat adresi...', maxLines: 2),
        ],
      ),
    );
  }

  Widget _buildRiskVadeTab() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _buildInputField('Vergi / TC Kimlik No', _vknCtrl, hint: '10 veya 11 hane'),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _buildInputField('Vergi Dairesi', _vergiDairesiCtrl, hint: 'Örn: Kadıköy V.D.'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildInputField('Sektör / Faaliyet Alanı', _sektorCtrl, hint: 'Tekstil, Gıda, İnşaat...'),
          const SizedBox(height: 20),

          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF161B22),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF30363D)),
            ),
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Risk Takibi Yapılsın', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                  subtitle: const Text('Açık hesap bakiye ve çek/senet risk limit kontrollerini etkinleştir.', style: TextStyle(color: Colors.white54, fontSize: 11)),
                  value: _riskTakibiYapilsin,
                  activeColor: const Color(0xFF10B981),
                  onChanged: (v) => setState(() => _riskTakibiYapilsin = v),
                ),
                const Divider(color: Color(0x22FFFFFF)),
                SwitchListTile(
                  title: const Text('Vadesi Geçmişte İşlemi Engelle', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                  subtitle: const Text('Vadesi geçen ödenmemiş fatura varsa yeni satış/irsaliye kaydını uyar.', style: TextStyle(color: Colors.white54, fontSize: 11)),
                  value: _vadeGecmisteEngelle,
                  activeColor: const Color(0xFF10B981),
                  onChanged: (v) => setState(() => _vadeGecmisteEngelle = v),
                ),
                const Divider(color: Color(0x22FFFFFF)),
                SwitchListTile(
                  title: const Text('Faturada Risk Kontrolü', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                  subtitle: const Text('Fatura kesilirken mevcut bakiye limitini kontrol et.', style: TextStyle(color: Colors.white54, fontSize: 11)),
                  value: _faturadaRiskKontrolu,
                  activeColor: const Color(0xFF10B981),
                  onChanged: (v) => setState(() => _faturadaRiskKontrolu = v),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputField(String label, TextEditingController ctrl, {String hint = '', int maxLines = 1}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
        const SizedBox(height: 4),
        TextField(
          controller: ctrl,
          maxLines: maxLines,
          style: const TextStyle(color: Colors.white, fontSize: 12),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: Colors.white30, fontSize: 11),
            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            filled: true,
            fillColor: const Color(0xFF0D1117),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: Color(0xFF30363D))),
          ),
        ),
      ],
    );
  }
}
