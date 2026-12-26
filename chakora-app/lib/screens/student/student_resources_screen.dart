// ============================================================
//  ChakoraHub Flutter Mobile App
//  Single-file implementation — all 7 services in tabbed grid
//  Base URL: http://13.62.242.164:5001  (home/student service)
//  Student Service: http://13.62.242.164:8001
//  Backend microservices handle all DB / Snowflake logic.
// ============================================================

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../../config/app_config.dart';

// ─────────────────────────────────────────────────────────────
//  UPDATED APP CONFIG (Using your EC2 Ports)
// ─────────────────────────────────────────────────────────────
class ResourceApiConfig {
  // Uses home-service (Port 5001) and student-service (Port 8001)
  static final String homeServiceUrl  = AppConfig.homeservice; 
  static final String studentService  = AppConfig.studentservice;

  // Endpoint paths matching your FastAPI routes
  static final String offersEndpoint        = '$studentService/api/student/dashboard-resources';
  static final String enquiryEndpoint       = '$homeServiceUrl/home/enquiry';
  static final String calendarEndpoint      = '$homeServiceUrl/calendar';
  static final String loginEndpoint         = '$homeServiceUrl/home/login';
  
  static final String practiceTestEndpoint  = '$studentService/api/student/practice-tests';
  static final String interviewEndpoint     = '$studentService/api/student/course-resources';
  static final String codeEndpoint          = '$studentService/api/student/course-resources';
  static final String pptEndpoint           = '$studentService/api/student/course-resources';
  static final String coursesEndpoint       = '$studentService/api/student/dashboard-resources';
}

// ─────────────────────────────────────────────────────────────
//  THEME
// ─────────────────────────────────────────────────────────────
class AppTheme {
  static const Color primary       = Color(0xFF0078D7);   // ChakoraHub website blue
  static const Color primaryLight  = Color(0xFF667EEA);
  static const Color accent        = Color(0xFF6C5CE7);   // ChakoraHub accent purple
  static const Color surface       = Color(0xFFF5F6FA);
  static const Color cardBg        = Colors.white;
  static const Color textPrimary   = Color(0xFF1C1F35);
  static const Color textSecondary = Color(0xFF6B7280);
  static const Color success       = Color(0xFF00897B);
  static const Color error         = Color(0xFFD32F2F);

  static ThemeData get theme => ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: primary,
      primary: primary,
      secondary: accent,
      surface: surface,
    ),
    fontFamily: 'Roboto',
    appBarTheme: const AppBarTheme(
      backgroundColor: primary,
      foregroundColor: Colors.white,
      elevation: 0,
      centerTitle: true,
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 24),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: primary, width: 2),
      ),
    ),
  );
}

// ─────────────────────────────────────────────────────────────
//  SESSION / AUTH STATE  (simple in-memory)
// ─────────────────────────────────────────────────────────────
class AuthState {
  static String? userId;
  static String? userEmail;
  static String? userType;   // "student" | "admin"
  static String? token;

  static bool get isLoggedIn => userId != null;

  static void logout() {
    userId    = null;
    userEmail = null;
    userType  = null;
    token     = null;
  }
}

