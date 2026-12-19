import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../models/book.dart';
import '../models/chat_message.dart';
import '../models/user_book.dart';
import '../providers/czytella_provider.dart';
import '../services/content_filter_service.dart';
import '../widgets/book_cover_widget.dart';
import '../widgets/user_avatar.dart';
import 'auth_dialog.dart';

class ChatDetailScreen extends StatefulWidget {
  final ChatConversation conversation;
  final bool isEmbedded;

  const ChatDetailScreen({
    super.key,
    required this.conversation,
    this.isEmbedded = false,
  });

  @override
  State<ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends State<ChatDetailScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  CzytellaProvider? _provider;
  String? _lastConversationId;
  int _lastMessageCount = 0;

  @override
  void initState() {
    super.initState();
    _lastConversationId = widget.conversation.id;
    _lastMessageCount = widget.conversation.messages.length;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _provider = context.read<CzytellaProvider>();
      _provider?.setActiveConversationId(widget.conversation.id);
      _jumpToBottom();
    });
  }

  @override
  void didUpdateWidget(covariant ChatDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversation.id != widget.conversation.id) {
      _lastConversationId = widget.conversation.id;
      _lastMessageCount = widget.conversation.messages.length;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _provider?.setActiveConversationId(widget.conversation.id);
        _jumpToBottom();
      });
    }
  }

  @override
  void dispose() {
    _provider?.setActiveConversationId(null);
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _jumpToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  String _formatMessageTimestamp(DateTime timestamp) {
    final local = timestamp.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDate = DateTime(local.year, local.month, local.day);
    final diffDays = today.difference(msgDate).inDays;
    final timeStr = DateFormat('HH:mm').format(local);

    if (diffDays <= 0) {
      return timeStr;
    } else if (diffDays == 1) {
      return 'Wczoraj, $timeStr';
    } else {
      return '${DateFormat('dd.MM.yyyy').format(local)}, $timeStr';
    }
  }

  void _sendMessage(CzytellaProvider provider, {String? text, ExchangeProposal? proposal}) {
    if (!provider.isAuthenticated || provider.sessionExpired) {
      AuthDialog.show(context);
      return;
    }
    final messageText = (text ?? _textController.text).trim();
    if (messageText.isEmpty && proposal == null) return;

    final modResult = ContentFilterService.checkFields(
      [
        messageText,
        proposal?.offeredBookTitle,
      ],
      imageUrls: [proposal?.offeredBookCover],
    );
    if (!modResult.isAllowed) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(modResult.reason ?? 'Wiadomość zawiera niedozwolone treści.'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      return;
    }

    provider.sendMessage(
      widget.conversation.id,
      messageText,
      proposal: proposal,
    );

    _textController.clear();
    _scrollToBottom();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<CzytellaProvider>();

    // Retrieve live conversation from provider to reflect new messages
    final liveConv = provider.conversations.firstWhere(
      (c) => c.id == widget.conversation.id,
      orElse: () => widget.conversation,
    );

    Book? matchedBook;
    for (final l in provider.allListings) {
      if (l.id == liveConv.listingId) {
        matchedBook = l.book;
        break;
      }
    }
    final contextBook = matchedBook ??
        Book(
          id: liveConv.listingId,
          title: liveConv.bookTitle,
          author: liveConv.bookAuthor,
          isbn: '',
          coverUrl: liveConv.bookCoverUrl,
        );

    if (_lastConversationId != liveConv.id) {
      _lastConversationId = liveConv.id;
      _lastMessageCount = liveConv.messages.length;
      _jumpToBottom();
    } else if (liveConv.messages.length > _lastMessageCount) {
      _lastMessageCount = liveConv.messages.length;
      _scrollToBottom();
    } else if (liveConv.messages.length < _lastMessageCount) {
      _lastMessageCount = liveConv.messages.length;
    }

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.isEmbedded,
        titleSpacing: widget.isEmbedded ? 16 : 0,
        title: Row(
          children: [
            UserAvatar(
              avatarUrl: liveConv.otherUserAvatarUrl,
              name: liveConv.otherUserName,
              radius: 18,
              backgroundColor: theme.colorScheme.primaryContainer,
              textColor: theme.colorScheme.primary,
              fontSize: 14,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    liveConv.otherUserName,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    '${liveConv.otherUserCity} • Czytella Czat',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.shield_outlined, color: Colors.teal),
            tooltip: 'Zasady bezpieczeństwa',
            onPressed: () {
              final isDark = theme.brightness == Brightness.dark;
              showDialog(
                context: context,
                builder: (ctx) => Dialog(
                  insetPadding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 24,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  backgroundColor:
                      isDark ? const Color(0xFF162518) : const Color(0xFFE8F5E9),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF28502C)
                              : const Color(0xFFA5D6A7),
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFFE4002B)
                                      : Colors.green.shade700,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.lock_outline,
                                  size: 20,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Bezpieczna wymiana w Czytelli',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: isDark
                                        ? const Color(0xFFE4002B)
                                        : Colors.green.shade900,
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: Icon(
                                  Icons.close,
                                  size: 20,
                                  color: isDark
                                      ? const Color(0xFFE4002B)
                                      : Colors.green.shade800,
                                ),
                                onPressed: () => Navigator.pop(ctx),
                                tooltip: 'Zamknij',
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Wszystkie szczegóły dogadaj bezpośrednio tutaj na wewnętrznym czacie. Nie ma potrzeby podawania numeru telefonu ani prywatnego profilu na Facebooku.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontSize: 15,
                              color: isDark
                                  ? const Color(0xFFD0ECD0)
                                  : Colors.green.shade900,
                              height: 1.45,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Pinned Context Book Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: theme.brightness == Brightness.dark
                  ? Colors.amber.shade900.withOpacity(0.25)
                  : Colors.amber.shade50,
              border: Border(
                bottom: BorderSide(
                  color: theme.brightness == Brightness.dark
                      ? Colors.amber.shade900
                      : Colors.amber.shade200,
                ),
              ),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    width: 52,
                    height: 76,
                    child: FittedBox(
                      fit: BoxFit.cover,
                      child: BookCoverWidget(
                        book: contextBook,
                        width: 75,
                        height: 110,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Dotyczy oferty: ${liveConv.bookTitle}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: theme.brightness == Brightness.dark
                              ? Colors.amber.shade200
                              : Colors.brown.shade900,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '🔒 Bezpieczna wymiana — nie podawaj numeru telefonu ani FB',
                        style: TextStyle(
                          fontSize: 10,
                          color: theme.brightness == Brightness.dark
                              ? Colors.amber.shade300
                              : Colors.brown.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Message Bubbles List
          Expanded(
            child: liveConv.messages.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.chat_bubble_outline_rounded,
                              size: 48, color: Colors.grey.shade400),
                          const SizedBox(height: 12),
                          Text(
                            'Rozpocznij rozmowę z ${liveConv.otherUserName}',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey.shade700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Wpisz wiadomość poniżej, aby bezpośrednio ustalić szczegóły.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(14),
                    itemCount: liveConv.messages.length,
                    itemBuilder: (context, index) {
                      final message = liveConv.messages[index];
                      return _buildMessageItem(
                          context, provider, message, liveConv);
                    },
                  ),
          ),

          // Chat Input Bar (or Login / Session Expired Banner)
          Container(
            padding: (provider.isAuthenticated && !provider.sessionExpired)
                ? const EdgeInsets.fromLTRB(10, 8, 10, 14)
                : const EdgeInsets.fromLTRB(16, 12, 16, 16),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.06),
                  blurRadius: 4,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: SafeArea(
              child: provider.isBlocked
                  ? Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.block_rounded,
                              size: 18, color: Colors.red),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'Twoje konto zostało zablokowane przez administratora.',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: Colors.red,
                            ),
                          ),
                        ),
                      ],
                    )
                  : (!provider.isAuthenticated || provider.sessionExpired)
                      ? Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: provider.sessionExpired
                                ? (theme.brightness == Brightness.dark
                                    ? Colors.orange.shade900.withOpacity(0.3)
                                    : Colors.orange.shade50)
                                : (theme.brightness == Brightness.dark
                                    ? Colors.green.shade900.withOpacity(0.3)
                                    : Colors.green.shade50),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            provider.sessionExpired
                                ? Icons.lock_clock_outlined
                                : Icons.lock_outline_rounded,
                            size: 18,
                            color: provider.sessionExpired
                                ? Colors.orange.shade700
                                : theme.colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            provider.sessionExpired
                                ? 'Sesja wygasła. Zaloguj się ponownie, aby wysyłać wiadomości.'
                                : 'Zaloguj się, aby pisać wiadomości i umawiać wymiany.',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: theme.colorScheme.primary,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                          ),
                          onPressed: () => AuthDialog.show(context),
                          child: Text(
                            provider.sessionExpired
                                ? 'Zaloguj ponownie'
                                : 'Zaloguj się',
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        // Propose exchange icon button
                        IconButton(
                          icon:
                              const Icon(Icons.swap_horiz, color: Colors.teal),
                          tooltip: 'Zaproponuj wymianę książek',
                          onPressed: () =>
                              _openProposalDialog(context, provider),
                        ),
                        const SizedBox(width: 4),

                        // Message field
                        Expanded(
                          child: TextField(
                            controller: _textController,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: InputDecoration(
                              hintText:
                                  'Napisz wiadomość (bezpiecznie w Czytelli)...',
                              hintStyle: TextStyle(
                                fontSize: 13,
                                color: Colors.grey.shade500,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              filled: true,
                              fillColor: theme.colorScheme.surfaceVariant
                                  .withOpacity(0.5),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: BorderSide.none,
                              ),
                            ),
                            onSubmitted: (_) => _sendMessage(provider),
                          ),
                        ),
                        const SizedBox(width: 6),

                        // Send button
                        CircleAvatar(
                          backgroundColor: theme.colorScheme.primary,
                          child: IconButton(
                            icon: const Icon(Icons.send,
                                size: 18, color: Colors.white),
                            onPressed: () => _sendMessage(provider),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageItem(
    BuildContext context,
    CzytellaProvider provider,
    ChatMessage msg,
    ChatConversation liveConv,
  ) {
    final theme = Theme.of(context);

    // System message
    if (msg.senderId == 'system') {
      final isDark = theme.brightness == Brightness.dark;
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF162E18) : Colors.green.shade50,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? const Color(0xFF28552D) : Colors.green.shade200,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.lock,
                size: 13,
                color: isDark ? const Color(0xFFE4002B) : Colors.teal,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  msg.text,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? const Color(0xFFC7EBC6) : Colors.green.shade900,
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final currentUserId = provider.currentUser?.id;
    final isMe = msg.isMe ||
        (currentUserId != null &&
            currentUserId.isNotEmpty &&
            msg.senderId == currentUserId);
    final maxBubbleWidth = MediaQuery.of(context).size.width * 0.75;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment:
            isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMe) ...[
            UserAvatar(
              avatarUrl: liveConv.otherUserAvatarUrl,
              name: msg.senderName,
              radius: 14,
              backgroundColor: Colors.grey.shade300,
              textColor: Colors.black87,
              fontSize: 11,
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxBubbleWidth),
              child: Column(
                crossAxisAlignment:
                    isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  // If message contains structured exchange proposal
                  if (msg.proposal != null)
                    _buildProposalCard(
                        context, provider, msg.proposal!, liveConv, isMe),

                  // Text Bubble
                  if (msg.text.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: isMe
                            ? theme.colorScheme.primary
                            : (theme.brightness == Brightness.dark
                                ? theme.colorScheme.surfaceContainerHighest
                                : Colors.grey.shade200),
                        borderRadius: BorderRadius.only(
                          topLeft: const Radius.circular(16),
                          topRight: const Radius.circular(16),
                          bottomLeft: Radius.circular(isMe ? 16 : 4),
                          bottomRight: Radius.circular(isMe ? 4 : 16),
                        ),
                      ),
                      child: Text(
                        msg.text,
                        style: TextStyle(
                          color: isMe
                              ? Colors.white
                              : (theme.brightness == Brightness.dark
                                  ? Colors.white
                                  : Colors.black87),
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  const SizedBox(height: 2),

                  // Timestamp + delivery/read checkmarks
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _formatMessageTimestamp(msg.timestamp),
                        style: TextStyle(fontSize: 10, color: Colors.grey.shade500),
                      ),
                      if (isMe) ...[
                        const SizedBox(width: 4),
                        Icon(
                          msg.isDelivered ? Icons.done_all : Icons.check,
                          size: 14,
                          color: msg.isRead
                              ? const Color(0xFF16A34A)
                              : Colors.grey.shade500,
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (isMe) ...[
            const SizedBox(width: 6),
            UserAvatar(
              avatarUrl: provider.currentUser?.avatarUrl,
              name: provider.currentUser?.name ?? msg.senderName,
              radius: 14,
              backgroundColor: theme.colorScheme.primaryContainer,
              textColor: theme.colorScheme.primary,
              fontSize: 11,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildProposalCard(
    BuildContext context,
    CzytellaProvider provider,
    ExchangeProposal prop,
    ChatConversation liveConv,
    bool isMe,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    Color statusColor;
    switch (prop.status) {
      case ProposalStatus.accepted:
        statusColor = Colors.green;
        break;
      case ProposalStatus.declined:
        statusColor = Colors.red;
        break;
      case ProposalStatus.pending:
        statusColor = Colors.orange;
        break;
    }

    return Container(
      width: 260,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.cardTheme.color ?? theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: statusColor, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.swap_horizontal_circle,
                  color: Colors.teal, size: 18),
              const SizedBox(width: 6),
              const Text(
                'Propozycja wymiany',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ],
          ),
          const Divider(height: 14),
              Text(
                'Oferowana książka:',
                style: TextStyle(
                  fontSize: 10,
                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                ),
              ),
              Text(
                '📚 ${prop.offeredBookTitle}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
              ),
              const SizedBox(height: 6),
              Text(
                'W zamian za:',
                style: TextStyle(
                  fontSize: 10,
                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                ),
              ),
              Text(
                '📖 ${prop.requestedBookTitle}',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
              ),
              if (prop.proposedLocation != null &&
                  prop.proposedLocation!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  '📍 Miejsce spotkania: ${prop.proposedLocation}',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? const Color(0xFFC7EBC6) : Colors.blueGrey.shade800,
                  ),
                ),
              ],
              const SizedBox(height: 10),

          // Status Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: statusColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              prop.status.label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: statusColor,
              ),
            ),
          ),

          // If pending and not me (or for testing), allow accept
          if (prop.status == ProposalStatus.pending) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      minimumSize: Size.zero,
                    ),
                    onPressed: () {
                      if (!provider.isAuthenticated || provider.sessionExpired) {
                        AuthDialog.show(context);
                        return;
                      }
                      provider.updateProposalStatus(
                        liveConv.id,
                        prop.id,
                        ProposalStatus.accepted,
                      );
                      provider.sendMessage(
                        liveConv.id,
                        'Super, zgadzam się na tę wymianę! Do zobaczenia na miejscu spotkania.',
                      );
                    },
                    child: const Text('Akceptuj',
                        style: TextStyle(fontSize: 12)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      minimumSize: Size.zero,
                    ),
                    onPressed: () {
                      if (!provider.isAuthenticated || provider.sessionExpired) {
                        AuthDialog.show(context);
                        return;
                      }
                      provider.updateProposalStatus(
                        liveConv.id,
                        prop.id,
                        ProposalStatus.declined,
                      );
                    },
                    child: const Text('Odrzuć',
                        style: TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _openProposalDialog(BuildContext context, CzytellaProvider provider) {
    if (!provider.isAuthenticated || provider.sessionExpired) {
      AuthDialog.show(context);
      return;
    }
    final userBooks = provider.userBooks;

    if (userBooks.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Dodaj najpierw książki do swojej półki, aby móc zaproponować wymianę.'),
        ),
      );
      return;
    }

    UserBook selected = userBooks.first;
    final locCtrl = TextEditingController(text: 'Kawiarnia / Stacja Metra');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Zaproponuj wymianę książek'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Wybierz książkę ze swojej półki:'),
              const SizedBox(height: 8),
              DropdownButton<UserBook>(
                isExpanded: true,
                value: selected,
                items: userBooks
                    .map((b) => DropdownMenuItem(
                          value: b,
                          child: Text(b.book.title,
                              overflow: TextOverflow.ellipsis),
                        ))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setDialogState(() => selected = val);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: locCtrl,
                decoration: const InputDecoration(
                  labelText: 'Proponowane bezpieczne miejsce spotkania',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Anuluj'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                final proposal = ExchangeProposal(
                  id: 'prop_${DateTime.now().millisecondsSinceEpoch}',
                  offeredBookTitle:
                      '${selected.book.title} (${selected.book.author})',
                  offeredBookCover: selected.book.coverUrl,
                  requestedBookTitle: widget.conversation.bookTitle,
                  proposedLocation: locCtrl.text.trim(),
                );
                _sendMessage(
                  provider,
                  text: '',
                  proposal: proposal,
                );
              },
              child: const Text('Wyślij propozycję'),
            ),
          ],
        ),
      ),
    );
  }
}
