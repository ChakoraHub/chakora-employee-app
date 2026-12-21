// ─────────────────────────────────────────────────────────────
//  UPDATED IMPORTS & CONFIG
// ─────────────────────────────────────────────────────────────
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../../config/app_config.dart';

// We use the Home Service (Port 5001) for Batch Scheduling
final String kBaseUrl = AppConfig.homeservice;

void main() {
  runApp(const ChakoraHubApp());
}

// ─────────────────────────────────────────────────────────────
//  THEME
// ─────────────────────────────────────────────────────────────
final ThemeData chakoraTheme = ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(
    seedColor: const Color(0xFF0E4FA0),
    brightness: Brightness.light,
    primary: const Color(0xFF1A6FD4),
    onPrimary: Colors.white,
    secondary: const Color(0xFF0E4FA0),
    surface: const Color(0xFFF4F6FB),
  ),
  fontFamily: 'Roboto',
  appBarTheme: const AppBarTheme(
    backgroundColor: Color(0xFF0E4FA0),
    foregroundColor: Colors.white,
    elevation: 4,
    titleTextStyle: TextStyle(
      fontFamily: 'Roboto',
      fontSize: 17,
      fontWeight: FontWeight.w700,
      color: Colors.white,
      letterSpacing: 0.3,
    ),
  ),
  cardTheme: CardThemeData(
    color: Colors.white,
    elevation: 2,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
  ),
  inputDecorationTheme: InputDecorationTheme(
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
  ),
  elevatedButtonTheme: ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      backgroundColor: const Color(0xFF1A6FD4),
      foregroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
      textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
    ),
  ),
);

// ─────────────────────────────────────────────────────────────
//  MODELS
// ─────────────────────────────────────────────────────────────
class Course {
  final int id;
  final String name;
  Course({required this.id, required this.name});
  factory Course.fromJson(Map<String, dynamic> j) =>
      Course(id: j['ID'] as int, name: j['COURSE_NAME'] as String);
}

class Batch {
  final int id;
  final String displayName;
  final String batchType;
  final String language;
  final DateTime? startDate;
  final DateTime? endDate;
  final String status;
  final String? notes;

  Batch({
    required this.id,
    required this.displayName,
    required this.batchType,
    required this.language,
    this.startDate,
    this.endDate,
    required this.status,
    this.notes,
  });