// ─────────────────────────────────────────────────────────────
//  HTTP HELPER
// ─────────────────────────────────────────────────────────────
class ApiClient {
  static Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
    if (AuthState.token != null) 'Authorization': 'Bearer ${AuthState.token}',
  };

  static Future<Map<String, dynamic>> get(String url,
      {Map<String, String>? params}) async {
    try {
      final uri = Uri.parse(url).replace(queryParameters: params);
      final res = await http.get(uri, headers: _headers)
          .timeout(const Duration(seconds: 15));
      return _parse(res);
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> post(String url,
      Map<String, dynamic> body) async {
    try {
      final res = await http
          .post(Uri.parse(url),
              headers: _headers, body: jsonEncode(body))
          .timeout(const Duration(seconds: 15));
      return _parse(res);
    } catch (e) {
      return {'success': false, 'message': e.toString()};
    }
  }

  static Map<String, dynamic> _parse(http.Response res) {
    try {
      final data = jsonDecode(res.body);
      if (data is Map<String, dynamic>) return data;
      return {'success': res.statusCode < 400, 'data': data};
    } catch (_) {
      return {
        'success': res.statusCode < 400,
        'message': res.body.length > 200
            ? res.body.substring(0, 200)
            : res.body,
      };
    }
  }
}

class StudentResourcesEntry extends StatelessWidget {
  const StudentResourcesEntry({super.key});

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.theme,
      child: const HomeScreen(),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  SPLASH SCREEN
// ─────────────────────────────────────────────────────────────
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _fade;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));
    _fade  = CurvedAnimation(parent: _ctrl, curve: Curves.easeIn);
    _scale = Tween<double>(begin: 0.7, end: 1.0)
        .animate(CurvedAnimation(parent: _ctrl, curve: Curves.elasticOut));
    _ctrl.forward();
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => const LoginScreen()));
      }
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppTheme.primary, AppTheme.primaryLight, Color(0xFF5C6BC0)],
          ),
        ),
        child: Center(
          child: FadeTransition(
            opacity: _fade,
            child: ScaleTransition(
              scale: _scale,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 100, height: 100,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.3),
                          blurRadius: 20, offset: const Offset(0, 8)),
                      ],
                    ),
                    child: const Center(
                      child: Text('CH',
                        style: TextStyle(
                          fontSize: 42, fontWeight: FontWeight.w900,
                          color: AppTheme.primary)),
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text('ChakoraHub',
                    style: TextStyle(
                      fontSize: 32, fontWeight: FontWeight.w700,
                      color: Colors.white, letterSpacing: 1.2)),
                  const SizedBox(height: 8),
                  Text('Empowering Education & Career Growth',
                    style: TextStyle(
                      fontSize: 14, color: Colors.white.withOpacity(0.85))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  LOGIN SCREEN
// ─────────────────────────────────────────────────────────────
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey   = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passCtrl  = TextEditingController();
  bool _loading    = false;
  bool _obscure    = true;
  String? _error;

  Future<void> _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _loading = true; _error = null; });

    final res = await ApiClient.post(ResourceApiConfig.loginEndpoint, {
      'username'   : _emailCtrl.text.trim(),
      'password'   : _passCtrl.text.trim(),
      'login_type' : 'user',
    });

    setState(() => _loading = false);

    if (res['success'] == true) {
      final user = res['user'] as Map<String, dynamic>? ?? {};
      AuthState.userId    = user['id']?.toString();
      AuthState.userEmail = user['email'] ?? _emailCtrl.text.trim();
      AuthState.userType  = user['usertype'] ?? 'student';
      if (mounted) {
        Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => const HomeScreen()));
      }
    } else {
      setState(() => _error = res['message'] ?? 'Login failed. Please try again.');
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.center,
            colors: [AppTheme.primary, Color(0xFF3949AB)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // ── Header
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Column(children: [
                  Text('ChakoraHub',
                    style: TextStyle(
                      fontSize: 28, fontWeight: FontWeight.w800,
                      color: Colors.white, letterSpacing: 1)),
                  SizedBox(height: 4),
                  Text('Sign in to continue',
                    style: TextStyle(color: Colors.white70, fontSize: 14)),
                ]),
              ),
              // ── Card
              Expanded(
                child: Container(
                  decoration: const BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(32),
                      topRight: Radius.circular(32)),
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(28),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 12),
                          const Text('Welcome Back',
                            style: TextStyle(
                              fontSize: 24, fontWeight: FontWeight.w700,
                              color: AppTheme.textPrimary)),
                          const SizedBox(height: 6),
                          const Text('Enter your credentials to access resources',
                            style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
                          const SizedBox(height: 32),

                          // Email
                          TextFormField(
                            controller: _emailCtrl,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'Email / Phone',
                              prefixIcon: Icon(Icons.person_outline)),
                            validator: (v) =>
                                (v == null || v.isEmpty) ? 'Required' : null,
                          ),
                          const SizedBox(height: 16),

                          // Password
                          TextFormField(
                            controller: _passCtrl,
                            obscureText: _obscure,
                            decoration: InputDecoration(
                              labelText: 'Password',
                              prefixIcon: const Icon(Icons.lock_outline),
                              suffixIcon: IconButton(
                                icon: Icon(_obscure
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined),
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                              ),
                            ),
                            validator: (v) =>
                                (v == null || v.isEmpty) ? 'Required' : null,
                          ),
                          const SizedBox(height: 8),

                          // Error
                          if (_error != null)
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppTheme.error.withOpacity(0.08),
                                borderRadius: BorderRadius.circular(8)),
                              child: Text(_error!,
                                style: const TextStyle(color: AppTheme.error, fontSize: 13)),
                            ),
                          const SizedBox(height: 24),

                          // Login button
                          SizedBox(
                            height: 52,
                            child: ElevatedButton(
                              onPressed: _loading ? null : _login,
                              child: _loading
                                  ? const SizedBox(
                                      width: 22, height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2, color: Colors.white))
                                  : const Text('Login',
                                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                            ),
                          ),
                          const SizedBox(height: 20),

                          // Offline / demo mode
                          Center(
                            child: TextButton(
                              onPressed: () {
                                AuthState.userId    = 'demo_001';
                                AuthState.userEmail = 'demo@chakorahub.com';
                                AuthState.userType  = 'student';
                                Navigator.pushReplacement(context,
                                  MaterialPageRoute(builder: (_) => const HomeScreen()));
                              },
                              child: const Text('Continue in Demo Mode',
                                style: TextStyle(color: AppTheme.primaryLight)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  HOME SCREEN  (Tabbed Grid — 7 services)
// ─────────────────────────────────────────────────────────────
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;

  // Tab definitions — index matches TabBar order
  static const List<_ServiceTab> _services = [
    _ServiceTab(Icons.local_offer_rounded,    'Offers',         Color(0xFFE53935), Color(0xFFFFEBEE)),
    _ServiceTab(Icons.quiz_rounded,           'Interview\nQ&A', Color(0xFF8E24AA), Color(0xFFF3E5F5)),
    _ServiceTab(Icons.code_rounded,           'Code',           Color(0xFF00897B), Color(0xFFE0F2F1)),
    _ServiceTab(Icons.contact_mail_rounded,   'Enquiry',        Color(0xFF1E88E5), Color(0xFFE3F2FD)),
    _ServiceTab(Icons.assignment_rounded,     'Practice\nTest', Color(0xFFFF6F00), Color(0xFFFFF8E1)),
    _ServiceTab(Icons.calendar_month_rounded, 'Calendar',       Color(0xFF43A047), Color(0xFFE8F5E9)),
    _ServiceTab(Icons.slideshow_rounded,      'PPT',            Color(0xFF6D4C41), Color(0xFFEFEBE9)),
  ];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: _services.length, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Widget _tabIcon(_ServiceTab svc, bool selected) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: selected ? svc.color : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(svc.icon,
            size: 22,
            color: selected ? Colors.white : AppTheme.textSecondary),
        ),
        const SizedBox(height: 3),
        Text(svc.label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
            color: selected ? svc.color : AppTheme.textSecondary,
          )),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(8)),
              child: const Text('CH',
                style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1))),
            const SizedBox(width: 10),
            const Text('ChakoraHub'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.person_outline),
            onPressed: () => _showProfile(context)),
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => _confirmLogout(context)),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(82),
          child: Container(
            color: AppTheme.primary,
            child: TabBar(
              controller: _tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              indicatorColor: Colors.transparent,
              dividerColor: Colors.transparent,
              padding: EdgeInsets.zero,
              labelPadding: EdgeInsets.zero,
              tabs: List.generate(_services.length, (i) =>
                AnimatedBuilder(
                  animation: _tabs,
                  builder: (_, __) => SizedBox(
                    width: 64,
                    child: _tabIcon(_services[i], _tabs.index == i)),
                )),
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [
          OffersTab(),
          InterviewTab(),
          CodeTab(),
          EnquiryTab(),
          PracticeTestTab(),
          CalendarTab(),
          PptTab(),
        ],
      ),
    );
  }

  void _showProfile(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 36,
              backgroundColor: AppTheme.primary.withOpacity(0.12),
              child: const Icon(Icons.person, size: 36, color: AppTheme.primary)),
            const SizedBox(height: 12),
            Text(AuthState.userEmail ?? 'Student',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
            Text(AuthState.userType ?? 'student',
              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.error),
            child: const Text('Logout')),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      AuthState.logout();
      Navigator.pop(context);
    }
  }
}

