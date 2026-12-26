import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../../config/app_config.dart';
import '../../services/login_service.dart';

// ─────────────────────────────────────────────
// CONFIGURATION
// ─────────────────────────────────────────────
final String kBaseUrl = AppConfig.studentservice;

// ─── COLORS (matches ChakoraHub Website & Employee Portal theme) ─────────────
const Color kPrimary = Color(0xFF0078D7);
const Color kAccent = Color(0xFF6C5CE7);
const Color kBg = Color(0xFFF8F9FA);
const Color kBgBottom = Color(0xFFE9ECEF);
const Color kCardBg = Color(0xFFFFFFFF);
const Color kDanger = Color(0xFFDC3545);
const Color kSuccess = Color(0xFF16A34A);
const Color kText = Color(0xFF333333);
const Color kSubText = Color(0xFF6B7280);
const Color kTabActive = kPrimary;

ThemeData _studentTheme(BuildContext context) {
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: kPrimary),
    scaffoldBackgroundColor: kBg,
    fontFamily: 'Roboto',
    appBarTheme: const AppBarTheme(
      backgroundColor: kPrimary,
      foregroundColor: Colors.white,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: Colors.white,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: kPrimary,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        textStyle: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 14,
      ),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: kPrimary, width: 1.8),
      ),
      labelStyle: const TextStyle(color: kSubText),
    ),
  );
}

class StudentPortalEntry extends StatelessWidget {
  final VoidCallback? onSwitchToEmployee;

  const StudentPortalEntry({super.key, this.onSwitchToEmployee});

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: _studentTheme(context),
      child: LoginScreen(onSwitchToEmployee: onSwitchToEmployee),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  HOME SCREEN  ─  Tabbed Grid  (Login / Register)
// ═══════════════════════════════════════════════════════════
class HomeScreen extends StatefulWidget {
  final VoidCallback? onSwitchToEmployee;

  const HomeScreen({super.key, this.onSwitchToEmployee});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _selectedTab = 0;

  // Grid items for Login tab
  static const List<_GridItem> _loginItems = [
    _GridItem(Icons.person_outline, 'Student Login', '/student/login'),
    _GridItem(Icons.school_outlined, 'Courses', '/student/courses'),
    _GridItem(Icons.info_outline, 'About Us', '/student/about'),
    _GridItem(Icons.article_outlined, 'Blog', '/blogger'),
    _GridItem(Icons.video_call_outlined, 'Meeting', '/meeting'),
    _GridItem(Icons.quiz_outlined, 'Resources', '/student/resources'),
  ];

