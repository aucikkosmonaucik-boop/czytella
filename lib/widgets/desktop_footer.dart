import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../services/cookie_consent_service.dart';
import '../services/url_launcher_service.dart';
import 'apk_download_dialog.dart';
import '../views/legal_info_dialog.dart';
import '../views/transaction_data_info_dialog.dart';

class DesktopFooter extends StatelessWidget {
  final Function(int)? onNavigate;

  const DesktopFooter({super.key, this.onNavigate});

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 800;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final textPrimary = isDark ? Colors.white : const Color(0xFF1F2937);
    final textSecondary =
        isDark ? Colors.white.withOpacity(0.75) : Colors.grey.shade700;
    final textMuted =
        isDark ? Colors.white.withOpacity(0.6) : Colors.grey.shade600;
    final brandColor = isDark ? Colors.white : const Color(0xFF1E5128);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF142416) : theme.colorScheme.surface,
        border: isDark
            ? null
            : Border(
                top: BorderSide(color: theme.dividerColor, width: 1.5),
              ),
      ),
      padding: EdgeInsets.symmetric(
        horizontal: isDesktop ? 40 : 20,
        vertical: 36,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1580),
          child: Column(
            children: [
              if (isDesktop)
                _buildDesktopGrid(
                  context,
                  isDark: isDark,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  brandColor: brandColor,
                )
              else
                _buildMobileLayout(
                  context,
                  isDark: isDark,
                  textPrimary: textPrimary,
                  textSecondary: textSecondary,
                  brandColor: brandColor,
                ),
              const SizedBox(height: 28),
              Divider(
                color: isDark
                    ? Colors.white.withOpacity(0.12)
                    : theme.dividerColor,
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  spacing: 16,
                  runSpacing: 10,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                  Text(
                    '© 2026 Czytella 📚 • Sąsiedzka platforma czytelników • Open-source na licencji MIT',
                    style: TextStyle(
                      fontSize: 12,
                      color: textMuted,
                    ),
                  ),
                  Wrap(
                    spacing: 14,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _buildBottomLegalLink(
                        context,
                        label: 'Polityka prywatności',
                        document: LegalDocumentType.privacyPolicy,
                        color: textMuted,
                      ),
                      Text('•', style: TextStyle(fontSize: 12, color: textMuted)),
                      _buildBottomLegalLink(
                        context,
                        label: 'Regulamin',
                        document: LegalDocumentType.terms,
                        color: textMuted,
                      ),
                      Text('•', style: TextStyle(fontSize: 12, color: textMuted)),
                      _buildBottomLegalLink(
                        context,
                        label: 'Cookies',
                        document: LegalDocumentType.cookies,
                        color: textMuted,
                      ),
                      if (kIsWeb) ...[
                        Text('•', style: TextStyle(fontSize: 12, color: textMuted)),
                        InkWell(
                          onTap: () => CookieConsentService.instance.reopenBanner(),
                          borderRadius: BorderRadius.circular(4),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              'Ustawienia cookies',
                              style: TextStyle(
                                fontSize: 12,
                                color: textMuted,
                                decoration: TextDecoration.underline,
                                decorationColor: textMuted.withOpacity(0.5),
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => UrlLauncherService.openGithubRepo(),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.code,
                              size: 16,
                              color: isDark
                                  ? Colors.white.withOpacity(0.7)
                                  : Colors.grey.shade700,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'GitHub',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white.withOpacity(0.85)
                                    : textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopGrid(
    BuildContext context, {
    required bool isDark,
    required Color textPrimary,
    required Color textSecondary,
    required Color brandColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Brand & Slogan
        Expanded(
          flex: 4,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset(
                      'assets/images/logo.png',
                      width: 32,
                      height: 32,
                      errorBuilder: (_, __, ___) => Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2E7D32),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.menu_book_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Czytella',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: brandColor,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Krajowa wymiana i sprzedaż książek.',
                style: TextStyle(
                  fontSize: 13,
                  color: textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 18),
              _buildPaymentBadges(isDark: isDark, textSecondary: textSecondary),
            ],
          ),
        ),
        const SizedBox(width: 40),

        // Navigation
        Expanded(
          flex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Nawigacja',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 12),
              _buildFooterLink('Przeglądaj ogłoszenia', () => onNavigate?.call(0), textSecondary),
              _buildFooterLink('Moja Półka książek', () => onNavigate?.call(1), textSecondary),
              _buildFooterLink('Lista życzeń (Wishlist)', () => onNavigate?.call(1), textSecondary),
              _buildFooterLink('Skaner kodów ISBN', () => onNavigate?.call(2), textSecondary),
              _buildFooterLink('Wiadomości / Czat', () => onNavigate?.call(3), textSecondary),
              _buildFooterLink(
                'Dane kupującego i sprzedającego',
                () => TransactionDataInfoDialog.show(context),
                textSecondary,
              ),
            ],
          ),
        ),

        // Mobile App / APK release (Crucial user requirement)
        Expanded(
          flex: 4,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withOpacity(0.06)
                  : const Color(0xFFF4F7F4),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark
                    ? Colors.white.withOpacity(0.12)
                    : Colors.grey.shade300,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.android,
                      color: isDark
                          ? const Color(0xFF4CAF50)
                          : const Color(0xFF2E7D32),
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Aplikacja mobilna Czytella',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: textPrimary,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.green.shade800,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        'v1.0.25 APK',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Pobierz plik APK bezpośrednio z GitHub Releases. Skanuj aparatem kody ISBN i korzystaj z radaru ofert w promieniu 5 km na telefonie.',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark
                        ? Colors.white.withOpacity(0.8)
                        : Colors.grey.shade700,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: isDark
                            ? const Color(0xFF4CAF50)
                            : const Color(0xFF1E5128),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      icon: const Icon(Icons.download, size: 16),
                      label: const Text(
                        'Pobierz APK z GitHub',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                      onPressed: () => UrlLauncherService.openGithubReleases(),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: isDark
                            ? Colors.white.withOpacity(0.9)
                            : const Color(0xFF1E5128),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                      ),
                      onPressed: () => ApkDownloadDialog.show(context),
                      child: const Text(
                        'Instrukcja instalacji',
                        style: TextStyle(
                          fontSize: 11,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMobileLayout(
    BuildContext context, {
    required bool isDark,
    required Color textPrimary,
    required Color textSecondary,
    required Color brandColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.asset(
                'assets/images/logo.png',
                width: 24,
                height: 24,
                errorBuilder: (_, __, ___) => const Icon(
                  Icons.menu_book,
                  color: Color(0xFF4CAF50),
                  size: 24,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Czytella',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: brandColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Krajowa wymiana i sprzedaż książek.',
          style: TextStyle(
            fontSize: 12,
            color: textSecondary,
          ),
        ),
        const SizedBox(height: 14),
        _buildPaymentBadges(isDark: isDark, textSecondary: textSecondary),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withOpacity(0.06)
                : const Color(0xFFF4F7F4),
            borderRadius: BorderRadius.circular(10),
            border: isDark ? null : Border.all(color: Colors.grey.shade300),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '📱 Pobierz aplikację APK z GitHub Releases',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Skaner kodów ISBN aparatem i powiadomienia w telefonie.',
                style: TextStyle(
                  fontSize: 11,
                  color: textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: isDark
                      ? const Color(0xFF4CAF50)
                      : const Color(0xFF1E5128),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                icon: const Icon(Icons.download, size: 14),
                label: const Text('Pobierz APK', style: TextStyle(fontSize: 12)),
                onPressed: () => UrlLauncherService.openGithubReleases(),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPaymentBadges({
    required bool isDark,
    required Color textSecondary,
  }) {
    final badgeBg =
        isDark ? Colors.white.withOpacity(0.07) : const Color(0xFFF4F7F4);
    final badgeBorder =
        isDark ? Colors.white.withOpacity(0.14) : Colors.grey.shade300;
    final labelColor = isDark ? Colors.white : const Color(0xFF1F2937);

    Widget badge({required String tooltip, required Widget child}) {
      return Tooltip(
        message: tooltip,
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: badgeBg,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: badgeBorder),
          ),
          child: Center(
            widthFactor: 1.0,
            child: child,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.lock_outline_rounded,
              size: 12,
              color: textSecondary.withOpacity(0.8),
            ),
            const SizedBox(width: 5),
            Text(
              'Obsługiwane płatności',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: textSecondary.withOpacity(0.85),
                letterSpacing: 0.2,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            // BLIK
            badge(
              tooltip: 'BLIK',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: Color(0xFFE30613),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'blik',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w900,
                      color: labelColor,
                      letterSpacing: -0.4,
                      height: 1,
                    ),
                  ),
                ],
              ),
            ),
            // Visa
            badge(
              tooltip: 'Visa',
              child: Text(
                'VISA',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  color: isDark
                      ? const Color(0xFF93C5FD)
                      : const Color(0xFF1A1F71),
                  letterSpacing: 0.6,
                  height: 1,
                ),
              ),
            ),
            // Mastercard
            badge(
              tooltip: 'Mastercard',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 20,
                    height: 12,
                    child: CustomPaint(
                      painter: _MastercardCirclesPainter(),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Mastercard',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: labelColor.withOpacity(0.9),
                      letterSpacing: -0.2,
                      height: 1,
                    ),
                  ),
                ],
              ),
            ),
            // Discover
            badge(
              tooltip: 'Discover',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'DISC',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: labelColor.withOpacity(0.9),
                      letterSpacing: 0.4,
                      height: 1,
                    ),
                  ),
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 0.5),
                    decoration: const BoxDecoration(
                      color: Color(0xFFFF6000),
                      shape: BoxShape.circle,
                    ),
                  ),
                  Text(
                    'VER',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: labelColor.withOpacity(0.9),
                      letterSpacing: 0.4,
                      height: 1,
                    ),
                  ),
                ],
              ),
            ),
            // Revolut
            badge(
              tooltip: 'Płatność Revolut',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: isDark
                          ? Colors.white.withOpacity(0.16)
                          : const Color(0xFF191C1F),
                      borderRadius: BorderRadius.circular(3.5),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      'R',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1,
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Revolut',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: labelColor,
                      letterSpacing: -0.2,
                      height: 1,
                    ),
                  ),
                ],
              ),
            ),
            // Klarna
            badge(
              tooltip: 'Klarna',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: Color(0xFFFFB3C7),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Klarna.',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w900,
                      color: isDark
                          ? const Color(0xFFFFC2D1)
                          : const Color(0xFF0A0B09),
                      letterSpacing: -0.3,
                      height: 1,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBottomLegalLink(
    BuildContext context, {
    required String label,
    required LegalDocumentType document,
    required Color color,
  }) {
    return InkWell(
      onTap: () => LegalInfoDialog.show(context, document: document),
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: color,
            decoration: TextDecoration.underline,
            decorationColor: color.withOpacity(0.5),
          ),
        ),
      ),
    );
  }

  Widget _buildFooterLink(String label, VoidCallback onTap, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        onTap: onTap,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: color,
          ),
        ),
      ),
    );
  }
}

class _MastercardCirclesPainter extends CustomPainter {
  const _MastercardCirclesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.height / 2;
    final leftCenter = Offset(radius, radius);
    final rightCenter = Offset(size.width - radius, radius);

    final redPaint = Paint()..color = const Color(0xFFEB001B);
    final orangePaint = Paint()..color = const Color(0xFFF79E1B);
    final overlapPaint = Paint()..color = const Color(0xFFFF5F00);

    canvas.drawCircle(leftCenter, radius, redPaint);
    canvas.drawCircle(rightCenter, radius, orangePaint);

    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: leftCenter, radius: radius)),
    );
    canvas.drawCircle(rightCenter, radius, overlapPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
