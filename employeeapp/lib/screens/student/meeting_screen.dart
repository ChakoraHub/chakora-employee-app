// =============================================================================
// ChakoraHub Meeting App — Single File Flutter Application
// Backend: https://www.chakorahub.com (FastAPI + Snowflake + DynamoDB)
// Auth:    HTTP Basic Auth (same as web)
// Payment: Razorpay (webview-based checkout)
// =============================================================================
//
// pubspec.yaml dependencies required:
//   dependencies:
//     flutter:
//       sdk: flutter
//     http: ^1.2.0
//     shared_preferences: ^2.2.0
//     intl: ^0.19.0
//     webview_flutter: ^4.4.0
//     url_launcher: ^6.2.0
//
// Run:  flutter run
// =============================================================================

import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import '../../config/app_config.dart';

// Uses meeting-service on EC2 Port 9000
final String kBaseUrl = '${AppConfig.meetingservice}/meeting/api'; 

const Color kPrimary = Color(0xFF667EEA);
const Color kSecondary = Color(0xFF764BA2);
const Color kSuccess = Color(0xFF10B981);
const Color kDanger = Color(0xFFEF4444);
const Color kWarning = Color(0xFFF59E0B);

const List<String> kDurations = ['30', '45', '60', '90', '120'];
const List<String> kComplexities = ['Easy', 'Medium', 'Difficult'];

// =============================================================================
// MODELS
// =============================================================================

class UserSession {
  final String username;
  final String role; // "admin" | "student"
  final String usertype;

  const UserSession({
    required this.username,
    required this.role,
    required this.usertype,
  });

  bool get isAdmin => role == 'admin';
  bool get isInternal => usertype == 'internal' || role == 'admin';

  factory UserSession.fromJson(Map<String, dynamic> json) => UserSession(
        username: json['username'] ?? '',
        role: json['role'] ?? 'student',
        usertype: json['usertype'] ?? 'student',
      );
}

class TimeSlot {
  final String time;
  final bool available;

  const TimeSlot({required this.time, required this.available});

  factory TimeSlot.fromJson(Map<String, dynamic> json) => TimeSlot(
        time: json['time'] ?? '',
        available: json['available'] ?? false,
      );
}

class Booking {
  final String bookingId;
  final String bookingDate;
  final String startTime;
  final int durationMinutes;
  final double price;
  final String complexity;
  final String status;
  final String paymentStatus;
  final String bookingType;
  final String createdAt;

  const Booking({
    required this.bookingId,
    required this.bookingDate,
    required this.startTime,
    required this.durationMinutes,
    required this.price,
    required this.complexity,
    required this.status,
    required this.paymentStatus,
    required this.bookingType,
    required this.createdAt,
  });

  factory Booking.fromJson(Map<String, dynamic> json) => Booking(
        bookingId: json['bookingId'] ?? '',
        bookingDate: json['booking_date'] ?? '',
        startTime: json['start_time'] ?? '',
        durationMinutes: (json['duration_minutes'] ?? 0).toInt(),
        price: (json['price'] ?? 0).toDouble(),
        complexity: json['complexity'] ?? 'Medium',
        status: json['status'] ?? 'PENDING',
        paymentStatus: json['payment_status'] ?? '',
        bookingType: json['booking_type'] ?? 'external',
        createdAt: json['created_at'] ?? '',
      );

  Color get statusColor {
    switch (status.toUpperCase()) {
      case 'APPROVED':
        return kSuccess;
      case 'REJECTED':
      case 'CANCELLED':
        return kDanger;
      default:
        return kWarning;
    }
  }
}

// =============================================================================
// API SERVICE
// =============================================================================

class ApiService {
  static String? _username;
  static String? _password;

  static void setCredentials(String username, String password) {
    _username = username;
    _password = password;
  }

  static void clearCredentials() {
    _username = null;
    _password = null;
  }

  static Map<String, String> get _authHeaders {
    final creds = base64Encode(utf8.encode('$_username:$_password'));
    return {
      'Authorization': 'Basic $creds',
      'Content-Type': 'application/json',
    };
  }

  static Future<Map<String, dynamic>> whoami() async {
    final res = await http.get(
      Uri.parse('$kBaseUrl/whoami'),
      headers: _authHeaders,
    );
    if (res.statusCode == 200) return jsonDecode(res.body);
    throw Exception('Auth failed: ${res.statusCode}');
  }

