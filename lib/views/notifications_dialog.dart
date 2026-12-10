import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/app_notification.dart';
import '../models/listing.dart';
import '../providers/czytella_provider.dart';
import '../services/api_service.dart';
import 'listing_detail_screen.dart';

class NotificationsDialog extends StatefulWidget {
  const NotificationsDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => const NotificationsDialog(),
    );
  }

  @override
  State<NotificationsDialog> createState() => _NotificationsDialogState();
}

class _NotificationsDialogState extends State<NotificationsDialog> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<CzytellaProvider>().loadNotifications();
      }
    });
  }

  Color _typeColor(String type) {
    switch (type) {
      case 'new_listing':
        return const Color(0xFFE4002B);
      case 'warning':
        return Colors.orange.shade700;
      case 'important':
        return Colors.red.shade700;
      case 'success':
        return Colors.green.shade700;
      default:
        return Colors.blue.shade700;
    }
  }

  IconData _typeIcon(String type) {
    switch (type) {
      case 'new_listing':
        return Icons.auto_stories_rounded;
      case 'warning':
        return Icons.warning_amber_rounded;
      case 'important':
        return Icons.campaign_rounded;
      case 'success':
        return Icons.check_circle_outline_rounded;
      default:
        return Icons.info_outline_rounded;
    }
  }

  String _formatDate(DateTime dt) {
    final local = dt.toLocal();
    final d = local.day.toString().padLeft(2, '0');
    final m = local.month.toString().padLeft(2, '0');
    final h = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    return '$d.$m.${local.year} $h:$min';
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CzytellaProvider>();
    final notifications = provider.notifications;
    final unreadCount = provider.unreadNotificationsCount;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 520,
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 14),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF141416) : const Color(0xFF0A0A0B),
                borderRadius: BorderRadius.zero,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.notifications_active_rounded,
                          color: Color(0xFFE4002B), size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Powiadomienia',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                            Text(
                              unreadCount > 0
                                  ? 'Nieprzeczytane: $unreadCount'
                                  : 'Wszystkie powiadomienia przeczytane',
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white),
                        padding: const EdgeInsets.all(6),
                        constraints: const BoxConstraints(),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  if (unreadCount > 0) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () => provider.markAllNotificationsAsRead(),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Icons.done_all_rounded,
                            size: 16, color: Color(0xFFE4002B)),
                        label: const Text(
                          'Oznacz jako przeczytane',
                          style: TextStyle(
                            color: Color(0xFFE4002B),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Flexible(
              child: notifications.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(36),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.notifications_none_rounded,
                              size: 48, color: Colors.grey.shade400),
                          const SizedBox(height: 10),
                          Text(
                            'Brak nowych powiadomień',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(14),
                      itemCount: notifications.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (ctx, i) {
                        final AppNotification n = notifications[i];
                        final color = _typeColor(n.type);
                        return InkWell(
                          onTap: () async {
                            if (!n.isRead) {
                              provider.markNotificationAsRead(n.id);
                            }
                            final targetListingId = n.listingId;
                            if (targetListingId != null &&
                                targetListingId.isNotEmpty) {
                              Listing? target;
                              for (final l in provider.allListings) {
                                if (l.id == targetListingId) {
                                  target = l;
                                  break;
                                }
                              }
                              target ??= await ApiService.fetchListingById(
                                  targetListingId);
                              if (target != null && context.mounted) {
                                Navigator.of(context).pop();
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        ListingDetailScreen(listing: target!),
                                  ),
                                );
                              }
                            }
                          },
                          borderRadius: BorderRadius.zero,
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: n.isRead
                                  ? (isDark ? const Color(0xFF1F261F) : Colors.white)
                                  : (isDark
                                      ? color.withOpacity(0.14)
                                      : color.withOpacity(0.06)),
                              borderRadius: BorderRadius.zero,
                              border: Border.all(
                                color: n.isRead
                                    ? (isDark ? Colors.grey.shade800 : Colors.grey.shade300)
                                    : color.withOpacity(0.5),
                                width: n.isRead ? 1 : 1.5,
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: color.withOpacity(0.14),
                                    borderRadius: BorderRadius.zero,
                                  ),
                                  child: Icon(_typeIcon(n.type), color: color, size: 20),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              n.title,
                                              style: TextStyle(
                                                fontWeight: n.isRead
                                                    ? FontWeight.w600
                                                    : FontWeight.w800,
                                                fontSize: 13.5,
                                              ),
                                            ),
                                          ),
                                          if (!n.isRead)
                                            Container(
                                              width: 8,
                                              height: 8,
                                              decoration: BoxDecoration(
                                                color: color,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        n.message,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: isDark
                                              ? Colors.grey.shade300
                                              : Colors.grey.shade800,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      SizedBox(
                                        width: double.infinity,
                                        child: Wrap(
                                          alignment: WrapAlignment.spaceBetween,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          spacing: 8,
                                          runSpacing: 4,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                color: n.isBroadcast
                                                    ? Colors.blueGrey
                                                        .withOpacity(0.15)
                                                    : color.withOpacity(0.15),
                                                borderRadius:
                                                    BorderRadius.zero,
                                              ),
                                              child: Text(
                                                n.isBroadcast
                                                    ? 'Ogłoszenie dla wszystkich'
                                                    : 'Wiadomość indywidualna',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w600,
                                                  color: n.isBroadcast
                                                      ? Colors.blueGrey
                                                      : color,
                                                ),
                                              ),
                                            ),
                                            Text(
                                              _formatDate(n.createdAt),
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                color: Colors.grey.shade500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
