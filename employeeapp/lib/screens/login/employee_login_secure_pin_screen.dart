// =============================================================================
// employee_login_secure_pin_screen.dart
//
// SCREEN 2 â€” Employee Login / Secure PIN Screen (full portal-style layout)
//
// Purpose: Authenticate an employee (Secure PIN or password), then let a
//          not-yet-authenticated user still browse a few useful sections
//          â€” same "browsable while logging in" pattern as the student
//          portal's login_portal_screen.dart, restyled for employee
//          content.
//
// THEME
// -----
// Matches the reference screenshot exactly: white rounded cards on a
// light gray-blue gradient background, #0078D7 primary / #6C5CE7
// secondary accents, Divider-flanked section titles (#E2E8F0).
//
// Sections vs. the student reference, and why each changed:
//   - Header card                 â€” same, "Employee Portal" swapped in
//     under the tagline.
//   - Secure Login card           â€” unchanged mechanics (PIN dots,
//     Forgot PIN, Login with Password).
//   - Quick Access grid           â€” Blog/Meeting/Courses/Feedback ->
//     Announcements/Meetings/Attendance/Leave (employee actions).
//   - "Current/Upcoming Batches"  â€” not meaningful for staff -> renamed
//     to "Today's Announcements" / "Upcoming Events" (same card shape).
//   - Gallery                     â€” kept as-is (team/office photos).
//   - "Careers" (apply/track)     â€” renamed to "Internal Job Openings"
//     (internal mobility postings) so the Apply/Track pattern still
//     makes sense for existing staff.
//   - Contact Us                  â€” renamed to "HR & IT Support".
//
// WIRING TODOs (left for you / Copilot):
//   1. _employeeBaseUrl / _dio        â€” EMPLOYEE_SERVICE_BASE_URL dart-define.
//   2. PIN login/status/setup         â€” /employee/pin/login|status|setup.
//   3. Password login                 â€” /employee/login.
//   4. _fetchAnnouncements()          â€” GET endpoint returning
//      { "announcements": [...], "events": [...] }; falls back to the
//      placeholder lists below if the call fails/isn't wired yet.
//   5. Gallery images                 â€” point at your real asset paths
//      or a network gallery endpoint.
//   6. Quick Access taps              â€” wire to your real Announcements /
//      Meetings / Attendance / Leave screens (currently "Coming soon").
//   7. Internal Job Openings          â€” wire Apply/Track to your real
//      internal-mobility screens (currently "Coming soon").
//   8. HR & IT Support                â€” phone/email are placeholders.
// =============================================================================

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../theme/app_theme.dart';
import '../../services/login_service.dart';
import '../../widgets/login/employee_id_field.dart';

// =============================================================================
// THEME â€” mirrors AppColors from theme/app_theme.dart, plus the extra
// surface/status/divider colors this screen needs.
// =============================================================================

class EmployeePortalColors {
  static const Color primary = AppColors.primary;
  static const Color secondary = AppColors.secondary;
  static const Color text = AppColors.textColor;
  static const Color backgroundTop = Color(0xFFF8F9FA);
  static const Color backgroundBottom = Color(0xFFE9ECEF);
  static const Color muted = Color(0xFF6B7280);
  static const Color success = Color(0xFF16A34A);
  static const Color danger = Color(0xFFDC3545);
  static const Color divider = Color(0xFFE2E8F0);
  static const Color cardShadow = Color(0x14000000);
}

// =============================================================================
// SIMPLE DATA MODELS
// =============================================================================

class AnnouncementItem {
  final String title;
  final String? subtitle;

  const AnnouncementItem({required this.title, this.subtitle});

  factory AnnouncementItem.fromJson(Map<String, dynamic> json) {
    return AnnouncementItem(
      title: (json['title'] ?? '').toString(),
      subtitle: json['subtitle']?.toString(),
    );
  }

  String get displayLabel =>
      subtitle != null && subtitle!.isNotEmpty ? '$title \u2014 $subtitle' : title;
}

class EmployeeQuickAccessItem {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const EmployeeQuickAccessItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });
}

// =============================================================================
// SCREEN
// =============================================================================

class EmployeeLoginSecurePinScreen extends StatefulWidget {
  final VoidCallback? onSwitchToStudent;

  const EmployeeLoginSecurePinScreen({super.key, this.onSwitchToStudent});

  @override
  State<EmployeeLoginSecurePinScreen> createState() => _EmployeeLoginSecurePinScreenState();
}