  factory Batch.fromJson(Map<String, dynamic> j) {
    DateTime? parseDate(dynamic v) {
      if (v == null || v.toString().isEmpty) return null;
      try {
        return DateTime.parse(v.toString());
      } catch (_) {
        return null;
      }
    }

    return Batch(
      id: j['ID'] as int,
      displayName: (j['DISPLAY_NAME'] ?? '').toString(),
      batchType: (j['BATCH_TYPE'] ?? 'regular').toString(),
      language: (j['LANGUAGE'] ?? 'Telugu').toString(),
      startDate: parseDate(j['START_DATE']),
      endDate: parseDate(j['END_DATE']),
      status: (j['STATUS'] ?? 'upcoming').toString(),
      notes: j['NOTES']?.toString(),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  API SERVICE (Updated for your Linux EC2)
// ─────────────────────────────────────────────────────────────
class ApiService {
  static final ApiService _inst = ApiService._();
  factory ApiService() => _inst;
  ApiService._();

  String? _sessionCookie; 

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (_sessionCookie != null) 'Cookie': _sessionCookie!,
      };

  // ── LOGIN ─────────────────────────────────────────────────
  Future<bool> login(String username, String password) async {
    // Hits Port 5001/login on your Linux EC2
    final res = await http.post(
      Uri.parse('$kBaseUrl/login'),
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body: {'username': username, 'password': password},
    );
    if (res.statusCode == 200 || res.statusCode == 302) {
      final raw = res.headers['set-cookie'];
      if (raw != null) _sessionCookie = raw.split(';').first;
      return true;
    }
    return false;
  }

  // ── FETCH BATCHES ──────────────────────────────────────────
  Future<List<Batch>> fetchBatches() async {
    // Hits Port 5001/api/batches
    final res = await http.get(
      Uri.parse('$kBaseUrl/api/batches'),
      headers: _headers,
    );
    if (res.statusCode == 200) {
      final List data = jsonDecode(res.body);
      return data.map((e) => Batch.fromJson(e)).toList();
    }
    return [];
  }

  // ── COURSES ───────────────────────────────────────────────
  Future<List<Course>> fetchCourses() async {
    final res = await http.get(
      Uri.parse('$kBaseUrl/api/courses'),
      headers: _headers,
    );
    if (res.statusCode == 200) {
      final List data = jsonDecode(res.body);
      return data.map((e) => Course.fromJson(e)).toList();
    }
    return [];
  }

  // ── CREATE BATCH ──────────────────────────────────────────
  Future<Map<String, dynamic>> createBatch({
    required String courseId,
    String? customName,
    String? customCourseCode,
    int? customCourseFee,
    required String batchType,
    required String language,
    required String startDate,
    String? endDate,
    required String status,
    String? notes,
  }) async {
    final res = await http.post(
      Uri.parse('$kBaseUrl/admin/batch-schedule'),
      headers: {
        'Content-Type': 'application/x-www-form-urlencoded',
        if (_sessionCookie != null) 'Cookie': _sessionCookie!
      },
      body: {
        'course_id': courseId,
        if (customName != null) 'custom_name': customName,
        if (customCourseCode != null) 'custom_course_code': customCourseCode,
        if (customCourseFee != null)
          'custom_course_fee': customCourseFee.toString(),
        'batch_type': batchType,
        'language': language,
        'start_date': startDate,
        if (endDate != null) 'end_date': endDate,
        'status': status,
        if (notes != null) 'notes': notes,
      },
    );
    return {'success': res.statusCode == 200 || res.statusCode == 302};
  }

  // ── BATCH ACTION (complete / delete / edit) ───────────────
  Future<bool> batchAction(int batchId, Map<String, String> fields) async {
    final res = await http.post(
      Uri.parse('$kBaseUrl/admin/batch-schedule/$batchId/action'),
      headers: {
        'Content-Type': 'application/x-www-form-urlencoded',
        if (_sessionCookie != null) 'Cookie': _sessionCookie!
      },
      body: fields,
    );
    return res.statusCode == 200 || res.statusCode == 302;
  }
}

// ─────────────────────────────────────────────────────────────
//  ROOT APP
// ─────────────────────────────────────────────────────────────
class ChakoraHubApp extends StatelessWidget {
  const ChakoraHubApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ChakoraHub Admin',
      debugShowCheckedModeBanner: false,
      theme: chakoraTheme,
      home: const LoginScreen(),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  SCREEN 1 — LOGIN
// ─────────────────────────────────────────────────────────────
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
    try {
      final ok =
          await ApiService().login(_userCtrl.text.trim(), _passCtrl.text);
      if (!mounted) return;
      if (ok) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const BatchScheduleScreen()),
        );
      } else {
        setState(() => _error = 'Invalid credentials. Please try again.');
      }
    } catch (e) {
      setState(() => _error = 'Connection error: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FB),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Logo / brand
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF1A6FD4), Color(0xFF0E4FA0)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                        color: const Color(0xFF0E4FA0).withAlpha(76),
                        blurRadius: 18,
                        offset: const Offset(0, 8))
                  ],
                ),
                child: const Icon(Icons.school_rounded,
                    size: 44, color: Colors.white),
              ),
              const SizedBox(height: 20),
              const Text('ChakoraHub',
                  style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0E4FA0),
                      letterSpacing: 0.5)),
              const SizedBox(height: 4),
              const Text('Admin Portal',
                  style: TextStyle(fontSize: 14, color: Color(0xFF9E9E9E))),
              const SizedBox(height: 36),
              // Card
              Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withAlpha(15),
                        blurRadius: 20,
                        offset: const Offset(0, 6))
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Sign In',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 20),
                    TextField(
                      controller: _userCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Username',
                          prefixIcon: Icon(Icons.person_outline)),
                    ),
                    const SizedBox(height: 14),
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
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                      onSubmitted: (_) => _login(),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                            color: const Color(0xFFFEE2E2),
                            borderRadius: BorderRadius.circular(8)),
                        child: Text(_error!,
                            style: const TextStyle(
                                color: Color(0xFF991B1B), fontSize: 13)),
                      ),
                    ],
                    const SizedBox(height: 22),
                    ElevatedButton(
                      onPressed: _loading ? null : _login,
                      child: _loading
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : const Text('Sign In'),
                    ),
                  ],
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
//  SCREEN 2 — BATCH SCHEDULE (Main Screen)
// ─────────────────────────────────────────────────────────────
class BatchScheduleScreen extends StatefulWidget {
  const BatchScheduleScreen({super.key});

