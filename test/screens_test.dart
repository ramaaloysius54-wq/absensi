import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rhris/main.dart';
import 'package:rhris/shared/widgets/ui.dart';
import 'fixtures/mock_repository.dart';
import 'package:rhris/core/router/router.dart';
import 'support.dart';

const shots = bool.fromEnvironment('CAPTURE');
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    if (shots) {
      await (FontLoader('Manrope')
            ..addFont(rootBundle.load('assets/fonts/Manrope.ttf'))
            ..addFont(rootBundle.load('assets/fonts/ManropeBold.ttf')))
          .load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    }
  });
  for (final hr in [false, true]) {
    testWidgets(
      '${hr ? 'HRD' : 'Employee'} login, routes, responsive layout and sign-out',
      (tester) async {
        final size = Size(shots ? 393 : 320, shots ? 852 : 700);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final prefs = Preferences();
        final app = AppController(prefs, MockRepository(MemoryVault()));
        await app.restore();
        final container = ProviderContainer(
          overrides: [appProvider.overrideWith((ref) => app)],
        );
        final boundary = GlobalKey();
        Future<void> snap(String name) async {
          if (!shots) return;
          await tester.pumpAndSettle();
          await tester.runAsync(() async {
            final b =
                boundary.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final img = await b.toImage(pixelRatio: 2);
            final out = await img.toByteData(format: ui.ImageByteFormat.png);
            Directory('screenshots').createSync();
            File(
              'screenshots/$name.png',
            ).writeAsBytesSync(out!.buffer.asUint8List());
            img.dispose();
          });
        }

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: RepaintBoundary(key: boundary, child: const Rhris()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Selamat datang'), findsOneWidget);
        expect(
          tester.widget<Text>(find.text('Selamat datang')).textAlign,
          TextAlign.center,
        );
        expect(
          tester.getCenter(find.byType(Brand)).dx,
          closeTo(size.width / 2, 1),
        );
        if (shots) {
          await tester.runAsync(() async {
            await precacheImage(
              const ResizeImage(
                AssetImage('assets/images/logo_foreground.png'),
                width: 192,
              ),
              tester.element(find.byType(Brand)),
            );
          });
          await tester.pump();
        }
        if (!hr) await snap('login');
        expect(find.text('Daftar sebagai HRD'), findsOneWidget);
        await tester.tap(find.text('Daftar sebagai HRD'));
        await tester.pumpAndSettle();
        expect(find.text('Daftar HRD'), findsOneWidget);
        expect(
          tester.widget<Text>(find.text('Daftar HRD')).textAlign,
          TextAlign.center,
        );
        expect(
          tester.getCenter(find.byType(Brand)).dx,
          closeTo(size.width / 2, 1),
        );
        expect(find.byType(TextField), findsNWidgets(4));
        expect(find.text('Daftar HRD sekarang'), findsOneWidget);
        if (hr) await snap('register');
        await tester.ensureVisible(find.text('Kembali ke login'));
        await tester.tap(find.text('Kembali ke login'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField).first,
          hr ? demoHR : demoEmployee,
        );
        await tester.enterText(find.byType(TextField).last, demoPassword);
        await tester.ensureVisible(find.text('Masuk'));
        await tester.tap(find.text('Masuk'));
        await tester.pumpAndSettle();
        expect(app.ready, isTrue);
        expect(app.hr, hr);
        await snap(hr ? 'hrd' : 'employee');
        expect(tester.takeException(), isNull);
        final router = container.read(routerProvider);
        final routes = hr
            ? [
                '/office',
                '/hrd-requests',
                '/employees',
                '/employees/new',
                '/employees/e001',
                '/shift',
                '/assign',
                '/shift/new',
                '/payroll',
                '/announcements/new',
                '/sick',
                '/history',
                '/slips',
                '/reports',
                '/kpi',
                '/profile',
              ]
            : [
                '/punch',
                '/history',
                '/shift',
                '/sick',
                '/sick/new',
                '/announcements',
                '/slips',
                '/slips/${app.data.slips.first.id}',
                '/more',
                '/reports',
                '/kpi',
                '/profile',
              ];
        if (hr) {
          for (int j = 0; j < 5; j++) {
            await tester.drag(
              find.byType(ListView).first,
              const Offset(0, -480),
            );
            await tester.pumpAndSettle();
            if (j == 1) await snap('charts');
            expect(tester.takeException(), isNull);
          }
        }
        for (final path in routes) {
          router.go(path);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: path);
          if (path == '/kpi' && !hr) {
            expect(find.text('Nadia Putri'), findsNothing);
            await snap('kpi');
          }
          if (path == '/reports' && hr) await snap('reports');
          if (path == '/shift' && !hr) await snap('shift');
          if (path.startsWith('/slips/')) await snap('slip');
          if (path == '/payroll') await snap('payroll');
        }
        await tester.ensureVisible(find.text('Keluar'));
        await tester.tap(find.text('Keluar'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Keluar').last);
        await tester.pumpAndSettle();
        expect(find.text('Selamat datang'), findsOneWidget);
        expect(
          tester.widget<Text>(find.text('Selamat datang')).textAlign,
          TextAlign.center,
        );
        expect(
          tester.getCenter(find.byType(Brand)).dx,
          closeTo(size.width / 2, 1),
        );
        expect(prefs.values, isEmpty);
        expect(app.ready, isFalse);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        container.dispose();
      },
    );
  }
}
