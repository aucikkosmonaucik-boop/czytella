import 'package:flutter/material.dart';
import '../models/listing.dart';
import '../services/api_service.dart';
import '../widgets/book_cover_widget.dart';
import 'listing_detail_screen.dart';

class _AdvisorMessage {
  final String role; // 'user' or 'assistant'
  final String content;
  final List<Listing> recommendedListings;
  final bool isError;

  const _AdvisorMessage({
    required this.role,
    required this.content,
    this.recommendedListings = const [],
    this.isError = false,
  });
}

class AiBookAdvisorScreen extends StatefulWidget {
  const AiBookAdvisorScreen({super.key});

  @override
  State<AiBookAdvisorScreen> createState() => _AiBookAdvisorScreenState();
}

class _AiBookAdvisorScreenState extends State<AiBookAdvisorScreen> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<_AdvisorMessage> _messages = [];
  bool _isLoading = false;

  static const List<String> _quickPrompts = [
    'Poleć dobry kryminał z Czytelli',
    'Szukam fantasy do 40 zł',
    'Co przeczytać po Diunie?',
    'Pokaż książki w Warszawie',
  ];

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _sendMessage([String? presetText]) async {
    final text = (presetText ?? _inputController.text).trim();
    if (text.isEmpty || _isLoading) return;

    if (presetText == null) {
      _inputController.clear();
    }

    setState(() {
      _messages.add(_AdvisorMessage(role: 'user', content: text));
      _isLoading = true;
    });
    _scrollToBottom();

    final historyPayload = _messages
        .where((m) => !m.isError)
        .map((m) => {'role': m.role, 'content': m.content})
        .toList();

    final result = await ApiService.sendAiBookChatMessage(historyPayload);
    if (!mounted) return;

    setState(() {
      _isLoading = false;
      if (result.success) {
        _messages.add(
          _AdvisorMessage(
            role: 'assistant',
            content: result.reply,
            recommendedListings: result.recommendedListings,
          ),
        );
      } else {
        _messages.add(
          _AdvisorMessage(
            role: 'assistant',
            content:
                result.error ?? 'Wystąpił błąd podczas komunikacji z AI.',
            isError: true,
          ),
        );
      }
    });
    _scrollToBottom();
  }

  void _resetChat() {
    if (_isLoading) return;
    setState(() {
      _messages.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.auto_awesome, size: 20),
            SizedBox(width: 8),
            Text(
              'Doradca Książkowy AI',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17),
            ),
          ],
        ),
        actions: [
          if (_messages.isNotEmpty)
            IconButton(
              tooltip: 'Wyczyść rozmowę',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _resetChat,
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: Column(
            children: [
              Expanded(
                child: _messages.isEmpty
                    ? _buildEmptyState(theme, colorScheme)
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                        itemCount: _messages.length + (_isLoading ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == _messages.length) {
                            return _buildLoadingBubble(colorScheme);
                          }
                          return _buildMessageBubble(
                            _messages[index],
                            theme,
                            colorScheme,
                          );
                        },
                      ),
              ),
              _buildInputBar(theme, colorScheme),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(ThemeData theme, ColorScheme colorScheme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const SizedBox(height: 24),
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: colorScheme.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              Icons.auto_awesome,
              size: 32,
              color: colorScheme.primary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Cześć! Jestem doradcą książkowym Czytelli.',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Mogę polecić Ci książki dopasowane do Twojego gustu, odpowiedzieć na pytania o autorów i od razu przeszukać aktualne oferty w Czytelli.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: _quickPrompts
                .map(
                  (prompt) => ActionChip(
                    avatar: Icon(
                      Icons.chat_bubble_outline,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                    label: Text(prompt),
                    onPressed: () => _sendMessage(prompt),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingBubble(ColorScheme colorScheme) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Szukam i piszę odpowiedź...',
              style: TextStyle(
                fontSize: 13,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageBubble(
    _AdvisorMessage msg,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    final isUser = msg.role == 'user';
    final bubbleColor = isUser
        ? colorScheme.primary
        : msg.isError
            ? colorScheme.errorContainer
            : colorScheme.surfaceContainerHighest;
    final textColor = isUser
        ? colorScheme.onPrimary
        : msg.isError
            ? colorScheme.onErrorContainer
            : colorScheme.onSurface;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment:
            isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(14),
                  topRight: const Radius.circular(14),
                  bottomLeft: Radius.circular(isUser ? 14 : 4),
                  bottomRight: Radius.circular(isUser ? 4 : 14),
                ),
              ),
              child: SelectableText(
                msg.content,
                style: TextStyle(
                  color: textColor,
                  fontSize: 14,
                  height: 1.45,
                ),
              ),
            ),
          ),
          if (msg.recommendedListings.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Pasujące oferty w Czytelli:',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 118,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: msg.recommendedListings.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, index) => _buildListingCard(
                  msg.recommendedListings[index],
                  theme,
                  colorScheme,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildListingCard(
    Listing listing,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    final priceText = listing.price != null
        ? '${listing.price!.toStringAsFixed(2)} zł'
        : listing.type.shortBadge;

    return InkWell(
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => ListingDetailScreen(listing: listing),
          ),
        );
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 245,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: theme.dividerColor),
        ),
        child: Row(
          children: [
            BookCoverWidget(
              book: listing.book,
              width: 60,
              height: 92,
              borderRadius: BorderRadius.circular(6),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        listing.book.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        listing.book.author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          priceText,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 12.5,
                            color: colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        listing.city,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurfaceVariant,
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
    );
  }

  Widget _buildInputBar(ThemeData theme, ColorScheme colorScheme) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        10,
        16,
        12 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(top: BorderSide(color: theme.dividerColor)),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _inputController,
              enabled: !_isLoading,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _sendMessage(),
              maxLines: 3,
              minLines: 1,
              decoration: InputDecoration(
                hintText: 'Zapytaj o książkę lub oferty w Czytelli...',
                filled: true,
                fillColor: colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.55),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            onPressed: _isLoading ? null : () => _sendMessage(),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Icon(Icons.send_rounded, size: 20),
          ),
        ],
      ),
    );
  }
}