  // Grid items for Register tab
  static const List<_GridItem> _registerItems = [
    _GridItem(Icons.app_registration_outlined, 'New Student', '/student/register'),
    _GridItem(Icons.payment_outlined, 'Pay Fees', null),
    _GridItem(Icons.calendar_month_outlined, 'Batches', '/student/courses'),
    _GridItem(Icons.star_border_outlined, 'Offers', null),
    _GridItem(Icons.people_outline, 'Enquiry', null),
    _GridItem(Icons.feedback_outlined, 'Feedback', null),
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(() => _selectedTab = _tabController.index);
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ChakoraHub Student'),
        actions: [
          IconButton(
            icon: const Icon(Icons.badge_outlined),
            tooltip: 'Switch to Employee Portal',
            onPressed: widget.onSwitchToEmployee ??
                () => Navigator.pushReplacementNamed(context, '/login'),
          ),
          IconButton(
            icon: const Icon(Icons.info_outline),
            tooltip: 'About',
            onPressed: () => Navigator.pushNamed(context, '/student/about'),
          ),
          IconButton(
            icon: const Icon(Icons.account_circle_outlined),
            tooltip: 'Student Login',
            onPressed: () => Navigator.pushNamed(context, '/student/login'),
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Top Banner Card ────────────────────────────
          _buildBannerCard(context),

          // ── Tab Bar (ICICI-style horizontal pills) ─────
          _buildTabBar(),

          // ── Grid Area ──────────────────────────────────
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [_buildGrid(_loginItems), _buildGrid(_registerItems)],
            ),
          ),
        ],
      ),
    );
  }

  // ── Banner Card ──────────────────────────────────────────
  Widget _buildBannerCard(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [kPrimary, kAccent],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: kPrimary.withOpacity(0.35),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          const CircleAvatar(
            radius: 28,
            backgroundColor: Colors.white24,
            child: Icon(Icons.school, size: 32, color: Colors.white),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Chakorahub',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Learn · Grow · Excel',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white60),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  onPressed: () => Navigator.pushNamed(context, '/student/register'),
                  child: const Text(
                    'Register Now',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Custom Tab Bar (like ICICI Transact/Invest/Loans) ────
  Widget _buildTabBar() {
    const tabs = ['Login', 'Register'];
    return Container(
      color: kBg,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: Row(
        children: List.generate(tabs.length, (i) {
          final isActive = _selectedTab == i;
          return GestureDetector(
            onTap: () {
              _tabController.animateTo(i);
              setState(() => _selectedTab = i);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 9),
              decoration: BoxDecoration(
                color: isActive ? kPrimary : Colors.white,
                borderRadius: BorderRadius.circular(24),
                boxShadow: isActive
                    ? [
                        BoxShadow(
                          color: kPrimary.withOpacity(0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ]
                    : [],
                border: isActive
                    ? null
                    : Border.all(color: const Color(0xFFD0C8F0)),
              ),
              child: Text(
                tabs[i],
                style: TextStyle(
                  color: isActive ? Colors.white : kSubText,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // ── 3-Column Grid ────────────────────────────────────────
  Widget _buildGrid(List<_GridItem> items) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: GridView.count(
        crossAxisCount: 3,
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        children: items.map((item) => _buildGridTile(item)).toList(),
      ),
    );
  }

  // ── Single Tile in Grid ───────────────────────────────────
  Widget _buildGridTile(_GridItem item) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () {
        if (item.route != null) {
          Navigator.pushNamed(context, item.route!);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${item.label} coming soon!'),
              duration: const Duration(seconds: 1),
            ),
          );
        }
      },
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: kBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(item.icon, color: kPrimary, size: 26),
          ),
          const SizedBox(height: 8),
          Text(
            item.label,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: const TextStyle(
              fontSize: 11,
              color: kText,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Grid Item model ──────────────────────────────────────────
class _GridItem {
  final IconData icon;
  final String label;
  final String? route;
  const _GridItem(this.icon, this.label, this.route);
}

// ═══════════════════════════════════════════════════════════
//  LOGIN SCREEN   POST /nrm_logins
// ═══════════════════════════════════════════════════════════
class LoginScreen extends StatefulWidget {
  final VoidCallback? onSwitchToEmployee;

  const LoginScreen({super.key, this.onSwitchToEmployee});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static const int _pinLength = 6;

  final _userCtrl = TextEditingController();
  final _userFocusNode = FocusNode();
  final _passCtrl = TextEditingController();
  final _passFocusNode = FocusNode();
  final _pinCtrl = TextEditingController();
  final _pinFocusNode = FocusNode();

  final LoginService _loginService = LoginService();

  bool _obscure = true;
  bool _loading = false;
  bool _isPasswordMode = false;
  bool _hasDevicePin = false;
  bool _checkingPinStatus = true;
  bool _resetPinAfterLogin = false;

  String? _deviceId;
  int? _lastPinUserId;
  String? _lastPinIdentifier;
  String? _errorText;
  String? _identifierError;

  bool _isLoadingBatches = true;
  List<String> _currentBatches = const [];
  List<String> _upcomingBatches = const [];

  @override
  void initState() {
    super.initState();
    _refreshPinStatus();
    _fetchPublicBatches();
  }

  Future<void> _fetchPublicBatches() async {
    if (mounted) setState(() => _isLoadingBatches = true);
    try {
      final res = await http
          .get(Uri.parse('${AppConfig.homeservice}/home/batches'))
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      if (res.statusCode == 200) {
        final data = json.decode(res.body) as Map<String, dynamic>;
        List<String> formatList(dynamic raw) {
          if (raw is! List) return const [];
          return raw.map((item) {
            final m = item is Map ? Map<String, dynamic>.from(item) : <String, dynamic>{};
            final name = (m['course_name'] ?? m['COURSE_NAME'] ?? '').toString().trim();
            final lang = (m['language_name'] ?? m['LANGUAGE'] ?? '').toString().trim();
            final date = (m['start_date'] ?? m['START_DATE'] ?? '').toString().trim();
            final parts = [if (name.isNotEmpty) name, if (lang.isNotEmpty) lang, if (date.isNotEmpty) date];
            return parts.isEmpty ? 'Batch Scheduled' : parts.join(' — ');
          }).toList();
        }

        setState(() {
          _currentBatches = formatList(data['current_batches']);
          _upcomingBatches = formatList(data['upcoming_batches']);
        });
      }
    } catch (_) {
      // Leave lists empty rather than showing dummy batches
    } finally {
      if (mounted) setState(() => _isLoadingBatches = false);
    }
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _userFocusNode.dispose();
    _passCtrl.dispose();
    _passFocusNode.dispose();
    _pinCtrl.dispose();
    _pinFocusNode.dispose();
    super.dispose();
  }

  Future<String> _getOrCreateDeviceId() async {
    if (_deviceId != null && _deviceId!.isNotEmpty) return _deviceId!;
    final id = await _loginService.getOrCreateDeviceId();
    _deviceId = id;
    return id;
  }

  Future<void> _refreshPinStatus() async {
    if (mounted) setState(() => _checkingPinStatus = true);
    try {
      final devId = await _getOrCreateDeviceId();
      final lastInfo = await _loginService.getLastStudentPinInfo();
      final parsedId = int.tryParse(lastInfo?['userId'] ?? '');
      final lastIdentifier = lastInfo?['identifier'] ?? '';

      var exists = false;
      if (parsedId != null) {
        exists = await _loginService.checkStudentPinStatus(
          userId: parsedId,
          deviceId: devId,
        );
      }

      if (!mounted) return;
      setState(() {
        _lastPinUserId = parsedId;
        _lastPinIdentifier = lastIdentifier.isNotEmpty ? lastIdentifier : null;
        _hasDevicePin = exists;
        if (_userCtrl.text.trim().isEmpty && lastIdentifier.isNotEmpty && exists) {
          _userCtrl.text = lastIdentifier;
        }
        // First time on this device (no PIN yet): start in Password mode or prompt PIN setup cleanly.
        if (!exists) {
          _isPasswordMode = false;
        }
      });
    } finally {
      if (mounted) setState(() => _checkingPinStatus = false);
    }
  }

  Future<void> _handlePinChanged(String value) async {
    setState(() => _errorText = null);
    if (value.length == _pinLength) {
      await _submitPin();
    }
  }

  Future<void> _submitPin() async {
    if (_pinCtrl.text.length < _pinLength) {
      setState(() => _errorText = 'Please enter all $_pinLength digits.');
      return;
    }

    final enteredId = _userCtrl.text.trim();
    if (_lastPinUserId == null || !_hasDevicePin) {
      setState(() {
        _errorText =
            'No Secure PIN found on this device. Sign in with Email / Password first.';
        _pinCtrl.clear();
      });
      return;
    }

    if (enteredId.isNotEmpty &&
        _lastPinIdentifier != null &&
        _lastPinIdentifier!.isNotEmpty &&
        enteredId.toLowerCase() != _lastPinIdentifier!.toLowerCase()) {
      setState(() {
        _errorText =
            'Sign in once with Email / Password for $enteredId to set or link its Secure PIN on this device.';
        _pinCtrl.clear();
      });
      return;
    }

    setState(() {
      _loading = true;
      _errorText = null;
      _identifierError = null;
    });

    try {
      final devId = await _getOrCreateDeviceId();
      final result = await _loginService.loginStudentWithPin(
        userId: _lastPinUserId!,
        identifier: enteredId.isNotEmpty ? enteredId : (_lastPinIdentifier ?? ''),
        deviceId: devId,
        pin: _pinCtrl.text,
      );

      if (!mounted) return;

      if (result.success) {
        _goToDashboard();
      } else {
        setState(() {
          if (result.pinNotFound) {
            _hasDevicePin = false;
          }
          _errorText = result.message;
          _pinCtrl.clear();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorText = 'Something went wrong: $e';
          _pinCtrl.clear();
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitPassword() async {
    final identifier = _userCtrl.text.trim();
    final password = _passCtrl.text.trim();

    if (identifier.isEmpty) {
      setState(() {
        _identifierError = 'Please enter your Email or Phone.';
        _errorText = null;
      });
      return;
    }
    if (password.isEmpty) {
      setState(() {
        _errorText = 'Please enter your password.';
        _identifierError = null;
      });
      return;
    }

    setState(() {
      _loading = true;
      _errorText = null;
      _identifierError = null;
    });

    try {
      final result = await _loginService.loginStudentWithPassword(
        identifier: identifier,
        password: password,
      );

      if (!mounted) return;

      if (result.success) {
        final devId = await _getOrCreateDeviceId();
        final userId = int.tryParse((result.user['id'] ?? '').toString());
        final resolvedIdText =
            (result.user['email'] ?? result.user['username'] ?? identifier)
                .toString();

        var pinExists = false;
        if (userId != null) {
          pinExists = await _loginService.checkStudentPinStatus(
            userId: userId,
            deviceId: devId,
          );
        }

        if (!mounted) return;

        if (userId != null && (_resetPinAfterLogin || !pinExists)) {
          _resetPinAfterLogin = false;
          _openPinSetupSheet(
            userId: userId,
            identifier: resolvedIdText,
            deviceId: devId,
          );
        } else {
          if (userId != null) {
            await _loginService.saveLastStudentPinInfo(
              userId: userId.toString(),
              identifier: resolvedIdText,
            );
          }
          _goToDashboard();
        }
      } else {
        setState(() => _errorText = result.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorText = 'Network error: $e');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openPinSetupSheet({
    required int userId,
    required String identifier,
    required String deviceId,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isDismissible: false,
      enableDrag: false,
      builder: (_) => Theme(
        data: _studentTheme(context),
        child: _StudentPinSetupSheet(
          pinLength: _pinLength,
          userId: userId,
          identifier: identifier,
          deviceId: deviceId,
          onSuccess: () {
            if (!mounted) return;
            setState(() {
              _hasDevicePin = true;
              _lastPinUserId = userId;
              _lastPinIdentifier = identifier;
            });
            Navigator.of(context).pop();
            _goToDashboard();
          },
          onSkip: () {
            if (!mounted) return;
            Navigator.of(context).pop();
            _goToDashboard();
          },
        ),
      ),
    );
  }

  void _startCreatePinFlow({bool isReset = false}) {
    setState(() {
      _isPasswordMode = true;
      _resetPinAfterLogin = true;
      _errorText = null;
      _identifierError = null;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            isReset
                ? 'Sign in with your Email / Phone & Password to reset your Secure PIN.'
                : 'Sign in once with your Email / Phone & Password to create your 6-digit Secure PIN.',
          ),
        ),
      );
    if (_userCtrl.text.trim().isEmpty) {
      _userFocusNode.requestFocus();
    } else {
      _passFocusNode.requestFocus();
    }
  }

  void _goToDashboard() {
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(
      context,
      '/student/dashboard',
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    return Theme(
      data: _studentTheme(context),
      child: Scaffold(
        appBar: canPop ? AppBar(title: const Text('Student Portal')) : null,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [kBg, kBgBottom],
            ),
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── Header Card (exact match to EmployeeLoginSecurePinScreen) ──
                  _studentCard(
                    child: Column(
                      children: [
                        Image.asset(
                          'assets/images/logo.png',
                          height: 72,
                          errorBuilder: (context, error, stackTrace) =>
                              Container(
                            height: 72,
                            width: 72,
                            decoration: BoxDecoration(
                              color: kPrimary.withValues(alpha: 0.08),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.school_rounded,
                              size: 40,
                              color: kPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'ChakoraHub',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: kPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Truth is Beautiful',
                          style: TextStyle(
                            fontSize: 13,
                            color: kSubText,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'Welcome back',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: kText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'Student Portal',
                          style: TextStyle(fontSize: 12.5, color: kSubText),
                        ),
                        const SizedBox(height: 10),
                        TextButton.icon(
                          onPressed: widget.onSwitchToEmployee ??
                              () => Navigator.pushReplacementNamed(
                                  context, '/login'),
                          icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                          label: const Text('Switch to Employee Portal'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ── Secure Login Card (matches Employee Login layout) ──
                  _studentCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Center(
                          child: Text(
                            'Secure Login',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: kText,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Mode Switcher: Secure PIN vs Email / Password
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  onTap: () {
                                    setState(() {
                                      _isPasswordMode = false;
                                      _errorText = null;
                                    });
                                  },
                                  borderRadius: BorderRadius.circular(8),
                                  child: Container(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    decoration: BoxDecoration(
                                      color: !_isPasswordMode
                                          ? Colors.white
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(8),
                                      boxShadow: !_isPasswordMode
                                          ? [
                                              BoxShadow(
                                                color: Colors.black
                                                    .withValues(alpha: 0.06),
                                                blurRadius: 4,
                                                offset: const Offset(0, 2),
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: Center(
                                      child: Text(
                                        'Secure PIN',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: !_isPasswordMode
                                              ? kPrimary
                                              : const Color(0xFF64748B),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: InkWell(
                                  onTap: () {
                                    setState(() {
                                      _isPasswordMode = true;
                                      _errorText = null;
                                    });
                                    _passFocusNode.requestFocus();
                                  },
                                  borderRadius: BorderRadius.circular(8),
                                  child: Container(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    decoration: BoxDecoration(
                                      color: _isPasswordMode
                                          ? Colors.white
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(8),
                                      boxShadow: _isPasswordMode
                                          ? [
                                              BoxShadow(
                                                color: Colors.black
                                                    .withValues(alpha: 0.06),
                                                blurRadius: 4,
                                                offset: const Offset(0, 2),
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: Center(
                                      child: Text(
                                        'Email / Password',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: _isPasswordMode
                                              ? kPrimary
                                              : const Color(0xFF64748B),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),

                        TextField(
                          controller: _userCtrl,
                          focusNode: _userFocusNode,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          onSubmitted: (_) {
                            if (_isPasswordMode) {
                              _passFocusNode.requestFocus();
                            } else {
                              _pinFocusNode.requestFocus();
                            }
                          },
                          decoration: InputDecoration(
                            labelText: 'Email / Phone',
                            prefixIcon:
                                const Icon(Icons.person_outline, size: 20),
                            errorText: _identifierError,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        if (!_isPasswordMode) ...[
                          if (_checkingPinStatus) ...[
                            const Center(
                              child: Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: kPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ] else if (!_hasDevicePin) ...[
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: kPrimary.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: kPrimary.withValues(alpha: 0.25),
                                ),
                              ),
                              child: Column(
                                children: [
                                  const Text(
                                    'No Secure PIN set on this device yet.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: kText,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Verify once with your Email / Phone & Password to create a 6-digit Secure PIN for quick login.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: kSubText,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  SizedBox(
                                    width: double.infinity,
                                    child: ElevatedButton.icon(
                                      onPressed: () =>
                                          _startCreatePinFlow(isReset: false),
                                      icon: const Icon(
                                          Icons.pin_outlined,
                                          size: 18),
                                      label: const Text('Create Secure PIN'),
                                      style: ElevatedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 11),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        elevation: 0,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                          ] else ...[
                            const Center(
                              child: Text(
                                'Enter 6-digit Secure PIN',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF374151),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            GestureDetector(
                              onTap: () => _pinFocusNode.requestFocus(),
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  SizedBox(
                                    height: 0,
                                    width: 0,
                                    child: Opacity(
                                      opacity: 0,
                                      child: TextField(
                                        controller: _pinCtrl,
                                        focusNode: _pinFocusNode,
                                        autofocus: false,
                                        keyboardType: TextInputType.number,
                                        inputFormatters: [
                                          FilteringTextInputFormatter
                                              .digitsOnly,
                                          LengthLimitingTextInputFormatter(
                                              _pinLength),
                                        ],
                                        onChanged: _handlePinChanged,
                                      ),
                                    ),
                                  ),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children:
                                        List.generate(_pinLength, (index) {
                                      return AnimatedBuilder(
                                        animation: _pinCtrl,
                                        builder: (context, _) {
                                          final isFilled =
                                              index < _pinCtrl.text.length;
                                          return Container(
                                            margin: const EdgeInsets.symmetric(
                                                horizontal: 6),
                                            width: 16,
                                            height: 16,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: isFilled
                                                  ? kPrimary
                                                  : Colors.transparent,
                                              border: Border.all(
                                                color: isFilled
                                                    ? kPrimary
                                                    : const Color(0xFFCBD5E1),
                                                width: 2,
                                              ),
                                            ),
                                          );
                                        },
                                      );
                                    }),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            Center(
                              child: TextButton(
                                onPressed: () => _pinFocusNode.requestFocus(),
                                child: const Text(
                                  'Tap to enter PIN',
                                  style: TextStyle(fontSize: 12, color: kSubText),
                                ),
                              ),
                            ),
                          ],
                        ] else ...[
                          const Text(
                            'Password',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF374151),
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _passCtrl,
                            focusNode: _passFocusNode,
                            obscureText: _obscure,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _submitPassword(),
                            decoration: InputDecoration(
                              hintText: 'Enter your password',
                              prefixIcon:
                                  const Icon(Icons.lock_outline, size: 20),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  size: 20,
                                ),
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _loading ? null : _submitPassword,
                              style: ElevatedButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 13),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                elevation: 0,
                              ),
                              child: _loading
                                  ? const SizedBox(
                                      height: 18,
                                      width: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text(
                                      'Login',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                            ),
                          ),
                        ],

                        if (_loading && !_isPasswordMode) ...[
                          const SizedBox(height: 14),
                          const Center(
                            child: SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: kPrimary,
                              ),
                            ),
                          ),
                        ],
                        if (_errorText != null) ...[
                          const SizedBox(height: 10),
                          Center(
                            child: Text(
                              _errorText!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: kDanger,
                                fontWeight: FontWeight.w600,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Flexible(
                              child: TextButton(
                                onPressed: () =>
                                    _startCreatePinFlow(isReset: true),
                                child: const Text('Forgot PIN'),
                              ),
                            ),
                            Flexible(
                              child: TextButton(
                                onPressed: () => Navigator.pushNamed(
                                    context, '/student/forgot'),
                                child: const Text('Forgot Password?'),
                              ),
                            ),
                          ],
                        ),
                        Center(
                          child: TextButton(
                            onPressed: () => Navigator.pushNamed(
                                context, '/student/register'),
                            child: const Text(
                              "Don't have an account? Register",
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // ── Quick Access Grid (2x2 matching Employee Portal) ──
                  _sectionDivider('Quick Access'),
                  const SizedBox(height: 14),
                  GridView.count(
                    crossAxisCount: 2,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.5,
                    children: [
                      _quickTile(
                        Icons.menu_book_outlined,
                        'Resources',
                        () => Navigator.pushNamed(context, '/student/resources'),
                      ),
                      _quickTile(
                        Icons.article_outlined,
                        'Blogger',
                        () => Navigator.pushNamed(context, '/blogger'),
                      ),
                      _quickTile(
                        Icons.calendar_month_outlined,
                        'Meeting',
                        () => Navigator.pushNamed(context, '/meeting'),
                      ),
                      _quickTile(
                        Icons.info_outline_rounded,
                        'About Us',
                        () => Navigator.pushNamed(context, '/student/about'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // ── Current & Upcoming Batches (live API data) ──
                  _batchesBox(
                    title: 'Current Batches',
                    icon: Icons.play_circle_outline_rounded,
                    iconColor: kSuccess,
                    dotColor: kSuccess,
                    items: _currentBatches,
                    emptyText: 'No active batches running right now.',
                    actionLabel: 'View Courses',
                    onAction: () =>
                        Navigator.pushNamed(context, '/student/courses'),
                  ),
                  const SizedBox(height: 16),
                  _batchesBox(
                    title: 'Upcoming Batches',
                    icon: Icons.calendar_month_rounded,
                    iconColor: kAccent,
                    dotColor: kPrimary,
                    items: _upcomingBatches,
                    emptyText: 'No upcoming batches scheduled yet.',
                    actionLabel: 'Register Now',
                    onAction: () =>
                        Navigator.pushNamed(context, '/student/register'),
                  ),
                  const SizedBox(height: 24),

                  // ── Admissions / Registration Card (matches Careers card) ──
                  _studentCard(
                    child: Column(
                      children: [
                        const Text(
                          'Student Enrollment',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: kText,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton(
                                onPressed: () => Navigator.pushNamed(
                                    context, '/student/register'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: kPrimary,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                child: const Text('Register'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => Navigator.pushNamed(
                                    context, '/student/report'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: kPrimary,
                                  side: const BorderSide(color: kPrimary),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                child: const Text('Reports'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // ── Contact Footer (matches Employee Support footer) ──
                  _sectionDivider('Contact Us'),
                  const SizedBox(height: 16),
                  const Text(
                    '+91 77991 01166',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: kSubText, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'info@chakorahub.com',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: kSubText, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'www.chakorahub.com',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: kPrimary, fontSize: 14),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    '\u00A9 ChakoraHub',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: kSubText, fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _studentCard({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 20,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _sectionDivider(String title) {
    return Row(
      children: [
        const Expanded(child: Divider(color: Color(0xFFE2E8F0), thickness: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: kText,
            ),
          ),
        ),
        const Expanded(child: Divider(color: Color(0xFFE2E8F0), thickness: 1)),
      ],
    );
  }

  Widget _quickTile(IconData icon, String label, VoidCallback onTap) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      elevation: 2,
      shadowColor: const Color(0x14000000),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 28, color: kPrimary),
              const SizedBox(height: 8),
              Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: kText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _batchesBox({
    required String title,
    required IconData icon,
    required Color iconColor,
    required Color dotColor,
    required List<String> items,
    required String emptyText,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    return _studentCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: iconColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: kText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_isLoadingBatches)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: CircularProgressIndicator(color: kPrimary),
              ),
            )
          else if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                emptyText,
                style: const TextStyle(color: kSubText),
              ),
            )
          else
            ...items.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 6, right: 12),
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: dotColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        item,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: kText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onAction,
              child: Text(
                actionLabel,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StudentPinSetupSheet extends StatefulWidget {
  final int pinLength;
  final int userId;
  final String identifier;
  final String deviceId;
  final VoidCallback onSuccess;
  final VoidCallback onSkip;

  const _StudentPinSetupSheet({
    required this.pinLength,
    required this.userId,
    required this.identifier,
    required this.deviceId,
    required this.onSuccess,
    required this.onSkip,
  });

  @override
  State<_StudentPinSetupSheet> createState() => _StudentPinSetupSheetState();
}

class _StudentPinSetupSheetState extends State<_StudentPinSetupSheet> {
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  bool _isSubmitting = false;
  String? _error;

  @override
  void dispose() {
    _pinController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final pin = _pinController.text.trim();
    final confirm = _confirmController.text.trim();

    if (pin.length != widget.pinLength) {
      setState(() => _error = 'Enter a ${widget.pinLength}-digit PIN.');
      return;
    }
    if (pin != confirm) {
      setState(() => _error = 'PINs do not match.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      final result = await LoginService().setupStudentPin(
        userId: widget.userId,
        identifier: widget.identifier,
        deviceId: widget.deviceId,
        pin: pin,
      );
      if (!mounted) return;
      if (result.success) {
        widget.onSuccess();
      } else {
        setState(() => _error = result.message.isNotEmpty
            ? result.message
            : 'Could not save PIN. Please try again.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not reach server. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Create a Secure PIN',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: kPrimary,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Set a 6-digit PIN once for quick login on this device.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: kSubText),
            ),
            const SizedBox(height: 20),
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: kDanger.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(color: kDanger),
                ),
              ),
              const SizedBox(height: 16),
            ],
            TextField(
              controller: _pinController,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: widget.pinLength,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(widget.pinLength),
              ],
              decoration: const InputDecoration(
                labelText: 'New PIN',
                counterText: '',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _confirmController,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: widget.pinLength,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(widget.pinLength),
              ],
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'Confirm PIN',
                counterText: '',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: _isSubmitting ? null : _submit,
              child: _isSubmitting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Save PIN'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _isSubmitting ? null : widget.onSkip,
              child: const Text('Skip for now'),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  REGISTER SCREEN
//  GET  /registration   → fetch courses & languages
//  POST /registration   → submit form
//  POST /create-payment-order → Razorpay order
// ═══════════════════════════════════════════════════════════
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();

  // Controllers
  final _firstCtrl = TextEditingController();
  final _lastCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  // Dropdowns
  List<Map<String, dynamic>> _courses = [];
  List<Map<String, dynamic>> _languages = [];
  int? _selectedCourseId;
  int? _selectedOfferingId;
  int? _selectedLangId;
  int _courseFee = 0;
  String? _selectedCourseCode;
  DateTime? _startDate;

  bool _loadingForm = true;
  bool _submitting = false;
  bool _obscurePass = true;
  String? _formLoadError;

  @override
  void initState() {
    super.initState();
    _loadFormData();
  }

  @override
  void dispose() {
    _firstCtrl.dispose();
    _lastCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _locationCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  // ── Load courses & languages from /api/student/registration/form-data ──
  Future<void> _loadFormData() async {
    setState(() {
      _loadingForm = true;
      _formLoadError = null;
    });

    final endpoints = <String>[
      '${AppConfig.studentservice}/api/student/registration/form-data',
      '${AppConfig.homeservice}/api/student/registration/form-data',
    ];

    final tried = <String>[];

    Object? lastError;
    for (final endpoint in endpoints) {
      tried.add(endpoint);
      try {
        final res = await http
            .get(
              Uri.parse(endpoint),
              headers: {'Accept': 'application/json'},
            )
            .timeout(const Duration(seconds: 10));

        if (res.statusCode != 200) {
          continue;
        }

        final data = json.decode(res.body) as Map<String, dynamic>;
        final courses = List<Map<String, dynamic>>.from(data['courses'] ?? []);
        final languages = List<Map<String, dynamic>>.from(data['languages'] ?? []);

        try {
          final offRes = await http
              .get(
                Uri.parse('${AppConfig.studentservice}/api/student/admin/course-offerings'),
                headers: {'Accept': 'application/json'},
              )
              .timeout(const Duration(seconds: 8));
          if (offRes.statusCode == 200) {
            final offList = List<Map<String, dynamic>>.from(
              json.decode(offRes.body) as List? ?? [],
            );
            final Map<int, Map<String, dynamic>> offeringByCourse = {};
            for (final o in offList) {
              final cid = int.tryParse((o['COURSE_ID'] ?? '').toString());
              if (cid == null) continue;
              final cat = (o['REGISTRATION_CATEGORY'] ?? '').toString().toLowerCase();
              if (!offeringByCourse.containsKey(cid) || cat.contains('live') || cat == 'student_co') {
                offeringByCourse[cid] = o;
              }
            }
            for (final c in courses) {
              final cid = int.tryParse((c['ID'] ?? c['id'] ?? '').toString());
              if (cid != null && offeringByCourse.containsKey(cid)) {
                c['OFFERING_ID'] = offeringByCourse[cid]!['OFFERING_ID'];
                c['COURSE_FEE'] = offeringByCourse[cid]!['COURSE_FEE'];
              }
            }
          }
        } catch (_) {}

        if (!mounted) return;
        setState(() {
          _courses = courses;
          _languages = languages;
          _loadingForm = false;
          _formLoadError = null;
        });
        return;
      } catch (e) {
        lastError = e;
      }
    }

    if (!mounted) return;
    setState(() {
      _loadingForm = false;
      _formLoadError = lastError != null
          ? 'Could not load registration data. Error: $lastError'
          : 'Could not load registration data from server. Please retry. Tried: ${tried.join(' | ')}';
    });
  }

  void _onCourseChanged(int? id) {
    if (id == null) return;
    final course = _courses.firstWhere(
      (c) => (c['ID'] ?? c['id']) == id,
      orElse: () => {},
    );
    setState(() {
      _selectedCourseId = id;
      _selectedOfferingId = int.tryParse(
        (course['OFFERING_ID'] ?? course['offering_id'] ?? '').toString(),
      );
      _courseFee =
          int.tryParse(
            (course['COURSE_FEE'] ?? course['course_fee'] ?? 0).toString(),
          ) ??
          0;
      _selectedCourseCode =
          (course['COURSE_CODE'] ?? course['course_code'] ?? '').toString();
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 1)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (ctx, child) => Theme(
        data: Theme.of(
          ctx,
        ).copyWith(colorScheme: const ColorScheme.light(primary: kPrimary)),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _startDate = picked);
  }

  Future<void> _submitRegistration() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedCourseId == null) {
      _showSnack('Please select a course', isError: true);
      return;
    }
    if (_selectedLangId == null) {
      _showSnack('Please select a language', isError: true);
      return;
    }
    if (_startDate == null) {
      _showSnack('Please select a start date', isError: true);
      return;
    }
    if (_passCtrl.text != _confirmCtrl.text) {
      _showSnack('Passwords do not match', isError: true);
      return;
    }

    setState(() => _submitting = true);

    try {
      // Submit registration directly to student-service (CORS enabled + JSON)
      final startStr =
          '${_startDate!.year.toString().padLeft(4, '0')}-'
          '${_startDate!.month.toString().padLeft(2, '0')}-'
          '${_startDate!.day.toString().padLeft(2, '0')}';

      final body = <String, dynamic>{
        'registration_type': 'student_co',
        'first_name': _firstCtrl.text.trim(),
        'last_name': _lastCtrl.text.trim(),
        'email': _emailCtrl.text.trim(),
        'phone': _phoneCtrl.text.trim(),
        'location': _locationCtrl.text.trim(),
        'course': _selectedCourseId,
        'offering_id': _selectedOfferingId ?? _selectedCourseId,
        'language': _selectedLangId,
        'start_date': startStr,
      };

      final res = await http
          .post(
            Uri.parse('${AppConfig.studentservice}/api/student/registration'),
            headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
            body: json.encode(body),
          )
          .timeout(const Duration(seconds: 20));

      if (!mounted) return;

      Map<String, dynamic> respData = {};
      try {
        respData = json.decode(res.body) as Map<String, dynamic>;
      } catch (_) {}

      if ((res.statusCode == 200 || res.statusCode == 201) &&
          (respData['success'] != false)) {
        _showSnack(
          respData['message']?.toString() ?? 'Registration successful! Please log in.',
          isError: false,
        );
        await Future.delayed(const Duration(seconds: 1));
        if (!mounted) return;
        Navigator.pushReplacementNamed(context, '/student/login');
      } else {
        final msg = respData['detail']?.toString() ??
            respData['message']?.toString() ??
            'Registration failed (${res.statusCode})';
        _showSnack(msg, isError: true);
      }
    } catch (e) {
      _showSnack('Error: $e', isError: true);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? kDanger : kSuccess,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: _studentTheme(context),
      child: Scaffold(
      appBar: AppBar(title: const Text('Student Registration')),
      body: _loadingForm
          ? const Center(child: CircularProgressIndicator(color: kPrimary))
          : (_formLoadError != null)
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Icon(Icons.cloud_off_outlined, color: kDanger, size: 56),
                        const SizedBox(height: 14),
                        Text(
                          _formLoadError!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: kSubText, fontSize: 13.5),
                        ),
                        const SizedBox(height: 18),
                        ElevatedButton.icon(
                          onPressed: _loadFormData,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Retry'),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Back'),
                        ),
                      ],
                    ),
                  ),
                )
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ── Section header ──────────────────
                      _sectionHeader('Personal Details', Icons.person_outline),
                      const SizedBox(height: 14),

                      // ── First / Last name row ───────────
                      Row(
                        children: [
                          Expanded(
                            child: _field(
                              controller: _firstCtrl,
                              label: 'First Name',
                              validator: _required,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _field(
                              controller: _lastCtrl,
                              label: 'Last Name',
                              validator: _required,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      _field(
                        controller: _emailCtrl,
                        label: 'Email',
                        keyboardType: TextInputType.emailAddress,
                        prefixIcon: Icons.email_outlined,
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Required';
                          if (!v.contains('@')) return 'Invalid email';
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),

                      _field(
                        controller: _phoneCtrl,
                        label: 'Phone (10 digits)',
                        keyboardType: TextInputType.phone,
                        prefixIcon: Icons.phone_outlined,
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Required';
                          if (v.length != 10) return 'Must be 10 digits';
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),

                      _field(
                        controller: _locationCtrl,
                        label: 'Location / City',
                        prefixIcon: Icons.location_on_outlined,
                        validator: _required,
                      ),
                      const SizedBox(height: 24),

                      // ── Course Details ──────────────────
                      _sectionHeader('Course Details', Icons.school_outlined),
                      const SizedBox(height: 14),

                      // Course dropdown
                      DropdownButtonFormField<int>(
                        decoration: const InputDecoration(
                          labelText: 'Course',
                          prefixIcon: Icon(Icons.book_outlined),
                        ),
                        value: _selectedCourseId,
                        items: _courses.map((c) {
                          final id = (c['ID'] ?? c['id']) as int?;
                          final name =
                              (c['COURSE_NAME'] ?? c['course_name'] ?? '')
                                  .toString();
                          final fee =
                              int.tryParse(
                                (c['COURSE_FEE'] ?? c['course_fee'] ?? 0)
                                    .toString(),
                              ) ??
                              0;
                          return DropdownMenuItem<int>(
                            value: id,
                            child: Text(
                              '$name — ₹$fee',
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: _onCourseChanged,
                        validator: (v) => v == null ? 'Select a course' : null,
                      ),
                      const SizedBox(height: 14),

                      // Language dropdown
                      DropdownButtonFormField<int>(
                        decoration: const InputDecoration(
                          labelText: 'Language',
                          prefixIcon: Icon(Icons.language_outlined),
                        ),
                        value: _selectedLangId,
                        items: _languages.map((l) {
                          final id = (l['ID'] ?? l['id']) as int?;
                          final lang = (l['LANGUAGE'] ?? l['language'] ?? '')
                              .toString();
                          return DropdownMenuItem<int>(
                            value: id,
                            child: Text(lang),
                          );
                        }).toList(),
                        onChanged: (v) => setState(() => _selectedLangId = v),
                        validator: (v) => v == null ? 'Select language' : null,
                      ),
                      const SizedBox(height: 14),

                      // Start date
                      GestureDetector(
                        onTap: _pickDate,
                        child: AbsorbPointer(
                          child: TextFormField(
                            decoration: InputDecoration(
                              labelText: 'Start Date',
                              prefixIcon: const Icon(
                                Icons.calendar_today_outlined,
                              ),
                              hintText: _startDate == null
                                  ? 'dd-mm-yyyy'
                                  : '${_startDate!.day.toString().padLeft(2, '0')}-'
                                        '${_startDate!.month.toString().padLeft(2, '0')}-'
                                        '${_startDate!.year}',
                            ),
                            validator: (_) =>
                                _startDate == null ? 'Select start date' : null,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Course fee display
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: kBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFD0C8F0)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Course Fee',
                              style: TextStyle(color: kSubText, fontSize: 14),
                            ),
                            Text(
                              _courseFee == 0
                                  ? 'Select course to see fee'
                                  : '₹ $_courseFee',
                              style: TextStyle(
                                color: _courseFee == 0 ? kSubText : kPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      // ── Account Security ────────────────
                      _sectionHeader('Account Security', Icons.lock_outline),
                      const SizedBox(height: 14),

                      TextFormField(
                        controller: _passCtrl,
                        obscureText: _obscurePass,
                        decoration: InputDecoration(
                          labelText: 'Password',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePass
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                            onPressed: () =>
                                setState(() => _obscurePass = !_obscurePass),
                          ),
                        ),
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Required';
                          if (v.length < 6) return 'Min 6 characters';
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),

                      TextFormField(
                        controller: _confirmCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Confirm Password',
                          prefixIcon: Icon(Icons.lock_outline),
                        ),
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Required';
                          if (v != _passCtrl.text)
                            return 'Passwords do not match';
                          return null;
                        },
                      ),
                      const SizedBox(height: 30),

                      // ── Action buttons ──────────────────
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(color: kDanger),
                                foregroundColor: kDanger,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: () => Navigator.pop(context),
                              child: const Text(
                                'Cancel',
                                style: TextStyle(fontSize: 15),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: _submitting
                                ? const Center(
                                    child: CircularProgressIndicator(
                                      color: kPrimary,
                                    ),
                                  )
                                : ElevatedButton(
                                    onPressed: _submitRegistration,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: kPrimary,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 14,
                                      ),
                                    ),
                                    child: Text(
                                      _courseFee > 0
                                          ? 'Proceed to Pay & Register'
                                          : 'Register',
                                      style: const TextStyle(fontSize: 14),
                                    ),
                                  ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
      ),
    );
  }

  Widget _sectionHeader(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: kPrimary, size: 20),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            color: kPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 8),
        const Expanded(child: Divider(color: Color(0xFFD0C8F0))),
      ],
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    TextInputType keyboardType = TextInputType.text,
    IconData? prefixIcon,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: prefixIcon != null ? Icon(prefixIcon) : null,
      ),
      validator: validator,
    );
  }

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Required' : null;
}

// ═══════════════════════════════════════════════════════════
//  ABOUT SCREEN  ─  PageView + Swiping Dot Indicator
//  Page 1: About the Company
//  Page 2: About the Founder
// ═══════════════════════════════════════════════════════════
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  static const List<_AboutPage> _pages = [
    _AboutPage(
      title: 'About Chakorahub',
      subtitle: 'Our Mission & Vision',
      icon: Icons.corporate_fare_outlined,
      gradient: [Color(0xFF0078D7), Color(0xFF42A5F5)],
      paragraphs: [
        'Chakorahub is a premier technology training institution dedicated to bridging the gap between industry demand and skilled talent.',
        'We offer comprehensive courses in Java, Python, Data Science, Cloud Technologies, and Full-Stack Development — all taught by industry veterans with real-world experience.',
        'With a state-of-the-art digital learning platform backed by Snowflake and FastAPI microservices, we deliver personalised learning experiences at scale.',
        'Our placement cell maintains strong relationships with 200+ partner companies ensuring every student gets the career support they deserve.',
        'Founded with the belief that quality education should be accessible, Chakorahub offers flexible batch timings, language options, and EMI-friendly fee structures.',
      ],
      highlights: [
        _Highlight(Icons.people_outline, '5,000+', 'Students Trained'),
        _Highlight(Icons.business_outlined, '200+', 'Hiring Partners'),
        _Highlight(Icons.workspace_premium, '95%', 'Placement Rate'),
        _Highlight(Icons.menu_book_outlined, '20+', 'Courses'),
      ],
    ),
    _AboutPage(
      title: 'About the Founder',
      subtitle: 'Vision Behind Chakorahub',
      icon: Icons.person_pin_outlined,
      gradient: [Color(0xFF1A237E), Color(0xFF3949AB)],
      paragraphs: [
        'Chakorahub was founded by a passionate technologist and educator with over two decades of hands-on experience in enterprise software development and education.',
        'Having worked across Fortune 500 companies and leading IT consulting firms, the founder identified a critical gap: technically sound graduates who lacked industry-ready skills.',
        'This insight drove the creation of Chakorahub — a place where curriculum is co-designed with industry, every session is practical, and mentorship is personalised.',
        'The founder\'s philosophy is simple: teach with purpose, mentor with patience, and measure success only when a student lands their dream role.',
        'Under this leadership, Chakorahub has grown from a small classroom to a multi-city, multi-language digital platform serving thousands of learners every year.',
      ],
      highlights: [
        _Highlight(Icons.star_outline, '20+ Yrs', 'Industry Exp.'),
        _Highlight(Icons.emoji_events_outlined, '3', 'Awards Won'),
        _Highlight(Icons.location_city_outlined, '5', 'Cities'),
        _Highlight(Icons.translate_outlined, '4', 'Languages'),
      ],
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: _studentTheme(context),
      child: Scaffold(
        appBar: AppBar(title: const Text('About')),
        body: Column(
          children: [
            // ── Swiping PageView ─────────────────────────
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: _pages.length,
                onPageChanged: (i) => setState(() => _currentPage = i),
                itemBuilder: (ctx, i) => _AboutPageWidget(page: _pages[i]),
              ),
            ),

            // ── Dot Indicator (like swiping_dots image) ──
            _DotIndicator(count: _pages.length, current: _currentPage),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

// ── About page data model ─────────────────────────────────
class _AboutPage {
  final String title;
  final String subtitle;
  final IconData icon;
  final List<Color> gradient;
  final List<String> paragraphs;
  final List<_Highlight> highlights;

  const _AboutPage({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.gradient,
    required this.paragraphs,
    required this.highlights,
  });
}

class _Highlight {
  final IconData icon;
  final String value;
  final String label;
  const _Highlight(this.icon, this.value, this.label);
}

// ── Single About page widget ──────────────────────────────
class _AboutPageWidget extends StatelessWidget {
  final _AboutPage page;
  const _AboutPageWidget({required this.page});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Hero card ─────────────────────────────────
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: page.gradient),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: page.gradient[0].withOpacity(0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(page.icon, size: 36, color: Colors.white),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        page.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        page.subtitle,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── Highlight stats row ───────────────────────
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: page.highlights.map((h) => _statChip(h)).toList(),
            ),
          ),
          const SizedBox(height: 20),

          // ── Paragraphs ────────────────────────────────
          ...page.paragraphs.map(
            (p) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(
                p,
                style: const TextStyle(fontSize: 14, color: kText, height: 1.6),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _statChip(_Highlight h) {
    return Column(
      children: [
        Icon(h.icon, color: kPrimary, size: 22),
        const SizedBox(height: 4),
        Text(
          h.value,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 15,
            color: kText,
          ),
        ),
        Text(h.label, style: const TextStyle(fontSize: 10, color: kSubText)),
      ],
    );
  }
}

// ── Dot Indicator widget (matches swiping_dots reference) ──
class _DotIndicator extends StatelessWidget {
  final int count;
  final int current;

  const _DotIndicator({required this.count, required this.current});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(count, (i) {
        final isActive = i == current;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          width: isActive ? 24 : 8,
          height: 8,
          decoration: BoxDecoration(
            color: isActive ? kPrimary : const Color(0xFFD0C8F0),
            borderRadius: BorderRadius.circular(4),
          ),
        );
      }),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  DASHBOARD SCREEN  (after login)
// ═══════════════════════════════════════════════════════════
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  String _userName = 'Student';
  bool _loading = true;
  Map<String, dynamic> _dashData = {};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    _userName = await LoginService().getStudentName();

    try {
      final res = await http
          .get(
            Uri.parse('${AppConfig.studentservice}/api/student/dashboard'),
            headers: {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        _dashData = json.decode(res.body) as Map<String, dynamic>? ?? {};
      }
    } catch (_) {}

    if (mounted) setState(() => _loading = false);
  }

  Future<void> _logout() async {
    try {
      await http
          .get(Uri.parse('${AppConfig.homeservice}/home/logout/user'))
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
    await LoginService().logoutStudent();
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/portal', (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final quickLinks = [
      _GridItem(Icons.menu_book_outlined, 'Resources', '/student/resources'),
      _GridItem(Icons.school_outlined, 'Courses', '/student/courses'),
      _GridItem(Icons.article_outlined, 'Blog', '/blogger'),
      _GridItem(Icons.video_call_outlined, 'Meeting', '/meeting'),
      _GridItem(Icons.assessment_outlined, 'Report', '/student/report'),
      _GridItem(Icons.info_outline, 'About Us', '/student/about'),
    ];

    return Theme(
      data: _studentTheme(context),
      child: Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        automaticallyImplyLeading: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Logout',
            onPressed: _logout,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kPrimary))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── Welcome card ────────────────────────
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [kPrimary, kAccent],
                      ),
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: kPrimary.withOpacity(0.3),
                          blurRadius: 14,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        const CircleAvatar(
                          radius: 26,
                          backgroundColor: Colors.white24,
                          child: Icon(
                            Icons.person,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Welcome back,',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                _userName,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── Quick Links grid ───────────────────
                  const Text(
                    'Quick Actions',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: kText,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.05),
                          blurRadius: 8,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: GridView.count(
                      crossAxisCount: 3,
                      physics: const NeverScrollableScrollPhysics(),
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(12),
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      children: quickLinks
                          .map((item) => _dashTile(item))
                          .toList(),
                    ),
                  ),

                  if (_dashData.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    _infoCard('Your Enrolments', _dashData['courses'] ?? []),
                  ],
                ],
              ),
            ),
      ),
    );
  }

  Widget _dashTile(_GridItem item) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () {
        if (item.route != null) {
          Navigator.pushNamed(context, item.route!);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${item.label} coming soon'),
              duration: const Duration(seconds: 1),
            ),
          );
        }
      },
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: kBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(item.icon, color: kPrimary, size: 24),
          ),
          const SizedBox(height: 7),
          Text(
            item.label,
            textAlign: TextAlign.center,
            maxLines: 2,
            style: const TextStyle(
              fontSize: 10,
              color: kText,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoCard(String title, dynamic data) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14,
              color: kText,
            ),
          ),
          const SizedBox(height: 10),
          if (data is List && data.isEmpty)
            const Text(
              'No enrolments yet.',
              style: TextStyle(color: kSubText, fontSize: 13),
            )
          else if (data is List)
            ...data.map(
              (e) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    const Icon(Icons.circle, size: 8, color: kPrimary),
                    const SizedBox(width: 8),
                    Text(
                      e.toString(),
                      style: const TextStyle(fontSize: 13, color: kText),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════
//  FORGOT PASSWORD SCREEN
//  POST /forgot-password
// ═══════════════════════════════════════════════════════════
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _emailCtrl = TextEditingController();
  bool _loading = false;
  bool _sent = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_emailCtrl.text.trim().isEmpty) return;
    setState(() => _loading = true);

    try {
      final res = await http.post(
        Uri.parse('${AppConfig.homeservice}/home/forgot-password'),
        headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
        body: json.encode({
          'login_type': 'user',
          'username': _emailCtrl.text.trim(),
        }),
      );
      if (res.statusCode == 200 || res.statusCode == 302) {
        setState(() => _sent = true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not send reset email'),
            backgroundColor: kDanger,
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Network error: $e'), backgroundColor: kDanger),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: _studentTheme(context),
      child: Scaffold(
        appBar: AppBar(title: const Text('Forgot Password')),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _sent
                ? _successView()
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 40),
                      const Icon(
                        Icons.lock_reset_outlined,
                        size: 64,
                        color: kPrimary,
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Reset your password',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: kText,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Enter your registered email address and we\'ll send you a link to reset your password.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: kSubText, fontSize: 14),
                      ),
                      const SizedBox(height: 32),
                      TextFormField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Email',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                      ),
                      const SizedBox(height: 24),
                      _loading
                          ? const Center(
                              child: CircularProgressIndicator(color: kPrimary),
                            )
                          : ElevatedButton(
                              onPressed: _submit,
                              child: const Text('Send Reset Link'),
                            ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _successView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.mark_email_read_outlined, size: 72, color: kSuccess),
          const SizedBox(height: 20),
          const Text(
            'Email Sent!',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: kText,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'A password reset link has been sent to\n${_emailCtrl.text.trim()}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: kSubText, fontSize: 14),
          ),
          const SizedBox(height: 30),
          ElevatedButton(
            onPressed: () =>
                Navigator.pushReplacementNamed(context, '/student/login'),
            child: const Text('Back to Login'),
          ),
        ],
      ),
    );
  }
}
