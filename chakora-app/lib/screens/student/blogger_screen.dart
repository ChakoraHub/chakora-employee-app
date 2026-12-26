// ============================================================
//  ChakoraHub — blogger_service.dart  (Fixed)
//
//  API Endpoints consumed (blogger-service on EC2):
//    GET  /blogger/posts            — list posts + archive meta
//    GET  /blogger/post/<id>        — full post content
//    POST /blogger/like/<id>        — like a post
//    GET  /blogger/subscriber_count — subscriber count
//    POST /blogger/subscribe        — subscribe (email + phone)
//    POST /nrm_logins               — employee login
//    GET  /check_session            — session check
//
//  FIX SUMMARY
//  ───────────────────────────────────────────────────────────
//  1. Removed `import 'constants.dart'` — file did not exist.
//  2. Replaced `AppConfig.bloggerService` with inline const URL.
//  3. Added missing colours:  secondary, dark, gray800, success.
//  4. Removed stale `void main()` / `ChakoraHubApp` — main.dart
//     owns the app root; this file exports `BloggerService` only.
//  5. Fixed `BloggerApiService._fetchPosts()` — it called
//     `setState`, `_posts`, `_archive`, `Post` which don't exist
//     in that class.  Method removed (logic lives in the State).
//  6. Replaced `Width.percentage(100)` with `Width(100, Unit.percent)`
//     (flutter_html v3 API).
//  7. `BloggerService` is the public widget exported for main.dart.
// ============================================================

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_html/flutter_html.dart';
import '../../config/app_config.dart' as cfg;

class AppConfig {
  // Blogger-service base URL (live EC2 blogger-service on port 7500)
  static const String bloggerBaseUrl = cfg.AppConfig.bloggerservice;

  // ── Brand colours (aligned with ChakoraHub Website & Employee Portal) ─────
  static const Color primary     = Color(0xFF0078D7);
  static const Color primaryDark = Color(0xFF005A9E);
  static const Color secondary   = Color(0xFF667EEA);   // FIX #3 — was missing
  static const Color success     = Color(0xFF10B981);   // FIX #3 — was missing
  static const Color dark        = Color(0xFF111827);   // FIX #3 — was missing
  static const Color gray50      = Color(0xFFF9FAFB);
  static const Color gray200     = Color(0xFFE5E7EB);
  static const Color gray600     = Color(0xFF4B5563);
  static const Color gray800     = Color(0xFF1F2937);   // FIX #3 — was missing
  static const Color gray900     = Color(0xFF111827);
}

// ══════════════════════════════════════════════════════════════
//  DATA MODEL
// ══════════════════════════════════════════════════════════════

class BlogPost {
  final int    id;
  final String title;
  final String summary;
  final String author;
  final String date;
  final List<String> tags;
  final bool   locked;
  int          likeCount;
  String?      content;
  bool         contentLoaded;
  final int    year;
  final String month;

  BlogPost({
    required this.id,
    required this.title,
    required this.summary,
    required this.author,
    required this.date,
    required this.tags,
    required this.locked,
    required this.likeCount,
    required this.year,
    required this.month,
    this.content,
    this.contentLoaded = false,
  });

  factory BlogPost.fromJson(Map<String, dynamic> j) => BlogPost(
        id:            j['id']         as int,
        title:         j['title']      as String? ?? '',
        summary:       j['summary']    as String? ?? '',
        author:        j['author']     as String? ?? '',
        date:          j['date']       as String? ?? '',
        tags:          List<String>.from(j['tags'] ?? []),
        locked:        j['locked']     == true,
        likeCount:     j['like_count'] as int?    ?? 0,
        year:          j['year']       as int?    ?? 0,
        month:         j['month']      as String? ?? '',
        content:       j['content']    as String?,
        contentLoaded: j['content']    != null,
      );
}

// ══════════════════════════════════════════════════════════════
//  API SERVICE
//  Calls blogger-service on EC2 directly (no Flask proxy needed).
// ══════════════════════════════════════════════════════════════

class BloggerApiService {
  // Singleton
  static final BloggerApiService _instance = BloggerApiService._();
  factory BloggerApiService() => _instance;
  BloggerApiService._();