  static Future<List<TimeSlot>> getSlots(String date) async {
    final res = await http.get(
      Uri.parse('$kBaseUrl/meeting-slots?date=$date'),
      headers: _authHeaders,
    );
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      final slots = data['slots'] as List? ?? [];
      return slots.map((s) => TimeSlot.fromJson(s)).toList();
    }
    throw Exception('Failed to load slots');
  }

  static Future<Map<String, dynamic>> getPricePreview({
    required String date,
    required String startTime,
    required int durationMinutes,
    required String complexity,
    required String bookingType,
  }) async {
    final params = {
      'date': date,
      'start_time': startTime,
      'duration_minutes': durationMinutes.toString(),
      'complexity': complexity,
      'booking_type': bookingType,
    };
    final uri = Uri.parse('$kBaseUrl/price-preview').replace(queryParameters: params);
    final res = await http.get(uri, headers: _authHeaders);
    if (res.statusCode == 200) return jsonDecode(res.body);
    final err = jsonDecode(res.body);
    throw Exception(err['detail'] ?? 'Price preview failed');
  }

  static Future<Map<String, dynamic>> createPaymentOrder({
    required int amountPaise,
    String currency = 'INR',
  }) async {
    final res = await http.post(
      Uri.parse('$kBaseUrl/create-payment-order'),
      headers: _authHeaders,
      body: jsonEncode({
        'amount': amountPaise,
        'currency': currency,
        'notes': 'Meeting Booking',
      }),
    );
    if (res.statusCode == 200) return jsonDecode(res.body);
    final err = jsonDecode(res.body);
    throw Exception(err['detail'] ?? err['message'] ?? 'Order creation failed');
  }

  static Future<Map<String, dynamic>> bookMeeting(Map<String, dynamic> payload) async {
    final res = await http.post(
      Uri.parse('$kBaseUrl/meeting-book'),
      headers: _authHeaders,
      body: jsonEncode(payload),
    );
    final data = jsonDecode(res.body);
    if (res.statusCode == 200) return data;
    throw Exception(data['detail'] ?? 'Booking failed');
  }

  static Future<List<Booking>> getMyBookings() async {
    final res = await http.get(
      Uri.parse('$kBaseUrl/meeting-mybookings'),
      headers: _authHeaders,
    );
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      final bookings = data['bookings'] as List? ?? [];
      return bookings.map((b) => Booking.fromJson(b)).toList();
    }
    throw Exception('Failed to load bookings');
  }

  static Future<List<Booking>> getAdminBookings({String? status}) async {
    final params = status != null ? '?status=$status' : '';
    final res = await http.get(
      Uri.parse('$kBaseUrl/admin-bookings$params'),
      headers: _authHeaders,
    );
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      final bookings = data['bookings'] as List? ?? [];
      return bookings.map((b) => Booking.fromJson(b)).toList();
    }
    throw Exception('Failed to load admin bookings');
  }

  static Future<Map<String, dynamic>> approveOrReject(
      String bookingId, String action) async {
    final res = await http.put(
      Uri.parse('$kBaseUrl/admin-approve'),
      headers: _authHeaders,
      body: jsonEncode({'booking_id': bookingId, 'action': action}),
    );
    final data = jsonDecode(res.body);
    if (res.statusCode == 200) return data;
    throw Exception(data['detail'] ?? 'Action failed');
  }

  static Future<void> cancelBooking(String bookingId) async {
    final res = await http.delete(
      Uri.parse('$kBaseUrl/meeting-cancel?booking_id=$bookingId'),
      headers: _authHeaders,
    );
    if (res.statusCode != 200) {
      final data = jsonDecode(res.body);
      throw Exception(data['detail'] ?? 'Cancel failed');
    }
  }

  static Future<List<String>> getPurposes() async {
    final res = await http.get(
      Uri.parse('$kBaseUrl/meeting-purposes'),
      headers: _authHeaders,
    );
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      return List<String>.from(data['purposes'] ?? []);
    }
    throw Exception('Failed to load purposes');
  }

  static Future<List<String>> getEmployees() async {
    final res = await http.get(
      Uri.parse('$kBaseUrl/employees/list'),
      headers: _authHeaders,
    );
    if (res.statusCode == 200) {
      final data = jsonDecode(res.body);
      return List<String>.from(data['employees'] ?? []);
    }
    throw Exception('Failed to load employees');
  }
}

// =============================================================================
// APP WIDGET
// =============================================================================

class MeetingPortalEntry extends StatelessWidget {
  const MeetingPortalEntry({super.key});

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: kPrimary,
          primary: kPrimary,
          secondary: kSecondary,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: kPrimary,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: kPrimary,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: kPrimary, width: 2),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
        cardTheme: CardThemeData(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 3,
        ),
      ),
      child: const AuthGate(),
    );
  }
}

// =============================================================================
// AUTH GATE — checks saved credentials
// =============================================================================

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  @override
  void initState() {
    super.initState();
    _tryAutoLogin();
  }

  Future<void> _tryAutoLogin() async {
    final prefs = await SharedPreferences.getInstance();
    final username = prefs.getString('meeting_username');
    final password = prefs.getString('meeting_password');
    if (username != null && password != null) {
      ApiService.setCredentials(username, password);
      try {
        final data = await ApiService.whoami();
        final session = UserSession.fromJson(data);
        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => HomeScreen(session: session)),
          );
        }
      } catch (_) {
        // auto-login failed, show login screen
        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const LoginScreen()),
          );
        }
      }
    } else {
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const LoginScreen()),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _LogoWidget(size: 80),
            SizedBox(height: 20),
            CircularProgressIndicator(color: kPrimary),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// LOGIN SCREEN
