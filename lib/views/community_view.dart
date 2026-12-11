import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/book.dart';
import '../models/book_discussion.dart';
import '../models/reader_ranking.dart';
import '../providers/czytella_provider.dart';
import '../services/api_service.dart';
import '../widgets/book_cover_widget.dart';
import '../widgets/book_discussion_section.dart';
import '../widgets/user_avatar.dart';

class CommunityView extends StatefulWidget {
  const CommunityView({super.key});

  @override
  State<CommunityView> createState() => _CommunityViewState();
}

class _CommunityViewState extends State<CommunityView>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _searchController = TextEditingController();

  List<BookDiscussionTopic> _topics = [];
  bool _isLoadingTopics = true;

  ReaderRankingsData? _rankings;
  bool _isLoadingRankings = true;
  int _rankingCategoryIndex = 0; // 0: Aktywni, 1: Recenzenci, 2: Sprzedawcy

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadTopics();
    _loadRankings();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadTopics() async {
    if (mounted) setState(() => _isLoadingTopics = true);
    final items = await ApiService.fetchBookDiscussionTopics(
      query: _searchController.text,
    );
    if (!mounted) return;
    setState(() {
      _topics = items;
      _isLoadingTopics = false;
    });
  }

  Future<void> _loadRankings() async {
    if (mounted) setState(() => _isLoadingRankings = true);
    final data = await ApiService.fetchReaderRankings();
    if (!mounted) return;
    setState(() {
      _rankings = data;
      _isLoadingRankings = false;
    });
  }

  Future<void> _openBookDiscussionModal(Book book) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final isDark = theme.brightness == Brightness.dark;
        return Dialog(
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720, maxHeight: 760),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  color: isDark ? const Color(0xFF141414) : Colors.black,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      BookCoverWidget(
                        book: book,
                        width: 36,
                        height: 52,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              book.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                            if (book.author.isNotEmpty)
                              Text(
                                book.author,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.grey.shade400,
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: BookDiscussionSection(
                      book: book,
                      onCommentChanged: _loadTopics,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    _loadTopics();
  }

  Future<void> _showNewDiscussionDialog() async {
    final provider = context.read<CzytellaProvider>();
    final titleController = TextEditingController();
    final authorController = TextEditingController();

    // Collect unique books from listings and user's shelf for quick selection
    final Map<String, Book> quickBooks = {};
    for (final l in provider.allListings) {
      final key = buildBookDiscussionKey(l.book);
      quickBooks.putIfAbsent(key, () => l.book);
    }
    for (final ub in provider.userBooks) {
      final key = buildBookDiscussionKey(ub.book);
      quickBooks.putIfAbsent(key, () => ub.book);
    }
    final suggestions = quickBooks.values.take(12).toList();

    final selectedBook = await showDialog<Book>(
      context: context,
      builder: (ctx) {
        return Dialog(
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520, maxHeight: 620),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.add_comment_outlined,
                        color: Color(0xFFE4002B),
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Rozpocznij dyskusję o książce',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: titleController,
                    decoration: const InputDecoration(
                      labelText: 'Tytuł książki *',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: authorController,
                    decoration: const InputDecoration(
                      labelText: 'Autor (opcjonalnie)',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFE4002B),
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.zero,
                        ),
                      ),
                      onPressed: () {
                        final t = titleController.text.trim();
                        if (t.isEmpty) return;
                        final a = authorController.text.trim();
                        Navigator.of(ctx).pop(
                          Book(
                            id: 'disc_${DateTime.now().millisecondsSinceEpoch}',
                            title: t,
                            author: a.isNotEmpty ? a : 'Autor nieznany',
                            isbn: '',
                          ),
                        );
                      },
                      child: const Text('Otwórz wątek dla tego tytułu'),
                    ),
                  ),
                  if (suggestions.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    const Text(
                      'Lub wybierz książkę z katalogu:',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: suggestions.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final b = suggestions[i];
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: BookCoverWidget(
                              book: b,
                              width: 30,
                              height: 44,
                            ),
                            title: Text(
                              b.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                            subtitle: Text(
                              b.author,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            trailing: const Icon(Icons.chevron_right, size: 18),
                            onTap: () => Navigator.of(ctx).pop(b),
                          );
                        },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );

    titleController.dispose();
    authorController.dispose();
    if (selectedBook != null && mounted) {
      await _openBookDiscussionModal(selectedBook);
    }
  }

  String _formatDate(DateTime dt) {
    final local = dt.toLocal();
    final diff = DateTime.now().difference(local);
    if (diff.inMinutes < 1) return 'przed chwilą';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min temu';
    if (diff.inHours < 24) return '${diff.inHours} godz. temu';
    if (diff.inDays < 7) return '${diff.inDays} dni temu';
    final d = local.day.toString().padLeft(2, '0');
    final m = local.month.toString().padLeft(2, '0');
    return '$d.$m.${local.year}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              border: Border(
                bottom: BorderSide(color: theme.dividerColor, width: 1),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.groups_rounded,
                      color: Color(0xFFE4002B),
                      size: 22,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'SPOŁECZNOŚĆ CZYTELLI',
                          maxLines: 1,
                          softWrap: false,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 10),
              TabBar(
                controller: _tabController,
                labelColor: const Color(0xFFE4002B),
                unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
                indicatorColor: const Color(0xFFE4002B),
                indicatorWeight: 3,
                labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                labelStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
                tabs: const [
                  Tab(
                    icon: Icon(Icons.forum_outlined, size: 18),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Dyskusje o książkach',
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                  ),
                  Tab(
                    icon: Icon(Icons.emoji_events_outlined, size: 18),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Rankingi czytelników',
                        maxLines: 1,
                        softWrap: false,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildDiscussionsTab(context, theme, isDark),
              _buildRankingsTab(context, theme, isDark),
            ],
          ),
        ),
      ],
      ),
    );
  }

  Widget _buildDiscussionsTab(
    BuildContext context,
    ThemeData theme,
    bool isDark,
  ) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onSubmitted: (_) => _loadTopics(),
                  decoration: InputDecoration(
                    hintText: 'Szukaj dyskusji po tytule, autorze lub ISBN...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              _loadTopics();
                            },
                          )
                        : null,
                    isDense: true,
                    border: const OutlineInputBorder(
                      borderRadius: BorderRadius.zero,
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE4002B),
                  foregroundColor: Colors.white,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.zero,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                ),
                icon: const Icon(Icons.add_comment_outlined, size: 18),
                label: const Text('Nowa dyskusja'),
                onPressed: _showNewDiscussionDialog,
              ),
            ],
          ),
        ),
        Expanded(
          child: _isLoadingTopics
              ? const Center(child: CircularProgressIndicator())
              : _topics.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.forum_outlined,
                              size: 52,
                              color: Colors.grey.shade400,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Brak aktywnych dyskusji o książkach',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Kliknij „Nowa dyskusja” lub otwórz dowolne ogłoszenie, aby skomentować książkę.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadTopics,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                        itemCount: _topics.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (ctx, i) {
                          final t = _topics[i];
                          return InkWell(
                            onTap: () => _openBookDiscussionModal(
                              Book(
                                id: t.bookKey,
                                title: t.bookTitle,
                                author: t.bookAuthor,
                                isbn: t.bookIsbn,
                                coverUrl: t.bookCoverUrl,
                              ),
                            ),
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withOpacity(0.04)
                                    : Colors.white,
                                border: Border.all(
                                  color: isDark
                                      ? Colors.grey.shade800
                                      : Colors.grey.shade300,
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  BookCoverWidget(
                                    book: Book(
                                      id: t.bookKey,
                                      title: t.bookTitle,
                                      author: t.bookAuthor,
                                      isbn: t.bookIsbn,
                                      coverUrl: t.bookCoverUrl,
                                    ),
                                    width: 48,
                                    height: 70,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                t.bookTitle,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  fontSize: 14.5,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 2,
                                              ),
                                              color: const Color(0xFFE4002B)
                                                  .withOpacity(0.12),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Icon(
                                                    Icons.comment_outlined,
                                                    size: 12,
                                                    color: Color(0xFFE4002B),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    '${t.commentCount}',
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: Color(0xFFE4002B),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (t.bookAuthor.isNotEmpty)
                                          Text(
                                            t.bookAuthor,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: theme.colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                          ),
                                        const SizedBox(height: 6),
                                        Text(
                                          '${t.lastUserName}: „${t.lastCommentSnippet}”',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12.5),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Ostatnia aktywność: ${_formatDate(t.lastActivityAt)}',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: theme
                                                .colorScheme.onSurfaceVariant,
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
        ),
      ],
    );
  }

  Widget _buildRankingsTab(
    BuildContext context,
    ThemeData theme,
    bool isDark,
  ) {
    final currentUserId = context.watch<CzytellaProvider>().currentUser?.id;

    if (_isLoadingRankings) {
      return const Center(child: CircularProgressIndicator());
    }

    final rankings = _rankings;
    if (rankings == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Nie udało się pobrać rankingów.'),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _loadRankings,
              child: const Text('Spróbuj ponownie'),
            ),
          ],
        ),
      );
    }

    final List<ReaderRankingEntry> entries;
    switch (_rankingCategoryIndex) {
      case 1:
        entries = rankings.topReviewers;
        break;
      case 2:
        entries = rankings.topSellers;
        break;
      case 0:
      default:
        entries = rankings.mostActive;
    }

    return RefreshIndicator(
      onRefresh: _loadRankings,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _categoryButton(
                index: 0,
                icon: Icons.local_fire_department_outlined,
                label: 'Najbardziej aktywni',
                isDark: isDark,
              ),
              _categoryButton(
                index: 1,
                icon: Icons.rate_review_outlined,
                label: 'Najlepsi recenzenci',
                isDark: isDark,
              ),
              _categoryButton(
                index: 2,
                icon: Icons.storefront_outlined,
                label: 'Najlepsi sprzedawcy',
                isDark: isDark,
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (entries.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                border: Border.all(color: theme.dividerColor),
              ),
              child: const Center(
                child: Text(
                  'Brak danych w tej kategorii rankingu. Bądź pierwszy!',
                ),
              ),
            )
          else ...[
            if (entries.length >= 3)
              _buildPodium(context, entries.take(3).toList(), isDark),
            const SizedBox(height: 12),
            for (var i = 0; i < entries.length; i++) ...[
              _buildRankingRow(
                context,
                rank: i + 1,
                entry: entries[i],
                isCurrentUser: currentUserId == entries[i].userId,
                isDark: isDark,
              ),
              const SizedBox(height: 8),
            ],
          ],
        ],
      ),
    );
  }

  Widget _categoryButton({
    required int index,
    required IconData icon,
    required String label,
    required bool isDark,
  }) {
    final selected = _rankingCategoryIndex == index;
    return InkWell(
      onTap: () => setState(() => _rankingCategoryIndex = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFFE4002B)
              : (isDark ? Colors.white.withOpacity(0.04) : Colors.white),
          border: Border.all(
            color: selected
                ? const Color(0xFFE4002B)
                : (isDark ? Colors.grey.shade800 : Colors.grey.shade300),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? Colors.white : null,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
                color: selected ? Colors.white : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  int _scoreFor(ReaderRankingEntry e) {
    switch (_rankingCategoryIndex) {
      case 1:
        return e.reviewerScore;
      case 2:
        return e.sellerScore;
      case 0:
      default:
        return e.activityScore;
    }
  }

  Widget _buildPodium(
    BuildContext context,
    List<ReaderRankingEntry> top3,
    bool isDark,
  ) {
    const medalColors = [
      Color(0xFFD4AF37), // Gold
      Color(0xFF9E9E9E), // Silver
      Color(0xFFCD7F32), // Bronze
    ];

    return Row(
      children: [
        for (var i = 0; i < top3.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withOpacity(0.04) : Colors.white,
                border: Border.all(color: medalColors[i], width: 1.5),
              ),
              child: Column(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    color: medalColors[i],
                    child: Text(
                      '#${i + 1}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  UserAvatar(
                    avatarUrl: top3[i].avatarUrl,
                    name: top3[i].name,
                    radius: 22,
                    backgroundColor: isDark
                        ? const Color(0xFF1C3A35)
                        : Colors.teal.shade100,
                    textColor: isDark
                        ? const Color(0xFF80CBC4)
                        : Colors.teal.shade800,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    top3[i].name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_scoreFor(top3[i])} pkt',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      color: Color(0xFFE4002B),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildRankingRow(
    BuildContext context, {
    required int rank,
    required ReaderRankingEntry entry,
    required bool isCurrentUser,
    required bool isDark,
  }) {
    final theme = Theme.of(context);
    final score = _scoreFor(entry);

    final List<String> metrics;
    if (_rankingCategoryIndex == 1) {
      metrics = [
        'Recenzje: ${entry.reviewsWrittenCount}',
        'Komentarze: ${entry.commentsCount}',
        'Polubienia: ${entry.likesReceived}',
      ];
    } else if (_rankingCategoryIndex == 2) {
      metrics = [
        'Ocena: ${entry.rating.toStringAsFixed(1)} ★',
        'Transakcje: ${entry.completedExchanges}',
        'Opinie: ${entry.sellerReviewsReceivedCount}',
        'Oferty: ${entry.listingsCount}',
      ];
    } else {
      metrics = [
        'Komentarze: ${entry.commentsCount}',
        'Recenzje: ${entry.reviewsWrittenCount}',
        'Oferty: ${entry.listingsCount}',
        'Transakcje: ${entry.completedExchanges}',
      ];
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isCurrentUser
            ? const Color(0xFFE4002B).withOpacity(0.07)
            : (isDark ? Colors.white.withOpacity(0.04) : Colors.white),
        border: Border.all(
          color: isCurrentUser
              ? const Color(0xFFE4002B)
              : (isDark ? Colors.grey.shade800 : Colors.grey.shade300),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 32,
            child: Text(
              '#$rank',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 14,
                color: rank <= 3
                    ? const Color(0xFFE4002B)
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          UserAvatar(
            avatarUrl: entry.avatarUrl,
            name: entry.name,
            radius: 20,
            backgroundColor:
                isDark ? const Color(0xFF1C3A35) : Colors.teal.shade100,
            textColor:
                isDark ? const Color(0xFF80CBC4) : Colors.teal.shade800,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        entry.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                    ),
                    if (isCurrentUser) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1),
                        color: const Color(0xFFE4002B),
                        child: const Text(
                          'TY',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                    if (entry.city.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          entry.city,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  runSpacing: 2,
                  children: metrics
                      .map(
                        (m) => Text(
                          m,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            color: const Color(0xFFE4002B).withOpacity(0.1),
            child: Text(
              '$score pkt',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
                color: Color(0xFFE4002B),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