  String? _sessionCookie;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (_sessionCookie != null) 'Cookie': _sessionCookie!,
      };

  void _captureSetCookie(http.Response response) {
    final sc = response.headers['set-cookie'];
    if (sc != null) _sessionCookie = sc;
  }

  // GET /blogger/posts
  Future<List<BlogPost>> fetchPosts() async {
    final uri      = Uri.parse('${AppConfig.bloggerBaseUrl}/blogger/posts');
    final response = await http.get(uri, headers: _headers)
        .timeout(const Duration(seconds: 10));
    _captureSetCookie(response);
    if (response.statusCode != 200) throw Exception('Failed to load posts');
    final data     = jsonDecode(response.body) as Map<String, dynamic>;
    final List raw = data['posts'] ?? [];
    return raw.map((j) => BlogPost.fromJson(j as Map<String, dynamic>)).toList();
  }

  // GET /blogger/post/<id>
  Future<BlogPost> fetchPostContent(int postId) async {
    final uri      = Uri.parse('${AppConfig.bloggerBaseUrl}/blogger/post/$postId');
    final response = await http.get(uri, headers: _headers)
        .timeout(const Duration(seconds: 10));
    _captureSetCookie(response);
    if (response.statusCode != 200) throw Exception('Failed to load post $postId');
    final data     = jsonDecode(response.body) as Map<String, dynamic>;
    if (data['success'] != true) throw Exception('API error: ${data['message']}');
    return BlogPost.fromJson(data['post'] as Map<String, dynamic>);
  }

  // POST /blogger/like/<id>
  Future<int> likePost(int postId) async {
    final uri      = Uri.parse('${AppConfig.bloggerBaseUrl}/blogger/like/$postId');
    final response = await http.post(uri, headers: _headers)
        .timeout(const Duration(seconds: 10));
    _captureSetCookie(response);
    if (response.statusCode != 200) throw Exception('Like failed');
    final data     = jsonDecode(response.body) as Map<String, dynamic>;
    return data['like_count'] as int? ?? 0;
  }

  // GET /blogger/subscriber_count
  Future<int> fetchSubscriberCount() async {
    final uri      = Uri.parse('${AppConfig.bloggerBaseUrl}/blogger/subscriber_count');
    final response = await http.get(uri, headers: _headers)
        .timeout(const Duration(seconds: 10));
    _captureSetCookie(response);
    if (response.statusCode != 200) return 0;
    final data     = jsonDecode(response.body) as Map<String, dynamic>;
    return data['count'] as int? ?? 0;
  }

  // POST /blogger/subscribe
  Future<Map<String, dynamic>> subscribe(String email, String phone) async {
    final uri      = Uri.parse('${AppConfig.bloggerBaseUrl}/blogger/subscribe');
    final response = await http.post(
      uri,
      headers: _headers,
      body:    jsonEncode({'email': email, 'phone': phone}),
    ).timeout(const Duration(seconds: 10));
    _captureSetCookie(response);
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  // POST /nrm_logins  (employee login — hits home-service)
  Future<bool> login(String username, String password) async {
    final uri      = Uri.parse('${AppConfig.bloggerBaseUrl}/nrm_logins');
    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body:    'username=${Uri.encodeComponent(username)}'
               '&password=${Uri.encodeComponent(password)}'
               '&login_type=employee',
    ).timeout(const Duration(seconds: 10));
    _captureSetCookie(response);
    return response.statusCode == 200;
  }

  // GET /check_session
  Future<bool> checkSession() async {
    try {
      final uri      = Uri.parse('${AppConfig.bloggerBaseUrl}/check_session');
      final response = await http.get(uri, headers: _headers)
          .timeout(const Duration(seconds: 5));
      _captureSetCookie(response);
      if (response.statusCode != 200) return false;
      final data     = jsonDecode(response.body) as Map<String, dynamic>;
      return data['logged_in'] == true && data['login_type'] == 'employee';
    } catch (_) {
      return false;
    }
  }
}

// ══════════════════════════════════════════════════════════════
//  LOCAL PREFERENCES HELPER
// ══════════════════════════════════════════════════════════════

class BlogPrefs {
  static Future<bool> isLiked(int postId) async {
    final p = await SharedPreferences.getInstance();
    return p.getBool('liked_$postId') ?? false;
  }

  static Future<void> setLiked(int postId) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('liked_$postId', true);
  }
}