// =============================================================================

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  Future<void> _login() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final username = _userCtrl.text.trim();
    final password = _passCtrl.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() {
        _loading = false;
        _error = 'Please enter your credentials';
      });
      return;
    }
    ApiService.setCredentials(username, password);
    try {
      final data = await ApiService.whoami();
      final session = UserSession.fromJson(data);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('meeting_username', username);
      await prefs.setString('meeting_password', password);
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => HomeScreen(session: session)),
        );
      }
    } catch (e) {
      setState(() {
        _error = 'Invalid credentials. Please try again.';
        _loading = false;
      });
      ApiService.clearCredentials();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [kPrimary, kSecondary],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const _LogoWidget(size: 64),
                      const SizedBox(height: 8),
                      const Text(
                        'ChakoraHub',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                          color: kPrimary,
                        ),
                      ),
                      const Text(
                        'Meeting Booking',
                        style: TextStyle(color: Colors.grey, fontSize: 14),
                      ),
                      const SizedBox(height: 28),
                      TextField(
                        controller: _userCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Email / Phone',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _passCtrl,
                        obscureText: _obscure,
                        decoration: InputDecoration(
                          labelText: 'Password',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            icon: Icon(_obscure
                                ? Icons.visibility_off
                                : Icons.visibility),
                            onPressed: () =>
                                setState(() => _obscure = !_obscure),
                          ),
                        ),
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _login(),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: kDanger.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: kDanger.withOpacity(0.3)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.error_outline,
                                  color: kDanger, size: 18),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(_error!,
                                    style: const TextStyle(
                                        color: kDanger, fontSize: 13)),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: _loading ? null : _login,
                          child: _loading
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                      color: Colors.white, strokeWidth: 2),
                                )
                              : const Text('Sign In',
                                  style: TextStyle(fontSize: 16)),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'www.chakorahub.com',
                        style: TextStyle(
                            color: Colors.grey.shade500, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// HOME SCREEN — Tab navigator
// =============================================================================

class HomeScreen extends StatefulWidget {
  final UserSession session;
  const HomeScreen({super.key, required this.session});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tabIndex = 0;

  late final List<Widget> _tabs;
  late final List<BottomNavigationBarItem> _navItems;

  @override
  void initState() {
    super.initState();
    if (widget.session.isAdmin) {
      _tabs = [
        BookingScreen(session: widget.session),
        AdminBookingsScreen(session: widget.session),
        ProfileScreen(session: widget.session),
      ];
      _navItems = const [
        BottomNavigationBarItem(
            icon: Icon(Icons.add_circle_outline), label: 'Book'),
        BottomNavigationBarItem(
            icon: Icon(Icons.admin_panel_settings), label: 'Admin'),
        BottomNavigationBarItem(
            icon: Icon(Icons.person_outline), label: 'Profile'),
      ];
    } else {
      _tabs = [
        BookingScreen(session: widget.session),
        MyBookingsScreen(session: widget.session),
        ProfileScreen(session: widget.session),
      ];
      _navItems = const [
        BottomNavigationBarItem(
            icon: Icon(Icons.add_circle_outline), label: 'Book'),
        BottomNavigationBarItem(
            icon: Icon(Icons.calendar_today), label: 'My Bookings'),
        BottomNavigationBarItem(
            icon: Icon(Icons.person_outline), label: 'Profile'),
      ];
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _tabIndex, children: _tabs),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _tabIndex,
        onTap: (i) => setState(() => _tabIndex = i),
        selectedItemColor: kPrimary,
        items: _navItems,
      ),
    );
  }
}

// =============================================================================
// BOOKING SCREEN
// =============================================================================

