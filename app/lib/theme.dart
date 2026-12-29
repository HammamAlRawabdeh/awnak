import 'package:material_ui/material_ui.dart';

/// Colours taken from the Awnak logo, packaging and launch video.
abstract final class Brand {
  static const teal = Color(0xFF15484B);
  static const softTeal = Color(0xFF3F8583);
  static const mint = Color(0xFFDDEBE6);
  static const orange = Color(0xFFC96A35);
  static const peach = Color(0xFFF6E4DA);
  static const cream = Color(0xFFFBF4F0);
  static const line = Color(0xFFEADDD6);
  static const ink = Color(0xFF113335);
  static const muted = Color(0xFF5C6F6E);
  static const danger = Color(0xFFC0392B);
}

/// The brand's Latin letters are Inter; Arabic falls through to Cairo.
const _latin = 'Inter';
const _arabic = ['Cairo'];

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: Brand.teal,
    primary: Brand.teal,
    primaryContainer: Brand.mint,
    onPrimaryContainer: Brand.ink,
    secondary: Brand.orange,
    secondaryContainer: Brand.mint,
    onSecondaryContainer: Brand.ink,
    error: Brand.danger,
    surface: Brand.cream,
    onSurface: Brand.ink,
    onSurfaceVariant: Brand.muted,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  final button = ButtonStyle(
    minimumSize: const WidgetStatePropertyAll(Size(64, 52)),
    shape: WidgetStatePropertyAll(shape),
    textStyle: const WidgetStatePropertyAll(
      TextStyle(fontFamily: _latin, fontFamilyFallback: _arabic, fontSize: 15, fontWeight: FontWeight.w600),
    ),
  );
  OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: color, width: width),
  );
  return ThemeData(
    colorScheme: scheme,
    fontFamily: _latin,
    fontFamilyFallback: _arabic,
    scaffoldBackgroundColor: Brand.cream,
    dividerTheme: const DividerThemeData(color: Brand.line),
    dialogTheme: const DialogThemeData(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent),
    appBarTheme: const AppBarTheme(
      backgroundColor: Brand.teal,
      foregroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      centerTitle: true,
      titleTextStyle: TextStyle(
        fontFamily: _latin,
        fontFamilyFallback: _arabic,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: Colors.white,
      ),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: Brand.mint,
      surfaceTintColor: Colors.transparent,
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: Brand.teal,
      foregroundColor: Colors.white,
    ),
    filledButtonTheme: FilledButtonThemeData(style: button),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: button.copyWith(side: const WidgetStatePropertyAll(BorderSide(color: Brand.teal))),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(textStyle: button.textStyle, foregroundColor: const WidgetStatePropertyAll(Brand.teal)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: border(Brand.line),
      enabledBorder: border(Brand.line),
      focusedBorder: border(Brand.teal, 2),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: Brand.teal),
  );
}

/// White rounded card used across the app.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: Brand.line),
    ),
    child: Padding(padding: padding, child: child),
  );
}
