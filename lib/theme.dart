import 'package:material_ui/material_ui.dart';

/// Brand colours from the My Day logo system.
class Brand {
  static const midnight = Color(0xFF16213E);
  static const sunrise = Color(0xFFF5A524);
  static const daylight = Color(0xFFFFF4E0);
  static const slate = Color(0xFF5B6478);
  static const mist = Color(0xFFF6F7FA);
  static const line = Color(0xFFE3E6EE);

  static const nightBg = Color(0xFF0E162C);
  static const nightSurface = Color(0xFF16213E);
  static const nightLine = Color(0xFF2C3A5C);
  static const nightMuted = Color(0xFFAEB6C8);
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: dark ? Brand.sunrise : Brand.midnight,
    onPrimary: dark ? Brand.midnight : Colors.white,
    secondary: Brand.sunrise,
    onSecondary: Brand.midnight,
    error: const Color(0xFFD64545),
    onError: Colors.white,
    surface: dark ? Brand.nightSurface : Colors.white,
    onSurface: dark ? Brand.daylight : Brand.midnight,
    onSurfaceVariant: dark ? Brand.nightMuted : Brand.slate,
    outline: dark ? Brand.nightMuted : Brand.slate,
    outlineVariant: dark ? Brand.nightLine : Brand.line,
    surfaceContainerHighest: dark ? const Color(0xFF22305A) : const Color(0xFFE9ECF3),
  );

  final base = ThemeData(brightness: brightness, useMaterial3: true, fontFamily: 'Inter');
  // Fonts are bundled (assets/fonts), so nothing is downloaded at startup.
  final body = base.textTheme.apply(fontFamily: 'Inter');
  TextStyle? grotesk(TextStyle? s) =>
      s?.copyWith(fontFamily: 'SpaceGrotesk', fontWeight: FontWeight.w700, letterSpacing: -0.5);
  final text = body
      .copyWith(
        displayLarge: grotesk(body.displayLarge),
        displayMedium: grotesk(body.displayMedium),
        displaySmall: grotesk(body.displaySmall),
        headlineLarge: grotesk(body.headlineLarge),
        headlineMedium: grotesk(body.headlineMedium),
        headlineSmall: grotesk(body.headlineSmall),
        titleLarge: grotesk(body.titleLarge),
      )
      .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);

  return base.copyWith(
    colorScheme: scheme,
    textTheme: text,
    scaffoldBackgroundColor: dark ? Brand.nightBg : Brand.mist,
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? Brand.nightBg : Brand.mist,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: text.headlineSmall,
    ),
    cardTheme: CardThemeData(
      color: scheme.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      indicatorColor: Brand.sunrise,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected) ? Brand.midnight : scheme.onSurfaceVariant,
        ),
      ),
      labelTextStyle: WidgetStateProperty.all(text.labelMedium),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 1),
  );
}
