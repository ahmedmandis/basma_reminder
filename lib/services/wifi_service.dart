import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:network_info_plus/network_info_plus.dart';

/// خدمة قراءة اسم شبكة Wi-Fi الحالية لتحسين الدقة داخل المباني والمصانع.
class WifiService {
  static final NetworkInfo _info = NetworkInfo();

  static String? normalizeSsid(String? raw) {
    if (raw == null) return null;
    var cleaned = raw.trim();
    if (cleaned.startsWith('"') && cleaned.endsWith('"') && cleaned.length > 1) {
      cleaned = cleaned.substring(1, cleaned.length - 1).trim();
    }
    if (cleaned.isEmpty ||
        cleaned == '<unknown ssid>' ||
        cleaned == '0x' ||
        cleaned == 'null') {
      return null;
    }
    return cleaned;
  }

  static Future<String?> getCurrentSsid() async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return null;
    try {
      final raw = await _info.getWifiName().timeout(const Duration(seconds: 3));
      return normalizeSsid(raw);
    } catch (e) {
      debugPrint('WifiService.getCurrentSsid error: $e');
      return null;
    }
  }

  static bool matches(String? currentSsid, String? targetSsid) {
    final c = normalizeSsid(currentSsid);
    final t = normalizeSsid(targetSsid);
    if (c == null || t == null) return false;
    return c.toLowerCase() == t.toLowerCase();
  }
}