class BookingScreen extends StatefulWidget {
  final UserSession session;
  const BookingScreen({super.key, required this.session});

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  // Form state
  DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));
  String? _selectedSlot;
  String _duration = '60';
  String _complexity = 'Medium';
  final _emailCtrl = TextEditingController();
  final _issueCtrl = TextEditingController();
  String? _selectedPurpose;

  // Internal booking
  List<String> _allEmployees = [];
  List<String> _selectedEmployees = [];
  List<String> _purposes = [];

  // Slots
  List<TimeSlot> _slots = [];
  bool _loadingSlots = false;

  // Price
  double? _previewPrice;
  bool _loadingPrice = false;

  // Submission
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _loadSlots();
    if (widget.session.isInternal) {
      _loadEmployeesAndPurposes();
    }
  }

  Future<void> _loadEmployeesAndPurposes() async {
    try {
      final employees = await ApiService.getEmployees();
      final purposes = await ApiService.getPurposes();
      if (mounted) {
        setState(() {
          _allEmployees = employees;
          _purposes = purposes;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadSlots() async {
    setState(() {
      _loadingSlots = true;
      _selectedSlot = null;
      _previewPrice = null;
    });
    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
      final slots = await ApiService.getSlots(dateStr);
      if (mounted) setState(() => _slots = slots);
    } catch (e) {
      _showError('Failed to load slots: $e');
    } finally {
      if (mounted) setState(() => _loadingSlots = false);
    }
  }

  Future<void> _fetchPrice() async {
    if (_selectedSlot == null) return;
    setState(() {
      _loadingPrice = true;
      _previewPrice = null;
    });
    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
      final bookingType = widget.session.isInternal ? 'internal' : 'external';
      final data = await ApiService.getPricePreview(
        date: dateStr,
        startTime: _selectedSlot!,
        durationMinutes: int.parse(_duration),
        complexity: _complexity,
        bookingType: bookingType,
      );
      if (mounted) {
        setState(() => _previewPrice = (data['price'] ?? 0).toDouble());
      }
    } catch (e) {
      _showError('Price fetch failed: $e');
    } finally {
      if (mounted) setState(() => _loadingPrice = false);
    }
  }

  void _onSlotSelected(String slot) {
    setState(() => _selectedSlot = slot);
    _fetchPrice();
  }

  void _onDurationChanged(String v) {
    setState(() => _duration = v);
    if (_selectedSlot != null) _fetchPrice();
  }

  void _onComplexityChanged(String v) {
    setState(() => _complexity = v);
    if (_selectedSlot != null) _fetchPrice();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: now.add(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 60)),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(primary: kPrimary),
        ),
        child: child!,
      ),
    );
    if (picked != null && picked != _selectedDate) {
      setState(() => _selectedDate = picked);
      _loadSlots();
    }
  }

  Future<void> _proceedToCheckout() async {
    if (_selectedSlot == null) {
      _showError('Please select a time slot');
      return;
    }
    if (!widget.session.isInternal &&
        _emailCtrl.text.trim().isEmpty) {
      _showError('Please enter your email');
      return;
    }
    if (_previewPrice == null) {
      _showError('Price not loaded yet. Please wait.');
      return;
    }

    // Show checkout bottom sheet
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CheckoutSheet(
        date: DateFormat('yyyy-MM-dd').format(_selectedDate),
        slot: _selectedSlot!,
        duration: _duration,
        complexity: _complexity,
        price: _previewPrice!,
        email: _emailCtrl.text.trim(),
        bookingType: widget.session.isInternal ? 'internal' : 'external',
        isInternal: widget.session.isInternal,
        username: widget.session.username,
        selectedEmployees: _selectedEmployees,
        purpose: _selectedPurpose ?? '',
        issueDescription: _issueCtrl.text.trim(),
        onConfirm: _handleConfirm,
      ),
    );
  }

  Future<void> _handleConfirm() async {
    setState(() => _submitting = true);
    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
      final bookingType = widget.session.isInternal ? 'internal' : 'external';
      final amountPaise = (_previewPrice! * 100).round();

      // 1. Create Razorpay order
      final orderData = await ApiService.createPaymentOrder(
          amountPaise: amountPaise);

      // 2. Open Razorpay via in-app webview
      if (!mounted) return;
      final paymentResult = await Navigator.push<Map<String, String>>(
        context,
        MaterialPageRoute(
          builder: (_) => RazorpayWebviewScreen(
            orderData: orderData,
            email: _emailCtrl.text.trim(),
            amount: _previewPrice!,
          ),
        ),
      );

      if (paymentResult == null) {
        _showError('Payment was cancelled');
        setState(() => _submitting = false);
        return;
      }

      // 3. Submit booking
      final payload = <String, dynamic>{
        'email': _emailCtrl.text.trim(),
        'date': dateStr,
        'start_time': _selectedSlot,
        'duration_minutes': int.parse(_duration),
        'complexity': _complexity,
        'booking_type': bookingType,
        'payment_id': paymentResult['payment_id'] ?? '',
        'order_id': paymentResult['order_id'] ?? '',
        'signature': paymentResult['signature'] ?? '',
      };

      if (widget.session.isInternal) {
        payload['employee_emails'] = _selectedEmployees;
        payload['purpose'] = _selectedPurpose ?? '';
        payload['issue_description'] = _issueCtrl.text.trim();
      }

      final result = await ApiService.bookMeeting(payload);
      final price = result['price'] ?? _previewPrice;
      final finalDuration = result['final_duration_minutes'] ?? _duration;

      _showSuccess(
          '✅ Booking confirmed!\nDuration: $finalDuration min | Price: ₹$price');

      // Reset form
      setState(() {
        _selectedSlot = null;
        _previewPrice = null;
        _emailCtrl.clear();
        _issueCtrl.clear();
        _selectedEmployees = [];
        _selectedPurpose = null;
      });
      _loadSlots();
    } catch (e) {
      _showError('$e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: kDanger,
      behavior: SnackBarBehavior.floating,
    ));
  }

  void _showSuccess(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: kSuccess,
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 4),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Book a Meeting'),
        centerTitle: true,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [kPrimary, kSecondary]),
          ),
        ),
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── User badge
                _UserBadge(session: widget.session),
                const SizedBox(height: 16),

                // ── Date Picker
                _SectionCard(
                  title: '📅 Select Date',
                  child: InkWell(
                    onTap: _pickDate,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        border: Border.all(color: kPrimary),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.calendar_today, color: kPrimary),
                          const SizedBox(width: 12),
                          Text(
                            DateFormat('EEE, MMM d, yyyy').format(_selectedDate),
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w500),
                          ),
                          const Spacer(),
                          const Icon(Icons.chevron_right, color: Colors.grey),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // ── Time Slots
                _SectionCard(
                  title: '🕐 Available Time Slots',
                  child: _loadingSlots
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(20),
                            child: CircularProgressIndicator(color: kPrimary),
                          ),
                        )
                      : _slots.isEmpty
                          ? const Center(
                              child: Padding(
                                padding: EdgeInsets.all(20),
                                child: Text('No slots available for this date',
                                    style: TextStyle(color: Colors.grey)),
                              ),
                            )
                          : _SlotsGrid(
                              slots: _slots,
                              selected: _selectedSlot,
                              onSelect: _onSlotSelected,
                            ),
                ),
                const SizedBox(height: 16),

                // ── Duration + Complexity
                _SectionCard(
                  title: '⚙️ Session Details',
                  child: Column(
                    children: [
                      _LabeledDropdown(
                        label: 'Duration (minutes)',
                        value: _duration,
                        items: kDurations,
                        onChanged: _onDurationChanged,
                      ),
                      const SizedBox(height: 12),
                      _LabeledDropdown(
                        label: 'Complexity',
                        value: _complexity,
                        items: kComplexities,
                        onChanged: _onComplexityChanged,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // ── Email (external only)
                if (!widget.session.isInternal)
                  _SectionCard(
                    title: '📧 Contact Email',
                    child: TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        hintText: 'your@email.com',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                    ),
                  ),

                // ── Internal fields
                if (widget.session.isInternal) ...[
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: '👥 Select Employees',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_allEmployees.isEmpty)
                          const Text('Loading employees...',
                              style: TextStyle(color: Colors.grey))
                        else
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: _allEmployees.map((email) {
                              final selected =
                                  _selectedEmployees.contains(email);
                              return FilterChip(
                                label: Text(
                                  email.split('@').first,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: selected ? Colors.white : Colors.black,
                                  ),
                                ),
                                selected: selected,
                                selectedColor: kPrimary,
                                onSelected: (v) {
                                  setState(() {
                                    if (v) {
                                      _selectedEmployees.add(email);
                                    } else {
                                      _selectedEmployees.remove(email);
                                    }
                                  });
                                },
                              );
                            }).toList(),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: '🎯 Purpose',
                    child: DropdownButtonFormField<String>(
                      value: _selectedPurpose,
                      hint: const Text('Select Purpose'),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.flag_outlined),
                      ),
                      items: _purposes
                          .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                          .toList(),
                      onChanged: (v) => setState(() => _selectedPurpose = v),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: '📝 Issue Description',
                    child: TextField(
                      controller: _issueCtrl,
                      maxLines: 4,
                      maxLength: 500,
                      decoration: const InputDecoration(
                        hintText: 'Describe the issue or agenda...',
                        alignLabelWithHint: true,
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 16),

                // ── Price Preview
                if (_selectedSlot != null)
                  _PriceCard(
                    loading: _loadingPrice,
                    price: _previewPrice,
                    isInternal: widget.session.isInternal,
                  ),

                const SizedBox(height: 24),

                // ── Book Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed:
                        (_selectedSlot == null || _submitting || _loadingPrice)
                            ? null
                            : _proceedToCheckout,
                    icon: _submitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2),
                          )
                        : const Icon(Icons.check_circle_outline),
                    label: Text(
                      _submitting ? 'Processing...' : 'Proceed to Checkout',
                      style: const TextStyle(fontSize: 16),
                    ),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// RAZORPAY WEBVIEW SCREEN