// ══════════════════════════════════════════════════════════════
//  PUBLIC ENTRY WIDGET
//  Import this in main.dart:
//    import 'screens/blogger_service.dart';
//  Route in main.dart:
//    AppRoutes.blogger: (_) => const BloggerService(),
// ══════════════════════════════════════════════════════════════

class BloggerService extends StatefulWidget {
  const BloggerService({super.key});

  @override
  State<BloggerService> createState() => _BloggerServiceState();
}

class _BloggerServiceState extends State<BloggerService> {
  final _api = BloggerApiService();

  List<BlogPost> _allPosts      = [];
  List<BlogPost> _filteredPosts = [];
  bool           _isLoggedIn    = false;
  bool           _loading       = true;
  String?        _errorMessage;

  int?    _filterYear;
  String? _filterMonth;

  // { year: { month: count } }
  Map<int, Map<String, int>> _archive = {};

  @override
  void initState() {
    super.initState();
    _initScreen();
  }

  Future<void> _initScreen() async {
    _isLoggedIn = await _api.checkSession();
    await _loadPosts();
  }

  Future<void> _loadPosts() async {
    setState(() { _loading = true; _errorMessage = null; });
    try {
      final posts = await _api.fetchPosts();
      _buildArchive(posts);
      setState(() {
        _allPosts      = posts;
        _filteredPosts = posts;
        _loading       = false;
      });
    } catch (e) {
      setState(() { _loading = false; _errorMessage = e.toString(); });
    }
  }

  void _buildArchive(List<BlogPost> posts) {
    final Map<int, Map<String, int>> archive = {};
    for (final p in posts) {
      archive.putIfAbsent(p.year, () => {});
      archive[p.year]![p.month] = (archive[p.year]![p.month] ?? 0) + 1;
    }
    _archive = archive;
  }

  void _applyFilter(int? year, String? month) {
    setState(() {
      _filterYear  = year;
      _filterMonth = month;
      _filteredPosts = (year == null || month == null)
          ? _allPosts
          : _allPosts.where((p) => p.year == year && p.month == month).toList();
    });
  }

  void _onLoginSuccess() => setState(() => _isLoggedIn = true);

