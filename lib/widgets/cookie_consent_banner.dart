import 'package:flutter/material.dart';
import '../services/cookie_consent_service.dart';
import '../views/legal_info_dialog.dart';

/// Bottom cookie consent banner for Czytella Web (RODO / Google Consent Mode v2).
class CookieConsentBanner extends StatelessWidget {
  const CookieConsentBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final service = CookieConsentService.instance;

    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        if (!service.isBannerVisible) {
          return const SizedBox.shrink();
        }

        final theme = Theme.of(context);
        final screenWidth = MediaQuery.of(context).size.width;
        final isCompact = screenWidth < 680;

        final cardColor = theme.colorScheme.surface;
        final borderColor = theme.dividerColor;
        final accentColor = theme.colorScheme.primary;
        final primaryButtonBg = theme.colorScheme.primary;

        return SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                isCompact ? 12 : 24,
                0,
                isCompact ? 12 : 24,
                isCompact ? 12 : 20,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: Material(
                  color: cardColor,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.zero,
                    side: BorderSide(color: borderColor, width: 1.5),
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(isCompact ? 14 : 18),
                    child: isCompact
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildTextSection(
                                context,
                                theme: theme,
                                accentColor: accentColor,
                              ),
                              const SizedBox(height: 12),
                              _buildActions(
                                service: service,
                                accentColor: accentColor,
                                primaryButtonBg: primaryButtonBg,
                                fullWidth: true,
                              ),
                            ],
                          )
                        : Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: _buildTextSection(
                                  context,
                                  theme: theme,
                                  accentColor: accentColor,
                                ),
                              ),
                              const SizedBox(width: 18),
                              _buildActions(
                                service: service,
                                accentColor: accentColor,
                                primaryButtonBg: primaryButtonBg,
                                fullWidth: false,
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTextSection(
    BuildContext context, {
    required ThemeData theme,
    required Color accentColor,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.cookie_outlined, size: 18, color: accentColor),
            const SizedBox(width: 8),
            Text(
              'Ustawienia plików cookies',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Używamy niezbędnych plików cookies do działania logowania, koszyka, płatności Stripe i mapy InPost. '
          'Za Twoją zgodą korzystamy również z analitycznych cookies (Google Tag Manager / Google Analytics), aby ulepszać serwis.',
          style: theme.textTheme.bodySmall?.copyWith(height: 1.42),
        ),
        const SizedBox(height: 4),
        InkWell(
          onTap: () => LegalInfoDialog.show(
            context,
            document: LegalDocumentType.cookies,
          ),
          borderRadius: BorderRadius.circular(4),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Text(
              'Dowiedz się więcej w Polityce cookies',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: accentColor,
                decoration: TextDecoration.underline,
                decorationColor: accentColor.withOpacity(0.6),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildActions({
    required CookieConsentService service,
    required Color accentColor,
    required Color primaryButtonBg,
    required bool fullWidth,
  }) {
    final essentialButton = OutlinedButton(
      onPressed: () => service.setConsent(CookieConsentChoice.essentialOnly),
      style: OutlinedButton.styleFrom(
        foregroundColor: accentColor,
        side: BorderSide(color: accentColor),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
      child: const Text('Tylko niezbędne'),
    );

    final acceptAllButton = FilledButton(
      onPressed: () => service.setConsent(CookieConsentChoice.all),
      style: FilledButton.styleFrom(
        backgroundColor: primaryButtonBg,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
      child: const Text('Akceptuję wszystkie'),
    );

    if (fullWidth) {
      return Row(
        children: [
          Expanded(child: essentialButton),
          const SizedBox(width: 10),
          Expanded(child: acceptAllButton),
        ],
      );
    }

    return Wrap(
      spacing: 10,
      runSpacing: 8,
      children: [
        essentialButton,
        acceptAllButton,
      ],
    );
  }
}