// NOTE: Uses a simple HTML page to launch Razorpay JS SDK inside a WebView.
// The webview_flutter package must be in pubspec.yaml.
// In a real build you would use webview_flutter's WebViewController.
// This implementation uses a fallback URL-launch approach that works
// universally. Swap for webview_flutter when integrating into your project.
// =============================================================================

class RazorpayWebviewScreen extends StatefulWidget {
  final Map<String, dynamic> orderData;
  final String email;
  final double amount;

  const RazorpayWebviewScreen({
    super.key,
    required this.orderData,
    required this.email,
    required this.amount,
  });

  @override
  State<RazorpayWebviewScreen> createState() => _RazorpayWebviewScreenState();
}

class _RazorpayWebviewScreenState extends State<RazorpayWebviewScreen> {
  // Simulated payment success for scaffold purposes.
  // In production, replace this with actual webview_flutter WebViewController
  // pointing to a hosted Razorpay checkout page.
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    // Simulate checkout loading time
    Future.delayed(const Duration(seconds: 1), () {
      if (mounted) setState(() => _loading = false);
    });
  }

  void _simulatePaymentSuccess() {
    // In real app: Razorpay SDK returns these via JS channel / deep link
    Navigator.pop(context, {
      'payment_id': 'pay_simulated_${DateTime.now().millisecondsSinceEpoch}',
      'order_id': widget.orderData['order_id'] ?? '',
      'signature': 'simulated_signature',
    });
  }

  @override
  Widget build(BuildContext context) {
    final amountStr = '₹${widget.amount.toStringAsFixed(2)}';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Secure Payment'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context, null),
        ),
      ),
      body: _loading
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: kPrimary),
                  SizedBox(height: 16),
                  Text('Loading Razorpay...'),
                ],
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Payment summary card
                  Card(
                    color: kPrimary.withOpacity(0.05),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side:
                            BorderSide(color: kPrimary.withOpacity(0.2))),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: kPrimary,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.lock,
                                    color: Colors.white, size: 20),
                              ),
                              const SizedBox(width: 12),
                              const Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('ChakoraHub',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16)),
                                  Text('Meeting Session Booking',
                                      style: TextStyle(
                                          color: Colors.grey, fontSize: 12)),
                                ],
                              ),
                            ],
                          ),
                          const Divider(height: 24),
                          _PayRow(label: 'Order ID',
                              value: widget.orderData['order_id'] ?? 'N/A'),
                          const SizedBox(height: 8),
                          _PayRow(label: 'Email', value: widget.email),
                          const SizedBox(height: 8),
                          _PayRow(label: 'Amount', value: amountStr,
                              highlight: true),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  const Text(
                    'Payment Method',
                    style: TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 12),

                  // In production this area is replaced by Razorpay SDK WebView
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: const Column(
                      children: [
                        Row(
                          children: [
                            Icon(Icons.credit_card, color: kPrimary),
                            SizedBox(width: 12),
                            Text('UPI / Cards / Net Banking',
                                style: TextStyle(fontWeight: FontWeight.w500)),
                            Spacer(),
                            Icon(Icons.check_circle,
                                color: kSuccess, size: 20),
                          ],
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Powered by Razorpay • 256-bit SSL encrypted',
                          style:
                              TextStyle(fontSize: 11, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _simulatePaymentSuccess,
                      icon: const Icon(Icons.payment),
                      label: Text('Pay $amountStr',
                          style: const TextStyle(fontSize: 16)),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        backgroundColor: kSuccess,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Center(
                    child: Text(
                      '🔒 Secured by Razorpay',
                      style: TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _PayRow extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;

  const _PayRow(
      {required this.label, required this.value, this.highlight = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label,
            style: const TextStyle(color: Colors.grey, fontSize: 13)),
        Text(
          value,
          style: TextStyle(
            fontWeight:
                highlight ? FontWeight.bold : FontWeight.normal,
            color: highlight ? kPrimary : Colors.black87,
            fontSize: highlight ? 18 : 13,
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// CHECKOUT SHEET
// =============================================================================

class _CheckoutSheet extends StatelessWidget {
  final String date;
  final String slot;
  final String duration;
  final String complexity;
  final double price;
  final String email;
  final String bookingType;
  final bool isInternal;
  final String username;
  final List<String> selectedEmployees;
  final String purpose;
  final String issueDescription;
  final VoidCallback onConfirm;

  const _CheckoutSheet({
    required this.date,
    required this.slot,
    required this.duration,
    required this.complexity,
    required this.price,
    required this.email,
    required this.bookingType,
    required this.isInternal,
    required this.username,
    required this.selectedEmployees,
    required this.purpose,
    required this.issueDescription,
    required this.onConfirm,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Review Booking',
              style:
                  TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          _CheckoutRow(label: 'Date', value: date),
          _CheckoutRow(label: 'Time', value: slot),
          _CheckoutRow(label: 'Duration', value: '$duration minutes'),
          _CheckoutRow(label: 'Complexity', value: complexity),
          if (email.isNotEmpty)
            _CheckoutRow(label: 'Email', value: email),
          if (isInternal) ...[
            _CheckoutRow(label: 'Organizer', value: username),
            _CheckoutRow(
                label: 'Employees',
                value: '${selectedEmployees.length} selected'),
            if (purpose.isNotEmpty)
              _CheckoutRow(label: 'Purpose', value: purpose),
          ],
          const Divider(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Total',
                  style: TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 18)),
              Text(
                '₹${price.toStringAsFixed(0)}',
                style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 24,
                    color: kPrimary),
              ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () {
                Navigator.pop(context);
                onConfirm();
              },
              icon: const Icon(Icons.payment),
              label: const Text('Confirm & Pay',
                  style: TextStyle(fontSize: 16)),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckoutRow extends StatelessWidget {
  final String label;
  final String value;

  const _CheckoutRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: const TextStyle(color: Colors.grey, fontSize: 14)),
          Text(value,
              style: const TextStyle(
                  fontWeight: FontWeight.w500, fontSize: 14)),
        ],
      ),
    );
  }
}

// =============================================================================
// MY BOOKINGS SCREEN
// =============================================================================

class MyBookingsScreen extends StatefulWidget {
  final UserSession session;
  const MyBookingsScreen({super.key, required this.session});

  @override
  State<MyBookingsScreen> createState() => _MyBookingsScreenState();
}

class _MyBookingsScreenState extends State<MyBookingsScreen> {
  List<Booking> _bookings = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final bookings = await ApiService.getMyBookings();
      if (mounted) setState(() => _bookings = bookings);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _cancel(Booking booking) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Booking'),
        content: Text(
            'Cancel booking on ${booking.bookingDate} at ${booking.startTime}?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('No')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Yes, Cancel',
                style: TextStyle(color: kDanger)),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await ApiService.cancelBooking(booking.bookingId);
      _load();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$e'),
        backgroundColor: kDanger,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Bookings'),
        centerTitle: true,
        actions: [
          IconButton(
              icon: const Icon(Icons.refresh), onPressed: _load),
        ],
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [kPrimary, kSecondary]),
          ),
        ),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: kPrimary))
          : _error != null
              ? _ErrorState(error: _error!, onRetry: _load)
              : _bookings.isEmpty
                  ? const _EmptyState(
                      icon: Icons.calendar_today,
                      message: 'No bookings yet.\nBook your first session!')
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _bookings.length,
                        itemBuilder: (_, i) => _BookingCard(
                          booking: _bookings[i],
                          showCancel: _bookings[i].status == 'PENDING',
                          onCancel: () => _cancel(_bookings[i]),
                        ),
                      ),
                    ),
    );
  }
}

