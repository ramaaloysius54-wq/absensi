import 'package:flutter_test/flutter_test.dart';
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
    throw PendingHrd('registration-id', first: first);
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
  for (final first in [true, false]) {
    testWidgets(
      'Four-field registration stays signed out until review (first=$first)',
      (tester) async {
        final api = RegistrationApi()..first = first;
        final storage = Preferences();
        final app = AppController(storage, api);
        await app.restore();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [appProvider.overrideWith((ref) => app)],
            child: const MaterialApp(home: LoginPage()),
          ),
        );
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
        expect(find.text('Menunggu persetujuan'), findsOneWidget);
        expect(find.text('Salin ID'), first ? findsOneWidget : findsNothing);
        expect(storage.values, isEmpty);
        expect(app.session, isNull);
        await tester.tap(find.text('Mengerti'));
        await tester.pumpAndSettle();
        expect(find.text('Masuk'), findsOneWidget);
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
