import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../models/book.dart';
import '../services/api_service.dart';

class BookCoverWidget extends StatefulWidget {
  final Book book;
  final double width;
  final double height;
  final BorderRadius? borderRadius;
  final List<BoxShadow>? boxShadow;

  const BookCoverWidget({
    super.key,
    required this.book,
    this.width = 75,
    this.height = 110,
    this.borderRadius,
    this.boxShadow,
  });

  @override
  State<BookCoverWidget> createState() => _BookCoverWidgetState();
}

class _BookCoverWidgetState extends State<BookCoverWidget> {
  static final Map<String, Future<String?>> _coverFutureCache = {};
  static final Map<String, String?> _resolvedCoverCache = {};

  String? _fetchedUrl;
  bool _primaryFailed = false;
  bool _fetchedFailed = false;

  String get _cacheKey {
    final isbn = widget.book.isbn.replaceAll(RegExp(r'[^0-9Xx]'), '');
    if (isbn.isNotEmpty) return 'isbn:$isbn';
    return 'title:${widget.book.title.trim().toLowerCase()}|${widget.book.author.trim().toLowerCase()}';
  }

  @override
  void initState() {
    super.initState();
    _initCoverLookup();
  }

  @override
  void didUpdateWidget(covariant BookCoverWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.book.title != widget.book.title ||
        oldWidget.book.author != widget.book.author ||
        oldWidget.book.isbn != widget.book.isbn ||
        oldWidget.book.coverUrl != widget.book.coverUrl) {
      _primaryFailed = false;
      _fetchedFailed = false;
      _fetchedUrl = null;
      _initCoverLookup();
    }
  }

  void _initCoverLookup() {
    final hasPrimary =
        widget.book.coverUrl != null && widget.book.coverUrl!.trim().isNotEmpty;
    if (!hasPrimary) {
      _triggerAutoFetch();
    }
  }

  void _triggerAutoFetch() {
    final key = _cacheKey;
    if (_resolvedCoverCache.containsKey(key)) {
      _fetchedUrl = _resolvedCoverCache[key];
      return;
    }

    final future = _coverFutureCache.putIfAbsent(
      key,
      () => _fetchAutomaticCoverUrl(widget.book),
    );
    future.then((url) {
      _resolvedCoverCache[key] = url;
      if (mounted && url != null && url.isNotEmpty) {
        setState(() => _fetchedUrl = url);
      }
    });
  }

  static String _cleanQueryPart(String raw) {
    return raw
        .replaceAll(RegExp(r'[/]+$'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static Future<String?> _fetchFromGoogleBooks(
      String cleanIsbn, String cleanTitle, String cleanAuthor) async {
    try {
      final query = cleanIsbn.length >= 10
          ? 'isbn:$cleanIsbn'
          : (cleanAuthor.isNotEmpty
              ? 'intitle:${Uri.encodeQueryComponent(cleanTitle)}+inauthor:${Uri.encodeQueryComponent(cleanAuthor)}'
              : 'intitle:${Uri.encodeQueryComponent(cleanTitle)}');

      final gbUri = Uri.parse(
        'https://www.googleapis.com/books/v1/volumes?q=$query&maxResults=1',
      );
      final res = await http.get(gbUri).timeout(const Duration(milliseconds: 2500));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final items = data['items'] as List<dynamic>?;
        if (items != null && items.isNotEmpty) {
          final volumeInfo =
              (items.first as Map<String, dynamic>)['volumeInfo']
                  as Map<String, dynamic>?;
          final imageLinks =
              volumeInfo?['imageLinks'] as Map<String, dynamic>?;
          final rawThumb = (imageLinks?['thumbnail'] ??
              imageLinks?['smallThumbnail']) as String?;
          if (rawThumb != null && rawThumb.isNotEmpty) {
            return rawThumb.replaceFirst('http://', 'https://');
          }
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<String?> _fetchFromOpenLibrary(
      String cleanTitle, String cleanAuthor) async {
    if (cleanTitle.isEmpty) return null;
    try {
      final olUri = Uri.parse(
        'https://openlibrary.org/search.json?title=${Uri.encodeQueryComponent(cleanTitle)}'
        '${cleanAuthor.isNotEmpty ? '&author=${Uri.encodeQueryComponent(cleanAuthor)}' : ''}'
        '&limit=1',
      );
      final res = await http.get(olUri).timeout(const Duration(milliseconds: 2500));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        final docs = data['docs'] as List<dynamic>?;
        if (docs != null && docs.isNotEmpty) {
          final coverId = (docs.first as Map<String, dynamic>)['cover_i'];
          if (coverId != null) {
            return 'https://covers.openlibrary.org/b/id/$coverId-M.jpg?default=false';
          }
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<String?> _fetchAutomaticCoverUrl(Book book) async {
    final cleanIsbn = book.isbn.replaceAll(RegExp(r'[^0-9Xx]'), '');
    final cleanTitle = _cleanQueryPart(book.title);
    final cleanAuthor = _cleanQueryPart(book.author);

    final results = await Future.wait<String?>([
      _fetchFromGoogleBooks(cleanIsbn, cleanTitle, cleanAuthor),
      _fetchFromOpenLibrary(cleanTitle, cleanAuthor),
    ]);
    return results[0] ?? results[1];
  }

  Color _getCoverThemeColor(String title) {
    const palette = [
      Color(0xFF1E5128), // Czytella forest green
      Color(0xFF1B365D), // Midnight navy
      Color(0xFF5A1827), // Deep burgundy
      Color(0xFF2C3E50), // Classic slate
      Color(0xFF4A3525), // Leather brown
      Color(0xFF2E4057), // Steel blue
    ];
    int hash = 0;
    for (int i = 0; i < title.length; i++) {
      hash = (hash * 31 + title.codeUnitAt(i)) & 0x7FFFFFFF;
    }
    return palette[hash % palette.length];
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final width = widget.width;
    final height = widget.height;
    final radius = widget.borderRadius ?? BorderRadius.circular(8);
    final themeColor = _getCoverThemeColor(book.title);

    // Normalize URL - add default=false to openlibrary to avoid transparent 43-byte gifs,
    // downsize -L.jpg to -M.jpg for compact card thumbnails,
    // and route external cover hosts through CORS proxy on Web (desktop www & Android browser).
    String? normalizeDisplayUrl(String? raw) {
      if (raw == null || raw.trim().isEmpty) return null;
      var url = raw.trim();
      if (url.contains('openlibrary.org')) {
        if (width <= 160) {
          url = url.replaceFirst(RegExp(r'-L\.jpg(?=\?|$)'), '-M.jpg');
        }
        if (!url.contains('default=false')) {
          url = url.contains('?') ? '$url&default=false' : '$url?default=false';
        }
      }
      return ApiService.resolveImageUrl(url);
    }

    final dpr = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.5);
    final int? targetCacheWidth =
        (width.isFinite && width > 0) ? (width * dpr).round() : null;

    final String? primaryUrl = normalizeDisplayUrl(book.coverUrl);
    final String? fallbackUrl = normalizeDisplayUrl(_fetchedUrl);

    final String? effectiveUrl = (!_primaryFailed && primaryUrl != null)
        ? primaryUrl
        : (!_fetchedFailed ? fallbackUrl : null);

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: widget.boxShadow ??
            [
              BoxShadow(
                color: Colors.black.withOpacity(0.12),
                blurRadius: 6,
                offset: const Offset(1, 2),
              ),
            ],
      ),
      clipBehavior: Clip.antiAlias,
      child: effectiveUrl != null && effectiveUrl.isNotEmpty
          ? Image.network(
              effectiveUrl,
              width: width,
              height: height,
              cacheWidth: targetCacheWidth,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
              gaplessPlayback: true,
              errorBuilder: (_, __, ___) {
                if (!_primaryFailed &&
                    primaryUrl != null &&
                    primaryUrl.trim().isNotEmpty) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) {
                      setState(() => _primaryFailed = true);
                      _triggerAutoFetch();
                    }
                  });
                } else if (!_fetchedFailed) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) {
                      setState(() => _fetchedFailed = true);
                    }
                  });
                }
                return _buildStylizedJacket(themeColor);
              },
              loadingBuilder: (context, child, loadingProgress) {
                if (loadingProgress == null) return child;
                return Container(
                  width: width,
                  height: height,
                  color: themeColor.withOpacity(0.14),
                  child: Center(
                    child: Icon(
                      Icons.menu_book_rounded,
                      size: width > 90 ? 24 : 18,
                      color: themeColor.withOpacity(0.35),
                    ),
                  ),
                );
              },
            )
          : _buildStylizedJacket(themeColor),
    );
  }

  Widget _buildStylizedJacket(Color themeColor) {
    final book = widget.book;
    final width = widget.width;
    final height = widget.height;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            themeColor,
            Color.alphaBlend(Colors.black.withOpacity(0.35), themeColor),
          ],
        ),
      ),
      child: Stack(
        children: [
          // Left spine binding line
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: width > 90 ? 7 : 4,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.black.withOpacity(0.4),
                    Colors.white.withOpacity(0.1),
                    Colors.black.withOpacity(0.25),
                  ],
                ),
              ),
            ),
          ),

          // Content
          Padding(
            padding: EdgeInsets.fromLTRB(
              width > 90 ? 12 : 8,
              width > 90 ? 10 : 6,
              width > 90 ? 8 : 6,
              width > 90 ? 10 : 6,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.menu_book_rounded,
                  color: Colors.white.withOpacity(0.85),
                  size: width > 90 ? 20 : 14,
                ),
                const Spacer(),
                Text(
                  book.title,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: width > 90 ? 12 : 9.5,
                    height: 1.15,
                  ),
                  maxLines: width > 90 ? 4 : 3,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  book.author,
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.8),
                    fontSize: width > 90 ? 10 : 7.5,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
