import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rhris/main.dart';
import 'package:rhris/features/dashboard_hrd/dashboard.dart';
import 'package:rhris/features/auth/pages.dart';
import 'package:rhris/shared/data/repository.dart';
import 'package:rhris/shared/widgets/ui.dart';
import 'fixtures/mock_repository.dart';
import 'support.dart';

class RegistrationApi extends MockRepository {
  RegistrationApi() : super(MemoryVault());
  Json? sent;
  bool first = true;
  bool reviewed = false;

  @override
  Future<Session> register(Json input) async {
    sent = input;
    if (first) return login(demoHR, demoPassword);
    throw const PendingHrd();
  }

  @override
  Future<List<Json>> hrdRequests() async => reviewed
      ? []
      : [
          {
            'id': 'other',
            'name': 'Dewi',
            'email': 'dewi@example.org',
            'nik': 'HR003',
          },
        ];
  @override
  Future<void> reviewHrd(String id, bool approve) async {
    expect(id, 'other');
    expect(approve, isTrue);
    reviewed = true;
  }
}

void main() {
  setUpAll(() => initializeDateFormatting('id_ID'));
  for (final first in [true, false]) {
    testWidgets(
      'Direct dashboard for first HRD, review for later registrations (first=$first)',
      (tester) async {
        final api = RegistrationApi()..first = first;
        final storage = Preferences();
        final app = AppController(storage, api);
        await app.restore();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [appProvider.overrideWith((ref) => app)],
            child: const Rhris(),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Daftar sebagai HRD'));
        await tester.pumpAndSettle();
        final inputs = find.byType(TextField);
        expect(inputs, findsNWidgets(4));
        for (final f in [
          'Dewi',
          'HR003',
          'dewi@example.org',
          'TestAccount!234',
        ].indexed) {
          await tester.enterText(inputs.at(f.$1), f.$2);
        }
        await tester.ensureVisible(find.text('Daftar HRD sekarang'));
        await tester.tap(find.text('Daftar HRD sekarang'));
        await tester.pumpAndSettle();
        expect(
          api.sent?.keys,
          unorderedEquals(['name', 'nik', 'email', 'password']),
        );
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('Salin ID'), findsNothing);
        if (first) {
          expect(app.ready && app.hr, isTrue);
          expect(storage.values.containsKey(app.key), isTrue);
          expect(find.byType(HrdDashboard), findsOneWidget);
          expect(find.byType(LoginPage), findsNothing);
        } else {
          expect(app.session, isNull);
          expect(storage.values, isEmpty);
          expect(find.textContaining('Pendaftaran diterima.'), findsOneWidget);
          expect(find.text('Masuk'), findsOneWidget);
        }
        expect(find.text('TestAccount!234'), findsNothing);
      },
    );
  }
  testWidgets('Active HRD must confirm a request before approval', (
    tester,
  ) async {
    final api = RegistrationApi();
    final app = AppController(Preferences(), api);
    await app.restore();
    await app.login(demoHR, demoPassword);
    expect(app.hr, isTrue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appProvider.overrideWith((ref) => app)],
        child: const MaterialApp(home: HrdRequestsPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Setujui'));
    await tester.pumpAndSettle();
    expect(api.reviewed, isFalse);
    await tester.tap(find.text('Setujui').last);
    await tester.pumpAndSettle();
    expect(api.reviewed, isTrue);
    expect(find.text('Tidak ada pendaftaran yang menunggu.'), findsOneWidget);
  });
}