  // ── Build ────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppConfig.gray50,
      body: RefreshIndicator(
        onRefresh: _loadPosts,
        color: AppConfig.primary,
        child: CustomScrollView(slivers: [
          _buildHeroAppBar(),
          if (_loading)
            const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()))
          else if (_errorMessage != null)
            SliverFillRemaining(child: _buildError())
          else ...[
            SliverToBoxAdapter(child: _buildArchiveFilter()),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              sliver: _filteredPosts.isEmpty
                  ? const SliverFillRemaining(child: _EmptyState())
                  : SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (ctx, i) => _BlogPostCard(
                          post: _filteredPosts[i],
                          isLoggedIn: _isLoggedIn,
                          onLoginRequired: () => _showLoginModal(context),
                          api: _api,
                        ),
                        childCount: _filteredPosts.length,
                      ),
                    ),
            ),
            SliverToBoxAdapter(child: _SubscriptionCard(api: _api)),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ]),
      ),
    );
  }

  // ── Hero App Bar ─────────────────────────────────────────────

  SliverAppBar _buildHeroAppBar() {
    return SliverAppBar(
      expandedHeight: 220,
      pinned: true,
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppConfig.primary, AppConfig.secondary],  // FIX #3
            ),
          ),
          child: SafeArea(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 20),
                const Text(
                  'ChakoraHub Blog',
                  style: TextStyle(
                    fontFamily: 'Georgia',
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Insights · Teachings · Technical Articles',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.white.withOpacity(0.9),
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _HeroStat(value: '${_allPosts.length}', label: 'Articles'),
                    const SizedBox(width: 40),
                    _HeroStat(
                        value: _isLoggedIn ? 'Member' : 'Guest',
                        label: 'Access'),
                  ],
                ),
              ],
            ),
          ),
        ),
        title: const Text('ChakoraHub Blog', style: TextStyle(fontSize: 16)),
        collapseMode: CollapseMode.parallax,
      ),
      actions: [
        if (!_isLoggedIn)
          IconButton(
            icon: const Icon(Icons.login, color: Colors.white),
            tooltip: 'Employee Login',
            onPressed: () => _showLoginModal(context),
          )
        else
          const Padding(
            padding: EdgeInsets.only(right: 12),
            child: Icon(Icons.verified_user, color: Colors.white),
          ),
      ],
    );
  }

  // ── Archive Filter ───────────────────────────────────────────

  Widget _buildArchiveFilter() {
    if (_archive.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppConfig.gray200),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8)],
      ),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        leading: const Icon(Icons.calendar_month_outlined, color: AppConfig.primary),
        title: const Text('Browse by Month',
            style: TextStyle(fontWeight: FontWeight.w600, color: AppConfig.dark)), // FIX #3
        trailing: _filterYear != null
            ? GestureDetector(
                onTap: () => _applyFilter(null, null),
                child: Chip(
                  label: const Text('Clear', style: TextStyle(fontSize: 11)),
                  deleteIcon: const Icon(Icons.close, size: 14),
                  onDeleted: () => _applyFilter(null, null),
                  backgroundColor: AppConfig.primary.withOpacity(0.1),
                  labelStyle: const TextStyle(color: AppConfig.primary),
                ),
              )
            : const Icon(Icons.expand_more, color: AppConfig.primary),
        children: _archive.entries.map((yearEntry) {
          final year = yearEntry.key;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                child: Text('$year',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppConfig.primary,
                        fontSize: 13)),
              ),
              ...yearEntry.value.entries.map((monthEntry) {
                final isActive =
                    _filterYear == year && _filterMonth == monthEntry.key;
                return ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 32),
                  leading: Icon(Icons.circle, size: 8,
                      color: isActive ? AppConfig.primary : AppConfig.gray200),
                  title: Text(
                    '${monthEntry.key} (${monthEntry.value})',
                    style: TextStyle(
                        fontSize: 13,
                        color: isActive ? AppConfig.primary : AppConfig.gray600,
                        fontWeight: isActive ? FontWeight.w600 : FontWeight.normal),
                  ),
                  tileColor: isActive ? AppConfig.primary.withOpacity(0.07) : null,
                  onTap: () => _applyFilter(year, monthEntry.key),
                );
              }),
            ],
          );
        }).toList(),
      ),
    );
  }

  // ── Error Widget ─────────────────────────────────────────────

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.wifi_off_rounded, size: 64, color: AppConfig.gray200),
          const SizedBox(height: 16),
          const Text('Could not load posts',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
          const SizedBox(height: 8),
          Text(_errorMessage ?? '',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppConfig.gray600, fontSize: 13)),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: _loadPosts,
            icon: const Icon(Icons.refresh),
            label: const Text('Try Again'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppConfig.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ]),
      ),
    );
  }

  // ── Login Modal ──────────────────────────────────────────────

  void _showLoginModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _LoginBottomSheet(api: _api, onSuccess: _onLoginSuccess),
    );
  }
}

// ══════════════════════════════════════════════════════════════
//  BLOG POST CARD
// ══════════════════════════════════════════════════════════════

class _BlogPostCard extends StatefulWidget {
  final BlogPost         post;
  final bool             isLoggedIn;
  final VoidCallback     onLoginRequired;
  final BloggerApiService api;

  const _BlogPostCard({
    required this.post,
    required this.isLoggedIn,
    required this.onLoginRequired,
    required this.api,
  });

  @override
  State<_BlogPostCard> createState() => _BlogPostCardState();
}

class _BlogPostCardState extends State<_BlogPostCard> {
  bool _expanded       = false;
  bool _loadingContent = false;
  bool _liked          = false;
  bool _liking         = false;

  @override
  void initState() {
    super.initState();
    _checkLikeStatus();
  }

  Future<void> _checkLikeStatus() async {
    final liked = await BlogPrefs.isLiked(widget.post.id);
    if (mounted) setState(() => _liked = liked);
  }

  Future<void> _toggleExpand() async {
    if (widget.post.locked && !widget.isLoggedIn) {
      widget.onLoginRequired();
      return;
    }
    if (!_expanded && !widget.post.contentLoaded) {
      setState(() => _loadingContent = true);
      try {
        final full = await widget.api.fetchPostContent(widget.post.id);
        widget.post
          ..content       = full.content
          ..contentLoaded = true
          ..likeCount     = full.likeCount;
      } catch (_) {
        widget.post.content       = '<p>Could not load article. Please try again.</p>';
        widget.post.contentLoaded = true;
      } finally {
        if (mounted) setState(() => _loadingContent = false);
      }
    }
    setState(() => _expanded = !_expanded);
  }