  @override
  State<BatchScheduleScreen> createState() => _BatchScheduleScreenState();
}

class _BatchScheduleScreenState extends State<BatchScheduleScreen>
    with TickerProviderStateMixin {
  late TabController _tabCtrl;
  List<Batch> _batches = [];
  List<Course> _courses = [];
  bool _loadingBatches = true;
  bool _loadingCourses = true;
  String? _flashMsg;
  bool _flashSuccess = true;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _loadingBatches = true;
      _loadingCourses = true;
    });
    try {
      final results = await Future.wait([
        ApiService().fetchBatches(),
        ApiService().fetchCourses(),
      ]);
      if (mounted) {
        setState(() {
          _batches = results[0] as List<Batch>;
          _courses = results[1] as List<Course>;
          _loadingBatches = false;
          _loadingCourses = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadingBatches = false;
          _loadingCourses = false;
        });
        _showFlash('Error loading data: $e', false);
      }
    }
  }

  void _showFlash(String msg, bool success) {
    setState(() {
      _flashMsg = msg;
      _flashSuccess = success;
    });
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted) setState(() => _flashMsg = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F6FB),
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.calendar_month_rounded, size: 20),
            SizedBox(width: 8),
            Text('Manage Batches & Workshops'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadData,
            tooltip: 'Refresh',
          ),
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            onPressed: () => Navigator.pushReplacement(context,
                MaterialPageRoute(builder: (_) => const LoginScreen())),
            tooltip: 'Logout',
          ),
        ],
        bottom: TabBar(
          controller: _tabCtrl,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          tabs: const [
            Tab(icon: Icon(Icons.list_alt_rounded), text: 'All Batches'),
            Tab(
                icon: Icon(Icons.add_circle_outline_rounded),
                text: 'Schedule New'),
          ],
        ),
      ),
      body: Column(
        children: [
          // Flash message
          if (_flashMsg != null)
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: double.infinity,
              color: _flashSuccess
                  ? const Color(0xFFDCFCE7)
                  : const Color(0xFFFEE2E2),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Icon(
                      _flashSuccess
                          ? Icons.check_circle_outline
                          : Icons.error_outline,
                      color: _flashSuccess
                          ? const Color(0xFF166534)
                          : const Color(0xFF991B1B),
                      size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Text(_flashMsg!,
                          style: TextStyle(
                              color: _flashSuccess
                                  ? const Color(0xFF166534)
                                  : const Color(0xFF991B1B),
                              fontSize: 13,
                              fontWeight: FontWeight.w600))),
                  GestureDetector(
                      onTap: () => setState(() => _flashMsg = null),
                      child: Icon(Icons.close,
                          size: 16, color: Colors.grey.shade600)),
                ],
              ),
            ),
          Expanded(
            child: TabBarView(
              controller: _tabCtrl,
              children: [
                _BatchListTab(
                  batches: _batches,
                  loading: _loadingBatches,
                  onRefresh: _loadData,
                  onFlash: _showFlash,
                ),
                _CreateBatchTab(
                  courses: _courses,
                  loadingCourses: _loadingCourses,
                  onCreated: (msg) {
                    _loadData();
                    _showFlash(msg, true);
                    _tabCtrl.animateTo(0);
                  },
                  onError: (msg) => _showFlash(msg, false),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  TAB 1 — BATCH LIST
// ─────────────────────────────────────────────────────────────
class _BatchListTab extends StatelessWidget {
  final List<Batch> batches;
  final bool loading;
  final VoidCallback onRefresh;
  final void Function(String, bool) onFlash;

  const _BatchListTab({
    required this.batches,
    required this.loading,
    required this.onRefresh,
    required this.onFlash,
  });

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (batches.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.event_busy_rounded,
                size: 64, color: Colors.grey.shade300),
            const SizedBox(height: 12),
            Text('No batches scheduled yet.',
                style: TextStyle(color: Colors.grey.shade500, fontSize: 15)),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
              onPressed: onRefresh,
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () async => onRefresh(),
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 10),
        itemCount: batches.length,
        itemBuilder: (ctx, i) => _BatchCard(
          batch: batches[i],
          onRefresh: onRefresh,
          onFlash: onFlash,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  BATCH CARD WIDGET
// ─────────────────────────────────────────────────────────────
class _BatchCard extends StatelessWidget {
  final Batch batch;
  final VoidCallback onRefresh;
  final void Function(String, bool) onFlash;

  const _BatchCard(
      {required this.batch, required this.onRefresh, required this.onFlash});

  Color get _statusColor {
    switch (batch.status) {
      case 'current':
        return const Color(0xFF166534);
      case 'upcoming':
        return const Color(0xFF1E40AF);
      default:
        return const Color(0xFF6B7280);
    }
  }

  Color get _statusBg {
    switch (batch.status) {
      case 'current':
        return const Color(0xFFDCFCE7);
      case 'upcoming':
        return const Color(0xFFDBEAFE);
      default:
        return const Color(0xFFF3F4F6);
    }
  }

  String get _statusLabel {
    switch (batch.status) {
      case 'current':
        return '🟢 Running';
      case 'upcoming':
        return '🔵 Upcoming';
      default:
        return '✓ Completed';
    }
  }

  Color get _typeColor {
    switch (batch.batchType) {
      case 'workshop':
        return const Color(0xFF854D0E);
      case 'bootcamp':
        return const Color(0xFF6D28D9);
      case 'demo':
        return const Color(0xFF0369A1);
      default:
        return const Color(0xFF475569);
    }
  }

  Color get _typeBg {
    switch (batch.batchType) {
      case 'workshop':
        return const Color(0xFFFEF9C3);
      case 'bootcamp':
        return const Color(0xFFEDE9FE);
      case 'demo':
        return const Color(0xFFE0F2FE);
      default:
        return const Color(0xFFF1F5F9);
    }
  }

  String _fmtDate(DateTime? d) =>
      d == null ? '—' : DateFormat('dd MMM yyyy').format(d);

  Future<void> _markComplete(BuildContext ctx) async {
    final ok = await _confirm(ctx, 'Mark as Completed?',
        '"${batch.displayName}" will be marked as completed.', Colors.green);
    if (!ok) return;
    final res =
        await ApiService().batchAction(batch.id, {'action': 'complete'});
    onFlash(res ? 'Batch marked completed.' : 'Error updating batch.', res);
    if (res) onRefresh();
  }

  Future<void> _delete(BuildContext ctx) async {
    final ok = await _confirm(ctx, 'Delete this Batch?',
        '"${batch.displayName}" will be permanently deleted.', Colors.red);
    if (!ok) return;
    final res = await ApiService().batchAction(batch.id, {'action': 'delete'});
    onFlash(res ? 'Batch deleted.' : 'Error deleting batch.', res);
    if (res) onRefresh();
  }

  Future<void> _edit(BuildContext ctx) async {
    final result = await showModalBottomSheet<Map<String, String>>(
      context: ctx,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EditBatchSheet(batch: batch),
    );
    if (result == null) return;
    result['action'] = 'edit';
    final res = await ApiService().batchAction(batch.id, result);
    onFlash(res ? 'Batch updated.' : 'Error updating batch.', res);
    if (res) onRefresh();
  }

  Future<bool> _confirm(
      BuildContext ctx, String title, String msg, Color color) async {
    return await showDialog<bool>(
          context: ctx,
          builder: (c) => AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Text(title,
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
            content: Text(msg,
                style: const TextStyle(fontSize: 14, color: Color(0xFF64748B))),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(c, false),
                  child: const Text('Cancel')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: color),
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Confirm'),
              ),
            ],
          ),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title row
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(batch.displayName,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: Color(0xFF1E293B))),
                ),
                const SizedBox(width: 8),
                _Pill(batch.batchType.toUpperCase(), _typeBg, _typeColor),
              ],
            ),
            const SizedBox(height: 10),
            // Meta row
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _MetaChip(
                    Icons.flag_rounded, _statusLabel, _statusBg, _statusColor),
                _MetaChip(Icons.language_rounded, batch.language,
                    const Color(0xFFF1F5F9), const Color(0xFF475569)),
                _MetaChip(
                    Icons.calendar_today_rounded,
                    _fmtDate(batch.startDate),
                    const Color(0xFFF0F5FF),
                    const Color(0xFF0E4FA0)),
                if (batch.endDate != null)
                  _MetaChip(Icons.event_rounded, _fmtDate(batch.endDate),
                      const Color(0xFFF0F5FF), const Color(0xFF0E4FA0)),
              ],
            ),
            if (batch.notes != null && batch.notes!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7ED),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded,
                        size: 14, color: Color(0xFF9A3412)),
                    const SizedBox(width: 6),
                    Expanded(
                        child: Text(batch.notes!,
                            style: const TextStyle(
                                fontSize: 12, color: Color(0xFF9A3412)))),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            // Action buttons
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _ActionBtn('Edit', Icons.edit_rounded, const Color(0xFFE0F2FE),
                    const Color(0xFF0369A1), () => _edit(context)),
                const SizedBox(width: 8),
                if (batch.status != 'completed')
                  _ActionBtn(
                      'Complete',
                      Icons.check_rounded,
                      const Color(0xFFDCFCE7),
                      const Color(0xFF166534),
                      () => _markComplete(context)),
                if (batch.status != 'completed') const SizedBox(width: 8),
                _ActionBtn(
                    'Delete',
                    Icons.delete_outline_rounded,
                    const Color(0xFFFEE2E2),
                    const Color(0xFF991B1B),
                    () => _delete(context)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  EDIT BATCH BOTTOM SHEET
// ─────────────────────────────────────────────────────────────
class _EditBatchSheet extends StatefulWidget {
  final Batch batch;
  const _EditBatchSheet({required this.batch});

  @override
  State<_EditBatchSheet> createState() => _EditBatchSheetState();
}

class _EditBatchSheetState extends State<_EditBatchSheet> {
  late TextEditingController _nameCtrl;
  late TextEditingController _notesCtrl;
  late String _batchType;
  late String _language;
  late String _status;
  DateTime? _startDate;
  DateTime? _endDate;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.batch.displayName);
    _notesCtrl = TextEditingController(text: widget.batch.notes ?? '');
    _batchType = widget.batch.batchType;
    _language = widget.batch.language;
    _status = widget.batch.status;
    _startDate = widget.batch.startDate;
    _endDate = widget.batch.endDate;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  String _fmtDate(DateTime? d) =>
      d == null ? '' : DateFormat('yyyy-MM-dd').format(d);

  Future<void> _pickDate(bool isStart) async {
    final d = await showDatePicker(
      context: context,
      initialDate: (isStart ? _startDate : _endDate) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (d != null) setState(() => isStart ? _startDate = d : _endDate = d);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      padding: EdgeInsets.only(
        left: 22,
        right: 22,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle
            Center(
                child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 18),
            Row(
              children: [
                Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                        color: const Color(0xFFDBEAFE),
                        borderRadius: BorderRadius.circular(8)),
                    child: const Icon(Icons.edit_rounded,
                        color: Color(0xFF2563EB), size: 18)),
                const SizedBox(width: 10),
                const Text('Edit Batch',
                    style:
                        TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 18),
            _sheetLabel('Course / Workshop Name *'),
            TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(hintText: 'Display name')),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      _sheetLabel('Batch Type'),
                      _DropdownField(
                        value: _batchType,
                        items: const [
                          'regular',
                          'workshop',
                          'bootcamp',
                          'demo'
                        ],
                        labels: const [
                          'Regular',
                          'Workshop',
                          'Bootcamp',
                          'Demo/Free'
                        ],
                        onChanged: (v) => setState(() => _batchType = v!),
                      ),
                    ])),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      _sheetLabel('Language'),
                      _DropdownField(
                        value: _language,
                        items: const ['Telugu', 'English', 'Hindi'],
                        labels: const ['Telugu', 'English', 'Hindi'],
                        onChanged: (v) => setState(() => _language = v!),
                      ),
                    ])),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      _sheetLabel('Start Date *'),
                      _DatePickerField(
                          date: _startDate, onTap: () => _pickDate(true)),
                    ])),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      _sheetLabel('End Date (optional)'),
                      _DatePickerField(
                          date: _endDate, onTap: () => _pickDate(false)),
                    ])),
              ],
            ),
            const SizedBox(height: 14),
            _sheetLabel('Status'),
            _DropdownField(
              value: _status,
              items: const ['upcoming', 'current', 'completed'],
              labels: const ['Upcoming', 'Currently Running', 'Completed'],
              onChanged: (v) => setState(() => _status = v!),
            ),
            const SizedBox(height: 14),
            _sheetLabel('Notes (shown on home page)'),
            TextField(
                controller: _notesCtrl,
                decoration: const InputDecoration(
                    hintText:
                        'e.g. Free for existing students · Limited seats')),
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel')),
                const SizedBox(width: 10),
                ElevatedButton.icon(
                  icon: const Icon(Icons.save_rounded, size: 16),
                  label: const Text('Save Changes'),
                  onPressed: () {
                    final name = _nameCtrl.text.trim();
                    if (name.isEmpty) return;
                    if (_startDate == null) return;
                    Navigator.pop(context, {
                      'edit_display_name': name,
                      'edit_batch_type': _batchType,
                      'edit_language': _language,
                      'edit_start_date': _fmtDate(_startDate),
                      'edit_end_date': _fmtDate(_endDate),
                      'edit_status': _status,
                      'edit_notes': _notesCtrl.text.trim(),
                    });
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _sheetLabel(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Text(t,
            style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Color(0xFF475569))),
      );
}

