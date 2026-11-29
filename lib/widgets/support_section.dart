import 'package:flutter/material.dart';
import '../services/url_launcher_service.dart';

/// Sekcja wsparcia projektu Czytella z przyciskiem przekierowującym na BuyCoffee.to.
class SupportSection extends StatelessWidget {
  final bool isDark;

  const SupportSection({
    super.key,
    this.isDark = false,
  });

  @override
  Widget build(BuildContext context) {
    final backgroundColor = isDark
        ? Colors.white.withOpacity(0.06)
        : const Color(0xFFFFF8E1);
    final borderColor = isDark
        ? Colors.white.withOpacity(0.12)
        : const Color(0xFFFFE082);
    final titleColor = isDark ? Colors.white : const Color(0xFF1B2E1E);
    final subtitleColor = isDark
        ? Colors.white.withOpacity(0.8)
        : const Color(0xFF4A5D4E);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(
                Icons.coffee_rounded,
                color: Color(0xFFFFB300),
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Wesprzyj utrzymanie czytella.pl',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: titleColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Czytella działa bez reklam i prowizji. Jeśli platforma Ci się przydaje, możesz postawić symboliczną kawę na serwer i domenę (BLIK / karta / Apple Pay).',
            style: TextStyle(
              fontSize: 12,
              color: subtitleColor,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFFB300),
              foregroundColor: const Color(0xFF142416),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            icon: const Icon(Icons.coffee, size: 16),
            label: const Text(
              'Postaw kawę na BuyCoffee',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
            ),
            onPressed: () => UrlLauncherService.openBuyCoffee(),
          ),
        ],
      ),
    );
  }
}