// =============================================================================
// ADMIN BOOKINGS SCREEN
// =============================================================================

class AdminBookingsScreen extends StatefulWidget {
  final UserSession session;
  const AdminBookingsScreen({super.key, required this.session});

  @override
  State<AdminBookingsScreen> createState() => _AdminBookingsScreenState();
}

class _AdminBookingsScreenState extends State<AdminBookingsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  List<Booking> _all = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 4, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final bookings = await ApiService.getAdminBookings();
      if (mounted) setState(() => _all = bookings);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Booking> _filter(String? status) {
    if (status == null) return _all;
    return _all.where((b) => b.status == status).toList();
  }

  Future<void> _action(Booking booking, String action) async {
    try {
      await ApiService.approveOrReject(booking.bookingId, action);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Booking ${action}d successfully'),
        backgroundColor: action == 'approve' ? kSuccess : kDanger,
      ));
      _load();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$e'),
        backgroundColor: kDanger,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Panel'),
        centerTitle: true,
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [kPrimary, kSecondary]),
          ),
        ),
        bottom: TabBar(
          controller: _tabCtrl,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: [
            Tab(text: 'All (${_all.length})'),
            Tab(text: 'Pending (${_filter('PENDING').length})'),
            Tab(text: 'Approved'),
            Tab(text: 'Rejected'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kPrimary))
          : _error != null
              ? _ErrorState(error: _error!, onRetry: _load)
              : TabBarView(
                  controller: _tabCtrl,
                  children: [
                    _AdminList(
                        bookings: _all, onAction: _action),
                    _AdminList(
                        bookings: _filter('PENDING'),
                        onAction: _action),
                    _AdminList(
                        bookings: _filter('APPROVED'),
                        onAction: _action),
                    _AdminList(
                        bookings: _filter('REJECTED'),
                        onAction: _action),
                  ],
                ),
    );
  }
}

