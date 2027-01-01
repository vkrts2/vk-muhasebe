import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:printing/printing.dart';

// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

/// Web tarayıcısında Excel / CSV / PDF / Rapor dosyalarını doğrudan kullanıcının
/// bilgisayarına indiren ve dosya seçtiren yardımcı servis. UTF-8 BOM ekleyerek Türkçe
/// karakterlerin (ç, ğ, ı, ö, ş, ü, ₺) Excel'de hatasız açılmasını sağlar.
class WebFileDownloader {
  static Future<void> downloadFile(
    String filename,
    Uint8List bytes, {
    String? mimeType,
  }) async {
    if (kIsWeb) {
      try {
        final blob = html.Blob([bytes], mimeType ?? 'application/octet-stream');
        final url = html.Url.createObjectUrlFromBlob(blob);
        final anchor = html.AnchorElement(href: url)
          ..setAttribute('download', filename)
          ..click();
        html.Url.revokeObjectUrl(url);
        return;
      } catch (e) {
        debugPrint('[WebFileDownloader] html download error: $e');
      }
    }
    await Printing.sharePdf(bytes: bytes, filename: filename);
  }

  static Future<void> downloadCsv(String filename, String csvContent) async {
    // UTF-8 BOM ekle (Excel için zorunlu)
    final bom = [0xEF, 0xBB, 0xBF];
    final encoded = utf8.encode(csvContent);
    final fullBytes = Uint8List.fromList([...bom, ...encoded]);
    await downloadFile(filename, fullBytes, mimeType: 'text/csv;charset=utf-8');
  }

  static Future<void> downloadJson(String filename, String jsonContent) async {
    final encoded = utf8.encode(jsonContent);
    await downloadFile(filename, Uint8List.fromList(encoded), mimeType: 'application/json');
  }

  static Future<void> downloadTextFile(String filename, String textContent, {String? mimeType}) async {
    final encoded = utf8.encode(textContent);
    await downloadFile(filename, Uint8List.fromList(encoded), mimeType: mimeType ?? 'text/plain');
  }

  static Future<void> downloadExcelFile(String filename, Uint8List bytes) async {
    await downloadFile(
      filename,
      bytes,
      mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
  }

  /// Web tarayıcısında binary dosya seçici açar (.xlsx, .xls, .csv, .txt, .pdf vb.)
  /// Dosyayı ArrayBuffer olarak okur ve adıyla birlikte Uint8List baytlarını döndürür.
  static Future<WebPickedFile?> pickBinaryFile({
    List<String> extensions = const ['.xlsx', '.xls', '.csv', '.txt'],
  }) async {
    if (!kIsWeb) return null;
    try {
      final completer = Completer<WebPickedFile?>();
      final uploadInput = html.FileUploadInputElement();
      uploadInput.accept = extensions.join(',');
      uploadInput.click();

      uploadInput.onChange.listen((e) {
        final files = uploadInput.files;
        if (files == null || files.isEmpty) {
          if (!completer.isCompleted) completer.complete(null);
          return;
        }
        final file = files[0];
        final reader = html.FileReader();
        reader.onLoadEnd.listen((e) {
          try {
            final result = reader.result;
            if (result is ByteBuffer) {
              completer.complete(WebPickedFile(name: file.name, bytes: Uint8List.view(result)));
            } else if (result is Uint8List) {
              completer.complete(WebPickedFile(name: file.name, bytes: result));
            } else if (result is List<int>) {
              completer.complete(WebPickedFile(name: file.name, bytes: Uint8List.fromList(result)));
            } else {
              completer.complete(null);
            }
          } catch (err) {
            debugPrint('[WebFileDownloader] decode error: $err');
            completer.complete(null);
          }
        });
        reader.onError.listen((e) {
          if (!completer.isCompleted) completer.complete(null);
        });
        reader.readAsArrayBuffer(file);
      });

      return completer.future;
    } catch (e) {
      debugPrint('[WebFileDownloader] pickBinaryFile error: $e');
      return null;
    }
  }

  /// Masaüstü OpenFilePickerAsync ile birebir eşdeğer:
  /// Web tarayıcısında dosya seçici açar (.csv, .xlsx, .txt) ve seçilen dosya içeriğini metin olarak okur.
  static Future<String?> pickTextFile({List<String> extensions = const ['.csv', '.txt', '.tsv']}) async {
    if (!kIsWeb) return null;
    try {
      final completer = Completer<String?>();
      final uploadInput = html.FileUploadInputElement();
      uploadInput.accept = extensions.join(',');
      uploadInput.click();

      uploadInput.onChange.listen((e) {
        final files = uploadInput.files;
        if (files == null || files.isEmpty) {
          if (!completer.isCompleted) completer.complete(null);
          return;
        }
        final file = files[0];
        final reader = html.FileReader();
        reader.onLoadEnd.listen((e) {
          if (!completer.isCompleted) completer.complete(reader.result as String?);
        });
        reader.onError.listen((e) {
          if (!completer.isCompleted) completer.complete(null);
        });
        reader.readAsText(file);
      });

      return completer.future;
    } catch (e) {
      debugPrint('[WebFileDownloader] pickTextFile error: $e');
      return null;
    }
  }
}

class WebPickedFile {
  final String name;
  final Uint8List bytes;

  WebPickedFile({required this.name, required this.bytes});

  bool get isExcel => name.toLowerCase().endsWith('.xlsx') || name.toLowerCase().endsWith('.xls');
  bool get isCsvOrText =>
      name.toLowerCase().endsWith('.csv') ||
      name.toLowerCase().endsWith('.txt') ||
      name.toLowerCase().endsWith('.tsv');
}


