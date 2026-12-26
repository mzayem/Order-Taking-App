import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../db/database.dart';

/// The main software's licence, judged with the date and access rules of its
/// core (SYSValidator.EvaluateLocal).
///
/// The phone only copies the licence from `/api/Setting`: the main software
/// fetches it from LicenseHub, and the API verifies and enforces it on login and
/// every request. The check here is for use away from the server.
class Licence {
  Licence._();

  /// The core blocks this long after the grace end or the signed licence end.
  static const blockAfter = Duration(days: 3);

  static Map<String, dynamic>? _decode(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final json = jsonDecode(utf8.decode(base64Decode(payload)));
      return json is Map<String, dynamic> ? json : null;
    } catch (_) {
      return null;
    }
  }

  /// "allow", "readonly" or null for anything else ("restricted", unknown).
  static String? _access(Object? value) {
    final a = value?.toString().trim().toLowerCase().replaceAll(
          RegExp('[-_]'),
          '',
        );
    return a == 'allow' || a == 'readonly' ? a : null;
  }

  /// The earlier of the signed licence end and the grace end.
  static DateTime _end(Map<String, dynamic> json) {
    final exp =
        DateTime.fromMillisecondsSinceEpoch((json['exp'] as num).toInt());
    final grace = DateTime.tryParse(json['graceUntil']?.toString() ?? '');
    return grace != null && grace.isBefore(exp) ? grace : exp;
  }

  /// Whether a licence payload (base64 JSON) no longer lets the app open: access
  /// restricted, or past the block date. Between `exp` / `graceUntil` and that
  /// date the licence is only read-only (the API then accepts cash alone).
  /// Null when the payload cannot be read.
  static bool? isBlocked(String? payload, {DateTime? now}) {
    final json = _decode(payload);
    if (json == null || json['exp'] is! num) return null;
    if (json['access'] != null && _access(json['access']) == null) return true;
    return (now ?? DateTime.now()).isAfter(_end(json).add(blockAfter));
  }

  /// Copies a newer licence from the main software. Offline or on any error the
  /// stored one is kept. False only when the server now belongs to a different
  /// installation (nothing is stored then).
  static Future<bool> sync() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final baseUrl = prefs.getString('baseUrl') ?? '';
      if (baseUrl.isEmpty) return true;

      final res = await http
          .get(Uri.parse('$baseUrl/api/Setting'))
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return true;

      final current = jsonDecode(res.body)['headerRef']?.toString();
      if (current == null || current.isEmpty) return true;

      // The licence text changes about once a day: only a different
      // installation id means this phone now points at another company.
      final saved = prefs.getString('headerRef');
      final savedId = AppDatabase.licenceSettingsId(saved);
      final currentId = AppDatabase.licenceSettingsId(current);
      if (savedId != null && currentId != null && savedId != currentId) {
        return false;
      }

      if (current != saved) {
        await prefs.setString('headerRef', current);
        await AppDatabase.updateLicence(current);
      }
    } catch (e) {
      debugPrint('Licence sync failed: $e'); // keep the stored licence
    }
    return true;
  }
}