  Future<void> _handleLike() async {
    if (_liked || _liking) return;
    setState(() => _liking = true);
    try {
      final newCount = await widget.api.likePost(widget.post.id);
      await BlogPrefs.setLiked(widget.post.id);
      setState(() { widget.post.likeCount = newCount; _liked = true; });
    } catch (_) {}
    setState(() => _liking = false);
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppConfig.gray200),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 12, offset: const Offset(0, 4))
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _buildHeader(post),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
          child: Text(post.summary,
              style: const TextStyle(color: AppConfig.gray800, height: 1.7, fontSize: 14)), // FIX #3
        ),
        if (_loadingContent)
          const Padding(
            padding: EdgeInsets.all(20),
            child: Center(child: CircularProgressIndicator(color: AppConfig.primary)),
          )
        else if (_expanded && post.contentLoaded && post.content != null)
          _buildContent(post.content!),
        _buildActions(post),
        _buildFooterButton(post),
      ]),
    );
  }

  Widget _buildHeader(BlogPost post) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
      decoration: const BoxDecoration(
        color: AppConfig.gray50,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: GestureDetector(
              onTap: _toggleExpand,
              child: Text(post.title,
                  style: const TextStyle(
                    fontFamily: 'Georgia',
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: AppConfig.dark,    // FIX #3
                    height: 1.3,
                  )),
            ),
          ),
          const SizedBox(width: 10),
          _AccessBadge(locked: post.locked),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 16, runSpacing: 6, children: [
          _MetaChip(icon: Icons.calendar_today_outlined, label: post.date),
          _MetaChip(icon: Icons.person_outline,          label: post.author),
        ]),
        if (post.tags.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8, runSpacing: 6,
            children: post.tags.map((t) => _TagChip(label: t)).toList(),
          ),
        ],
      ]),
    );
  }

  Widget _buildContent(String html) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppConfig.gray200))),
      child: Html(
        data: html,
        style: {
          'body': Style(
            fontFamily: 'Inter',
            fontSize: FontSize(14),
            color: AppConfig.gray800,          // FIX #3
            lineHeight: const LineHeight(1.8),
          ),
          'h4': Style(
            fontFamily: 'Georgia',
            fontWeight: FontWeight.w700,
            fontSize: FontSize(17),
            color: AppConfig.dark,             // FIX #3
          ),
          'p':   Style(margin: Margins.only(bottom: 12)),
          // FIX #6 — Width.percentage removed; use Width(100, Unit.percent)
          'img': Style(width: Width(100, Unit.percent), display: Display.block),
        },
      ),
    );
  }

  Widget _buildActions(BlogPost post) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppConfig.gray200)),
        color: AppConfig.gray50,
      ),
      child: Row(children: [
        // Like button
        GestureDetector(
          onTap: _handleLike,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(
              color: _liked ? const Color(0xFFFF6B6B) : Colors.white,
              borderRadius: BorderRadius.circular(50),
              border: Border.all(
                color: _liked ? const Color(0xFFFF6B6B) : AppConfig.gray200,
                width: 2,
              ),
              boxShadow: _liked
                  ? [BoxShadow(
                      color: const Color(0xFFFF6B6B).withOpacity(0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 4))]
                  : [],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(_liked ? '❤️' : '🤍', style: const TextStyle(fontSize: 18)),
              const SizedBox(width: 8),
              Text(
                '${post.likeCount}',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: _liked ? Colors.white : AppConfig.gray800,  // FIX #3
                ),
              ),
            ]),
          ),
        ),
        const Spacer(),
        Row(children: [
          Icon(Icons.remove_red_eye_outlined, size: 15, color: AppConfig.gray600),
          const SizedBox(width: 4),
          Text('${post.likeCount * 7 + 42} views',
              style: const TextStyle(fontSize: 12, color: AppConfig.gray600)),
        ]),
      ]),
    );
  }

  Widget _buildFooterButton(BlogPost post) {
    final bool requiresLogin = post.locked && !widget.isLoggedIn;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: requiresLogin ? widget.onLoginRequired : _toggleExpand,
          icon: Icon(
            requiresLogin
                ? Icons.lock_outline
                : (_expanded ? Icons.expand_less : Icons.menu_book_outlined),
            size: 18,
          ),
          label: Text(requiresLogin
              ? 'Login to Read Full Article'
              : (_expanded ? 'Show Less' : 'Read Full Article')),
          style: ElevatedButton.styleFrom(
            backgroundColor:
                requiresLogin ? const Color(0xFFEF4444) : AppConfig.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════
//  SUBSCRIPTION CARD
// ══════════════════════════════════════════════════════════════

class _SubscriptionCard extends StatefulWidget {
  final BloggerApiService api;
  const _SubscriptionCard({required this.api});

  @override
  State<_SubscriptionCard> createState() => _SubscriptionCardState();
}

class _SubscriptionCardState extends State<_SubscriptionCard> {
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  bool _loading         = false;
  int  _subscriberCount = 0;

  @override
  void initState() { super.initState(); _loadCount(); }

  Future<void> _loadCount() async {
    final count = await widget.api.fetchSubscriberCount();
    if (mounted) setState(() => _subscriberCount = count);
  }

  Future<void> _subscribe() async {
    final email = _emailCtrl.text.trim();
    final phone = _phoneCtrl.text.trim();
    if (!email.contains('@')) { _snack('Please enter a valid email address'); return; }
    if (phone.length < 8)    { _snack('Please enter a valid phone number');  return; }

    setState(() => _loading = true);
    try {
      final result = await widget.api.subscribe(email, phone);
      if (result['success'] == true) {
        _snack('✅ Subscribed! You\'ll receive notifications for new posts.');
        _emailCtrl.clear();
        _phoneCtrl.clear();
        _loadCount();
      } else {
        _snack(result['message'] ?? 'Subscription failed. Please try again.');
      }
    } catch (_) {
      _snack('Network error. Please try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppConfig.primary, AppConfig.secondary],   // FIX #3
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppConfig.primary.withOpacity(0.35),
            blurRadius: 20, offset: const Offset(0, 8),
          )
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('📬 Stay Updated',
            style: TextStyle(
                fontFamily: 'Georgia', fontSize: 20,
                fontWeight: FontWeight.w700, color: Colors.white)),
        const SizedBox(height: 8),
        Text('Subscribe to get notified when new articles are published.',
            style: TextStyle(color: Colors.white.withOpacity(0.95), fontSize: 13)),
        const SizedBox(height: 16),
        _subField(_emailCtrl, 'Email address', Icons.email_outlined, TextInputType.emailAddress),
        const SizedBox(height: 10),
        _subField(_phoneCtrl, 'Phone number',  Icons.phone_outlined,  TextInputType.phone),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _loading ? null : _subscribe,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppConfig.primary,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            child: _loading
                ? const SizedBox(width: 20, height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AppConfig.primary))
                : const Text('Subscribe Now'),
          ),
        ),
        if (_subscriberCount > 0) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(children: [
              Text('$_subscriberCount',
                  style: const TextStyle(
                      fontSize: 28, fontWeight: FontWeight.w700, color: Colors.white),
                  textAlign: TextAlign.center),
              const SizedBox(height: 4),
              Text('ACTIVE SUBSCRIBERS',
                  style: TextStyle(
                      fontSize: 11, color: Colors.white.withOpacity(0.9), letterSpacing: 0.8),
                  textAlign: TextAlign.center),
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _subField(TextEditingController ctrl, String hint,
      IconData icon, TextInputType keyboardType) {
    return TextField(
      controller: ctrl,
      keyboardType: keyboardType,
      style: const TextStyle(fontSize: 14),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon, size: 18, color: AppConfig.gray600),
        filled: true,
        fillColor: Colors.white.withOpacity(0.95),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════
//  LOGIN BOTTOM SHEET
// ══════════════════════════════════════════════════════════════

class _LoginBottomSheet extends StatefulWidget {
  final BloggerApiService api;
  final VoidCallback      onSuccess;
  const _LoginBottomSheet({required this.api, required this.onSuccess});

  @override
  State<_LoginBottomSheet> createState() => _LoginBottomSheetState();
}

class _LoginBottomSheetState extends State<_LoginBottomSheet> {
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _loading = false;
  bool _obscure = true;

  Future<void> _login() async {
    if (_userCtrl.text.isEmpty || _passCtrl.text.isEmpty) {
      _snack('Please enter both username and password');
      return;
    }
    setState(() => _loading = true);
    try {
      final ok = await widget.api.login(_userCtrl.text, _passCtrl.text);
      if (ok) {
        widget.onSuccess();
        if (mounted) Navigator.of(context).pop();
        _snack('✅ Login successful! You now have access to exclusive content.');
      } else {
        _snack('❌ Invalid credentials. Please try again.');
      }
    } catch (_) {
      _snack('❌ Login failed. Please try again.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        left: 24, right: 24, top: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 40, height: 4,
            decoration: BoxDecoration(
                color: AppConfig.gray200, borderRadius: BorderRadius.circular(2))),
        const SizedBox(height: 20),
        const Icon(Icons.lock_person_outlined, size: 44, color: AppConfig.primary),
        const SizedBox(height: 12),
        const Text('Employee Login',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppConfig.dark)), // FIX #3
        const SizedBox(height: 6),
        const Text('Sign in to access members-only articles',
            style: TextStyle(color: AppConfig.gray600, fontSize: 13)),
        const SizedBox(height: 24),
        TextField(controller: _userCtrl, decoration: _inputDecor('Username', Icons.person_outline)),
        const SizedBox(height: 12),
        TextField(
          controller: _passCtrl,
          obscureText: _obscure,
          decoration: _inputDecor('Password', Icons.lock_outline).copyWith(
            suffixIcon: IconButton(
              icon: Icon(
                _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                color: AppConfig.gray600,
              ),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _loading ? null : _login,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppConfig.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
            ),
            child: _loading
                ? const SizedBox(width: 20, height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Text('Login'),
          ),
        ),
      ]),
    );
  }

  InputDecoration _inputDecor(String hint, IconData icon) => InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon, size: 20, color: AppConfig.gray600),
        filled: true,
        fillColor: AppConfig.gray50,
        border:        OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppConfig.gray200)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppConfig.gray200)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppConfig.primary, width: 2)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      );
}