// ─────────────────────────────────────────────────────────────
//  TAB 2 — CREATE BATCH FORM
// ─────────────────────────────────────────────────────────────
class _CreateBatchTab extends StatefulWidget {
  final List<Course> courses;
  final bool loadingCourses;
  final void Function(String) onCreated;
  final void Function(String) onError;

  const _CreateBatchTab({
    required this.courses,
    required this.loadingCourses,
    required this.onCreated,
    required this.onError,
  });

  @override
  State<_CreateBatchTab> createState() => _CreateBatchTabState();
}

class _CreateBatchTabState extends State<_CreateBatchTab> {
  String? _selectedCourseId;
  bool _isCustom = false;
  final _customNameCtrl = TextEditingController();
  final _customCodeCtrl = TextEditingController();
  final _customFeeCtrl = TextEditingController();
  String _batchType = 'regular';
  String _language = 'Telugu';
  DateTime? _startDate;
  DateTime? _endDate;
  String _status = 'upcoming';
  final _notesCtrl = TextEditingController();
  bool _submitting = false;

  String _fmtDate(DateTime? d) =>
      d == null ? '' : DateFormat('yyyy-MM-dd').format(d);

  Future<void> _pickDate(bool isStart) async {
    final d = await showDatePicker(
      context: context,
      initialDate: (isStart ? _startDate : _endDate) ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
    );
    if (d != null) setState(() => isStart ? _startDate = d : _endDate = d);
  }