class _ServiceTab {
  final IconData icon;
  final String   label;
  final Color    color;
  final Color    lightColor;
  const _ServiceTab(this.icon, this.label, this.color, this.lightColor);
}

// ─────────────────────────────────────────────────────────────
//  SHARED WIDGETS
// ─────────────────────────────────────────────────────────────
class _TabHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;

  const _TabHeader({
    required this.title, required this.subtitle,
    required this.icon, required this.color});

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.all(16),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        colors: [color, color.withOpacity(0.7)],
        begin: Alignment.topLeft, end: Alignment.bottomRight),
      borderRadius: BorderRadius.circular(16),
      boxShadow: [
        BoxShadow(color: color.withOpacity(0.3), blurRadius: 12, offset: const Offset(0, 4)),
      ],
    ),
    child: Row(children: [
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.2),
          borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, color: Colors.white, size: 28)),
      const SizedBox(width: 16),
      Expanded(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(
            color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 3),
          Text(subtitle, style: TextStyle(
            color: Colors.white.withOpacity(0.85), fontSize: 12)),
        ],
      )),
    ]),
  );
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard();
  @override
  Widget build(BuildContext context) => const Center(
    child: Padding(
      padding: EdgeInsets.all(40),
      child: CircularProgressIndicator(color: AppTheme.primary)));
}

class _ErrorCard extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;
  const _ErrorCard({required this.message, this.onRetry});

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.wifi_off_rounded, size: 56, color: Colors.grey.shade400),
        const SizedBox(height: 16),
        Text('Unable to load', style: TextStyle(
          fontSize: 16, fontWeight: FontWeight.w600, color: Colors.grey.shade600)),
        const SizedBox(height: 6),
        Text(message, textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey.shade500, fontSize: 13)),
        if (onRetry != null) ...[
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry')),
        ],
      ]),
    ),
  );
}

class _EmptyCard extends StatelessWidget {
  final String message;
  final IconData icon;
  const _EmptyCard({required this.message, required this.icon});

  @override
  Widget build(BuildContext context) => Center(
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 56, color: Colors.grey.shade300),
      const SizedBox(height: 16),
      Text(message, style: TextStyle(color: Colors.grey.shade500, fontSize: 14)),
    ]),
  );
}

class _SectionCard extends StatelessWidget {
  final Widget child;
  const _SectionCard({required this.child});

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    decoration: BoxDecoration(
      color: AppTheme.cardBg,
      borderRadius: BorderRadius.circular(14),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.06),
          blurRadius: 10, offset: const Offset(0, 3)),
      ],
    ),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: child),
  );
}

// ─────────────────────────────────────────────────────────────
//  1. OFFERS TAB
//  Routes:  GET /offers_page  → JSON { courses: [], offers: [] }
// ─────────────────────────────────────────────────────────────
class OffersTab extends StatefulWidget {
  const OffersTab({super.key});
  @override State<OffersTab> createState() => _OffersTabState();
}

