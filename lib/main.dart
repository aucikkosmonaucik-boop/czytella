import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'providers/czytella_provider.dart';
import 'services/api_service.dart';
import 'services/cookie_consent_service.dart';
import 'services/push_notification_service.dart';
import 'views/home_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pl');
  await ApiService.initialize();
  await PushNotificationService.instance.initialize();
  await CookieConsentService.instance.init();
  runApp(const CzytellaApp());
}

class CzytellaApp extends StatelessWidget {
  const CzytellaApp({super.key});

  static const Color swissRed = Color(0xFFE4002B);
  static const Color swissWhite = Color(0xFFFFFFFF);
  static const Color swissNeutral = Color(0xFFF7F7F8);
  static const Color swissInk = Color(0xFF0A0A0B);
  static const Color swissMutedInk = Color(0xFF52525B);
  static const Color swissHairline = Color(0xFFE2E2E6);

  static const Color swissDarkBg = Color(0xFF0D0D0E);
  static const Color swissDarkSurface = Color(0xFF141416);
  static const Color swissDarkHairline = Color(0xFF27272B);

  static const List<String> _fontFallback = [
    'Helvetica Neue',
    'Inter',
    'Arial',
    'sans-serif',
  ];

  static const TextStyle _buttonTextStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.3,
    fontFamilyFallback: _fontFallback,
  );

  static TextTheme _buildTextTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final primaryInk = isDark ? const Color(0xFFF4F4F5) : swissInk;
    final secondaryInk =
        isDark ? const Color(0xFFA1A1AA) : swissMutedInk;
    final headingInk = isDark ? Colors.white : swissInk;

    TextStyle style({
      required double size,
      required FontWeight weight,
      required Color color,
      double? height,
      double? letterSpacing,
    }) {
      return TextStyle(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
        fontFamilyFallback: _fontFallback,
      );
    }

    return TextTheme(
      headlineLarge: style(
        size: 28,
        weight: FontWeight.w800,
        color: headingInk,
        height: 1.2,
        letterSpacing: -0.4,
      ),
      headlineMedium: style(
        size: 24,
        weight: FontWeight.w700,
        color: headingInk,
        height: 1.22,
        letterSpacing: -0.3,
      ),
      headlineSmall: style(
        size: 20,
        weight: FontWeight.w700,
        color: headingInk,
        height: 1.25,
        letterSpacing: -0.2,
      ),
      titleLarge: style(
        size: 20,
        weight: FontWeight.w700,
        color: headingInk,
        height: 1.25,
        letterSpacing: -0.2,
      ),
      titleMedium: style(
        size: 16,
        weight: FontWeight.w700,
        color: headingInk,
        height: 1.3,
        letterSpacing: -0.1,
      ),
      titleSmall: style(
        size: 14,
        weight: FontWeight.w600,
        color: primaryInk,
        height: 1.3,
        letterSpacing: 0.0,
      ),
      bodyLarge: style(
        size: 15.5,
        weight: FontWeight.w500,
        color: primaryInk,
        height: 1.42,
        letterSpacing: 0.05,
      ),
      bodyMedium: style(
        size: 14,
        weight: FontWeight.w400,
        color: primaryInk,
        height: 1.42,
        letterSpacing: 0.05,
      ),
      bodySmall: style(
        size: 12.5,
        weight: FontWeight.w500,
        color: secondaryInk,
        height: 1.38,
        letterSpacing: 0.1,
      ),
      labelLarge: style(
        size: 14,
        weight: FontWeight.w600,
        color: primaryInk,
        height: 1.25,
        letterSpacing: 0.1,
      ),
      labelMedium: style(
        size: 12.5,
        weight: FontWeight.w600,
        color: secondaryInk,
        height: 1.25,
        letterSpacing: 0.15,
      ),
      labelSmall: style(
        size: 11.5,
        weight: FontWeight.w600,
        color: secondaryInk,
        height: 1.25,
        letterSpacing: 0.2,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lightTextTheme = _buildTextTheme(Brightness.light);
    final darkTextTheme = _buildTextTheme(Brightness.dark);

    return ChangeNotifierProvider(
      create: (_) => CzytellaProvider(),
      child: Consumer<CzytellaProvider>(
        builder: (context, provider, _) {
          return MaterialApp(
            title: 'Czytella',
            debugShowCheckedModeBanner: false,
            themeMode: provider.themeMode,
            theme: ThemeData(
              useMaterial3: true,
              brightness: Brightness.light,
              scaffoldBackgroundColor: swissNeutral,
              dividerColor: swissHairline,
              colorScheme: const ColorScheme.light(
                primary: swissRed,
                onPrimary: Colors.white,
                secondary: swissInk,
                onSecondary: Colors.white,
                surface: swissWhite,
                onSurface: swissInk,
                onSurfaceVariant: swissMutedInk,
                outline: swissHairline,
              ),
              textTheme: lightTextTheme,
              filledButtonTheme: FilledButtonThemeData(
                style: FilledButton.styleFrom(
                  backgroundColor: swissRed,
                  foregroundColor: Colors.white,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.zero,
                  ),
                  elevation: 0,
                  textStyle: _buttonTextStyle,
                ),
              ),
              outlinedButtonTheme: OutlinedButtonThemeData(
                style: OutlinedButton.styleFrom(
                  foregroundColor: swissInk,
                  side: const BorderSide(color: swissInk, width: 1),
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.zero,
                  ),
                  textStyle: _buttonTextStyle,
                ),
              ),
              textButtonTheme: TextButtonThemeData(
                style: TextButton.styleFrom(
                  foregroundColor: swissRed,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.zero,
                  ),
                  textStyle: _buttonTextStyle,
                ),
              ),
              cardTheme: const CardThemeData(
                color: swissWhite,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.zero,
                  side: BorderSide(color: swissHairline, width: 1),
                ),
              ),
              appBarTheme: const AppBarTheme(
                centerTitle: false,
                elevation: 0,
                scrolledUnderElevation: 0,
                backgroundColor: swissWhite,
                foregroundColor: swissInk,
              ),
              navigationBarTheme: NavigationBarThemeData(
                backgroundColor: swissWhite,
                elevation: 0,
                indicatorColor: swissRed.withOpacity(0.10),
                iconTheme: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return const IconThemeData(color: swissRed);
                  }
                  return const IconThemeData(color: swissMutedInk);
                }),
                labelTextStyle: WidgetStateProperty.resolveWith((states) {
                  final selected = states.contains(WidgetState.selected);
                  return TextStyle(
                    fontSize: 10.0,
                    letterSpacing: -0.2,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? swissRed : swissMutedInk,
                    fontFamilyFallback: _fontFallback,
                  );
                }),
              ),
              inputDecorationTheme: InputDecorationTheme(
                filled: true,
                fillColor: swissWhite,
                labelStyle: const TextStyle(
                  color: swissMutedInk,
                  fontWeight: FontWeight.w500,
                  fontSize: 14,
                  fontFamilyFallback: _fontFallback,
                ),
                floatingLabelStyle: const TextStyle(
                  color: swissRed,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  fontFamilyFallback: _fontFallback,
                ),
                hintStyle: const TextStyle(
                  color: swissMutedInk,
                  fontWeight: FontWeight.w400,
                  fontSize: 14,
                  fontFamilyFallback: _fontFallback,
                ),
                border: const OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: swissHairline, width: 1),
                ),
                enabledBorder: const OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: swissHairline, width: 1),
                ),
                focusedBorder: const OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: swissInk, width: 1.5),
                ),
              ),
              dividerTheme: const DividerThemeData(
                color: swissHairline,
                thickness: 1,
                space: 1,
              ),
              dialogTheme: const DialogThemeData(
                backgroundColor: swissWhite,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.zero,
                  side: BorderSide(color: swissInk, width: 1),
                ),
              ),
              popupMenuTheme: const PopupMenuThemeData(
                color: swissWhite,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.zero,
                  side: BorderSide(color: swissHairline, width: 1),
                ),
              ),
              snackBarTheme: const SnackBarThemeData(
                behavior: SnackBarBehavior.floating,
                backgroundColor: swissInk,
                contentTextStyle: TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                ),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
              ),
            ),
            darkTheme: ThemeData(
              useMaterial3: true,
              brightness: Brightness.dark,
              scaffoldBackgroundColor: swissDarkBg,
              dividerColor: swissDarkHairline,
              colorScheme: const ColorScheme.dark(
                primary: swissRed,
                onPrimary: Colors.white,
                secondary: Colors.white,
                onSecondary: swissDarkBg,
                surface: swissDarkSurface,
                onSurface: Color(0xFFF4F4F5),
                onSurfaceVariant: Color(0xFFA1A1AA),
                outline: swissDarkHairline,
              ),
              textTheme: darkTextTheme,
              chipTheme: const ChipThemeData(
                backgroundColor: swissDarkSurface,
                selectedColor: swissRed,
                disabledColor: swissDarkBg,
                labelStyle: TextStyle(color: Color(0xFFF4F4F5), fontSize: 12),
                secondaryLabelStyle: TextStyle(color: Colors.white, fontSize: 12),
                side: BorderSide(color: swissDarkHairline),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
              ),
              filledButtonTheme: FilledButtonThemeData(
                style: FilledButton.styleFrom(
                  backgroundColor: swissRed,
                  foregroundColor: Colors.white,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.zero,
                  ),
                  elevation: 0,
                  textStyle: _buttonTextStyle,
                ),
              ),
              outlinedButtonTheme: OutlinedButtonThemeData(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Color(0xFFF4F4F5), width: 1),
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.zero,
                  ),
                  textStyle: _buttonTextStyle,
                ),
              ),
              textButtonTheme: TextButtonThemeData(
                style: TextButton.styleFrom(
                  foregroundColor: swissRed,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.zero,
                  ),
                  textStyle: _buttonTextStyle,
                ),
              ),
              cardTheme: const CardThemeData(
                color: swissDarkSurface,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.zero,
                  side: BorderSide(color: swissDarkHairline, width: 1),
                ),
              ),
              appBarTheme: const AppBarTheme(
                centerTitle: false,
                elevation: 0,
                scrolledUnderElevation: 0,
                backgroundColor: swissDarkSurface,
                foregroundColor: Colors.white,
              ),
              navigationBarTheme: NavigationBarThemeData(
                backgroundColor: swissDarkSurface,
                elevation: 0,
                indicatorColor: swissRed.withOpacity(0.18),
                iconTheme: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    return const IconThemeData(color: swissRed);
                  }
                  return const IconThemeData(color: Color(0xFFA1A1AA));
                }),
                labelTextStyle: WidgetStateProperty.resolveWith((states) {
                  final selected = states.contains(WidgetState.selected);
                  return TextStyle(
                    fontSize: 10.0,
                    letterSpacing: -0.2,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? swissRed : const Color(0xFFA1A1AA),
                    fontFamilyFallback: _fontFallback,
                  );
                }),
              ),
              inputDecorationTheme: const InputDecorationTheme(
                filled: true,
                fillColor: swissDarkSurface,
                hintStyle: TextStyle(color: Color(0xFFA1A1AA)),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: swissDarkHairline),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: swissDarkHairline),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: Colors.white, width: 1.5),
                ),
              ),
              dividerTheme: const DividerThemeData(
                color: swissDarkHairline,
                thickness: 1,
                space: 1,
              ),
              dialogTheme: const DialogThemeData(
                backgroundColor: swissDarkSurface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.zero,
                  side: BorderSide(color: swissDarkHairline, width: 1),
                ),
              ),
              popupMenuTheme: const PopupMenuThemeData(
                color: swissDarkSurface,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.zero,
                  side: BorderSide(color: swissDarkHairline, width: 1),
                ),
              ),
              snackBarTheme: const SnackBarThemeData(
                behavior: SnackBarBehavior.floating,
                backgroundColor: swissDarkSurface,
                contentTextStyle: TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                ),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
              ),
            ),
            builder: (context, child) {
              final screenWidth = MediaQuery.sizeOf(context).width;
              final theme = Theme.of(context);
              return Theme(
                data: theme.copyWith(
                  snackBarTheme: theme.snackBarTheme.copyWith(
                    behavior: SnackBarBehavior.floating,
                    width: screenWidth >= 520 ? 400.0 : null,
                    insetPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                  ),
                ),
                child: child ?? const SizedBox.shrink(),
              );
            },
            home: const HomeScreen(),
          );
        },
      ),
    );
  }
}