  Future<void> _submit() async {
    if (_startDate == null) {
      widget.onError('Start date is required.');
      return;
    }
    if (_isCustom && _customNameCtrl.text.trim().isEmpty) {
      widget.onError('Please enter a custom name.');
      return;
    }
    if (_isCustom && _customCodeCtrl.text.trim().isEmpty) {
      widget.onError('Please enter a course code.');
      return;
    }
    if (!_isCustom &&
        (_selectedCourseId == null || _selectedCourseId!.isEmpty)) {
      widget.onError('Please select a course.');
      return;
    }

    setState(() => _submitting = true);
    try {
      final res = await ApiService().createBatch(
        courseId: _isCustom ? '0' : _selectedCourseId!,
        customName: _isCustom ? _customNameCtrl.text.trim() : null,
        customCourseCode:
            _isCustom ? _customCodeCtrl.text.trim().toUpperCase() : null,
        customCourseFee:
            _isCustom ? int.tryParse(_customFeeCtrl.text.trim()) : null,
        batchType: _batchType,
        language: _language,
        startDate: _fmtDate(_startDate),
        endDate: _endDate != null ? _fmtDate(_endDate) : null,
        status: _status,
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
      );
      if (res['success'] == true) {
        widget.onCreated(_isCustom
            ? 'Course created and batch scheduled successfully.'
            : 'Batch scheduled successfully.');
        setState(() {
          _selectedCourseId = null;
          _isCustom = false;
          _customNameCtrl.clear();
          _customCodeCtrl.clear();
          _customFeeCtrl.clear();
          _batchType = 'regular';
          _language = 'Telugu';
          _startDate = null;
          _endDate = null;
          _status = 'upcoming';
          _notesCtrl.clear();
        });
      } else {
        widget.onError('Error scheduling batch. Please try again.');
      }
    } catch (e) {
      widget.onError('Connection error: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  void dispose() {
    _customNameCtrl.dispose();
    _customCodeCtrl.dispose();
    _customFeeCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withAlpha(12),
                blurRadius: 12,
                offset: const Offset(0, 4))
          ],
        ),
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                        color: const Color(0xFFDBEAFE),
                        borderRadius: BorderRadius.circular(9)),
                    child: const Icon(Icons.add_circle_outline_rounded,
                        color: Color(0xFF0E4FA0))),
                const SizedBox(width: 10),
                const Text('Schedule New Batch / Workshop',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: Color(0xFF0E4FA0))),
              ],
            ),
            const Divider(height: 28, color: Color(0xFFE5EAF2), thickness: 1.5),

            // Course selection
            _formLabel('Course / Workshop Name *'),
            widget.loadingCourses
                ? const Center(child: CircularProgressIndicator())
                : DropdownButtonFormField<String>(
                    initialValue: _isCustom ? '0' : _selectedCourseId,
                    decoration:
                        const InputDecoration(hintText: '— Select Course —'),
                    items: [
                      const DropdownMenuItem(
                          value: '0', child: Text('✍ Custom (type below)')),
                      ...widget.courses.map((c) => DropdownMenuItem(
                          value: c.id.toString(), child: Text(c.name))),
                    ],
                    onChanged: (v) => setState(() {
                      if (v == '0') {
                        _isCustom = true;
                        _selectedCourseId = null;
                      } else {
                        _isCustom = false;
                        _selectedCourseId = v;
                      }
                    }),
                  ),

            // Custom fields
            if (_isCustom) ...[
              const SizedBox(height: 14),
              _formLabel('Custom Name *'),
              TextField(
                  controller: _customNameCtrl,
                  decoration: const InputDecoration(
                      hintText: 'e.g. Workshop on GitHub Copilot')),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        _formLabel('Course Code *'),
                        TextField(
                            controller: _customCodeCtrl,
                            decoration:
                                const InputDecoration(hintText: 'e.g. REDIS')),
                      ])),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        _formLabel('Course Fee'),
                        TextField(
                            controller: _customFeeCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                hintText: 'e.g. 4999', prefixText: '₹ ')),
                      ])),
                ],
              ),
            ],

            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      _formLabel('Batch Type *'),
                      _DropdownField(
                        value: _batchType,
                        items: const [
                          'regular',
                          'workshop',
                          'bootcamp',
                          'demo'
                        ],
                        labels: const [
                          'Regular',
                          'Workshop',
                          'Bootcamp',
                          'Demo/Free'
                        ],
                        onChanged: (v) => setState(() => _batchType = v!),
                      ),
                    ])),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      _formLabel('Language'),
                      _DropdownField(
                        value: _language,
                        items: const ['Telugu', 'English', 'Hindi'],
                        labels: const ['Telugu', 'English', 'Hindi'],
                        onChanged: (v) => setState(() => _language = v!),
                      ),
                    ])),
              ],
            ),

            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      _formLabel('Start Date *'),
                      _DatePickerField(
                          date: _startDate, onTap: () => _pickDate(true)),
                    ])),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      _formLabel('End Date (optional)'),
                      _DatePickerField(
                          date: _endDate, onTap: () => _pickDate(false)),
                    ])),
              ],
            ),

            const SizedBox(height: 14),
            _formLabel('Status'),
            _DropdownField(
              value: _status,
              items: const ['upcoming', 'current'],
              labels: const ['Upcoming', 'Currently Running'],
              onChanged: (v) => setState(() => _status = v!),
            ),

            const SizedBox(height: 14),
            _formLabel('Notes (shown on home page)'),
            TextField(
              controller: _notesCtrl,
              decoration: const InputDecoration(
                  hintText: 'e.g. Free for existing students · Limited seats'),
              maxLines: 2,
            ),

            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                icon: _submitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.save_rounded, size: 18),
                label: Text(
                    _submitting ? 'Saving...' : 'Save & Publish to Home Page'),
                onPressed: _submitting ? null : _submit,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _formLabel(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Text(t,
            style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF444444))),
      );
}

