import 'package:flutter_test/flutter_test.dart';
import 'package:rhris/core/router/router.dart';
import 'package:rhris/features/auth/controller.dart';
import 'package:rhris/features/reports/pages.dart';
import 'package:rhris/shared/models/models.dart';
import 'support.dart';

void main() {
  test('No default accounts and no insecure endpoints', () async {
    final storage = Preferences();
    final app = AppController(storage, null);
    await app.restore();
    expect(app.ready, isFalse);
    if (app.configurable) {
      expect(() => app.repo, throwsA(isA<Problem>()));
      for (final url in [
        'http://example.org',
        'https://u:p@example.org',
        'https://example.org/v1?token=1',
        'https://example.org/x',
      ]) {
        await expectLater(app.configure(url), throwsA(isA<Problem>()));
      }
      await app.configure('https://hr.example.org/');
      expect(app.server, 'https://hr.example.org/v1');
      expect(storage.values.keys, [AppController.serverKey]);
      final next = AppController(storage, null);
      await next.restore();
      expect(next.server, app.server);
      expect(next.ready, isFalse);
    }
  });
  test('Reports require login and setting an office requires HRD', () {
    expect(guard(false, false, '/reports'), '/login');
    expect(guard(true, false, '/kpi'), isNull);
    expect(guard(true, false, '/office'), '/employee');
    expect(guard(true, true, '/office'), isNull);
    expect(guard(true, false, '/hrd-requests'), '/employee');
    expect(guard(true, true, '/hrd-requests'), isNull);
  });
  test('CSV contains grades and escapes formulas and double quotes', () {
    final csv = reportCsv(
      [
        {
          'employee': 'A',
          'period': '2026-12',
          'name': '=123',
          'department': 'Produksi "A"',
        },
      ],
      {
        'A': {'score': 89},
      },
    );
    expect(csv, contains("'=123"));
    expect(csv, contains('Produksi ""A""'));
    expect(csv, contains('"89"'));
  });
}