class _EmployeeLoginSecurePinScreenState extends State<EmployeeLoginSecurePinScreen> {
  // ---------------------------------------------------------------------
  // Backend wiring
  // ---------------------------------------------------------------------

  static const String _employeeBaseUrl = String.fromEnvironment(
    'EMPLOYEE_SERVICE_BASE_URL',
    defaultValue: 'http://13.62.242.164:8040',
  );

  final Dio _dio = Dio(BaseOptions(
    baseUrl: _employeeBaseUrl,
    connectTimeout: const Duration(seconds: 5),
    receiveTimeout: const Duration(seconds: 10),
  ));

  SharedPreferences? _prefs;

  // LoginService — handles POST /api/auth/login and session storage
  final LoginService _loginService = LoginService();

  // Employee ID field (new — replaces device-stored ID lookup)
  final TextEditingController _employeeIdController = TextEditingController();
  final FocusNode _employeeIdFocusNode = FocusNode();
  String? _employeeIdError;

  // ---------------------------------------------------------------------
  // Secure PIN state
  // ---------------------------------------------------------------------

  static const int _pinLength = 6;
  final TextEditingController _pinController = TextEditingController();
  final FocusNode _pinFocusNode = FocusNode();
  bool _isSubmittingPin = false;
  String? _pinError;

  // Password login state
  bool _isPasswordMode = false;
  final TextEditingController _passwordController = TextEditingController();
  final FocusNode _passwordFocusNode = FocusNode();
  bool _obscurePassword = true;
  bool _hasDevicePin = false;
  bool _checkingPinStatus = true;
  bool _resetPinAfterLogin = false;
  String? _deviceId;

  // ---------------------------------------------------------------------
  // Announcements / events state (Batches-card equivalent)
  // ---------------------------------------------------------------------

  bool _isLoadingAnnouncements = true;
  List<AnnouncementItem> _announcements = const [];
  List<AnnouncementItem> _events = const [];

  static const List<AnnouncementItem> _fallbackAnnouncements = [
    AnnouncementItem(title: 'Q3 Town Hall scheduled'),
    AnnouncementItem(title: 'New HR policy update'),
    AnnouncementItem(title: 'Holiday calendar released'),
    AnnouncementItem(title: 'Health insurance enrollment open'),
  ];
  static const List<AnnouncementItem> _fallbackEvents = [
    AnnouncementItem(title: 'Annual Day', subtitle: 'Dec 15'),
    AnnouncementItem(title: 'Team Outing', subtitle: 'Nov 20'),
    AnnouncementItem(title: 'Performance Review Cycle begins'),
  ];

  // ---------------------------------------------------------------------
  // Gallery state
  // ---------------------------------------------------------------------

  final PageController _galleryController = PageController();
  int _galleryPage = 0;