class _OffersTabState extends State<OffersTab> {
  List<Map<String, dynamic>> _offers  = [];
  bool   _loading = true;
  String? _error;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    final res = await ApiClient.get(ResourceApiConfig.offersEndpoint);
    if (mounted) {
      setState(() {
        _loading = false;
        if (res['success'] != false) {
          final raw = res['offers'] ?? res['data'] ?? [];
          if (raw is List) {
            _offers = List<Map<String, dynamic>>.from(
              raw.map((e) => Map<String, dynamic>.from(e as Map)));
          } else if (raw is Map) {
            final parsed = <Map<String, dynamic>>[];
            raw.forEach((courseName, info) {
              final infoMap = info is Map
                  ? Map<String, dynamic>.from(info)
                  : <String, dynamic>{};
              parsed.add({
                'course_name': courseName.toString(),
                'course_fee': infoMap['original_fee'] ?? infoMap['course_fee'] ?? 0,
                'discount_percentage':
                    infoMap['discount_percentage'] ?? infoMap['discount'] ?? 0,
                'is_active': true,
              });
            });
            _offers = parsed;
          } else {
            _offers = [];
          }
        } else {
          _error = res['message'] ?? 'Failed to load offers';
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
    const _TabHeader(
      title: 'Course Offers', subtitle: 'Current discounts & promotions',
      icon: Icons.local_offer_rounded, color: Color(0xFFE53935)),
    Expanded(child: _loading
      ? const _LoadingCard()
      : _error != null
        ? _ErrorCard(message: _error!, onRetry: _load)
        : _offers.isEmpty
          ? const _EmptyCard(message: 'No active offers', icon: Icons.local_offer_outlined)
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.only(bottom: 24),
                itemCount: _offers.length,
                itemBuilder: (_, i) => _OfferCard(offer: _offers[i])))),
  ]);
}

class _OfferCard extends StatelessWidget {
  final Map<String, dynamic> offer;
  const _OfferCard({required this.offer});

  @override
  Widget build(BuildContext context) {
    final discount = offer['discount_percentage'] ?? offer['discount'] ?? 0;
    final course   = offer['course_name'] ?? offer['display_name'] ?? 'Course';
    final fee      = offer['course_fee'] ?? 0;
    final from     = offer['valid_from'] ?? '';
    final to       = offer['valid_to']   ?? '';
    final active   = offer['is_active'] == 1 || offer['is_active'] == true;

    return _SectionCard(
      child: Row(children: [
        Container(
          width: 64, height: 64,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFE53935), Color(0xFFFF5722)]),
            borderRadius: BorderRadius.circular(12)),
          child: Center(
            child: Text('$discount%',
              style: const TextStyle(
                color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)))),
        const SizedBox(width: 14),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(course, style: const TextStyle(
              fontWeight: FontWeight.w700, fontSize: 15, color: AppTheme.textPrimary)),
            const SizedBox(height: 4),
            if (fee > 0)
              Text('₹${(fee * (1 - discount / 100)).round()} '
                  '(was ₹$fee)',
                style: const TextStyle(color: AppTheme.success, fontSize: 13, fontWeight: FontWeight.w600)),
            if (from.isNotEmpty || to.isNotEmpty)
              Text('$from – $to',
                style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
          ],
        )),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: active ? AppTheme.success.withOpacity(0.1) : Colors.grey.shade100,
            borderRadius: BorderRadius.circular(20)),
          child: Text(active ? 'Active' : 'Expired',
            style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w600,
              color: active ? AppTheme.success : Colors.grey))),
      ]),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  2. INTERVIEW QUESTIONS TAB
//  Route: GET /api/student/course-resources  → ppts, code, interview lists
//  Filters: type=interview
// ─────────────────────────────────────────────────────────────
class InterviewTab extends StatefulWidget {
  const InterviewTab({super.key});
  @override State<InterviewTab> createState() => _InterviewTabState();
}

class _InterviewTabState extends State<InterviewTab> {
  List<String> _subjects   = [];
  String?      _selected;
  List<Map<String, dynamic>> _questions = [];
  bool   _loading     = true;
  bool   _qLoading    = false;
  String? _error;

  @override
  void initState() { super.initState(); _loadSubjects(); }

  Future<void> _loadSubjects() async {
    setState(() { _loading = true; _error = null; });
    final res = await ApiClient.get(ResourceApiConfig.coursesEndpoint);
    if (mounted) {
      setState(() {
        _loading = false;
        final raw = res['courses'] ?? res['offers'] ?? [];
        _subjects = List<String>.from(
          (raw as List).map((e) {
            if (e is Map) return e['course_name'] ?? e['COURSE_NAME'] ?? '';
            return e.toString();
          }).where((s) => s.isNotEmpty));
        if (_subjects.isEmpty) {
          // fallback static subjects
          _subjects = const [
            'Informatica', 'IICS', 'Unix', 'Oracle', 'Snowflake', 'Python for Web Development'
          ];
        }
      });
    }
  }

