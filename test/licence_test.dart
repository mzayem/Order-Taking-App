import 'dart:convert';

import 'package:dmc/services/licence.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 1, 10);

  String payload({required DateTime exp, String? access, DateTime? grace}) =>
      base64Encode(utf8.encode(jsonEncode({
        'exp': exp.millisecondsSinceEpoch,
        if (access != null) 'access': access,
        if (grace != null) 'graceUntil': grace.toIso8601String(),
      })));

  bool? blocked(String? p) => Licence.isBlocked(p, now: now);
  DateTime ago(int days) => now.subtract(Duration(days: days));

  test('stays open (read-only) for 3 days after the licence ends', () {
    expect(blocked(payload(exp: ago(2), access: 'allow')), false);
    expect(blocked(payload(exp: ago(4), access: 'allow')), true);
  });

  test('an earlier grace end starts the 3 days', () {
    final future = now.add(const Duration(days: 5));
    expect(blocked(payload(exp: future, grace: ago(2))), false);
    expect(blocked(payload(exp: future, grace: ago(4))), true);
  });

  test('access: allow and read-only open, anything else is blocked', () {
    final future = now.add(const Duration(days: 5));
    expect(blocked(payload(exp: future, access: 'read-only')), false);
    expect(blocked(payload(exp: future, access: 'restricted')), true);
  });

  test('unreadable payload is unknown', () {
    expect(blocked(null), null);
    expect(blocked('{}'), null);
  });
}
