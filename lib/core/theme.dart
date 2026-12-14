import 'package:material_ui/material_ui.dart';

class StudyTheme {
  static const rust = Color(0xffa43723);
  static const brightClay = Color(0xffffad93);
  static const honey = Color(0xfffac779);
  static const ink = Color(0xff301f1c);

  static ThemeData build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final colors = ColorScheme.fromSeed(seedColor: rust, brightness: brightness)
        .copyWith(
          primary: dark ? brightClay : const Color(0xff9d3826),
          onPrimary: dark ? const Color(0xff441c13) : Colors.white,
          primaryContainer: dark
              ? const Color(0xff4d2d24)
              : const Color(0xfff8d7c4),
          onPrimaryContainer: dark
              ? const Color(0xffffe1d0)
              : const Color(0xff6d2c20),
          surface: dark ? const Color(0xff241917) : const Color(0xfffff5e9),
          surfaceContainer: dark ? const Color(0xff322321) : Colors.white,
          surfaceContainerHighest: dark
              ? const Color(0xff44302a)
              : const Color(0xfff6e6d6),
          outlineVariant: dark
              ? const Color(0xff62463b)
              : const Color(0xffe8d5c6),
          onSurface: dark ? const Color(0xfffff2e8) : ink,
          tertiary: dark ? const Color(0xffcbd28f) : const Color(0xff55562a),
          tertiaryContainer: dark
              ? const Color(0xff38391f)
              : const Color(0xffe6e7bd),
          onTertiaryContainer: dark
              ? const Color(0xffe6e9b9)
              : const Color(0xff38391f),
          secondary: dark ? const Color(0xfff7c683) : const Color(0xff765127),
          secondaryContainer: dark
              ? const Color(0xff4f3824)
              : const Color(0xfffae1b6),
          onSecondaryContainer: dark
              ? const Color(0xffffe7c2)
              : const Color(0xff493019),
          onSurfaceVariant: dark
              ? const Color(0xffd9bdb0)
              : const Color(0xff6e5247),
        );
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: colors,
      fontFamily: 'Inter',
    );
    final t = base.textTheme;
    TextStyle? h(TextStyle? style, [FontWeight weight = FontWeight.w800]) =>
        style?.copyWith(
          fontFamily: 'Manrope',
          fontWeight: weight,
          letterSpacing: -.65,
        );
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: colors.outlineVariant),
    );
    return base.copyWith(
      scaffoldBackgroundColor: colors.surface,
      textTheme: t.copyWith(
        displayLarge: h(t.displayLarge),
        displayMedium: h(t.displayMedium),
        displaySmall: h(t.displaySmall),
        headlineLarge: h(t.headlineLarge),
        headlineMedium: h(t.headlineMedium),
        headlineSmall: h(t.headlineSmall),
        titleLarge: h(t.titleLarge),
        titleMedium: h(t.titleMedium, FontWeight.w700),
        titleSmall: h(t.titleSmall, FontWeight.w700),
      ),
      appBarTheme: AppBarTheme(
        shape: Border(bottom: BorderSide(color: colors.outlineVariant)),
        centerTitle: false,
        backgroundColor: colors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: h(t.titleLarge)
            ?.copyWith(color: colors.onSurface, fontSize: 23),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceContainer,
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: colors.primary, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: colors.surfaceContainer,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
          side: BorderSide(color: colors.outlineVariant),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 69,
        backgroundColor: colors.surfaceContainer,
        indicatorColor: colors.primaryContainer,
        labelTextStyle: WidgetStatePropertyAll(
          t.labelSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class StudyMark extends StatelessWidget {
  const StudyMark({super.key, this.size = 42});
  final double size;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * .24),
    child: Image.asset(
      'assets/branding/studysync.png',
      width: size,
      height: size,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
      errorBuilder: (context, error, stackTrace) => SizedBox.square(
        dimension: size,
        child: ColoredBox(
          color: StudyTheme.rust,
          child: Icon(
            Icons.auto_awesome,
            color: Colors.white,
            size: size * .56,
          ),
        ),
      ),
    ),
  );
}

/// A printed chapter tab rather than a floating dashboard card.
class ChapterTag extends StatelessWidget {
  const ChapterTag(this.text, {super.key, this.ink});
  final String text;
  final Color? ink;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text.toUpperCase(),
      style: theme.textTheme.labelSmall?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: 1.5,
        color: ink ?? theme.colorScheme.primary,
      ),
    );
  }
}
