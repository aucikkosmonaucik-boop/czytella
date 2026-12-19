import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../models/chat_message.dart';
import '../providers/czytella_provider.dart';
import '../widgets/safe_exchange_badge.dart';
import '../widgets/user_avatar.dart';
import 'chat_detail_screen.dart';
import 'auth_dialog.dart';

class ChatListView extends StatefulWidget {
  const ChatListView({super.key});

  @override
  State<ChatListView> createState() => _ChatListViewState();
}

class _ChatListViewState extends State<ChatListView> {
  String? _selectedConversationId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<CzytellaProvider>();
      if (provider.isAuthenticated && !provider.sessionExpired) {
        provider.refreshConversations();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final provider = context.watch<CzytellaProvider>();
    final conversations = provider.conversations;

    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 800;

    final requestedConvId = provider.selectedChatConversationId;
    if (requestedConvId != null &&
        conversations.any((c) => c.id == requestedConvId)) {
      _selectedConversationId = requestedConvId;
    }

    // Default select first conversation on desktop if none selected
    if (isDesktop && _selectedConversationId == null && conversations.isNotEmpty) {
      _selectedConversationId = conversations.first.id;
    }

    if (isDesktop) {
      ChatConversation? selectedConv;
      if (_selectedConversationId != null && conversations.isNotEmpty) {
        selectedConv = conversations.firstWhere(
          (c) => c.id == _selectedConversationId,
          orElse: () => conversations.first,
        );
      }

      return Scaffold(
        body: Row(
          children: [
            // Left pane: Chat list
            Container(
              width: 380,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF141416) : Colors.white,
                border: Border(
                  right: BorderSide(
                    color: isDark ? const Color(0xFF27272B) : Colors.grey.shade200,
                    width: 1.5,
                  ),
                ),
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Wiadomości i czaty',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: isDark ? const Color(0xFFE4002B) : const Color(0xFFE4002B),
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                  if (!provider.isAuthenticated)
                    _buildGuestBanner(context)
                  else if (provider.sessionExpired)
                    _buildSessionExpiredBanner(context),
                  const SizedBox(height: 8),
                  Expanded(
                    child: _buildConversationList(
                      context,
                      theme,
                      provider,
                      conversations,
                      isDesktop: true,
                    ),
                  ),
                ],
              ),
            ),

            // Right pane: Active conversation
            Expanded(
              child: selectedConv != null
                  ? ChatDetailScreen(
                      conversation: selectedConv,
                      isEmbedded: true,
                    )
                  : Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.chat_bubble_outline_rounded,
                                size: 64,
                                color: isDark
                                    ? const Color(0xFF27272B)
                                    : Colors.grey.shade300),
                            const SizedBox(height: 16),
                            Text(
                              conversations.isEmpty
                                  ? 'Brak aktywnych rozmów'
                                  : 'Wybierz rozmowę z listy po lewej',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: isDark ? Colors.grey.shade400 : Colors.grey,
                              ),
                            ),
                            if (conversations.isEmpty) ...[
                              const SizedBox(height: 8),
                              Text(
                                'Gdy napiszesz do innego czytelnika w sprawie ogłoszenia książki,\nrozmowa pojawi się tutaj.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                                ),
                              ),
                            ],
                            const SizedBox(height: 24),
                            const SafeExchangeBadge(),
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        ),
      );
    }

    // Mobile layout
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Wiadomości',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (provider.isAuthenticated)
            IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'Odśwież wiadomości',
              onPressed: () {
                if (provider.sessionExpired) {
                  AuthDialog.show(context);
                } else {
                  provider.refreshConversations();
                }
              },
            ),
        ],
      ),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14),
            child: SafeExchangeBadge(),
          ),
          if (!provider.isAuthenticated)
            _buildGuestBanner(context)
          else if (provider.sessionExpired)
            _buildSessionExpiredBanner(context),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                if (provider.sessionExpired) {
                  await AuthDialog.show(context);
                } else {
                  await provider.refreshConversations();
                }
              },
              child: _buildConversationList(
                context,
                theme,
                provider,
                conversations,
                isDesktop: false,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGuestBanner(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF1F1215)
            : const Color(0xFFFCE8EC),
        borderRadius: BorderRadius.zero,
        border: Border.all(color: theme.colorScheme.primary),
      ),
      child: Row(
        children: [
          Icon(Icons.lock_outline_rounded,
              color: theme.colorScheme.primary, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Zaloguj się, aby pisać wiadomości i umawiać wymiany.',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () => AuthDialog.show(context),
            child: Text(
              'Zaloguj',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSessionExpiredBanner(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF2B1C0E)
            : const Color(0xFFFFF4E5),
        borderRadius: BorderRadius.zero,
        border: Border.all(color: Colors.orange.shade700),
      ),
      child: Row(
        children: [
          Icon(Icons.lock_clock_outlined,
              color: Colors.orange.shade700, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Sesja wygasła. Zaloguj się ponownie, aby załadować wiadomości czatu.',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.orange.shade200 : Colors.orange.shade900,
              ),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () => AuthDialog.show(context),
            child: Text(
              'Zaloguj',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.orange.shade200 : Colors.orange.shade900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConversationList(
    BuildContext context,
    ThemeData theme,
    CzytellaProvider provider,
    List<ChatConversation> conversations, {
    required bool isDesktop,
  }) {
    final isDark = theme.brightness == Brightness.dark;

    if (conversations.isEmpty) {
      if (provider.isAuthenticated && provider.sessionExpired) {
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 64),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.lock_reset_rounded,
                      size: 56, color: Colors.orange.shade700),
                  const SizedBox(height: 14),
                  Text(
                    'Wymagane ponowne logowanie',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Twoja sesja wygasła po aktualizacji zabezpieczeń. Zaloguj się ponownie, aby zobaczyć swoje rozmowy.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => AuthDialog.show(context),
                    icon: const Icon(Icons.login_rounded, size: 18),
                    label: const Text('Zaloguj się ponownie'),
                  ),
                ],
              ),
            ),
          ],
        );
      }
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 64),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.chat_bubble_outline,
                    size: 56,
                    color: isDark ? const Color(0xFF27272B) : Colors.grey.shade400),
                const SizedBox(height: 14),
                Text(
                  'Brak aktywnych rozmów',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Gdy znajdziesz interesującą książkę w ogłoszeniach, kliknij "Napisz na czacie", aby bezpiecznie dogadać wymianę.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      padding: isDesktop ? null : const EdgeInsets.only(bottom: 88),
      itemCount: conversations.length,
      separatorBuilder: (_, __) =>
          Divider(height: 1, color: isDark ? const Color(0xFF27272B) : Colors.grey.shade200),
      itemBuilder: (context, index) {
        final conv = conversations[index];
        final hasUnread = conv.unreadCount > 0;
        final isSelected = isDesktop && conv.id == _selectedConversationId;

        return Container(
          color: isSelected
              ? (isDark ? const Color(0xFF271317) : const Color(0xFFEAF4EA))
              : Colors.transparent,
          child: ListTile(
            selected: isSelected,
            onTap: () {
              provider.markConversationAsRead(conv.id);
              if (isDesktop) {
                setState(() => _selectedConversationId = conv.id);
              } else {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (ctx) => ChatDetailScreen(conversation: conv),
                  ),
                );
              }
            },
            leading: Stack(
              children: [
                UserAvatar(
                  avatarUrl: conv.otherUserAvatarUrl,
                  name: conv.otherUserName,
                  radius: 24,
                  backgroundColor: isSelected
                      ? (isDark ? const Color(0xFFE4002B) : const Color(0xFFE4002B))
                      : (isDark ? const Color(0xFF1E3520) : theme.colorScheme.primaryContainer),
                  textColor: isSelected
                      ? Colors.white
                      : (isDark ? const Color(0xFFE4002B) : theme.colorScheme.primary),
                ),
                if (hasUnread)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    conv.otherUserName,
                    style: TextStyle(
                      fontWeight:
                          hasUnread ? FontWeight.bold : FontWeight.w600,
                      fontSize: 14,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  _formatTime(conv.lastActivity),
                  style: TextStyle(
                    fontSize: 11,
                    color: hasUnread
                        ? (isDark ? const Color(0xFFE4002B) : theme.colorScheme.primary)
                        : (isDark ? Colors.grey.shade400 : Colors.grey.shade500),
                    fontWeight:
                        hasUnread ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ],
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(Icons.menu_book,
                        size: 12,
                        color: isDark ? Colors.grey.shade400 : Colors.grey.shade600),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        conv.bookTitle,
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.grey.shade400 : Colors.grey.shade700,
                          fontStyle: FontStyle.italic,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  conv.lastMessageSnippet,
                  style: TextStyle(
                    fontSize: 12,
                    color: hasUnread
                        ? (isDark ? Colors.white : Colors.black87)
                        : (isDark ? Colors.grey.shade400 : Colors.grey.shade600),
                    fontWeight:
                        hasUnread ? FontWeight.w600 : FontWeight.normal,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
            trailing: hasUnread
                ? Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFFE4002B) : const Color(0xFFE4002B),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${conv.unreadCount}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  )
                : null,
          ),
        );
      },
    );
  }

  String _formatTime(DateTime dt) {
    final local = dt.toLocal();
    final now = DateTime.now();
    final diff = now.difference(local);

    if (diff.inMinutes <= 0) {
      return 'teraz';
    } else if (diff.inMinutes < 60) {
      return '${diff.inMinutes} m';
    } else if (diff.inHours < 24) {
      return '${diff.inHours} h';
    } else if (diff.inDays < 7) {
      return '${diff.inDays} d';
    } else {
      try {
        return DateFormat('d MMM', 'pl').format(local);
      } catch (_) {
        return DateFormat('dd.MM').format(local);
      }
    }
  }
}