  Future<void> _loadQuestions(String subject) async {
    setState(() { _selected = subject; _qLoading = true; _questions = []; });
    final res = await ApiClient.get(
      '${ResourceApiConfig.interviewEndpoint}/$subject',
      params: {'type': 'interview'});
    if (mounted) {
      setState(() {
        _qLoading = false;
        final raw = res['interview'] ?? res['resources'] ?? res['data'] ?? [];
        _questions = List<Map<String, dynamic>>.from(
          (raw as List).map((e) => Map<String, dynamic>.from(e as Map)));
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
    const _TabHeader(
      title: 'Interview Q&A', subtitle: 'Course-wise interview questions',
      icon: Icons.quiz_rounded, color: Color(0xFF8E24AA)),
    Expanded(child: _loading
      ? const _LoadingCard()
      : _error != null
        ? _ErrorCard(message: _error!, onRetry: _loadSubjects)
        : Row(children: [
            // Subject list
            Container(
              width: 110,
              color: Colors.white,
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: _subjects.length,
                itemBuilder: (_, i) {
                  final s = _subjects[i];
                  final sel = s == _selected;
                  return InkWell(
                    onTap: () => _loadQuestions(s),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      decoration: BoxDecoration(
                        color: sel ? const Color(0xFFF3E5F5) : null,
                        border: Border(
                          left: BorderSide(
                            color: sel ? const Color(0xFF8E24AA) : Colors.transparent,
                            width: 3))),
                      child: Text(s, style: TextStyle(
                        fontSize: 12, fontWeight: sel ? FontWeight.w700 : FontWeight.w400,
                        color: sel ? const Color(0xFF8E24AA) : AppTheme.textPrimary))),
                  );
                }),
            ),
            const VerticalDivider(width: 1),
            // Content
            Expanded(child: _selected == null
              ? const Center(child: Text('← Select a subject',
                  style: TextStyle(color: AppTheme.textSecondary)))
              : _qLoading
                ? const _LoadingCard()
                : _questions.isEmpty
                  ? _EmptyCard(
                      message: 'No interview Q&A for $_selected',
                      icon: Icons.quiz_outlined)
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: _questions.length,
                      itemBuilder: (_, i) => _ResourceTile(
                        item: _questions[i], accent: const Color(0xFF8E24AA)))),
          ])),
  ]);
}

// ─────────────────────────────────────────────────────────────
//  3. CODE TAB
// ─────────────────────────────────────────────────────────────
class CodeTab extends StatefulWidget {
  const CodeTab({super.key});
  @override State<CodeTab> createState() => _CodeTabState();
}

class _CodeTabState extends State<CodeTab> {
  final List<String> _subjects = const [
    'Informatica', 'IICS', 'Unix', 'Oracle', 'Snowflake',
    'Python for Web Development', 'Python for Automation',
  ];
  String?  _selected;
  List<Map<String, dynamic>> _files = [];
  bool     _loading = false;

  Future<void> _load(String subject) async {
    setState(() { _selected = subject; _loading = true; _files = []; });
    final res = await ApiClient.get(
      '${ResourceApiConfig.codeEndpoint}/$subject',
      params: {'type': 'code'});
    if (mounted) {
      setState(() {
        _loading = false;
        final raw = res['code'] ?? res['resources'] ?? res['data'] ?? [];
        _files = List<Map<String, dynamic>>.from(
          (raw as List).map((e) => Map<String, dynamic>.from(e as Map)));
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
    const _TabHeader(
      title: 'Code Resources', subtitle: 'Sample code, scripts & programs',
      icon: Icons.code_rounded, color: Color(0xFF00897B)),
    Expanded(child: Row(children: [
      Container(
        width: 110, color: Colors.white,
        child: ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: _subjects.length,
          itemBuilder: (_, i) {
            final s = _subjects[i]; final sel = s == _selected;
            return InkWell(
              onTap: () => _load(s),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  color: sel ? const Color(0xFFE0F2F1) : null,
                  border: Border(left: BorderSide(
                    color: sel ? const Color(0xFF00897B) : Colors.transparent, width: 3))),
                child: Text(s, style: TextStyle(
                  fontSize: 12, fontWeight: sel ? FontWeight.w700 : FontWeight.w400,
                  color: sel ? const Color(0xFF00897B) : AppTheme.textPrimary))));
          })),
      const VerticalDivider(width: 1),
      Expanded(child: _selected == null
        ? const Center(child: Text('← Select a subject',
            style: TextStyle(color: AppTheme.textSecondary)))
        : _loading
          ? const _LoadingCard()
          : _files.isEmpty
            ? _EmptyCard(message: 'No code files for $_selected', icon: Icons.code_outlined)
            : ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: _files.length,
                itemBuilder: (_, i) => _ResourceTile(
                  item: _files[i], accent: const Color(0xFF00897B)))),
    ])),
  ]);
}

// ─────────────────────────────────────────────────────────────
//  SHARED RESOURCE TILE (used by Interview / Code / PPT)
// ─────────────────────────────────────────────────────────────
class _ResourceTile extends StatelessWidget {
  final Map<String, dynamic> item;
  final Color accent;
  const _ResourceTile({required this.item, required this.accent});

  @override
  Widget build(BuildContext context) {
    final title = item['title'] ?? item['label'] ?? item['name'] ?? 'Resource';
    final url   = item['url'] ?? item['file_url'] ?? '';
    return Card(
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: ListTile(
        leading: Container(
          width: 40, height: 40,
          decoration: BoxDecoration(
            color: accent.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
          child: Icon(Icons.insert_drive_file_rounded, color: accent, size: 22)),
        title: Text(title, style: const TextStyle(
          fontSize: 13, fontWeight: FontWeight.w600)),
        subtitle: url.isNotEmpty
          ? Text(url, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary))
          : null,
        trailing: url.isNotEmpty
          ? IconButton(
              icon: Icon(Icons.open_in_new, color: accent, size: 20),
              onPressed: () => _showUrl(context, url))
          : null,
      ),
    );
  }