// ══════════════════════════════════════════════════════════════
//  SMALL REUSABLE WIDGETS
// ══════════════════════════════════════════════════════════════

class _HeroStat extends StatelessWidget {
  final String value, label;
  const _HeroStat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Text(value,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white)),
      const SizedBox(height: 2),
      Text(label.toUpperCase(),
          style: TextStyle(
              fontSize: 10, color: Colors.white.withOpacity(0.85), letterSpacing: 0.8)),
    ]);
  }
}

class _AccessBadge extends StatelessWidget {
  final bool locked;
  const _AccessBadge({required this.locked});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: locked
              ? [const Color(0xFFEF4444), const Color(0xFFDC2626)]
              : [AppConfig.success, const Color(0xFF059669)],  // FIX #3
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(locked ? Icons.lock_outline : Icons.lock_open_outlined,
            color: Colors.white, size: 12),
        const SizedBox(width: 4),
        Text(locked ? 'Members Only' : 'Public',
            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final IconData icon;
  final String   label;
  const _MetaChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 13, color: AppConfig.primary),
      const SizedBox(width: 4),
      Text(label, style: const TextStyle(fontSize: 12, color: AppConfig.gray600)),
    ]);
  }
}

class _TagChip extends StatelessWidget {
  final String label;
  const _TagChip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppConfig.primary.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppConfig.primary.withOpacity(0.2)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.tag, size: 10, color: AppConfig.primary),
        const SizedBox(width: 3),
        Text(label,
            style: const TextStyle(
                fontSize: 11, color: AppConfig.primary, fontWeight: FontWeight.w500)),
      ]),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(48),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.article_outlined, size: 72, color: AppConfig.gray200),
          const SizedBox(height: 16),
          const Text('No posts found',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          const Text('Try a different month or clear the filter.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppConfig.gray600, fontSize: 13)),
        ]),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════
//  pubspec.yaml dependencies required:
//
//  dependencies:
//    flutter:
//      sdk: flutter
//    http: ^1.2.1
//    shared_preferences: ^2.2.3
//    flutter_html: ^3.0.0-beta.2
// ══════════════════════════════════════════════════════════════
