import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'providers/czytella_provider.dart';
import 'services/api_service.dart';
import 'services/cookie_consent_service.dart';
import 'views/home_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ApiService.initialize();
  await CookieConsentService.instance.init();
  runApp(const CzytellaApp());
}

class CzytellaApp extends StatelessWidget {
  const CzytellaApp({super.key});

  static const List<String> _fontFallback = [
    'Plus Jakarta Sans',
    'Inter',
    'Segoe UI',
    'Roboto',
    'Helvetica Neue',
    'Arial',
    'sans-serif',
  ];

  static const TextStyle _buttonTextStyle = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.1,
    fontFamilyFallback: _fontFallback,
  );

  static TextTheme _buildTextTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final primaryInk =
        isDark ? const Color(0xFFEEF3EE) : const Color(0xFF152218);
    final secondaryInk =
        isDark ? const Color(0xFFC4CEC4) : const Color(0xFF334436);
    final headingInk = isDark ? Colors.white : const Color(0xFF101C13);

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
              scaffoldBackgroundColor: const Color(0xFFF4F4F0),
              colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xFF1E5128),
                brightness: Brightness.light,
                primary: const Color(0xFF1E5128),
                secondary: const Color(0xFF8C5523),
                surface: const Color(0xFFFAFAF7),
                onSurface: const Color(0xFF152218),
                onSurfaceVariant: const Color(0xFF334436),
                background: const Color(0xFFF4F4F0),
                onBackground: const Color(0xFF152218),
              ),
              textTheme: lightTextTheme,
              filledButtonTheme: FilledButtonThemeData(
                style: FilledButton.styleFrom(
                  textStyle: _buttonTextStyle,
                ),
              ),
              outlinedButtonTheme: OutlinedButtonThemeData(
                style: OutlinedButton.styleFrom(
                  textStyle: _buttonTextStyle,
                ),
              ),
              textButtonTheme: TextButtonThemeData(
                style: TextButton.styleFrom(
                  textStyle: _buttonTextStyle,
                ),
              ),
              cardTheme: CardThemeData(
                color: Colors.white,
                elevation: 1.5,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              appBarTheme: const AppBarTheme(
                centerTitle: false,
                elevation: 0,
                scrolledUnderElevation: 1,
                backgroundColor: Color(0xFFFAFAF7),
                foregroundColor: Color(0xFF101C13),
              ),
              navigationBarTheme: NavigationBarThemeData(
                indicatorColor: const Color(0xFFD6E8D5),
                labelTextStyle: WidgetStateProperty.all(
                  const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF152218),
                    fontFamilyFallback: _fontFallback,
                  ),
                ),
              ),
              inputDecorationTheme: InputDecorationTheme(
                filled: true,
                fillColor: Colors.white,
                labelStyle: const TextStyle(
                  color: Color(0xFF2D3E30),
                  fontWeight: FontWeight.w500,
                  fontSize: 14,
                  fontFamilyFallback: _fontFallback,
                ),
                floatingLabelStyle: const TextStyle(
                  color: Color(0xFF1E5128),
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  fontFamilyFallback: _fontFallback,
                ),
                hintStyle: const TextStyle(
                  color: Color(0xFF5A6B5D),
                  fontWeight: FontWeight.w400,
                  fontSize: 14,
                  fontFamilyFallback: _fontFallback,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide:
                      const BorderSide(color: Color(0xFF1E5128), width: 1.8),
                ),
              ),
            ),
            darkTheme: ThemeData(
              useMaterial3: true,
              brightness: Brightness.dark,
              scaffoldBackgroundColor: const Color(0xFF121612),
              colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xFF4E9F3D),
                brightness: Brightness.dark,
                primary: const Color(0xFF5DBB4D),
                onPrimary: Colors.white,
                secondary: const Color(0xFFD49B6A),
                onSecondary: Colors.white,
                surface: const Color(0xFF1B231C),
                onSurface: const Color(0xFFEEF3EE),
                onSurfaceVariant: const Color(0xFFC4CEC4),
                background: const Color(0xFF121612),
                onBackground: const Color(0xFFEEF3EE),
              ),
              textTheme: darkTextTheme,
              chipTheme: ChipThemeData(
                backgroundColor: const Color(0xFF1F2B20),
                selectedColor: const Color(0xFF2E6B32),
                disabledColor: const Color(0xFF161E17),
                labelStyle: const TextStyle(color: Color(0xFFE2E8E2), fontSize: 12),
                secondaryLabelStyle: const TextStyle(color: Colors.white, fontSize: 12),
                side: const BorderSide(color: Color(0xFF2E3D30)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              filledButtonTheme: FilledButtonThemeData(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF2E7D32),
                  foregroundColor: Colors.white,
                  textStyle: _buttonTextStyle,
                ),
              ),
              outlinedButtonTheme: OutlinedButtonThemeData(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF86E875),
                  side: const BorderSide(color: Color(0xFF4E9F3D)),
                  textStyle: _buttonTextStyle,
                ),
              ),
              textButtonTheme: TextButtonThemeData(
                style: TextButton.styleFrom(
                  textStyle: _buttonTextStyle,
                ),
              ),
              cardTheme: CardThemeData(
                color: const Color(0xFF1B231C),
                elevation: 1.5,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              appBarTheme: const AppBarTheme(
                centerTitle: false,
                elevation: 0,
                scrolledUnderElevation: 1,
                backgroundColor: Color(0xFF171E17),
                foregroundColor: Colors.white,
              ),
              navigationBarTheme: NavigationBarThemeData(
                backgroundColor: const Color(0xFF141914),
                indicatorColor: const Color(0xFF264028),
                labelTextStyle: WidgetStateProperty.all(
                  const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    fontFamilyFallback: _fontFallback,
                  ),
                ),
              ),
              inputDecorationTheme: InputDecorationTheme(
                filled: true,
                fillColor: const Color(0xFF1B231C),
                hintStyle: const TextStyle(color: Color(0xFF8E9E8E)),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFF2E3D30)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFF2E3D30)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide:
                      const BorderSide(color: Color(0xFF5DBB4D), width: 1.8),
                ),
              ),
              dividerTheme: const DividerThemeData(color: Color(0xFF2E3D30)),
              dialogTheme: const DialogThemeData(
                backgroundColor: Color(0xFF1B231C),
              ),
              snackBarTheme: const SnackBarThemeData(
                backgroundColor: Color(0xFF232E24),
                contentTextStyle: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            home: const HomeScreen(),
          );
        },
      ),
    );
  }
}
