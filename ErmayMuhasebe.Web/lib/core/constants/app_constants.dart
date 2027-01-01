import 'dart:math';

class AppConstants {
  static const String appName = 'VK';
  static const String appVersion = '2026.1 Web';

  // Supabase Cloud Project Configuration
  static const String supabaseUrl = 'https://fqgbdymffknglqeqoogt.supabase.co';
  static const String supabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImZxZ2JkeW1mZmtuZ2xxZXFvb2d0Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODk1ODUzMDEsImV4cCI6MjEwNTE2MTMwMX0.pBeE2ivWpbkAd8KSN1y2pXNZPIr_1mGMLXXHYPzjTDg';

  static const String defaultTenantId = 'tenant_ermay_master';

  // Web ID Pool Contract: 2,000,000,000 .. 2,147,483,640
  static const int webIdMin = 2000000000;
  static const int webIdMax = 2147483640;

  // Document Prefixes (Web Contract)
  static const String webInvoicePrefix = 'WB-FTR-';
  static const String webOrderPrefix = 'WB-SIP-';
  static const String webQuotePrefix = 'WB-TKF-';
  static const String webReceiptPrefix = 'WB-THS-';
  static const String webPaymentPrefix = 'WB-ODM-';
  static const String webDocPrefix = 'WB-';

  static int _lastGeneratedId = webIdMin;
  static int _docSeq = 0;
  static final Random _rng = Random();

  /// Generates a strictly monotonic numeric ID in the Web ID pool (2,000,000,000 .. 2,147,483,640)
  static int generateWebId() {
    final tsPart = (DateTime.now().millisecondsSinceEpoch ~/ 1000) % 140000000;
    int candidate = webIdMin + tsPart;
    if (candidate <= _lastGeneratedId) {
      candidate = _lastGeneratedId + 1;
    }
    if (candidate > webIdMax) {
      candidate = webIdMin + ((candidate - webIdMin) % (webIdMax - webIdMin));
    }
    _lastGeneratedId = candidate;
    return candidate;
  }

  /// Generates a standard UUIDv4 string for sync_guid / uuid columns
  static String generateUuid() {
    final bytes = List<int>.generate(16, (_) => _rng.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
    bytes[8] = (bytes[8] & 0x3f) | 0x80; // variant
    String hex(int b) => b.toRadixString(16).padLeft(2, '0');
    return '${hex(bytes[0])}${hex(bytes[1])}${hex(bytes[2])}${hex(bytes[3])}-'
        '${hex(bytes[4])}${hex(bytes[5])}-'
        '${hex(bytes[6])}${hex(bytes[7])}-'
        '${hex(bytes[8])}${hex(bytes[9])}-'
        '${hex(bytes[10])}${hex(bytes[11])}${hex(bytes[12])}${hex(bytes[13])}${hex(bytes[14])}${hex(bytes[15])}';
  }

  /// Generates a Web document number such as WB-FTR-20261122-0001
  static String generateWebDocumentNo([String type = 'FTR', DateTime? date]) {
    final d = date ?? DateTime.now();
    final yyyy = d.year.toString().padLeft(4, '0');
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    _docSeq = (_docSeq + 1) % 10000;
    final randSuffix = ((d.millisecondsSinceEpoch % 9000) + 1000 + _docSeq) % 10000;
    final cleanType = type.toUpperCase().replaceAll('WB-', '').replaceAll('-', '');
    final prefix = cleanType.isEmpty ? 'FTR' : cleanType;
    return 'WB-$prefix-$yyyy$mm$dd-${randSuffix.toString().padLeft(4, '0')}';
  }

  // UI Breakpoints
  static const double mobileBreakpoint = 768.0;
  static const double tabletBreakpoint = 1024.0;
}
