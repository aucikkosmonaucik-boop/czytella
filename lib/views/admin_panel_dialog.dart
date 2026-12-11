import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/czytella_provider.dart';
import '../models/listing.dart';
import '../models/user_profile.dart';
import '../services/api_service.dart';
import '../widgets/book_cover_widget.dart';

class AdminPanelDialog extends StatefulWidget {
  const AdminPanelDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => const AdminPanelDialog(),
    );
  }

  @override
  State<AdminPanelDialog> createState() => _AdminPanelDialogState();
}

class _AdminPanelDialogState extends State<AdminPanelDialog>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _userSearchController = TextEditingController();
  final TextEditingController _listingSearchController = TextEditingController();

  List<Map<String, dynamic>> _users = [];
  bool _isLoadingUsers = true;
  String _userFilter = '';
  String _listingFilter = '';

  Map<String, dynamic> _stats = {};
  bool _isLoadingStats = true;

  // Notifications state
  final TextEditingController _notifTitleController = TextEditingController();
  final TextEditingController _notifMessageController = TextEditingController();
  bool _sendToAllUsers = true;
  String? _selectedNotifTargetEmail;
  String _selectedNotifType = 'info';
  bool _isSendingNotif = false;
  List<Map<String, dynamic>> _adminNotifications = [];
  bool _isLoadingNotifs = true;

  // Moderation state (reviews & book comments)
  List<Map<String, dynamic>> _modReviews = [];
  List<Map<String, dynamic>> _modComments = [];
  bool _isLoadingModeration = true;
  int _modFilterType = 0; // 0: Wszystkie, 1: Recenzje, 2: Komentarze
  final TextEditingController _modSearchController = TextEditingController();
  String _modSearch = '';

  // Fraud & irregularity reports state
  List<Map<String, dynamic>> _reports = [];
  bool _isLoadingReports = true;
  String _reportStatusFilter = 'all';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
    _loadUsers();
    _loadStats();
    _loadAdminNotifications();
    _loadModerationItems();
    _loadReports();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _userSearchController.dispose();
    _listingSearchController.dispose();
    _notifTitleController.dispose();
    _notifMessageController.dispose();
    _modSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadUsers() async {
    setState(() => _isLoadingUsers = true);
    final provider = context.read<CzytellaProvider>();
    final users = await provider.fetchAdminUsers();
    if (mounted) {
      setState(() {
        _users = users;
        _isLoadingUsers = false;
      });
    }
  }

  Future<void> _loadStats() async {
    setState(() => _isLoadingStats = true);
    final provider = context.read<CzytellaProvider>();
    final stats = await provider.fetchAdminStats();
    if (mounted) {
      setState(() {
        _stats = stats;
        _isLoadingStats = false;
      });
    }
  }

  Future<void> _loadAdminNotifications() async {
    setState(() => _isLoadingNotifs = true);
    final provider = context.read<CzytellaProvider>();
    final list = await provider.fetchAdminNotifications();
    if (mounted) {
      setState(() {
        _adminNotifications = list;
        _isLoadingNotifs = false;
      });
    }
  }

  Future<void> _loadModerationItems() async {
    setState(() => _isLoadingModeration = true);
    final data = await ApiService.fetchAdminModerationItems();
    if (mounted) {
      setState(() {
        _modReviews = data['reviews'] ?? [];
        _modComments = data['comments'] ?? [];
        _isLoadingModeration = false;
      });
    }
  }

  Future<void> _loadReports() async {
    setState(() => _isLoadingReports = true);
    final list = await ApiService.fetchAdminReports();
    if (mounted) {
      setState(() {
        _reports = list;
        _isLoadingReports = false;
      });
    }
  }

  Future<void> _confirmDeleteUser(
      Map<String, dynamic> user, CzytellaProvider provider) async {
    final email = user['email'] as String? ?? '';
    final name = user['name'] as String? ?? 'Użytkownik';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.delete_forever_rounded, color: Colors.red),
            SizedBox(width: 8),
            Text('Usunąć konto użytkownika?'),
          ],
        ),
        content: Text(
          'Czy na pewno chcesz trwale usunąć konto $name ($email) wraz ze wszystkimi jego ogłoszeniami? Tej operacji nie można cofnąć.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Usuń konto'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final ok = await provider.deleteAdminUser(email);
      if (ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Konto $name ($email) zostało usunięte.'),
            backgroundColor: Colors.red.shade800,
          ),
        );
        _loadUsers();
        _loadStats();
      }
    }
  }

  void _openNotifyForUser(String email) {
    setState(() {
      _sendToAllUsers = false;
      _selectedNotifTargetEmail = email.toLowerCase();
    });
    _tabController.animateTo(3);
  }

  Future<void> _sendNotification(CzytellaProvider provider) async {
    final title = _notifTitleController.text.trim();
    final message = _notifMessageController.text.trim();
    if (title.isEmpty || message.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Podaj tytuł i treść powiadomienia.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }
    if (!_sendToAllUsers &&
        (_selectedNotifTargetEmail == null ||
            _selectedNotifTargetEmail!.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Wybierz użytkownika docelowego.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isSendingNotif = true);
    final res = await provider.sendAdminNotification(
      targetEmail: _sendToAllUsers ? null : _selectedNotifTargetEmail,
      title: title,
      message: message,
      type: _selectedNotifType,
    );
    if (!mounted) return;
    setState(() => _isSendingNotif = false);

    if (res['ok'] == true) {
      _notifTitleController.clear();
      _notifMessageController.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _sendToAllUsers
                ? 'Powiadomienie zostało wysłane do wszystkich użytkowników.'
                : 'Powiadomienie zostało wysłane do $_selectedNotifTargetEmail.',
          ),
          backgroundColor: Colors.green.shade800,
        ),
      );
      _loadAdminNotifications();
      _loadStats();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              res['error']?.toString() ?? 'Nie udało się wysłać powiadomienia.'),
          backgroundColor: Colors.red.shade800,
        ),
      );
    }
  }

  Future<void> _confirmToggleBlockUser(
      Map<String, dynamic> user, CzytellaProvider provider) async {
    final email = user['email'] as String? ?? '';
    final name = user['name'] as String? ?? 'Użytkownik';
    final isBlocked = user['isBlocked'] == true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(
              isBlocked ? Icons.lock_open_rounded : Icons.block_rounded,
              color: isBlocked ? Colors.green : Colors.red,
            ),
            const SizedBox(width: 8),
            Text(isBlocked ? 'Odblokować konto?' : 'Zablokować konto?'),
          ],
        ),
        content: Text(
          isBlocked
              ? 'Czy chcesz przywrócić dostęp do konta dla $name ($email)? Użytkownik znów będzie mógł publikować oferty i pisać wiadomości.'
              : 'Czy na pewno chcesz zablokować konto $name ($email)? Użytkownik straci możliwość publikowania ogłoszeń i pisania wiadomości w Czytelli.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: isBlocked ? Colors.green : Colors.red,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(isBlocked ? 'Odblokuj' : 'Zablokuj'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final ok = await provider.toggleBlockUser(email);
      if (ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isBlocked
                  ? 'Konto $name zostało pomyślnie odblokowane.'
                  : 'Konto $name zostało zablokowane.',
            ),
            backgroundColor: isBlocked ? Colors.green.shade800 : Colors.red.shade800,
          ),
        );
        _loadUsers();
        _loadStats();
      }
    }
  }

  Future<void> _confirmAdminDeleteListing(
      Listing listing, CzytellaProvider provider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red),
            SizedBox(width: 8),
            Text('Moderacja: Usunąć ogłoszenie?'),
          ],
        ),
        content: Text(
          'Jako administrator usuniesz ogłoszenie "${listing.book.title}" (wystawił: ${listing.sellerName}) z bazy platformy Czytella. Tej operacji nie można cofnąć.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Anuluj'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Usuń z platformy'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await provider.adminDeleteListing(listing.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Usunięto ogłoszenie "${listing.book.title}".'),
            backgroundColor: Colors.red.shade800,
          ),
        );
        _loadStats();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final provider = context.watch<CzytellaProvider>();
    final isDark = theme.brightness == Brightness.dark;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      elevation: 12,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 780,
          maxHeight: MediaQuery.of(context).size.height * 0.92,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Scaffold(
            backgroundColor: theme.scaffoldBackgroundColor,
            appBar: AppBar(
              backgroundColor: isDark ? const Color(0xFF141416) : const Color(0xFF0A0A0B),
              elevation: 0,
              automaticallyImplyLeading: false,
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFC107).withOpacity(0.2),
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFFFFC107), width: 1.5),
                    ),
                    child: const Icon(Icons.shield_rounded, color: Color(0xFFFFC107), size: 18),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Panel Administratora',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          'Zarządzanie kontami, moderacja i statystyki',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: Colors.white),
                  tooltip: 'Zamknij',
                ),
              ],
              bottom: TabBar(
                controller: _tabController,
                indicatorColor: const Color(0xFFFFC107),
                indicatorWeight: 3,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white60,
                labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  Tab(
                    icon: const Icon(Icons.people_alt_outlined, size: 18),
                    text: 'Konta (${_users.length})',
                  ),
                  Tab(
                    icon: const Icon(Icons.menu_book_outlined, size: 18),
                    text: 'Ogłoszenia (${provider.allListings.length})',
                  ),
                  const Tab(
                    icon: Icon(Icons.insights_rounded, size: 18),
                    text: 'Statystyki',
                  ),
                  const Tab(
                    icon: Icon(Icons.notifications_active_outlined, size: 18),
                    text: 'Powiadomienia',
                  ),
                  Tab(
                    icon: const Icon(Icons.rate_review_outlined, size: 18),
                    text:
                        'Moderacja (${_modReviews.length + _modComments.length})',
                  ),
                  Tab(
                    icon: const Icon(Icons.report_problem_outlined, size: 18),
                    text:
                        'Zgłoszenia (${_reports.where((r) => r['status'] == 'pending').length})',
                  ),
                ],
              ),
            ),
            body: TabBarView(
              controller: _tabController,
              children: [
                // TAB 1: Zarejestrowane konta, Banowanie & Usuwanie
                _buildUsersTab(context, provider, isDark),

                // TAB 2: Moderacja ogłoszeń
                _buildListingsModerationTab(context, provider, isDark),

                // TAB 3: Statystyki platformy & Baza danych
                _buildStatsTab(context, provider, isDark),

                // TAB 4: Powiadomienia użytkowników
                _buildNotificationsTab(context, provider, isDark),

                // TAB 5: Moderacja recenzji i komentarzy
                _buildModerationTab(context, provider, isDark),

                // TAB 6: Zgłoszenia oszustw i nieprawidłowości
                _buildReportsTab(context, provider, isDark),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // TAB 1: ZARZĄDZANIE KONTAMI I BLOKOWANIE
  // ==========================================
  Widget _buildUsersTab(
      BuildContext context, CzytellaProvider provider, bool isDark) {
    final filtered = _users.where((u) {
      if (_userFilter.isEmpty) return true;
      final q = _userFilter.toLowerCase();
      final name = (u['name'] as String? ?? '').toLowerCase();
      final email = (u['email'] as String? ?? '').toLowerCase();
      final city = (u['city'] as String? ?? '').toLowerCase();
      return name.contains(q) || email.contains(q) || city.contains(q);
    }).toList();

    return Column(
      children: [
        // Search & Refresh bar
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _userSearchController,
                  onChanged: (val) => setState(() => _userFilter = val.trim()),
                  decoration: InputDecoration(
                    hintText: 'Szukaj konta (imię, email, miasto)...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: _userFilter.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _userSearchController.clear();
                              setState(() => _userFilter = '');
                            },
                          )
                        : null,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                icon: const Icon(Icons.refresh, size: 20),
                tooltip: 'Odśwież listę kont',
                onPressed: _loadUsers,
              ),
            ],
          ),
        ),

        // List
        Expanded(
          child: _isLoadingUsers
              ? const Center(child: CircularProgressIndicator())
              : filtered.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.person_search_outlined,
                              size: 48, color: Colors.grey.shade400),
                          const SizedBox(height: 8),
                          Text(
                            _userFilter.isEmpty
                                ? 'Brak zarejestrowanych kont w bazie'
                                : 'Nie znaleziono kont dla "$_userFilter"',
                            style: TextStyle(color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (ctx, i) {
                        final u = filtered[i];
                        final email = u['email'] as String? ?? '';
                        final name = u['name'] as String? ?? 'Czytelnik';
                        final city = u['city'] as String? ?? 'Brak miasta';
                        final isBlocked = u['isBlocked'] == true;
                        final isSuperAdmin = UserProfile.isSuperAdminEmail(email);
                        final listingsCount = u['listingsCount'] as int? ?? 0;

                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isDark
                                ? (isBlocked
                                    ? Colors.red.shade900.withOpacity(0.2)
                                    : const Color(0xFF1F261F))
                                : (isBlocked
                                    ? Colors.red.shade50
                                    : Colors.white),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isBlocked
                                  ? Colors.red.shade300
                                  : (isSuperAdmin
                                      ? const Color(0xFFFFC107)
                                      : (isDark
                                          ? Colors.grey.shade800
                                          : Colors.grey.shade300)),
                              width: isSuperAdmin ? 1.5 : 1.0,
                            ),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 22,
                                backgroundColor: isBlocked
                                    ? Colors.red.shade200
                                    : (isSuperAdmin
                                        ? const Color(0xFFFFC107)
                                        : const Color(0xFFE4002B)),
                                child: Text(
                                  name.isNotEmpty ? name[0].toUpperCase() : 'U',
                                  style: TextStyle(
                                    color: isSuperAdmin ? Colors.black87 : Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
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
                                            name,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        if (isSuperAdmin)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFFC107),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: const Text(
                                              'ADMIN',
                                              style: TextStyle(
                                                fontSize: 9,
                                                fontWeight: FontWeight.w900,
                                                color: Colors.black87,
                                              ),
                                            ),
                                          ),
                                        if (isBlocked) ...[
                                          const SizedBox(width: 4),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: Colors.red.shade700,
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: const Text(
                                              'ZABLOKOWANY',
                                              style: TextStyle(
                                                fontSize: 9,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      email,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey.shade600,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Row(
                                      children: [
                                        Icon(Icons.place_outlined,
                                            size: 13, color: Colors.grey.shade600),
                                        const SizedBox(width: 3),
                                        Text(
                                          city,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey.shade700,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Icon(Icons.book_outlined,
                                            size: 13, color: Colors.grey.shade600),
                                        const SizedBox(width: 3),
                                        Text(
                                          'Ogłoszeń: $listingsCount',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey.shade700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (isSuperAdmin)
                                const Chip(
                                  avatar: Icon(Icons.verified, size: 14, color: Color(0xFFE4002B)),
                                  label: Text('Główny Admin', style: TextStyle(fontSize: 11)),
                                  padding: EdgeInsets.zero,
                                )
                              else
                                Wrap(
                                  spacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    IconButton(
                                      icon: const Icon(
                                        Icons.notifications_active_outlined,
                                        size: 18,
                                        color: Color(0xFFE4002B),
                                      ),
                                      tooltip: 'Wyślij powiadomienie do $name',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => _openNotifyForUser(email),
                                    ),
                                    FilledButton.tonal(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: isBlocked
                                            ? Colors.green.shade50
                                            : Colors.orange.shade50,
                                        foregroundColor: isBlocked
                                            ? Colors.green.shade800
                                            : Colors.orange.shade900,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 6),
                                        minimumSize: Size.zero,
                                      ),
                                      onPressed: () =>
                                          _confirmToggleBlockUser(u, provider),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            isBlocked
                                                ? Icons.lock_open_rounded
                                                : Icons.block_rounded,
                                            size: 14,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            isBlocked ? 'Odbanuj' : 'Zbanuj',
                                            style: const TextStyle(
                                                fontSize: 11, fontWeight: FontWeight.bold),
                                          ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.delete_forever_rounded,
                                        size: 20,
                                        color: Colors.red,
                                      ),
                                      tooltip: 'Usuń konto $name',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () =>
                                          _confirmDeleteUser(u, provider),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  // ==========================================
  // TAB 2: MODERACJA WSZYSTKICH OGŁOSZEŃ
  // ==========================================
  Widget _buildListingsModerationTab(
      BuildContext context, CzytellaProvider provider, bool isDark) {
    final theme = Theme.of(context);
    final listings = provider.allListings.where((l) {
      if (_listingFilter.isEmpty) return true;
      final q = _listingFilter.toLowerCase();
      final title = l.book.title.toLowerCase();
      final author = l.book.author.toLowerCase();
      final seller = l.sellerName.toLowerCase();
      final city = l.city.toLowerCase();
      return title.contains(q) ||
          author.contains(q) ||
          seller.contains(q) ||
          city.contains(q);
    }).toList();

    return Column(
      children: [
        // Search bar
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _listingSearchController,
                  onChanged: (val) =>
                      setState(() => _listingFilter = val.trim()),
                  decoration: InputDecoration(
                    hintText: 'Szukaj ogłoszenia (tytuł, autor, wystawiający)...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: _listingFilter.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _listingSearchController.clear();
                              setState(() => _listingFilter = '');
                            },
                          )
                        : null,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                icon: const Icon(Icons.refresh, size: 20),
                tooltip: 'Odśwież ogłoszenia',
                onPressed: () => provider.refreshListings(),
              ),
            ],
          ),
        ),

        // List
        Expanded(
          child: listings.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.library_books_outlined,
                          size: 48, color: Colors.grey.shade400),
                      const SizedBox(height: 8),
                      Text(
                        _listingFilter.isEmpty
                            ? 'Brak ogłoszeń na platformie'
                            : 'Nie znaleziono ogłoszeń dla "$_listingFilter"',
                        style: TextStyle(color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  itemCount: listings.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) {
                    final l = listings[i];

                    return Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1F261F) : Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
                        ),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: SizedBox(
                              width: 44,
                              height: 60,
                              child: BookCoverWidget(
                                book: l.book,
                                width: 44,
                                height: 60,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l.book.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  l.book.author,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.grey.shade600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Icon(Icons.person_outline,
                                        size: 12, color: Colors.grey.shade600),
                                    const SizedBox(width: 3),
                                    Flexible(
                                      child: Text(
                                        l.sellerName,
                                        style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: theme.colorScheme.primary),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Icon(Icons.place_outlined,
                                        size: 12, color: Colors.grey.shade600),
                                    const SizedBox(width: 2),
                                    Text(
                                      l.city,
                                      style: TextStyle(
                                          fontSize: 11, color: Colors.grey.shade600),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.delete_outline_rounded,
                                color: Colors.red),
                            tooltip: 'Usuń jako administrator',
                            onPressed: () =>
                                _confirmAdminDeleteListing(l, provider),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  // ==========================================
  // TAB 3: STATYSTYKI PLATFORMY & BAZA DANYCH
  // ==========================================
  Widget _buildStatsTab(
      BuildContext context, CzytellaProvider provider, bool isDark) {
    if (_isLoadingStats) {
      return const Center(child: CircularProgressIndicator());
    }

    final totalListings = _stats['totalListings'] ?? provider.allListings.length;
    final totalUsers = _stats['totalUsers'] ?? _users.length;
    final activeUsers = _stats['activeUsers'] ?? totalUsers;
    final verifiedUsers = _stats['verifiedUsers'] ?? totalUsers;
    final blockedUsers = _stats['blockedUsers'] ?? 0;
    final newUsersLast7Days = _stats['newUsersLast7Days'] ?? 0;
    final totalConversations = _stats['totalConversations'] ?? 0;
    final totalMessages = _stats['totalMessages'] ?? 0;
    final totalNotifications = _stats['totalNotifications'] ?? _adminNotifications.length;
    final listingsByType = (_stats['listingsByType'] as Map?) ?? {};
    final topCities = (_stats['topCities'] as List?) ?? [];
    final dbConnected = _stats['dbConnected'] == true;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Database Status banner
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: dbConnected
                  ? (isDark ? Colors.green.shade900.withOpacity(0.3) : Colors.green.shade50)
                  : (isDark ? Colors.amber.shade900.withOpacity(0.3) : Colors.amber.shade50),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: dbConnected ? Colors.green.shade400 : Colors.amber.shade400,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  dbConnected ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
                  color: dbConnected ? Colors.green.shade700 : Colors.amber.shade800,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dbConnected
                            ? 'Baza PostgreSQL na Railway: Połączono'
                            : 'Baza PostgreSQL: Tryb awaryjny (in-memory)',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        dbConnected
                            ? 'Dane są trwale zapisywane w chmurze Railway PostgreSQL.'
                            : 'Serwer działa lokalnie w pamięci RAM lub baza jest niedostępna.',
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Stat Cards Grid
          Row(
            children: [
              Expanded(
                child: _buildAdminStatCard(
                  title: 'Ilość użytkowników',
                  value: totalUsers.toString(),
                  icon: Icons.people_alt_rounded,
                  color: Colors.blue.shade700,
                  isDark: isDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildAdminStatCard(
                  title: 'Aktywni użytkownicy',
                  value: activeUsers.toString(),
                  icon: Icons.verified_user_outlined,
                  color: Colors.green.shade700,
                  isDark: isDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildAdminStatCard(
                  title: 'Zbanowane konta',
                  value: blockedUsers.toString(),
                  icon: Icons.block_rounded,
                  color: Colors.red.shade700,
                  isDark: isDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildAdminStatCard(
                  title: 'Nowi (ostatnie 7 dni)',
                  value: newUsersLast7Days.toString(),
                  icon: Icons.person_add_alt_1_rounded,
                  color: Colors.indigo.shade600,
                  isDark: isDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildAdminStatCard(
                  title: 'Wszystkie ogłoszenia',
                  value: totalListings.toString(),
                  icon: Icons.storefront_rounded,
                  color: const Color(0xFFE4002B),
                  isDark: isDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildAdminStatCard(
                  title: 'Zweryfikowani',
                  value: verifiedUsers.toString(),
                  icon: Icons.mark_email_read_outlined,
                  color: Colors.teal.shade700,
                  isDark: isDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildAdminStatCard(
                  title: 'Rozmowy / Czaty',
                  value: totalConversations.toString(),
                  icon: Icons.forum_outlined,
                  color: Colors.deepPurple.shade600,
                  isDark: isDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildAdminStatCard(
                  title: 'Wymienione wiadomości',
                  value: totalMessages.toString(),
                  icon: Icons.chat_bubble_outline_rounded,
                  color: Colors.cyan.shade700,
                  isDark: isDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _buildAdminStatCard(
            title: 'Wysłane powiadomienia systemowe',
            value: totalNotifications.toString(),
            icon: Icons.notifications_active_outlined,
            color: Colors.amber.shade800,
            isDark: isDark,
          ),

          if (listingsByType.isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1F261F) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Typy ogłoszeń',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Chip(label: Text('Sprzedaż: ${listingsByType['sale'] ?? 0}')),
                      Chip(label: Text('Wymiana: ${listingsByType['exchange'] ?? 0}')),
                      Chip(label: Text('Sprzedaż lub wymiana: ${listingsByType['both'] ?? 0}')),
                    ],
                  ),
                ],
              ),
            ),
          ],

          if (topCities.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1F261F) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Najpopularniejsze miasta',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: topCities
                        .map((c) => Chip(
                              avatar: const Icon(Icons.location_city, size: 15),
                              label: Text('${c['city']}: ${c['count']}'),
                            ))
                        .toList(),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 12),

          // Action buttons
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Odśwież statystyki'),
                  onPressed: () {
                    _loadStats();
                    _loadUsers();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAdminStatCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1F261F) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.grey.shade800 : Colors.grey.shade200,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 20, color: color),
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 4: POWIADOMIENIA UŻYTKOWNIKÓW
  // ==========================================
  Widget _buildNotificationsTab(
      BuildContext context, CzytellaProvider provider, bool isDark) {
    final nonAdminUsers = _users
        .where((u) => (u['email'] as String? ?? '').isNotEmpty)
        .toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1F261F) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.campaign_rounded, color: Color(0xFFE4002B)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Wyślij powiadomienie',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth >= 420) {
                      return SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment<bool>(
                            value: true,
                            icon: Icon(Icons.groups_rounded, size: 16),
                            label: Text('Wszyscy użytkownicy'),
                          ),
                          ButtonSegment<bool>(
                            value: false,
                            icon: Icon(Icons.person_rounded, size: 16),
                            label: Text('Konkretny użytkownik'),
                          ),
                        ],
                        selected: {_sendToAllUsers},
                        onSelectionChanged: (sel) {
                          setState(() => _sendToAllUsers = sel.first);
                        },
                      );
                    }
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          avatar: const Icon(Icons.groups_rounded, size: 16),
                          label: const Text('Wszyscy użytkownicy'),
                          selected: _sendToAllUsers,
                          onSelected: (_) =>
                              setState(() => _sendToAllUsers = true),
                        ),
                        ChoiceChip(
                          avatar: const Icon(Icons.person_rounded, size: 16),
                          label: const Text('Konkretny użytkownik'),
                          selected: !_sendToAllUsers,
                          onSelected: (_) =>
                              setState(() => _sendToAllUsers = false),
                        ),
                      ],
                    );
                  },
                ),
                if (!_sendToAllUsers) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    value: nonAdminUsers.any((u) =>
                            (u['email'] as String).toLowerCase() ==
                            _selectedNotifTargetEmail)
                        ? _selectedNotifTargetEmail
                        : null,
                    decoration: InputDecoration(
                      labelText: 'Wybierz użytkownika',
                      prefixIcon: const Icon(Icons.alternate_email),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      isDense: true,
                    ),
                    items: nonAdminUsers.map((u) {
                      final email = (u['email'] as String).toLowerCase();
                      final name = u['name'] as String? ?? 'Czytelnik';
                      return DropdownMenuItem<String>(
                        value: email,
                        child: Text('$name ($email)',
                            overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: (val) =>
                        setState(() => _selectedNotifTargetEmail = val),
                  ),
                ],
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  value: _selectedNotifType,
                  decoration: InputDecoration(
                    labelText: 'Typ powiadomienia',
                    prefixIcon: const Icon(Icons.label_outline),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(value: 'info', child: Text('Informacja')),
                    DropdownMenuItem(value: 'important', child: Text('Ważne')),
                    DropdownMenuItem(value: 'warning', child: Text('Ostrzeżenie')),
                    DropdownMenuItem(value: 'success', child: Text('Sukces / Nowość')),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedNotifType = val);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _notifTitleController,
                  decoration: InputDecoration(
                    labelText: 'Tytuł powiadomienia',
                    hintText: 'Np. Przerwa techniczna lub Nowa funkcja',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _notifMessageController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: 'Treść wiadomości',
                    hintText: 'Wpisz treść powiadomienia dla użytkowników...',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF0A0A0B),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed:
                        _isSendingNotif ? null : () => _sendNotification(provider),
                    icon: _isSendingNotif
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.send_rounded, size: 18),
                    label: Text(
                      _isSendingNotif
                          ? 'Wysyłanie...'
                          : 'Wyślij powiadomienie',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Historia wysłanych powiadomień',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.refresh, size: 20),
                tooltip: 'Odśwież historię',
                onPressed: _loadAdminNotifications,
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_isLoadingNotifs)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_adminNotifications.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: Text(
                  'Nie wysłano jeszcze żadnych powiadomień.',
                  style: TextStyle(color: Colors.grey.shade600),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _adminNotifications.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (ctx, i) {
                final n = _adminNotifications[i];
                final id = n['id'] as String? ?? '';
                final target = n['targetEmail'] as String?;
                final title = n['title'] as String? ?? '';
                final message = n['message'] as String? ?? '';
                final type = n['type'] as String? ?? 'info';

                return Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1F261F) : Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark ? Colors.grey.shade800 : Colors.grey.shade300,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  title,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold, fontSize: 13),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: target == null
                                        ? Colors.blue.withOpacity(0.12)
                                        : Colors.purple.withOpacity(0.12),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    target == null
                                        ? 'Wszyscy'
                                        : 'Do: $target',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: target == null
                                          ? Colors.blue.shade700
                                          : Colors.purple.shade700,
                                    ),
                                  ),
                                ),
                                Text(
                                  '[$type]',
                                  style: TextStyle(
                                      fontSize: 10, color: Colors.grey.shade500),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              message,
                              style: TextStyle(
                                  fontSize: 12, color: Colors.grey.shade700),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline,
                            color: Colors.red, size: 20),
                        tooltip: 'Usuń powiadomienie',
                        onPressed: () async {
                          final ok = await provider.deleteAdminNotification(id);
                          if (ok && mounted) {
                            _loadAdminNotifications();
                            _loadStats();
                          }
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  // ==========================================
  // TAB 5: MODERACJA RECENZJI I KOMENTARZY
  // ==========================================
  Widget _buildModerationTab(
      BuildContext context, CzytellaProvider provider, bool isDark) {
    final q = _modSearch.trim().toLowerCase();
    final showReviews = _modFilterType == 0 || _modFilterType == 1;
    final showComments = _modFilterType == 0 || _modFilterType == 2;

    final filteredReviews = showReviews
        ? _modReviews.where((r) {
            if (q.isEmpty) return true;
            return (r['comment']?.toString().toLowerCase().contains(q) ??
                    false) ||
                (r['reviewerName']?.toString().toLowerCase().contains(q) ??
                    false) ||
                (r['sellerName']?.toString().toLowerCase().contains(q) ??
                    false);
          }).toList()
        : <Map<String, dynamic>>[];

    final filteredComments = showComments
        ? _modComments.where((c) {
            if (q.isEmpty) return true;
            return (c['comment']?.toString().toLowerCase().contains(q) ??
                    false) ||
                (c['userName']?.toString().toLowerCase().contains(q) ??
                    false) ||
                (c['bookTitle']?.toString().toLowerCase().contains(q) ?? false);
          }).toList()
        : <Map<String, dynamic>>[];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _modSearchController,
                  onChanged: (v) => setState(() => _modSearch = v),
                  decoration: const InputDecoration(
                    hintText: 'Szukaj po treści, autorze lub tytule książki...',
                    prefixIcon: Icon(Icons.search, size: 20),
                    isDense: true,
                    border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Odśwież',
                icon: const Icon(Icons.refresh),
                onPressed: _loadModerationItems,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: Text(
                    'Wszystko (${_modReviews.length + _modComments.length})'),
                selected: _modFilterType == 0,
                onSelected: (_) => setState(() => _modFilterType = 0),
              ),
              ChoiceChip(
                label: Text('Recenzje sprzedawców (${_modReviews.length})'),
                selected: _modFilterType == 1,
                onSelected: (_) => setState(() => _modFilterType = 1),
              ),
              ChoiceChip(
                label: Text('Komentarze o książkach (${_modComments.length})'),
                selected: _modFilterType == 2,
                onSelected: (_) => setState(() => _modFilterType = 2),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _isLoadingModeration
              ? const Center(child: CircularProgressIndicator())
              : (filteredReviews.isEmpty && filteredComments.isEmpty)
                  ? const Center(
                      child: Text('Brak recenzji ani komentarzy do wyświetlenia.'),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (filteredReviews.isNotEmpty) ...[
                          const Text(
                            'RECENZJE SPRZEDAWCÓW',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final r in filteredReviews) ...[
                            Container(
                              margin: const EdgeInsets.only(bottom: 8),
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
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2),
                                              color: Colors.amber.shade700,
                                              child: Text(
                                                '${r['rating'] ?? 5} ★',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w800,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                '${r['reviewerName'] ?? 'Czytelnik'} → ${r['sellerName'] ?? 'Sprzedawca'}',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          (r['comment']?.toString().isNotEmpty ==
                                                  true)
                                              ? r['comment'].toString()
                                              : '(Ocena bez komentarza)',
                                          style: const TextStyle(fontSize: 12.5),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Usuń recenzję',
                                    icon: const Icon(Icons.delete_outline,
                                        color: Colors.red),
                                    onPressed: () async {
                                      final messenger =
                                          ScaffoldMessenger.of(context);
                                      final ok = await ApiService
                                          .adminDeleteSellerReview(
                                              r['id'].toString());
                                      if (ok && mounted) {
                                        _loadModerationItems();
                                        messenger.showSnackBar(
                                          const SnackBar(
                                              content: Text(
                                                  'Recenzja została usunięta.')),
                                        );
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                        ],
                        if (filteredComments.isNotEmpty) ...[
                          const Text(
                            'KOMENTARZE W DYSKUSJACH O KSIĄŻKACH',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12,
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final c in filteredComments) ...[
                            Container(
                              margin: const EdgeInsets.only(bottom: 8),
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
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${c['userName'] ?? 'Czytelnik'} • „${c['bookTitle'] ?? 'Książka'}”',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          c['comment']?.toString() ?? '',
                                          style: const TextStyle(fontSize: 12.5),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Usuń komentarz',
                                    icon: const Icon(Icons.delete_outline,
                                        color: Colors.red),
                                    onPressed: () async {
                                      final messenger =
                                          ScaffoldMessenger.of(context);
                                      final ok = await ApiService
                                          .adminDeleteDiscussionComment(
                                              c['id'].toString());
                                      if (ok && mounted) {
                                        _loadModerationItems();
                                        messenger.showSnackBar(
                                          const SnackBar(
                                              content: Text(
                                                  'Komentarz został usunięty.')),
                                        );
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
        ),
      ],
    );
  }

  // ==========================================
  // TAB 6: ZGŁOSZENIA OSZUSTW I NIEPRAWIDŁOWOŚCI
  // ==========================================
  String _reportCategoryLabel(String cat) {
    switch (cat) {
      case 'fraud':
        return 'Oszustwo / wyłudzenie';
      case 'counterfeit':
        return 'Fałszywa / niezgodna książka';
      case 'spam':
        return 'Spam / reklama';
      case 'harassment':
        return 'Nękanie / obraźliwe treści';
      default:
        return 'Inna nieprawidłowość';
    }
  }

  String _reportStatusLabel(String status) {
    switch (status) {
      case 'pending':
        return 'Oczekujące';
      case 'reviewed':
        return 'W trakcie';
      case 'resolved':
        return 'Rozwiązane';
      case 'dismissed':
        return 'Odrzucone';
      default:
        return status;
    }
  }

  Color _reportStatusColor(String status) {
    switch (status) {
      case 'pending':
        return const Color(0xFFE4002B);
      case 'reviewed':
        return Colors.orange.shade700;
      case 'resolved':
        return Colors.green.shade700;
      case 'dismissed':
        return Colors.grey.shade600;
      default:
        return Colors.grey;
    }
  }

  Future<void> _showUpdateReportDialog(
    Map<String, dynamic> report,
    CzytellaProvider provider,
  ) async {
    String selectedStatus = report['status']?.toString() ?? 'pending';
    final noteController =
        TextEditingController(text: report['adminNote']?.toString() ?? '');

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocalState) => AlertDialog(
          title: const Text('Obsługa zgłoszenia'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: selectedStatus,
                decoration: const InputDecoration(
                  labelText: 'Status',
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  isDense: true,
                ),
                items: const [
                  DropdownMenuItem(value: 'pending', child: Text('Oczekujące')),
                  DropdownMenuItem(
                      value: 'reviewed', child: Text('W trakcie analizy')),
                  DropdownMenuItem(value: 'resolved', child: Text('Rozwiązane')),
                  DropdownMenuItem(value: 'dismissed', child: Text('Odrzucone')),
                ],
                onChanged: (v) {
                  if (v != null) setLocalState(() => selectedStatus = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteController,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Notatka moderatora',
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Anuluj'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Zapisz'),
            ),
          ],
        ),
      ),
    );

    if (saved == true && mounted) {
      final updated = await ApiService.updateAdminReportStatus(
        reportId: report['id'].toString(),
        status: selectedStatus,
        adminNote: noteController.text.trim(),
        resolvedBy: provider.currentUser?.email ?? '',
      );
      if (updated != null && mounted) {
        _loadReports();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Status zgłoszenia został zaktualizowany.')),
        );
      }
    }
    noteController.dispose();
  }

  Widget _buildReportsTab(
      BuildContext context, CzytellaProvider provider, bool isDark) {
    final filtered = _reports.where((r) {
      if (_reportStatusFilter == 'all') return true;
      return r['status'] == _reportStatusFilter;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: Text('Wszystkie (${_reports.length})'),
                      selected: _reportStatusFilter == 'all',
                      onSelected: (_) =>
                          setState(() => _reportStatusFilter = 'all'),
                    ),
                    ChoiceChip(
                      label: Text(
                          'Oczekujące (${_reports.where((r) => r['status'] == 'pending').length})'),
                      selected: _reportStatusFilter == 'pending',
                      onSelected: (_) =>
                          setState(() => _reportStatusFilter = 'pending'),
                    ),
                    ChoiceChip(
                      label: const Text('W trakcie'),
                      selected: _reportStatusFilter == 'reviewed',
                      onSelected: (_) =>
                          setState(() => _reportStatusFilter = 'reviewed'),
                    ),
                    ChoiceChip(
                      label: const Text('Rozwiązane'),
                      selected: _reportStatusFilter == 'resolved',
                      onSelected: (_) =>
                          setState(() => _reportStatusFilter = 'resolved'),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Odśwież zgłoszenia',
                icon: const Icon(Icons.refresh),
                onPressed: _loadReports,
              ),
            ],
          ),
        ),
        Expanded(
          child: _isLoadingReports
              ? const Center(child: CircularProgressIndicator())
              : filtered.isEmpty
                  ? const Center(
                      child: Text('Brak zgłoszeń w wybranej kategorii.'),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (ctx, i) {
                        final r = filtered[i];
                        final status = r['status']?.toString() ?? 'pending';
                        final category = r['category']?.toString() ?? 'fraud';
                        final targetType = r['targetType']?.toString() ?? '';
                        final targetId = r['targetId']?.toString() ?? '';
                        final reportedEmail =
                            r['reportedUserEmail']?.toString() ?? '';
                        final reportedName =
                            r['reportedUserName']?.toString() ?? '';

                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withOpacity(0.04)
                                : Colors.white,
                            border: Border.all(
                              color: status == 'pending'
                                  ? const Color(0xFFE4002B)
                                  : (isDark
                                      ? Colors.grey.shade800
                                      : Colors.grey.shade300),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    color: _reportStatusColor(status),
                                    child: Text(
                                      _reportStatusLabel(status).toUpperCase(),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 3),
                                    color: Colors.orange.withOpacity(0.15),
                                    child: Text(
                                      _reportCategoryLabel(category),
                                      style: TextStyle(
                                        color: Colors.orange.shade900,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    targetType.toUpperCase(),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                r['targetLabel']?.toString() ?? '',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                r['description']?.toString() ?? '',
                                style: const TextStyle(fontSize: 12.5),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Zgłosił: ${r['reporterName'] ?? 'Czytelnik'}'
                                '${reportedName.isNotEmpty ? ' • Dotyczy użytkownika: $reportedName' : ''}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                              if ((r['adminNote']?.toString() ?? '')
                                  .isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(8),
                                  color: Colors.blue.withOpacity(0.08),
                                  child: Text(
                                    'Notatka moderatora: ${r['adminNote']}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.edit_note, size: 16),
                                    label: const Text('Zmień status / Notatka'),
                                    onPressed: () =>
                                        _showUpdateReportDialog(r, provider),
                                  ),
                                  if (reportedEmail.isNotEmpty)
                                    OutlinedButton.icon(
                                      icon: const Icon(Icons.block,
                                          size: 16, color: Colors.red),
                                      label: const Text(
                                        'Zablokuj użytkownika',
                                        style: TextStyle(color: Colors.red),
                                      ),
                                      onPressed: () async {
                                        final messenger =
                                            ScaffoldMessenger.of(context);
                                        final ok = await provider
                                            .toggleBlockUser(reportedEmail);
                                        if (ok && mounted) {
                                          _loadUsers();
                                          messenger.showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                  'Przełączono blokadę dla $reportedEmail.'),
                                            ),
                                          );
                                        }
                                      },
                                    ),
                                  if (targetId.isNotEmpty &&
                                      (targetType == 'listing' ||
                                          targetType == 'comment'))
                                    OutlinedButton.icon(
                                      icon: const Icon(Icons.delete_outline,
                                          size: 16, color: Colors.red),
                                      label: const Text(
                                        'Usuń zgłoszoną treść',
                                        style: TextStyle(color: Colors.red),
                                      ),
                                      onPressed: () async {
                                        final messenger =
                                            ScaffoldMessenger.of(context);
                                        bool ok = false;
                                        if (targetType == 'listing') {
                                          ok = await provider
                                              .adminDeleteListing(targetId);
                                        } else if (targetType == 'comment') {
                                          ok = await ApiService
                                              .adminDeleteDiscussionComment(
                                                  targetId);
                                        }
                                        if (ok && mounted) {
                                          _loadModerationItems();
                                          messenger.showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                  'Zgłoszona treść została usunięta.'),
                                            ),
                                          );
                                        }
                                      },
                                    ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
