import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'core/router/router.dart';
import 'shared/widgets/ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('id_ID');
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Manrope',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  runApp(const ProviderScope(child: Rhris()));
}

class Rhris extends ConsumerWidget {
  const Rhris({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(appProvider.select((a) => a.loading))) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: appTheme,
        home: const Scaffold(
          body: SafeArea(
            child: Padding(
              padding: EdgeInsets.all(22),
              child: Column(children: [Brand(), space, Loading()]),
            ),
          ),
        ),
      );
    }
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      key: ObjectKey(router),
      title: 'RHRIS',
      debugShowCheckedModeBanner: false,
      theme: appTheme,
      locale: const Locale('id', 'ID'),
      supportedLocales: const [Locale('id', 'ID')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: router,
    );
  }
}