  void _showUrl(BuildContext context, String url) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Open Resource'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(url, style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
          const SizedBox(height: 12),
          const Text('Use a browser or file viewer to open this resource.',
            style: TextStyle(fontSize: 13)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK')),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  4. ENQUIRY TAB
//  Route: POST /home/enquiry  { name, email, phone, enquiry }
// ─────────────────────────────────────────────────────────────
class EnquiryTab extends StatefulWidget {
  const EnquiryTab({super.key});
  @override State<EnquiryTab> createState() => _EnquiryTabState();
}

class _EnquiryTabState extends State<EnquiryTab> {
  final _form    = GlobalKey<FormState>();
  final _name    = TextEditingController();
  final _email   = TextEditingController();
  final _phone   = TextEditingController();
  final _enquiry = TextEditingController();
  bool   _loading  = false;
  bool   _success  = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Pre-fill from session
    if (AuthState.userEmail != null) _email.text = AuthState.userEmail!;
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() { _loading = true; _error = null; _success = false; });

    final res = await ApiClient.post(ResourceApiConfig.enquiryEndpoint, {
      'name'   : _name.text.trim(),
      'email'  : _email.text.trim(),
      'phone'  : _phone.text.trim(),
      'enquiry': _enquiry.text.trim(),
    });

    if (mounted) {
      setState(() {
        _loading = false;
        if (res['success'] == true || res['message']?.contains('success') == true) {
          _success = true;
          _name.clear(); _phone.clear(); _enquiry.clear();
        } else {
          _error = res['message'] ?? 'Submission failed. Please try again.';
        }
      });
    }
  }

  @override
  void dispose() {
    _name.dispose(); _email.dispose();
    _phone.dispose(); _enquiry.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
    const _TabHeader(
      title: 'Enquiry', subtitle: 'Send us your queries — we reply within 24h',
      icon: Icons.contact_mail_rounded, color: Color(0xFF1E88E5)),
    Expanded(child: SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Form(
        key: _form,
        child: Column(children: [
          if (_success) ...[
            _SectionCard(child: Column(children: [
              const Icon(Icons.check_circle_rounded,
                size: 56, color: AppTheme.success),
              const SizedBox(height: 12),
              const Text('Enquiry Submitted!',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              const Text("We'll get back to you within 24 hours.",
                textAlign: TextAlign.center,
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
            ])),
            const SizedBox(height: 16),
          ],
          if (_error != null)
            _SectionCard(
              child: Text(_error!,
                style: const TextStyle(color: AppTheme.error, fontSize: 13))),
          _SectionCard(
            child: Column(children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Full Name *',
                  prefixIcon: Icon(Icons.person_outline)),
                validator: (v) => (v?.isEmpty ?? true) ? 'Required' : null),
              const SizedBox(height: 14),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email *',
                  prefixIcon: Icon(Icons.email_outlined)),
                validator: (v) {
                  if (v == null || v.isEmpty) return 'Required';
                  if (!v.contains('@')) return 'Enter a valid email';
                  return null;
                }),
              const SizedBox(height: 14),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone *',
                  prefixIcon: Icon(Icons.phone_outlined)),
                validator: (v) {
                  if (v == null || v.isEmpty) return 'Required';
                  if (v.length != 10) return '10 digits required';
                  return null;
                }),
              const SizedBox(height: 14),
              TextFormField(
                controller: _enquiry,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Your Enquiry *',
                  alignLabelWithHint: true,
                  prefixIcon: Padding(
                    padding: EdgeInsets.only(bottom: 56),
                    child: Icon(Icons.chat_bubble_outline))),
                validator: (v) => (v?.isEmpty ?? true) ? 'Required' : null),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity, height: 50,
                child: ElevatedButton.icon(
                  onPressed: _loading ? null : _submit,
                  icon: _loading
                    ? const SizedBox(width: 20, height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.send_rounded),
                  label: Text(_loading ? 'Submitting...' : 'Submit Enquiry',
                    style: const TextStyle(fontSize: 15)))),
            ])),
        ]),
      ),
    )),
  ]);
}

// ─────────────────────────────────────────────────────────────
//  5. PRACTICE TEST TAB
//  Route: GET /api/student/practice-tests  → { subjects: [], tests: [] }
//  Serve: GET /uploads/practice-tests/<subject>/<filename>
// ─────────────────────────────────────────────────────────────
class PracticeTestTab extends StatefulWidget {
  const PracticeTestTab({super.key});
  @override State<PracticeTestTab> createState() => _PracticeTestTabState();
}

class _PracticeTestTabState extends State<PracticeTestTab> {
  final List<String> _subjects = const [
    'Informatica', 'IICS', 'Unix', 'Oracle', 'Snowflake',
    'Python for Web Development',
  ];
  String?  _selected;
  List<Map<String, dynamic>> _tests = [];
  bool     _loading = false;