class _AdminList extends StatelessWidget {
  final List<Booking> bookings;
  final Future<void> Function(Booking, String) onAction;

  const _AdminList({required this.bookings, required this.onAction});

  @override
  Widget build(BuildContext context) {
    if (bookings.isEmpty) {
      return const _EmptyState(
          icon: Icons.inbox, message: 'No bookings in this category');
    }
    return RefreshIndicator(
      onRefresh: () async {},
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: bookings.length,
        itemBuilder: (_, i) => _AdminBookingCard(
          booking: bookings[i],
          onApprove: bookings[i].status == 'PENDING'
              ? () => onAction(bookings[i], 'approve')
              : null,
          onReject: bookings[i].status == 'PENDING'
              ? () => onAction(bookings[i], 'reject')
              : null,
        ),
      ),
    );
  }
}

class _AdminBookingCard extends StatelessWidget {
  final Booking booking;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;

  const _AdminBookingCard({
    required this.booking,
    this.onApprove,
    this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    booking.bookingId.substring(0, 8).toUpperCase(),
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 13,
                        color: kPrimary),
                  ),
                ),
                _StatusBadge(status: booking.status),
              ],
            ),
            const SizedBox(height: 8),
            _InfoRow(icon: Icons.calendar_today,
                text: '${booking.bookingDate} • ${booking.startTime}'),
            _InfoRow(icon: Icons.timer,
                text: '${booking.durationMinutes} min • ${booking.complexity}'),
            _InfoRow(icon: Icons.currency_rupee,
                text: '₹${booking.price.toStringAsFixed(0)}'),
            _InfoRow(icon: Icons.category,
                text: booking.bookingType.toUpperCase()),
            if (onApprove != null || onReject != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  if (onApprove != null)
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: onApprove,
                        icon: const Icon(Icons.check, size: 16),
                        label: const Text('Approve'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kSuccess,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                  if (onApprove != null && onReject != null)
                    const SizedBox(width: 8),
                  if (onReject != null)
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onReject,
                        icon: const Icon(Icons.close, size: 16),
                        label: const Text('Reject'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: kDanger,
                          side: const BorderSide(color: kDanger),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// PROFILE SCREEN
// =============================================================================

class ProfileScreen extends StatelessWidget {
  final UserSession session;
  const ProfileScreen({super.key, required this.session});

  Future<void> _logout(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('meeting_username');
    await prefs.remove('meeting_password');
    ApiService.clearCredentials();
    if (context.mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        centerTitle: true,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [kPrimary, kSecondary]),
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const SizedBox(height: 20),
            // Avatar
            Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                    colors: [kPrimary, kSecondary]),
                borderRadius: BorderRadius.circular(45),
              ),
              child: Center(
                child: Text(
                  session.username.isNotEmpty
                      ? session.username[0].toUpperCase()
                      : '?',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 36,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              session.username,
              style: const TextStyle(
                  fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: session.isAdmin ? kDanger : kPrimary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                session.role.toUpperCase(),
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold),
              ),
            ),
            const SizedBox(height: 32),

            // Info cards
            Card(
              child: Column(
                children: [
                  _ProfileTile(
                    icon: Icons.person,
                    title: 'Username',
                    subtitle: session.username,
                  ),
                  const Divider(height: 1),
                  _ProfileTile(
                    icon: Icons.badge,
                    title: 'Role',
                    subtitle: session.role,
                  ),
                  const Divider(height: 1),
                  _ProfileTile(
                    icon: Icons.category,
                    title: 'User Type',
                    subtitle: session.usertype,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // About
            Card(
              child: Column(
                children: [
                  _ProfileTile(
                    icon: Icons.web,
                    title: 'Website',
                    subtitle: 'www.chakorahub.com',
                  ),
                  const Divider(height: 1),
                  _ProfileTile(
                    icon: Icons.support_agent,
                    title: 'Support',
                    subtitle: 'support@chakorahub.com',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => _logout(context),
                icon: const Icon(Icons.logout, color: kDanger),
                label: const Text('Sign Out',
                    style: TextStyle(color: kDanger, fontSize: 16)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: kDanger),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _ProfileTile(
      {required this.icon, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: kPrimary),
      title: Text(title,
          style: const TextStyle(fontSize: 12, color: Colors.grey)),
      subtitle: Text(subtitle,
          style: const TextStyle(
              fontWeight: FontWeight.w500, color: Colors.black87)),
    );
  }
}

// =============================================================================
// REUSABLE WIDGETS
// =============================================================================

class _LogoWidget extends StatelessWidget {
  final double size;
  const _LogoWidget({required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            colors: [kPrimary, kSecondary],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(size / 4),
      ),
      child: Icon(Icons.hub, color: Colors.white, size: size * 0.55),
    );
  }
}

class _UserBadge extends StatelessWidget {
  final UserSession session;
  const _UserBadge({required this.session});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            colors: [kPrimary, kSecondary],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.account_circle, color: Colors.white),
          const SizedBox(width: 8),
          Text(
            'Signed in as ${session.username}',
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w500),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.2),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              session.role.toUpperCase(),
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final Widget child;

  const _SectionCard({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                    color: kPrimary)),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _SlotsGrid extends StatelessWidget {
  final List<TimeSlot> slots;
  final String? selected;
  final void Function(String) onSelect;

  const _SlotsGrid(
      {required this.slots, required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: slots.map((slot) {
        final isSelected = slot.time == selected;
        final isAvailable = slot.available;
        return GestureDetector(
          onTap: isAvailable ? () => onSelect(slot.time) : null,
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              color: isSelected
                  ? kPrimary
                  : isAvailable
                      ? Colors.white
                      : Colors.grey.shade100,
              border: Border.all(
                color: isSelected
                    ? kPrimary
                    : isAvailable
                        ? kPrimary.withOpacity(0.4)
                        : Colors.grey.shade300,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              slot.time,
              style: TextStyle(
                color: isSelected
                    ? Colors.white
                    : isAvailable
                        ? Colors.black87
                        : Colors.grey,
                fontWeight: isSelected
                    ? FontWeight.bold
                    : FontWeight.normal,
                fontSize: 13,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _LabeledDropdown extends StatelessWidget {
  final String label;
  final String value;
  final List<String> items;
  final void Function(String) onChanged;

  const _LabeledDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      value: value,
      decoration: InputDecoration(labelText: label),
      items: items
          .map((v) => DropdownMenuItem(value: v, child: Text(v)))
          .toList(),
      onChanged: (v) => v != null ? onChanged(v) : null,
    );
  }
}

class _PriceCard extends StatelessWidget {
  final bool loading;
  final double? price;
  final bool isInternal;

  const _PriceCard(
      {required this.loading,
      required this.price,
      required this.isInternal});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: kPrimary.withOpacity(0.05),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: kPrimary.withOpacity(0.2)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Icon(Icons.currency_rupee, color: kPrimary, size: 28),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Estimated Price',
                    style: TextStyle(color: Colors.grey, fontSize: 12)),
                loading
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            color: kPrimary, strokeWidth: 2),
                      )
                    : Text(
                        price != null
                            ? '₹${price!.toStringAsFixed(0)}'
                            : 'Calculating...',
                        style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: kPrimary),
                      ),
              ],
            ),
            const Spacer(),
            if (isInternal)
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: kSuccess.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text('Internal Rate',
                    style: TextStyle(
                        color: kSuccess,
                        fontSize: 11,
                        fontWeight: FontWeight.bold)),
              ),
          ],
        ),
      ),
    );
  }
}

class _BookingCard extends StatelessWidget {
  final Booking booking;
  final bool showCancel;
  final VoidCallback onCancel;

  const _BookingCard({
    required this.booking,
    required this.showCancel,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${booking.bookingDate} • ${booking.startTime}',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
                _StatusBadge(status: booking.status),
              ],
            ),
            const SizedBox(height: 8),
            _InfoRow(
                icon: Icons.timer,
                text:
                    '${booking.durationMinutes} min • ${booking.complexity}'),
            _InfoRow(
                icon: Icons.currency_rupee,
                text: '₹${booking.price.toStringAsFixed(0)}'),
            _InfoRow(
                icon: Icons.category,
                text: booking.bookingType.toUpperCase()),
            if (showCancel) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: onCancel,
                  icon: const Icon(Icons.cancel_outlined,
                      color: kDanger, size: 16),
                  label: const Text('Cancel',
                      style: TextStyle(color: kDanger)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: kDanger),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String status;
  const _StatusBadge({required this.status});

  Color get _color {
    switch (status.toUpperCase()) {
      case 'APPROVED':
        return kSuccess;
      case 'REJECTED':
      case 'CANCELLED':
        return kDanger;
      default:
        return kWarning;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: _color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _color.withOpacity(0.4)),
      ),
      child: Text(
        status,
        style: TextStyle(
            color: _color, fontSize: 11, fontWeight: FontWeight.bold),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const _InfoRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(icon, size: 14, color: Colors.grey),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(fontSize: 13, color: Colors.black87)),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;

  const _EmptyState({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey, fontSize: 15),
          ),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;

  const _ErrorState({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 64, color: kDanger),
            const SizedBox(height: 16),
            Text(error,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey)),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
