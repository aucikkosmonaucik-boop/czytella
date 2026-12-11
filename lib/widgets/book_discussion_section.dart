import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/book.dart';
import '../models/book_discussion.dart';
import '../providers/czytella_provider.dart';
import '../services/api_service.dart';
import '../views/auth_dialog.dart';
import 'report_abuse_dialog.dart';
import 'user_avatar.dart';

class BookDiscussionSection extends StatefulWidget {
  final Book book;
  final VoidCallback? onCommentChanged;

  const BookDiscussionSection({
    super.key,
    required this.book,
    this.onCommentChanged,
  });

  @override
  State<BookDiscussionSection> createState() => _BookDiscussionSectionState();
}

class _BookDiscussionSectionState extends State<BookDiscussionSection> {
  final TextEditingController _commentController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();

  List<BookDiscussionComment> _comments = [];
  bool _isLoading = true;
  bool _isSubmitting = false;
  BookDiscussionComment? _replyingTo;
  String? _loadedBookKey;

  String get _bookKey => buildBookDiscussionKey(widget.book);

  @override
  void initState() {
    super.initState();
    _loadComments();
  }

  @override
  void didUpdateWidget(covariant BookDiscussionSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_loadedBookKey != _bookKey) {
      _loadComments();
    }
  }

  @override
  void dispose() {
    _commentController.dispose();
    _inputFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadComments() async {
    final key = _bookKey;
    _loadedBookKey = key;
    if (mounted) setState(() => _isLoading = true);
    final provider = context.read<CzytellaProvider>();
    final items = await ApiService.fetchBookDiscussionComments(
      bookKey: key,
      viewerUserId: provider.currentUser?.id,
    );
    if (!mounted || _loadedBookKey != key) return;
    setState(() {
      _comments = items;
      _isLoading = false;
    });
  }

  Future<void> _submitComment() async {
    final provider = context.read<CzytellaProvider>();
    if (!provider.isAuthenticated || provider.currentUser == null) {
      final loggedIn = await AuthDialog.show(context);
      if (loggedIn != true || !mounted) return;
    }

    final user = context.read<CzytellaProvider>().currentUser;
    if (user == null) return;

    final text = _commentController.text.trim();
    if (text.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Wpisz co najmniej 2 znaki komentarza.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    final created = await ApiService.postBookDiscussionComment(
      bookKey: _bookKey,
      bookTitle: widget.book.title,
      bookAuthor: widget.book.author,
      bookIsbn: widget.book.isbn,
      bookCoverUrl: widget.book.coverUrl,
      userId: user.id,
      userEmail: user.email,
      userName: user.name,
      comment: text,
      parentId: _replyingTo?.id,
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (created != null) {
      _commentController.clear();
      setState(() {
        _replyingTo = null;
        _comments = [..._comments, created];
      });
      widget.onCommentChanged?.call();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nie udało się dodać komentarza.')),
      );
    }
  }

  Future<void> _toggleLike(BookDiscussionComment item) async {
    final provider = context.read<CzytellaProvider>();
    if (!provider.isAuthenticated || provider.currentUser == null) {
      final loggedIn = await AuthDialog.show(context);
      if (loggedIn != true || !mounted) return;
    }
    final user = context.read<CzytellaProvider>().currentUser;
    if (user == null) return;

    final res = await ApiService.toggleBookDiscussionLike(
      commentId: item.id,
      userId: user.id,
    );
    if (!mounted || res == null) return;
    final likesCount = (res['likesCount'] as num?)?.toInt() ?? item.likesCount;
    final likedByUser = res['likedByUser'] == true;
    setState(() {
      _comments = _comments
          .map((c) => c.id == item.id
              ? c.copyWith(likesCount: likesCount, likedByUser: likedByUser)
              : c)
          .toList();
    });
  }

  Future<void> _deleteComment(BookDiscussionComment item) async {
    final user = context.read<CzytellaProvider>().currentUser;
    if (user == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Usuń komentarz'),
        content: const Text('Czy na pewno chcesz usunąć ten komentarz?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Usuń'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final ok = await ApiService.deleteBookDiscussionComment(
      commentId: item.id,
      userId: user.id,
      userEmail: user.email,
    );
    if (!mounted) return;
    if (ok) {
      setState(() {
        _comments = _comments
            .where((c) => c.id != item.id && c.parentId != item.id)
            .toList();
      });
      widget.onCommentChanged?.call();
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
    final provider = context.watch<CzytellaProvider>();
    final currentUser = provider.currentUser;

    final topLevel = _comments.where((c) => c.parentId == null).toList();
    final repliesByParent = <String, List<BookDiscussionComment>>{};
    for (final c in _comments) {
      if (c.parentId != null) {
        repliesByParent.putIfAbsent(c.parentId!, () => []).add(c);
      }
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withOpacity(0.03) : Colors.grey.shade50,
        border: Border.all(
          color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.forum_outlined,
                size: 18,
                color: Color(0xFFE4002B),
              ),
              const SizedBox(width: 8),
              Text(
                'Dyskusja o książce',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                color: const Color(0xFFE4002B).withOpacity(0.12),
                child: Text(
                  '${_comments.length}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFE4002B),
                  ),
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Odśwież dyskusję',
                icon: const Icon(Icons.refresh, size: 18),
                onPressed: _isLoading ? null : _loadComments,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_replyingTo != null)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFE4002B).withOpacity(0.08),
                border: Border.all(
                  color: const Color(0xFFE4002B).withOpacity(0.35),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Odpowiedź dla: ${_replyingTo!.userName}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _replyingTo = null),
                    child: const Icon(Icons.close, size: 16),
                  ),
                ],
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _commentController,
                  focusNode: _inputFocusNode,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 1500,
                  decoration: InputDecoration(
                    hintText: _replyingTo != null
                        ? 'Napisz odpowiedź...'
                        : 'Podziel się opinią o „${widget.book.title}”...',
                    isDense: true,
                    counterText: '',
                    border: const OutlineInputBorder(
                      borderRadius: BorderRadius.zero,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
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
                onPressed: _isSubmitting ? null : _submitComment,
                child: _isSubmitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Wyślij',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (topLevel.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                'Brak komentarzy pod tym tytułem. Rozpocznij dyskusję jako pierwszy!',
                style: TextStyle(
                  fontSize: 12.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else
            Column(
              children: [
                for (final c in topLevel) ...[
                  _buildCommentCard(
                    context,
                    c,
                    currentUserId: currentUser?.id,
                    isAdmin: currentUser?.isAdmin == true,
                    isDark: isDark,
                    canReply: true,
                  ),
                  if (repliesByParent[c.id]?.isNotEmpty == true)
                    Padding(
                      padding: const EdgeInsets.only(left: 28, top: 6),
                      child: Container(
                        padding: const EdgeInsets.only(left: 10),
                        decoration: BoxDecoration(
                          border: Border(
                            left: BorderSide(
                              color: isDark
                                  ? Colors.grey.shade700
                                  : Colors.grey.shade300,
                              width: 2,
                            ),
                          ),
                        ),
                        child: Column(
                          children: [
                            for (final reply in repliesByParent[c.id]!) ...[
                              _buildCommentCard(
                                context,
                                reply,
                                currentUserId: currentUser?.id,
                                isAdmin: currentUser?.isAdmin == true,
                                isDark: isDark,
                                canReply: false,
                              ),
                              const SizedBox(height: 6),
                            ],
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildCommentCard(
    BuildContext context,
    BookDiscussionComment item, {
    required String? currentUserId,
    required bool isAdmin,
    required bool isDark,
    required bool canReply,
  }) {
    final theme = Theme.of(context);
    final canDelete =
        currentUserId != null && (currentUserId == item.userId || isAdmin);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark ? Colors.black.withOpacity(0.22) : Colors.white,
        border: Border.all(
          color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              UserAvatar(
                avatarUrl: item.userAvatarUrl,
                name: item.userName,
                radius: 14,
                fontSize: 11,
                backgroundColor: isDark
                    ? const Color(0xFF1C3A35)
                    : Colors.teal.shade100,
                textColor: isDark
                    ? const Color(0xFF80CBC4)
                    : Colors.teal.shade800,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.userName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                    Text(
                      _formatDate(item.createdAt),
                      style: TextStyle(
                        fontSize: 10.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (canDelete)
                IconButton(
                  tooltip: 'Usuń komentarz',
                  icon: Icon(
                    Icons.delete_outline,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  constraints: const BoxConstraints(),
                  padding: const EdgeInsets.all(4),
                  onPressed: () => _deleteComment(item),
                )
              else
                IconButton(
                  tooltip: 'Zgłoś komentarz',
                  icon: Icon(
                    Icons.flag_outlined,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  constraints: const BoxConstraints(),
                  padding: const EdgeInsets.all(4),
                  onPressed: () => ReportAbuseDialog.show(
                    context,
                    targetType: 'comment',
                    targetId: item.id,
                    targetLabel:
                        'Komentarz pod „${widget.book.title}”: ${item.comment}',
                    reportedUserId: item.userId,
                    reportedUserName: item.userName,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            item.comment,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 13,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              InkWell(
                onTap: () => _toggleLike(item),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        item.likedByUser
                            ? Icons.thumb_up
                            : Icons.thumb_up_outlined,
                        size: 14,
                        color: item.likedByUser
                            ? const Color(0xFFE4002B)
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${item.likesCount}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: item.likedByUser
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: item.likedByUser
                              ? const Color(0xFFE4002B)
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (canReply) ...[
                const SizedBox(width: 16),
                InkWell(
                  onTap: () {
                    setState(() => _replyingTo = item);
                    _inputFocusNode.requestFocus();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      'Odpowiedz',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