  Future<void> _load(String subject) async {
    setState(() { _selected = subject; _loading = true; _tests = []; });
    final res = await ApiClient.get('${ResourceApiConfig.practiceTestEndpoint}/$subject');
    if (mounted) {
      setState(() {
        _loading = false;
        final raw = res['tests'] ?? res['files'] ?? res['data'] ?? [];
        _tests = List<Map<String, dynamic>>.from(
          (raw as List).map((e) {
            if (e is Map) return Map<String, dynamic>.from(e);
            return {'name': e.toString(), 'url': ''};
          }));
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
    const _TabHeader(
      title: 'Practice Tests', subtitle: 'Mock exams & past papers',
      icon: Icons.assignment_rounded, color: Color(0xFFFF6F00)),
    Expanded(child: Row(children: [
      Container(
        width: 110, color: Colors.white,
        child: ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: _subjects.length,
          itemBuilder: (_, i) {
            final s = _subjects[i]; final sel = s == _selected;
            return InkWell(
              onTap: () => _load(s),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  color: sel ? const Color(0xFFFFF8E1) : null,
                  border: Border(left: BorderSide(
                    color: sel ? const Color(0xFFFF6F00) : Colors.transparent, width: 3))),
                child: Text(s, style: TextStyle(
                  fontSize: 12, fontWeight: sel ? FontWeight.w700 : FontWeight.w400,
                  color: sel ? const Color(0xFFFF6F00) : AppTheme.textPrimary))));
          })),
      const VerticalDivider(width: 1),
      Expanded(child: _selected == null
        ? const Center(child: Text('← Pick a subject',
            style: TextStyle(color: AppTheme.textSecondary)))
        : _loading
          ? const _LoadingCard()
          : _tests.isEmpty
            ? _EmptyCard(message: 'No tests for $_selected', icon: Icons.assignment_outlined)
            : ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: _tests.length,
                itemBuilder: (_, i) {
                  final t = _tests[i];
                  final name = t['name'] ?? t['filename'] ?? 'Test ${i + 1}';
                  final url  = t['url'] ?? '';
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    child: ListTile(
                      leading: Container(
                        width: 40, height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF8E1),
                          borderRadius: BorderRadius.circular(8)),
                        child: const Icon(Icons.article_rounded,
                          color: Color(0xFFFF6F00), size: 22)),
                      title: Text(name,
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      trailing: url.isNotEmpty
                        ? const Icon(Icons.download_rounded, color: Color(0xFFFF6F00))
                        : null));
                })),
    ])),
  ]);
}

// ─────────────────────────────────────────────────────────────
//  6. CALENDAR TAB
//  Route: GET /calendar?month=&year=
//  Returns calendar_data: { 'YYYY-MM-DD': { festival, bookings } }
// ─────────────────────────────────────────────────────────────
class CalendarTab extends StatefulWidget {
  const CalendarTab({super.key});
  @override State<CalendarTab> createState() => _CalendarTabState();
}

class _CalendarTabState extends State<CalendarTab> {
  DateTime _current = DateTime.now();
  Map<String, dynamic> _calData = {};
  bool    _loading = true;
  String? _error;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    final res = await ApiClient.get(ResourceApiConfig.calendarEndpoint, params: {
      'month': _current.month.toString(),
      'year' : _current.year.toString(),
    });
    if (mounted) {
      setState(() {
        _loading = false;
        if (res['calendar_data'] != null) {
          _calData = Map<String, dynamic>.from(res['calendar_data'] as Map);
        } else if (res['success'] == false) {
          _error = res['message'] ?? 'Failed to load calendar';
        }
      });
    }
  }

  void _prevMonth() {
    setState(() => _current = DateTime(_current.year, _current.month - 1, 1));
    _load();
  }

  void _nextMonth() {
    setState(() => _current = DateTime(_current.year, _current.month + 1, 1));
    _load();
  }

  static const List<String> _weekDays = ['Sun','Mon','Tue','Wed','Thu','Fri','Sat'];
  static const List<String> _months = [
    '', 'January','February','March','April','May','June',
    'July','August','September','October','November','December'
  ];

  Color _dayColor(String dateStr) {
    final d = _calData[dateStr];
    if (d == null) return Colors.transparent;
    if (d['festival'] != null) return const Color(0xFFFF8F00).withOpacity(0.2);
    final bookings = (d['bookings'] as List?) ?? [];
    final booked = bookings.any((b) => b['status'] == 'Booked');
    if (booked) return const Color(0xFF1E88E5).withOpacity(0.2);
    return Colors.transparent;
  }

  String _dayLabel(String dateStr) {
    final d = _calData[dateStr];
    if (d == null) return '';
    return d['festival'] ?? '';
  }

  @override
  Widget build(BuildContext context) {
    final firstDay = DateTime(_current.year, _current.month, 1);
    final daysInMonth = DateTime(_current.year, _current.month + 1, 0).day;
    final startOffset = firstDay.weekday % 7; // 0=Sun

    return Column(children: [
      const _TabHeader(
        title: 'Calendar', subtitle: 'Festivals, sessions & slot availability',
        icon: Icons.calendar_month_rounded, color: Color(0xFF43A047)),

      // Month navigation
      _SectionCard(
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          IconButton(icon: const Icon(Icons.chevron_left_rounded), onPressed: _prevMonth),
          Text('${_months[_current.month]} ${_current.year}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          IconButton(icon: const Icon(Icons.chevron_right_rounded), onPressed: _nextMonth),
        ])),

      // Week day headers
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: _weekDays.map((d) =>
          Expanded(child: Center(child: Text(d,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary))))).toList())),
      const SizedBox(height: 4),

      // Calendar grid
      Expanded(child: _loading
        ? const _LoadingCard()
        : _error != null
          ? _ErrorCard(message: _error!, onRetry: _load)
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7, mainAxisSpacing: 4, crossAxisSpacing: 4,
                  childAspectRatio: 0.9),
                itemCount: startOffset + daysInMonth,
                itemBuilder: (_, idx) {
                  if (idx < startOffset) return const SizedBox();
                  final day = idx - startOffset + 1;
                  final dateStr =
                    '${_current.year}-${_current.month.toString().padLeft(2,'0')}-${day.toString().padLeft(2,'0')}';
                  final isToday = DateTime.now().year == _current.year &&
                    DateTime.now().month == _current.month &&
                    DateTime.now().day == day;
                  final bgColor = _dayColor(dateStr);
                  final festival = _dayLabel(dateStr);

                  return GestureDetector(
                    onTap: () => festival.isNotEmpty
                      ? ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('🎉 $festival'), duration: const Duration(seconds: 2)))
                      : null,
                    child: Container(
                      decoration: BoxDecoration(
                        color: isToday ? const Color(0xFF43A047) : bgColor,
                        borderRadius: BorderRadius.circular(8),
                        border: isToday ? null : (bgColor != Colors.transparent
                          ? Border.all(color: const Color(0xFF43A047).withOpacity(0.3))
                          : null)),
                      child: Stack(children: [
                        Center(child: Text('$day',
                          style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600,
                            color: isToday ? Colors.white : AppTheme.textPrimary))),
                        if (festival.isNotEmpty)
                          const Positioned(bottom: 3, right: 3,
                            child: Icon(Icons.celebration, size: 10, color: Color(0xFFFF8F00))),
                      ]),
                    ),
                  );
                }),
            )),

      // Legend
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
          _LegendDot(color: const Color(0xFF43A047), label: 'Today'),
          _LegendDot(color: const Color(0xFFFF8F00).withOpacity(0.5), label: 'Festival'),
          _LegendDot(color: const Color(0xFF1E88E5).withOpacity(0.5), label: 'Booked'),
        ])),
    ]);
  }
}

