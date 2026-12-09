import 'dart:async';
import 'package:flutter/material.dart';
import 'user_avatar.dart';

class InAppNotificationItem {
  final String id;
  final String title;
  final String body;
  final String? subtitle;
  final String? avatarUrl;
  final String? conversationId;
  final String type;

  const InAppNotificationItem({
    required this.id,
    required this.title,
    required this.body,
    this.subtitle,
    this.avatarUrl,
    this.conversationId,
    this.type = 'chat',
  });

  bool get isChat => type == 'chat' && conversationId != null && conversationId!.isNotEmpty;
}

class InAppNotificationController {
  OverlayEntry? _currentEntry;
  Timer? _autoDismissTimer;

  void show(
    BuildContext context,
    InAppNotificationItem item, {
    required VoidCallback onTap,
    Duration duration = const Duration(seconds: 5),
  }) {
    dismiss();

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (ctx) => _InAppNotificationOverlayWrapper(
        item: item,
        duration: duration,
        onDismiss: () {
          if (_currentEntry == entry) {
            dismiss();
          }
        },
        onTap: () {
          dismiss();
          onTap();
        },
      ),
    );

    _currentEntry = entry;
    overlay.insert(entry);
    _autoDismissTimer = Timer(duration, dismiss);
  }

  void dismiss() {
    _autoDismissTimer?.cancel();
    _autoDismissTimer = null;
    _currentEntry?.remove();
    _currentEntry = null;
  }

  void dispose() {
    dismiss();
  }
}

class _InAppNotificationOverlayWrapper extends StatefulWidget {
  final InAppNotificationItem item;
  final Duration duration;
  final VoidCallback onDismiss;
  final VoidCallback onTap;

  const _InAppNotificationOverlayWrapper({
    required this.item,
    required this.duration,
    required this.onDismiss,
    required this.onTap,
  });

  @override
  State<_InAppNotificationOverlayWrapper> createState() =>
      _InAppNotificationOverlayWrapperState();
}

class _InAppNotificationOverlayWrapperState
    extends State<_InAppNotificationOverlayWrapper>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _slideAnimation;
  late final Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, -1.0),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    ));
    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final isDesktop = media.size.width >= 700;
    final topPadding = media.padding.top + 12;

    return Positioned(
      top: topPadding,
      left: isDesktop ? null : 12,
      right: isDesktop ? 20 : 12,
      width: isDesktop ? 390 : null,
      child: Material(
        color: Colors.transparent,
        child: SlideTransition(
          position: _slideAnimation,
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: Dismissible(
              key: ValueKey('in_app_notif_${widget.item.id}'),
              direction: DismissDirection.up,
              onDismissed: (_) => widget.onDismiss(),
              child: InAppNotificationBanner(
                item: widget.item,
                onTap: widget.onTap,
                onClose: widget.onDismiss,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class InAppNotificationBanner extends StatelessWidget {
  final InAppNotificationItem item;
  final VoidCallback onTap;
  final VoidCallback onClose;

  const InAppNotificationBanner({
    super.key,
    required this.item,
    required this.onTap,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    const accentRed = Color(0xFFE4002B);

    final bgColor = isDark ? const Color(0xFF18181B) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
    final titleColor = isDark ? Colors.white : const Color(0xFF0A0A0B);
    final bodyColor =
        isDark ? const Color(0xFFD4D4D8) : const Color(0xFF3F3F46);
    final mutedColor =
        isDark ? const Color(0xFFA1A1AA) : const Color(0xFF71717A);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.14),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    _buildLeading(accentRed),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: titleColor,
                                    letterSpacing: -0.1,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: accentRed.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  item.isChat ? 'Czat' : 'Nowe',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: accentRed,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (item.subtitle != null &&
                              item.subtitle!.trim().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              item.subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: mutedColor,
                              ),
                            ),
                          ],
                          const SizedBox(height: 3),
                          Text(
                            item.body,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.3,
                              color: bodyColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      onPressed: onClose,
                      tooltip: 'Zamknij',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                      icon: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: mutedColor,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                height: 3,
                width: double.infinity,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [accentRed, Color(0xFFFF4D6D)],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLeading(Color accentRed) {
    if (item.isChat) {
      return Stack(
        clipBehavior: Clip.none,
        children: [
          UserAvatar(
            name: item.title,
            avatarUrl: item.avatarUrl,
            radius: 21,
          ),
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: accentRed,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              child: const Icon(
                Icons.chat_bubble_rounded,
                size: 8.5,
                color: Colors.white,
              ),
            ),
          ),
        ],
      );
    }

    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        color: accentRed.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        Icons.notifications_active_rounded,
        color: accentRed,
        size: 22,
      ),
    );
  }
}
