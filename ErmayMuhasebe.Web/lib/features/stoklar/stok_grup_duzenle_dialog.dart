import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/models/app_models.dart';
import '../../core/services/supabase_service.dart';

/// Masaüstü StokGrupDuzenleView.axaml ile 1-e-1 Uyumlu Dinamik Stok Grubu Yönetim Penceresi
class StokGrupDuzenleDialog {
  static Future<void> show(
    BuildContext context, {
    VoidCallback? onGroupsChanged,
  }) async {
    await showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => _StokGrupDuzenleContent(onGroupsChanged: onGroupsChanged),
    );
  }
}

class _StokGrupDuzenleContent extends StatefulWidget {
  final VoidCallback? onGroupsChanged;

  const _StokGrupDuzenleContent({this.onGroupsChanged});

  @override
  State<_StokGrupDuzenleContent> createState() => _StokGrupDuzenleContentState();
}

class _StokGrupDuzenleContentState extends State<_StokGrupDuzenleContent> {
  final _service = SupabaseService();
  List<StokGrupDef> _gruplar = [];
  bool _isLoading = true;

  final _adCtrl = TextEditingController();
  final _aciklamaCtrl = TextEditingController();
  StokGrupDef? _selectedGroup;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadGroups();
  }

  @override
  void dispose() {
    _adCtrl.dispose();
    _aciklamaCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadGroups() async {
    setState(() => _isLoading = true);
    final list = await _service.fetchStokGruplari();
    if (mounted) {
      setState(() {
        _gruplar = list;
        _isLoading = false;
      });
    }
  }

  void _selectGroup(StokGrupDef g) {
    setState(() {
      _selectedGroup = g;
      _adCtrl.text = g.grupAdi;
      _aciklamaCtrl.text = g.aciklama ?? '';
    });
  }

  void _clearSelection() {
    setState(() {
      _selectedGroup = null;
      _adCtrl.clear();
      _aciklamaCtrl.clear();
    });
  }

  Future<void> _saveGroup() async {
    final ad = _adCtrl.text.trim();
    if (ad.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lütfen grup adını giriniz.'), backgroundColor: Colors.red),
      );
      return;
    }

    setState(() => _isSaving = true);
    final item = StokGrupDef(
      id: _selectedGroup?.id ?? '',
      uuid: _selectedGroup?.uuid ?? 'GRP-${DateTime.now().millisecondsSinceEpoch}',
      grupAdi: ad,
      aciklama: _aciklamaCtrl.text.trim(),
      sira: _selectedGroup?.sira ?? (_gruplar.length + 1),
    );

    final success = await _service.saveStokGrup(item);
    setState(() => _isSaving = false);

    if (mounted) {
      if (success) {
        _clearSelection();
        _loadGroups();
        widget.onGroupsChanged?.call();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Stok grubu başarıyla kaydedildi.'), backgroundColor: Color(0xFF10B981)),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kayıt sırasında hata oluştu.'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _deleteGroup(StokGrupDef g) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF161B22),
        title: const Text('Grubu Sil', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Text('\'${g.grupAdi}\' grubunu silmek istediğinizden emin misiniz?', style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç', style: TextStyle(color: Colors.white60))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sil', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      setState(() {
        _gruplar.removeWhere((item) => item.uuid == g.uuid || item.grupAdi == g.grupAdi);
        if (_selectedGroup?.uuid == g.uuid) _clearSelection();
      });

      await _service.deleteStokGrup(g.uuid);
      if (mounted) {
        _loadGroups();
        widget.onGroupsChanged?.call();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Stok grubu silindi.'), backgroundColor: Color(0xFF10B981)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFF161B22),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFF30363D)),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 50, vertical: 30),
      child: SizedBox(
        width: 780,
        height: 560,
        child: Column(
          children: [
            // Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Color(0xFF30363D))),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0x2610B981),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(CupertinoIcons.square_grid_2x2_fill, color: Color(0xFF10B981), size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Text('Stok Grupları Yönetimi', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white)),
                        SizedBox(height: 2),
                        Text('Ürün kategorilerini ve hiyerarşik grup tanımlarını yapılandırın.', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(CupertinoIcons.xmark_circle_fill, color: Colors.white60, size: 22),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Content (Sol Liste, Sağ Form)
            Expanded(
              child: Row(
                children: [
                  // Sol Liste
                  Expanded(
                    flex: 5,
                    child: Container(
                      decoration: const BoxDecoration(
                        border: Border(right: BorderSide(color: Color(0xFF30363D))),
                      ),
                      child: _isLoading
                          ? const Center(child: CupertinoActivityIndicator(radius: 12, color: Color(0xFF10B981)))
                          : ListView.separated(
                              itemCount: _gruplar.length,
                              separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFF21262D)),
                              itemBuilder: (_, idx) {
                                final g = _gruplar[idx];
                                final isSelected = _selectedGroup?.uuid == g.uuid;
                                return ListTile(
                                  dense: true,
                                  selected: isSelected,
                                  selectedTileColor: const Color(0x2610B981),
                                  leading: CircleAvatar(
                                    radius: 14,
                                    backgroundColor: isSelected ? const Color(0xFF10B981) : const Color(0xFF21262D),
                                    child: Text(
                                      g.grupAdi.isNotEmpty ? g.grupAdi[0].toUpperCase() : 'G',
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isSelected ? Colors.white : Colors.white70),
                                    ),
                                  ),
                                  title: Text(g.grupAdi, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white)),
                                  subtitle: g.aciklama != null && g.aciklama!.isNotEmpty ? Text(g.aciklama!, style: const TextStyle(fontSize: 11, color: Colors.white60)) : null,
                                  trailing: IconButton(
                                    tooltip: 'Grubu Sil',
                                    icon: const Icon(CupertinoIcons.trash, size: 16, color: Color(0xFFEF4444)),
                                    onPressed: () => _deleteGroup(g),
                                  ),
                                  onTap: () => _selectGroup(g),
                                );
                              },
                            ),
                    ),
                  ),

                  // Sağ Form
                  Expanded(
                    flex: 6,
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                _selectedGroup != null ? 'Grubu Düzenle' : 'Yeni Grup Ekle',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF10B981)),
                              ),
                              if (_selectedGroup != null)
                                TextButton.icon(
                                  icon: const Icon(CupertinoIcons.plus_circle, size: 14, color: Colors.white60),
                                  label: const Text('Yeni Giriş', style: TextStyle(color: Colors.white60, fontSize: 12)),
                                  onPressed: _clearSelection,
                                ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          const Text('Grup Adı *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white70)),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _adCtrl,
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                            decoration: InputDecoration(
                              hintText: 'Örn: Tekstil, Hammadde, Gıda...',
                              hintStyle: const TextStyle(color: Colors.white30, fontSize: 13),
                              filled: true,
                              fillColor: const Color(0xFF0D1117),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF30363D))),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF30363D))),
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text('Açıklama', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white70)),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _aciklamaCtrl,
                            maxLines: 3,
                            style: const TextStyle(color: Colors.white, fontSize: 13),
                            decoration: InputDecoration(
                              hintText: 'Grup hakkında opsiyonel not veya açıklama...',
                              hintStyle: const TextStyle(color: Colors.white30, fontSize: 13),
                              filled: true,
                              fillColor: const Color(0xFF0D1117),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF30363D))),
                              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFF30363D))),
                            ),
                          ),
                          const Spacer(),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF10B981),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              icon: _isSaving
                                  ? const CupertinoActivityIndicator(radius: 8, color: Colors.white)
                                  : const Icon(CupertinoIcons.checkmark_alt_circle_fill, size: 18),
                              label: Text(_isSaving ? 'Kaydediliyor...' : (_selectedGroup != null ? 'Değişiklikleri Kaydet' : 'Grubu Sisteme Ekle'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                              onPressed: _isSaving ? null : _saveGroup,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

