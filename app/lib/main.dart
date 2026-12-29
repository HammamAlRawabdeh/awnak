import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/home.dart';
import 'screens/pair.dart';
import 'screens/sign_in.dart';
import 'store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Cairo font'], await rootBundle.loadString('assets/fonts/OFL.txt'));
    yield LicenseEntryWithLineBreaks(['Inter font'], await rootBundle.loadString('assets/fonts/Inter-OFL.txt'));
  });
  final store = Store(await SharedPreferences.getInstance());
  await store.start();
  runApp(AwnakApp(store: store));
}

class AwnakApp extends StatelessWidget {
  const AwnakApp({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      store: store,
      child: Builder(
        builder: (context) => MaterialApp(
          title: 'Awnak',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(),
          locale: StoreScope.of(context).locale,
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const _Root(),
        ),
      ),
    );
  }
}

class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    if (!store.signedIn) return const SignInScreen();
    if (store.watches?.isEmpty ?? false) return const PairScreen(first: true);
    return const HomeScreen();
  }
}
