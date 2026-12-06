import 'dart:async';
import 'package:flutter/material.dart';

/// Displays a compact, auto-dismissing floating toast when a book is added to
/// the cart, replacing any previously visible cart toast.
class CartToast {
  static OverlayEntry? _activeEntry;
  static VoidCallback? _activeDismiss;

  static void show(
    BuildContext context, {
    required String bookTitle,
    String actionLabel = 'Koszyk',
    required VoidCallback onAction,
    Duration duration = const Duration(seconds: 6),
  }) {
    dismiss(immediate: true);

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (overlayContext) => _CartToastOverlay(
        bookTitle: bookTitle,
        actionLabel: actionLabel,
        duration: duration,
        onRegisterDismiss: (fn) {
          if (_activeEntry == entry) {
            _activeDismiss = fn;
          }
        },
        onAction: () {
          dismiss(immediate: true);
          onAction();
        },
        onDismissed: () {
          if (_activeEntry == entry) {
            _activeEntry = null;
            _activeDismiss = null;
          }
          if (entry.mounted) {
            entry.remove();
          }
        },
      ),
    );

    _activeEntry = entry;
    overlay.insert(entry);
  }

  static void dismiss({bool immediate = false}) {
    if (!immediate) {
      final dismissFn = _activeDismiss;
      if (dismissFn != null) {
        dismissFn();
        return;
      }
    }
    _activeDismiss = null;
    final entry = _activeEntry;
    _activeEntry = null;
    if (entry != null && entry.mounted) {
      entry.remove();
    }
  }
}

class _CartToastOverlay extends StatefulWidget {
  final String bookTitle;
  final String actionLabel;
  final Duration duration;
  final void Function(VoidCallback dismissFn) onRegisterDismiss;
  final VoidCallback onAction;
  final VoidCallback onDismissed;

  const _CartToastOverlay({
    required this.bookTitle,
    required this.actionLabel,
    required this.duration,
    required this.onRegisterDismiss,
    required this.onAction,
    required this.onDismissed,
  });

  @override
  State<_CartToastOverlay> createState() => _CartToastOverlayState();
}

class _CartToastOverlayState extends State<_CartToastOverlay>
    with TickerProviderStateMixin {
  late final AnimationController _enterController;
  late final AnimationController _progressController;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;
  Timer? _timer;
  bool _isDismissing = false;

  @override
  void initState() {
    super.initState();
    _enterController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      reverseDuration: const Duration(milliseconds: 180),
    );
    _opacity = CurvedAnimation(
      parent: _enterController,
      curve: Curves.easeOut,
      reverseCurve: Curves.easeIn,
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.35),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _enterController,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
    );

    _progressController = AnimationController(
      vsync: this,
      duration: widget.duration,
    );

    widget.onRegisterDismiss(_dismiss);
    _enterController.forward();
    _progressController.forward();
    _timer = Timer(widget.duration, _dismiss);
  }

  Future<void> _dismiss() async {
    if (_isDismissing || !mounted) return;
    _isDismissing = true;
    _timer?.cancel();
    await _enterController.reverse();
    if (mounted) {
      widget.onDismissed();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _enterController.dispose();
    _progressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.viewPaddingOf(context).bottom;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const swissRed = Color(0xFFE4002B);
    final bgColor =
        isDark ? const Color(0xFF141416) : const Color(0xFF0A0A0B);
    const borderColor = Color(0xFF27272B);
    const mutedInk = Color(0xFFA1A1AA);

    return Positioned(
      left: 16,
      right: 16,
      bottom: bottomPadding + 20,
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SlideTransition(
              position: _slide,
              child: FadeTransition(
                opacity: _opacity,
                child: Dismissible(
                  key: ValueKey('cart_toast_${widget.bookTitle}'),
                  direction: DismissDirection.horizontal,
                  onDismissed: (_) {
                    _timer?.cancel();
                    widget.onDismissed();
                  },
                  child: Material(
                    color: Colors.transparent,
                    child: Container(
                      decoration: BoxDecoration(
                        color: bgColor,
                        borderRadius: BorderRadius.zero,
                        border: Border.all(
                          color: borderColor,
                          width: 1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.32),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                            child: Row(
                              children: [
                                Container(
                                  width: 30,
                                  height: 30,
                                  decoration: const BoxDecoration(
                                    color: swissRed,
                                    shape: BoxShape.rectangle,
                                  ),
                                  child: const Icon(
                                    Icons.check_rounded,
                                    color: Colors.white,
                                    size: 18,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Dodano do koszyka',
                                        style: TextStyle(
                                          color: mutedInk,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          height: 1.15,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        widget.bookTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                          height: 1.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Material(
                                  color: swissRed,
                                  borderRadius: BorderRadius.zero,
                                  child: InkWell(
                                    borderRadius: BorderRadius.zero,
                                    onTap: widget.onAction,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 7,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            widget.actionLabel,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          const Icon(
                                            Icons.arrow_forward_rounded,
                                            color: Colors.white,
                                            size: 14,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          AnimatedBuilder(
                            animation: _progressController,
                            builder: (context, _) {
                              return LinearProgressIndicator(
                                value: 1.0 - _progressController.value,
                                minHeight: 2.5,
                                backgroundColor: Colors.transparent,
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  swissRed,
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