class _LegendDot extends StatelessWidget {
  final Color  color;
  final String label;
  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 12, height: 12,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
    const SizedBox(width: 5),
    Text(label, style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
  ]);
}

// ─────────────────────────────────────────────────────────────
//  7. PPT TAB
//  Route: GET /api/student/course-resources/<subject>?type=ppt
// ─────────────────────────────────────────────────────────────
class PptTab extends StatefulWidget {
  const PptTab({super.key});
  @override State<PptTab> createState() => _PptTabState();
}

class _PptTabState extends State<PptTab> {
  final List<String> _subjects = const [
    'Informatica', 'IICS', 'Unix', 'Oracle', 'Snowflake',
    'Python for Web Development', 'Informatica MDM', 'BDM',
  ];
  String?  _selected;
  List<Map<String, dynamic>> _ppts = [];
  bool     _loading = false;

  Future<void> _load(String subject) async {
    setState(() { _selected = subject; _loading = true; _ppts = []; });
    final res = await ApiClient.get(
      '${ResourceApiConfig.pptEndpoint}/$subject',
      params: {'type': 'ppt'});
    if (mounted) {
      setState(() {
        _loading = false;
        final raw = res['ppts'] ?? res['resources'] ?? res['data'] ?? [];
        _ppts = List<Map<String, dynamic>>.from(
          (raw as List).map((e) => Map<String, dynamic>.from(e as Map)));
      });
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
    const _TabHeader(
      title: 'Presentations', subtitle: 'Course slide decks & study material',
      icon: Icons.slideshow_rounded, color: Color(0xFF6D4C41)),
    Expanded(child: Row(children: [
      Container(
        width: 110, color: Colors.white,
        child: ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: _subjects.length,
          itemBuilder: (_, i) {
            final s = _subjects[i]; final sel = s == _selected;
            return InkWell(
              onTap: () => _load(s),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  color: sel ? const Color(0xFFEFEBE9) : null,
                  border: Border(left: BorderSide(
                    color: sel ? const Color(0xFF6D4C41) : Colors.transparent, width: 3))),
                child: Text(s, style: TextStyle(
                  fontSize: 12, fontWeight: sel ? FontWeight.w700 : FontWeight.w400,
                  color: sel ? const Color(0xFF6D4C41) : AppTheme.textPrimary))));
          })),
      const VerticalDivider(width: 1),
      Expanded(child: _selected == null
        ? const Center(child: Text('← Select a subject',
            style: TextStyle(color: AppTheme.textSecondary)))
        : _loading
          ? const _LoadingCard()
          : _ppts.isEmpty
            ? _EmptyCard(message: 'No PPTs for $_selected', icon: Icons.slideshow_outlined)
            : ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: _ppts.length,
                itemBuilder: (_, i) => _PptTile(ppt: _ppts[i]))),
    ])),
  ]);
}

class _PptTile extends StatelessWidget {
  final Map<String, dynamic> ppt;
  const _PptTile({required this.ppt});

  @override
  Widget build(BuildContext context) {
    final title = ppt['title'] ?? ppt['label'] ?? ppt['name'] ?? 'Presentation';
    final url   = ppt['url'] ?? ppt['file_url'] ?? '';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          if (url.isNotEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Open: $url', overflow: TextOverflow.ellipsis),
                action: SnackBarAction(label: 'Copy', onPressed: () {
                  Clipboard.setData(ClipboardData(text: url));
                })));
          }
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(
              width: 48, height: 48,
              decoration: BoxDecoration(
                color: const Color(0xFFEFEBE9),
                borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.picture_as_pdf_rounded,
                color: Color(0xFF6D4C41), size: 28)),
            const SizedBox(width: 14),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary)),
                if (url.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(url, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
                ],
              ],
            )),
            const Icon(Icons.download_rounded, color: Color(0xFF6D4C41), size: 22),
          ]),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  END OF FILE
//
//  pubspec.yaml dependencies needed:
//    dependencies:
//      flutter:
//        sdk: flutter
//      http: ^1.2.0
//
//  Run:  flutter pub get  then  flutter run
// ─────────────────────────────────────────────────────────────