  // TODO: replace with real image URLs/asset paths from your gallery
  // service or asset bundle.
  final List<String> _galleryImages = const [
    'assets/images/gallery_1.jpg',
    'assets/images/gallery_2.jpg',
    'assets/images/gallery_3.jpg',
  ];

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    _prefs = await SharedPreferences.getInstance();
    await _refreshPinStatus();
    await _fetchAnnouncements();
  }

  Future<void> _refreshPinStatus() async {
    if (mounted) setState(() => _checkingPinStatus = true);
    try {
      final devId = _deviceId ?? await _loginService.getOrCreateDeviceId();
      _deviceId = devId;
      final lastId = await _loginService.getLastPinIdentifier();
      final currentInput = _employeeIdController.text.trim();
      final lookupId = currentInput.isNotEmpty ? currentInput : (lastId ?? '');
      final status = await _loginService.checkPinStatus(
        identifier: lookupId,
        deviceId: devId,
      );
      if (!mounted) return;
      final exists = status['pin_exists'] == true;
      final resolvedId = (status['employee_id'] ?? '').toString().trim();
      setState(() {
        _hasDevicePin = exists;
        if (_employeeIdController.text.trim().isEmpty && resolvedId.isNotEmpty) {
          _employeeIdController.text = resolvedId;
        }
      });
    } finally {
      if (mounted) setState(() => _checkingPinStatus = false);
    }
  }

  @override
  void dispose() {
    _pinController.dispose();
    _pinFocusNode.dispose();
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    _employeeIdController.dispose();
    _employeeIdFocusNode.dispose();
    _galleryController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // Device id
  // ---------------------------------------------------------------------

  Future<String> _getOrCreateDeviceId() async {
    if (_deviceId != null && _deviceId!.isNotEmpty) return _deviceId!;
    final id = await _loginService.getOrCreateDeviceId();
    _deviceId = id;
    return id;
  }

  // ---------------------------------------------------------------------
  // Announcements/events â€” TODO: point at your real endpoint
  // ---------------------------------------------------------------------

  Future<void> _fetchAnnouncements() async {
    setState(() => _isLoadingAnnouncements = true);
    try {
      // TODO: replace '/employee/announcements' with your actual route
      // returning { "announcements": [...], "events": [...] }.
      final response = await _dio.get('/employee/announcements');
      final data = response.data;
      if (data is Map) {
        final announcements = (data['announcements'] as List?)
                ?.map((e) => AnnouncementItem.fromJson(Map<String, dynamic>.from(e)))
                .toList() ??
            _fallbackAnnouncements;
        final events = (data['events'] as List?)
                ?.map((e) => AnnouncementItem.fromJson(Map<String, dynamic>.from(e)))
                .toList() ??
            _fallbackEvents;
        setState(() {
          _announcements = announcements;
          _events = events;
        });
      } else {
        throw Exception('Unexpected announcements response');
      }
    } catch (_) {
      // Not wired up yet (or offline) â€” show placeholder content.
      setState(() {
        _announcements = _fallbackAnnouncements;
        _events = _fallbackEvents;
      });
    } finally {
      if (mounted) setState(() => _isLoadingAnnouncements = false);
    }
  }

  // ---------------------------------------------------------------------
  // PIN login
  // ---------------------------------------------------------------------

  Future<void> _handlePinChanged(String value) async {
    setState(() => _pinError = null);
    if (value.length == _pinLength) {
      await _submitPin();
    }
  }

  Future<void> _submitPin() async {
    if (_pinController.text.length < _pinLength) {
      setState(() => _pinError = 'Please enter all $_pinLength digits.');
      return;
    }

    setState(() {
      _isSubmittingPin = true;
      _pinError = null;
      _employeeIdError = null;
    });

    try {
      final devId = await _getOrCreateDeviceId();
      final result = await _loginService.loginWithPin(
        identifier: _employeeIdController.text.trim(),
        deviceId: devId,
        pin: _pinController.text,
      );

      if (!mounted) return;

      if (result.isSuccess) {
        _goToHome();
      } else {
        setState(() {
          if (result.status == LoginStatus.notFound) {
            _hasDevicePin = false;
          }
          _pinError = result.message;
          _pinController.clear();
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _pinError = 'Something went wrong. Please try again.';
          _pinController.clear();
        });
      }
    } finally {
      if (mounted) setState(() => _isSubmittingPin = false);
    }
  }

  Future<void> _submitPassword() async {
    final empId = _employeeIdController.text.trim();
    final pwd = _passwordController.text.trim();

    if (empId.isEmpty) {
      setState(() {
        _employeeIdError = 'Please enter your Employee ID or Email.';
        _pinError = null;
      });
      return;
    }
    if (pwd.isEmpty) {
      setState(() {
        _pinError = 'Please enter your password.';
      });
      return;
    }

    setState(() {
      _isSubmittingPin = true;
      _pinError = null;
      _employeeIdError = null;
    });

    try {
      final result = await _loginService.login(
        employeeId: empId,
        pin: pwd,
      );

      if (!mounted) return;

      if (result.isSuccess && result.session != null) {
        final devId = await _getOrCreateDeviceId();
        final status = await _loginService.checkPinStatus(
          identifier: result.session!.employeeId,
          deviceId: devId,
        );
        if (!mounted) return;
        final needsPinSetup =
            _resetPinAfterLogin || status['pin_exists'] != true;
        if (needsPinSetup) {
          _resetPinAfterLogin = false;
          _openPinSetupSheet(
            employeeId: result.session!.employeeId,
            deviceId: devId,
          );
        } else {
          _goToHome();
        }
      } else {
        setState(() {
          _pinError = result.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _pinError = 'Something went wrong. Please try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _isSubmittingPin = false);
    }
  }

  // _mapError removed — error mapping is now handled by LoginService

  void _goToHome() {
    if (!mounted) return;
    Navigator.of(context).pushReplacementNamed('/home');
  }

  void _startCreatePinFlow({bool isReset = false}) {
    setState(() {
      _isPasswordMode = true;
      _resetPinAfterLogin = true;
      _pinError = null;
      _employeeIdError = null;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            isReset
                ? 'Sign in with your Employee ID or Email & Password to reset your Secure PIN.'
                : 'Sign in once with your Employee ID or Email & Password to create your 6-digit Secure PIN.',
          ),
        ),
      );
    if (_employeeIdController.text.trim().isEmpty) {
      _employeeIdFocusNode.requestFocus();
    } else {
      _passwordFocusNode.requestFocus();
    }
  }

  void _goToForgotPin() {
    _startCreatePinFlow(isReset: true);
  }

  void _showComingSoon(String featureName) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('$featureName - Coming soon')),
      );
  }

  // ---------------------------------------------------------------------
  // Password login â€” opens as a bottom sheet, posts to /employee/login
  // ---------------------------------------------------------------------

  void _openPasswordLogin() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _EmployeePasswordLoginSheet(
        dio: _dio,
        onSuccess: (employeeId) async {
          // Session is already persisted by LoginService inside the sheet.
          // Just close the modal and go to home.
          if (!mounted) return;
          Navigator.of(context).pop();
          _goToHome();
        },
      ),
    );
  }

  // ---------------------------------------------------------------------
  // PIN setup â€” POST /employee/pin/setup, run once per device right
  // after a password login when /employee/pin/status says
  // pin_exists == false.
  // ---------------------------------------------------------------------

  void _openPinSetupSheet({required String employeeId, required String deviceId}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isDismissible: false,
      enableDrag: false,
      builder: (_) => _EmployeePinSetupSheet(
        pinLength: _pinLength,
        employeeId: employeeId,
        deviceId: deviceId,
        onSuccess: () {
          if (!mounted) return;
          setState(() => _hasDevicePin = true);
          Navigator.of(context).pop();
          _goToHome();
        },
        onSkip: () {
          if (!mounted) return;
          Navigator.of(context).pop();
          _goToHome();
        },
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [EmployeePortalColors.backgroundTop, EmployeePortalColors.backgroundBottom],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _EmployeeHeaderCard(
                  onSwitchToStudent: widget.onSwitchToStudent,
                ),
                const SizedBox(height: 16),
                _EmployeeSecureLoginCard(
                  pinLength: _pinLength,
                  pinController: _pinController,
                  pinFocusNode: _pinFocusNode,
                  isSubmitting: _isSubmittingPin,
                  errorText: _pinError,
                  onChanged: _handlePinChanged,
                  onForgotPin: _goToForgotPin,
                  onLoginWithPassword: () {
                    setState(() {
                      _isPasswordMode = true;
                      _pinError = null;
                    });
                    _passwordFocusNode.requestFocus();
                  },
                  employeeIdController: _employeeIdController,
                  employeeIdFocusNode: _employeeIdFocusNode,
                  employeeIdError: _employeeIdError,
                  isPasswordMode: _isPasswordMode,
                  onModeChanged: (val) {
                    setState(() {
                      _isPasswordMode = val;
                      _pinError = null;
                    });
                    if (val) {
                      _passwordFocusNode.requestFocus();
                    } else {
                      _pinFocusNode.requestFocus();
                    }
                  },
                  passwordController: _passwordController,
                  passwordFocusNode: _passwordFocusNode,
                  obscurePassword: _obscurePassword,
                  onToggleObscurePassword: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  onSubmitPassword: _submitPassword,
                  hasDevicePin: _hasDevicePin,
                  checkingPinStatus: _checkingPinStatus,
                  onCreatePinPressed: () => _startCreatePinFlow(),
                ),
                const SizedBox(height: 24),
                _QuickAccessGrid(
                  items: [
                    EmployeeQuickAccessItem(
                      icon: Icons.campaign_outlined,
                      label: 'Announcements',
                      onTap: () => _showComingSoon('Announcements'),
                    ),
                    EmployeeQuickAccessItem(
                      icon: Icons.calendar_month_outlined,
                      label: 'Meetings',
                      onTap: () => _showComingSoon('Meetings'),
                    ),
                    EmployeeQuickAccessItem(
                      icon: Icons.access_time_outlined,
                      label: 'Attendance',
                      onTap: () => _showComingSoon('Attendance'),
                    ),
                    EmployeeQuickAccessItem(
                      icon: Icons.event_available_outlined,
                      label: 'Leave',
                      onTap: () => _showComingSoon('Leave'),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                _AnnouncementsCard(
                  title: "Today's Announcements",
                  icon: Icons.campaign_rounded,
                  iconColor: EmployeePortalColors.primary,
                  dotColor: EmployeePortalColors.success,
                  isLoading: _isLoadingAnnouncements,
                  items: _announcements,
                  actionLabel: 'View All',
                  onAction: () => _showComingSoon('Announcements'),
                ),
                const SizedBox(height: 16),
                _AnnouncementsCard(
                  title: 'Upcoming Events',
                  icon: Icons.calendar_month_rounded,
                  iconColor: EmployeePortalColors.secondary,
                  dotColor: EmployeePortalColors.primary,
                  isLoading: _isLoadingAnnouncements,
                  items: _events,
                  actionLabel: 'Explore',
                  onAction: () => _showComingSoon('Events'),
                ),
                const SizedBox(height: 24),
                _GallerySection(
                  images: _galleryImages,
                  controller: _galleryController,
                  currentPage: _galleryPage,
                  onPageChanged: (page) => setState(() => _galleryPage = page),
                ),
                const SizedBox(height: 24),
                _InternalJobsSection(
                  onApply: () => _showComingSoon('Internal Job Openings'),
                  onTrackStatus: () => _showComingSoon('Application Status'),
                ),
                const SizedBox(height: 24),
                const _SupportFooterSection(
                  // TODO: fill in real HR / IT support details
                  phone: '+91 77991 01166',
                  email: 'hr@chakorahub.com',
                  website: 'www.chakorahub.com',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// SECTION WIDGETS
// =============================================================================

class _EmployeeSectionCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const _EmployeeSectionCard({
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(color: EmployeePortalColors.cardShadow, blurRadius: 20, offset: Offset(0, 4)),
        ],
      ),
      child: child,
    );
  }
}

class _EmployeeHeaderCard extends StatelessWidget {
  final VoidCallback? onSwitchToStudent;

  const _EmployeeHeaderCard({this.onSwitchToStudent});

  @override
  Widget build(BuildContext context) {
    return _EmployeeSectionCard(
      child: Column(
        children: [
          // ChakoraHub Logo â€” same asset path as the student login screen.
          Image.asset(
            'assets/images/logo.png',
            height: 72,
            errorBuilder: (context, error, stackTrace) => Container(
              height: 72,
              width: 72,
              decoration: BoxDecoration(
                color: EmployeePortalColors.primary.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.badge_rounded, size: 40, color: EmployeePortalColors.primary),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'ChakoraHub',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: EmployeePortalColors.primary,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'Truth is Beautiful',
            style: TextStyle(fontSize: 13, color: EmployeePortalColors.muted, fontStyle: FontStyle.italic),
          ),
          const SizedBox(height: 14),
          const Text(
            'Welcome back',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: EmployeePortalColors.text),
          ),
          const SizedBox(height: 2),
          const Text(
            'Employee Portal',
            style: TextStyle(fontSize: 12.5, color: EmployeePortalColors.muted),
          ),
          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: onSwitchToStudent ??
                () => Navigator.of(context).pushReplacementNamed('/portal'),
            icon: const Icon(Icons.swap_horiz_rounded, size: 18),
            label: const Text('Switch to Student Portal'),
          ),
        ],
      ),
    );
  }
}

class _EmployeeSecureLoginCard extends StatelessWidget {
  final int pinLength;
  final TextEditingController pinController;
  final FocusNode pinFocusNode;
  final bool isSubmitting;
  final String? errorText;
  final ValueChanged<String> onChanged;
  final VoidCallback onForgotPin;
  final VoidCallback onLoginWithPassword;
  final TextEditingController employeeIdController;
  final FocusNode employeeIdFocusNode;
  final String? employeeIdError;

  final bool isPasswordMode;
  final ValueChanged<bool> onModeChanged;
  final TextEditingController passwordController;
  final FocusNode passwordFocusNode;
  final bool obscurePassword;
  final VoidCallback onToggleObscurePassword;
  final VoidCallback onSubmitPassword;
  final bool hasDevicePin;
  final bool checkingPinStatus;
  final VoidCallback onCreatePinPressed;

  const _EmployeeSecureLoginCard({
    required this.pinLength,
    required this.pinController,
    required this.pinFocusNode,
    required this.isSubmitting,
    required this.errorText,
    required this.onChanged,
    required this.onForgotPin,
    required this.onLoginWithPassword,
    required this.employeeIdController,
    required this.employeeIdFocusNode,
    this.employeeIdError,
    required this.isPasswordMode,
    required this.onModeChanged,
    required this.passwordController,
    required this.passwordFocusNode,
    required this.obscurePassword,
    required this.onToggleObscurePassword,
    required this.onSubmitPassword,
    required this.hasDevicePin,
    required this.checkingPinStatus,
    required this.onCreatePinPressed,
  });

  @override
  Widget build(BuildContext context) {
    return _EmployeeSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Center(
            child: Text(
              'Secure Login',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: EmployeePortalColors.text,
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Mode Switcher: Secure PIN vs Password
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
                    onTap: () => onModeChanged(false),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: !isPasswordMode ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: !isPasswordMode
                            ? [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.06),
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
                            color: !isPasswordMode
                                ? EmployeePortalColors.primary
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: InkWell(
                    onTap: () => onModeChanged(true),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: isPasswordMode ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: isPasswordMode
                            ? [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.06),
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
                            color: isPasswordMode
                                ? EmployeePortalColors.primary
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

          // Employee ID Field
          EmployeeIdField(
            controller: employeeIdController,
            focusNode: employeeIdFocusNode,
            errorText: employeeIdError,
            onSubmitted: () {
              if (isPasswordMode) {
                passwordFocusNode.requestFocus();
              } else {
                pinFocusNode.requestFocus();
              }
            },
          ),
          const SizedBox(height: 16),

          if (!isPasswordMode) ...[
            if (!checkingPinStatus && !hasDevicePin) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: EmployeePortalColors.primary.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: EmployeePortalColors.primary.withValues(alpha: 0.25),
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
                        color: EmployeePortalColors.text,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Verify once with your Employee ID or Email & Password to create a 6-digit Secure PIN for quick login.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: EmployeePortalColors.muted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: onCreatePinPressed,
                        icon: const Icon(Icons.pin_outlined, size: 18),
                        label: const Text('Create Secure PIN'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: EmployeePortalColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          elevation: 0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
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
              onTap: () => pinFocusNode.requestFocus(),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    height: 0,
                    width: 0,
                    child: Opacity(
                      opacity: 0,
                      child: TextField(
                        controller: pinController,
                        focusNode: pinFocusNode,
                        autofocus: false,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(pinLength),
                        ],
                        onChanged: onChanged,
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(pinLength, (index) {
                      return AnimatedBuilder(
                        animation: pinController,
                        builder: (context, _) {
                          final isFilled = index < pinController.text.length;
                          return Container(
                            margin: const EdgeInsets.symmetric(horizontal: 6),
                            width: 16,
                            height: 16,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isFilled
                                  ? EmployeePortalColors.primary
                                  : Colors.transparent,
                              border: Border.all(
                                color: isFilled
                                    ? EmployeePortalColors.primary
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
              controller: passwordController,
              focusNode: passwordFocusNode,
              obscureText: obscurePassword,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => onSubmitPassword(),
              decoration: InputDecoration(
                hintText: 'Enter your password',
                prefixIcon: const Icon(Icons.lock_outline, size: 20),
                suffixIcon: IconButton(
                  icon: Icon(
                    obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                  ),
                  onPressed: onToggleObscurePassword,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(
                    color: EmployeePortalColors.primary,
                    width: 2,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: isSubmitting ? null : onSubmitPassword,
                style: ElevatedButton.styleFrom(
                  backgroundColor: EmployeePortalColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 0,
                ),
                child: isSubmitting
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

          if (isSubmitting && !isPasswordMode) ...[
            const SizedBox(height: 14),
            const Center(
              child: SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: EmployeePortalColors.primary,
                ),
              ),
            ),
          ],
          if (errorText != null) ...[
            const SizedBox(height: 10),
            Center(
              child: Text(
                errorText!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: EmployeePortalColors.danger,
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
                  onPressed: onForgotPin,
                  child: const Text('Forgot PIN'),
                ),
              ),
              Flexible(
                child: TextButton(
                  onPressed: () => onModeChanged(!isPasswordMode),
                  child: Text(
                    isPasswordMode ? 'Login with PIN' : 'Login with Email / Password',
                    textAlign: TextAlign.right,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _QuickAccessGrid extends StatelessWidget {
  final List<EmployeeQuickAccessItem> items;

  const _QuickAccessGrid({required this.items});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const _SectionDividerTitle(title: 'Quick Access'),
        const SizedBox(height: 14),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.5,
          children: [for (final item in items) _QuickAccessCard(item: item)],
        ),
      ],
    );
  }
}

class _QuickAccessCard extends StatelessWidget {
  final EmployeeQuickAccessItem item;
  const _QuickAccessCard({required this.item});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      elevation: 2,
      shadowColor: EmployeePortalColors.cardShadow,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: item.onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(item.icon, size: 28, color: EmployeePortalColors.primary),
              const SizedBox(height: 8),
              Text(
                item.label,
                style: const TextStyle(fontWeight: FontWeight.w700, color: EmployeePortalColors.text),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionDividerTitle extends StatelessWidget {
  final String title;
  const _SectionDividerTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: Divider(color: EmployeePortalColors.divider, thickness: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: EmployeePortalColors.text,
            ),
          ),
        ),
        const Expanded(child: Divider(color: EmployeePortalColors.divider, thickness: 1)),
      ],
    );
  }
}

class _AnnouncementsCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color iconColor;
  final Color dotColor;
  final bool isLoading;
  final List<AnnouncementItem> items;
  final String actionLabel;
  final VoidCallback onAction;

  const _AnnouncementsCard({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.dotColor,
    required this.isLoading,
    required this.items,
    required this.actionLabel,
    required this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return _EmployeeSectionCard(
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
                    color: EmployeePortalColors.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (isLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(16.0),
                child: CircularProgressIndicator(color: EmployeePortalColors.primary),
              ),
            )
          else if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8.0),
              child: Text(
                'Nothing to show right now.',
                style: TextStyle(color: EmployeePortalColors.muted),
              ),
            )
          else
            ...items.map((item) => Padding(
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
                          item.displayLabel,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: EmployeePortalColors.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                )),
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

class _GallerySection extends StatelessWidget {
  final List<String> images;
  final PageController controller;
  final int currentPage;
  final ValueChanged<int> onPageChanged;

  const _GallerySection({
    required this.images,
    required this.controller,
    required this.currentPage,
    required this.onPageChanged,
  });

  @override
  Widget build(BuildContext context) {
    if (images.isEmpty) return const SizedBox.shrink();

    return Column(
      children: [
        const _SectionDividerTitle(title: 'Gallery'),
        const SizedBox(height: 16),
        SizedBox(
          height: 200,
          child: PageView.builder(
            controller: controller,
            onPageChanged: onPageChanged,
            itemCount: images.length,
            itemBuilder: (context, index) {
              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  color: Colors.grey[300],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.asset(
                    images[index],
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => Container(
                      color: EmployeePortalColors.primary.withValues(alpha: 0.08),
                      alignment: Alignment.center,
                      child: const Icon(Icons.image_outlined, size: 40, color: EmployeePortalColors.muted),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(
            images.length,
            (index) => Container(
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: currentPage == index
                    ? EmployeePortalColors.primary
                    : Colors.grey[400],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _InternalJobsSection extends StatelessWidget {
  final VoidCallback onApply;
  final VoidCallback onTrackStatus;

  const _InternalJobsSection({
    required this.onApply,
    required this.onTrackStatus,
  });

  @override
  Widget build(BuildContext context) {
    return _EmployeeSectionCard(
      child: Column(
        children: [
          const Text(
            'Internal Job Openings',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: EmployeePortalColors.text,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: onApply,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: EmployeePortalColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text('Apply Now'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton(
                  onPressed: onTrackStatus,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: EmployeePortalColors.primary,
                    side: const BorderSide(color: EmployeePortalColors.primary),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text('Track Status'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SupportFooterSection extends StatelessWidget {
  final String phone;
  final String email;
  final String website;

  const _SupportFooterSection({
    required this.phone,
    required this.email,
    required this.website,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const _SectionDividerTitle(title: 'HR & IT Support'),
        const SizedBox(height: 16),
        Text(
          '$phone',
          style: const TextStyle(color: EmployeePortalColors.muted, fontSize: 14),
        ),
        const SizedBox(height: 8),
        Text(
          '$email',
          style: const TextStyle(color: EmployeePortalColors.muted, fontSize: 14),
        ),
        const SizedBox(height: 8),
        Text(
          '$website',
          style: const TextStyle(color: EmployeePortalColors.primary, fontSize: 14),
        ),
        const SizedBox(height: 16),
        const Text(
          '\u00A9 ChakoraHub',
          style: TextStyle(color: EmployeePortalColors.muted, fontSize: 12.5),
        ),
      ],
    );
  }
}

// =============================================================================
// PIN SETUP BOTTOM SHEET
// Collects a new 6-digit PIN + confirmation and POSTs to
// /employee/pin/setup. Shown right after password login when
// /employee/pin/status says pin_exists is false.
// =============================================================================

class _EmployeePinSetupSheet extends StatefulWidget {
  final int pinLength;
  final String employeeId;
  final String deviceId;
  final VoidCallback onSuccess;
  final VoidCallback onSkip;

  const _EmployeePinSetupSheet({
    required this.pinLength,
    required this.employeeId,
    required this.deviceId,
    required this.onSuccess,
    required this.onSkip,
  });

  @override
  State<_EmployeePinSetupSheet> createState() => _EmployeePinSetupSheetState();
}

class _EmployeePinSetupSheetState extends State<_EmployeePinSetupSheet> {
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
      final result = await LoginService().setupPin(
        deviceId: widget.deviceId,
        pin: pin,
      );
      if (!mounted) return;
      if (result.isSuccess) {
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
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: EmployeePortalColors.primary),
          ),
          const SizedBox(height: 6),
          const Text(
            'Set a PIN for quick login on this device.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: EmployeePortalColors.muted),
          ),
          const SizedBox(height: 20),
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: EmployeePortalColors.danger.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(_error!, style: const TextStyle(color: EmployeePortalColors.danger)),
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
            style: ElevatedButton.styleFrom(
              backgroundColor: EmployeePortalColors.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: _isSubmitting
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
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

// =============================================================================
// PASSWORD LOGIN BOTTOM SHEET
// POST /employee/login with username + password.
// =============================================================================

// _EmployeePasswordLoginSheet
// -----------------------------------------------------------------------
// Now uses Employee ID + PIN via LoginService (same as the main PIN card).
// The "Login with Password" button opens this sheet for users who prefer
// a modal flow, or who need to re-authenticate quickly.
// -----------------------------------------------------------------------
class _EmployeePasswordLoginSheet extends StatefulWidget {
  final Dio dio;
  final Future<void> Function(String employeeId) onSuccess;

  const _EmployeePasswordLoginSheet({required this.dio, required this.onSuccess});

  @override
  State<_EmployeePasswordLoginSheet> createState() => _EmployeePasswordLoginSheetState();
}

class _EmployeePasswordLoginSheetState extends State<_EmployeePasswordLoginSheet> {
  final _formKey = GlobalKey<FormState>();
  final _employeeIdController = TextEditingController();
  final _pinController = TextEditingController();
  bool _obscurePin = true;
  bool _isSubmitting = false;
  String? _error;
  final _loginService = LoginService();

  @override
  void dispose() {
    _employeeIdController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() { _isSubmitting = true; _error = null; });
    try {
      final result = await _loginService.login(
        employeeId: _employeeIdController.text.trim(),
        pin: _pinController.text.trim(),
      );
      if (!mounted) return;
      if (result.isSuccess) {
        await widget.onSuccess(result.session!.employeeId);
      } else {
        setState(() => _error = result.message);
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20, right: 20, top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Employee Login',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: EmployeePortalColors.primary,
              ),
            ),
            const SizedBox(height: 20),
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: EmployeePortalColors.danger.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: EmployeePortalColors.danger.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: EmployeePortalColors.danger, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _error!,
                        style: const TextStyle(color: EmployeePortalColors.danger, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            // Employee ID or Email field
            TextFormField(
              controller: _employeeIdController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Employee ID or Email',
                hintText: 'e.g. CH26016 or email@chakorahub.com',
                prefixIcon: Icon(Icons.badge_outlined),
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Please enter your Employee ID or Email' : null,
            ),
            const SizedBox(height: 14),
            // Password field (shown as text with toggle)
            TextFormField(
              controller: _pinController,
              obscureText: _obscurePin,
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: 'Password',
                hintText: 'Enter your password',
                prefixIcon: const Icon(Icons.lock_outline),
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePin ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => setState(() => _obscurePin = !_obscurePin),
                ),
              ),
              validator: (v) {
                if (v == null || v.trim().isEmpty) return 'Please enter your password';
                return null;
              },
            ),
            const SizedBox(height: 18),
            ElevatedButton(
              onPressed: _isSubmitting ? null : _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: EmployeePortalColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: _isSubmitting
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Login', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }
}