// ─────────────────────────────────────────────────────────────
//  REUSABLE SMALL WIDGETS
// ─────────────────────────────────────────────────────────────
class _Pill extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;
  const _Pill(this.label, this.bg, this.fg);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(30)),
        child: Text(label,
            style: TextStyle(
                fontSize: 10, fontWeight: FontWeight.w700, color: fg)),
      );
}

class _MetaChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;
  const _MetaChip(this.icon, this.label, this.bg, this.fg);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(7)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w600, color: fg)),
        ]),
      );
}

class _ActionBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;
  const _ActionBtn(this.label, this.icon, this.bg, this.fg, this.onTap);

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration:
              BoxDecoration(color: bg, borderRadius: BorderRadius.circular(7)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
            Text(label,
                style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
          ]),
        ),
      );
}

class _DropdownField extends StatelessWidget {
  final String value;
  final List<String> items;
  final List<String> labels;
  final void Function(String?) onChanged;
  const _DropdownField(
      {required this.value,
      required this.items,
      required this.labels,
      required this.onChanged});

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
        initialValue: value,
        decoration: const InputDecoration(),
        items: List.generate(
            items.length,
            (i) => DropdownMenuItem(
                value: items[i],
                child: Text(labels[i], style: const TextStyle(fontSize: 13)))),
        onChanged: onChanged,
      );
}

class _DatePickerField extends StatelessWidget {
  final DateTime? date;
  final VoidCallback onTap;
  const _DatePickerField({required this.date, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFD1D5DB)),
            borderRadius: BorderRadius.circular(10),
            color: const Color(0xFFF8FAFC),
          ),
          child: Row(
            children: [
              const Icon(Icons.calendar_today_rounded,
                  size: 16, color: Color(0xFF94A3B8)),
              const SizedBox(width: 8),
              Text(
                date == null
                    ? 'Pick date'
                    : DateFormat('dd MMM yyyy').format(date!),
                style: TextStyle(
                  fontSize: 13,
                  color: date == null
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF1E293B),
                ),
              ),
            ],
          ),
        ),
      );
}
