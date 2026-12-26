// ============================================================
// ChakoraHub — Student Report Screen (Single File Flutter)
// Two tabs:
//   1. Student Reports — searchable list with View Report action
//   2. Generate Certificate — lookup by Reg ID, show cert card
// Routes via Flask Proxy → FastAPI backend → Snowflake DB
// ============================================================

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../../config/app_config.dart';

class C {
  static const brand      = Color(0xFF0078D7);
  static const brandLight = Color(0xFF667EEA);
  static const brandDark  = Color(0xFF005A9E);
  static const accent     = Color(0xFF6C5CE7);
  static const success    = Color(0xFF10B981);
  static const warning    = Color(0xFFF59E0B);
  static const danger     = Color(0xFFEF4444);
  static const bg         = Color(0xFFF5F6FA);
  static const surface    = Color(0xFFFFFFFF);
  static const surface2   = Color(0xFFF8F9FA);
  static const border     = Color(0xFFE4E6F0);
  static const textPri    = Color(0xFF111827);
  static const textSec    = Color(0xFF6B7280);
  static const textMuted  = Color(0xFF9CA3AF);
}

class Api {
  // Points to student-service
  static const String kBaseUrl = AppConfig.studentservice;

  static Uri get reports => Uri.parse('$kBaseUrl/api/student/report/students');
  static Uri get lookup => Uri.parse('$kBaseUrl/student-lookup');

  // Endpoint for generating the PDF certificate from student-service
  static Uri certificate(String regId) =>
      Uri.parse('$kBaseUrl/api/student/report/certificate');
}

Future<Map<String, dynamic>> _apiGet(String path) async {
  try {
    final res = await http
        .get(Uri.parse('${Api.kBaseUrl}$path'))
        .timeout(const Duration(seconds: 20));
    return jsonDecode(res.body) as Map<String, dynamic>;
  } catch (e) {
    return {'success': false, 'message': 'Network error: $e'};
  }
}

Future<Map<String, dynamic>> _apiPost(
    String path, Map<String, dynamic> body) async {
  try {
    final res = await http
        .post(Uri.parse('${Api.kBaseUrl}$path'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body))
        .timeout(const Duration(seconds: 20));
    return jsonDecode(res.body) as Map<String, dynamic>;
  } catch (e) {
    return {'success': false, 'message': 'Network error: $e'};
  }
}

// Fetch full student list (student-service report endpoint)
Future<Map<String, dynamic>> fetchStudents() =>
    _apiGet('/api/student/report/students');

// Fetch single student by registration ID for certificate
Future<Map<String, dynamic>> fetchStudentByRegId(String regId) =>
    _apiPost('/api/student/report/certificate', {'reg_id': regId});

// ── App Root ─────────────────────────────────────────────────
class StudentReportApp extends StatelessWidget {
  const StudentReportApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: ThemeData(
        colorSchemeSeed: C.brand,
        useMaterial3: true,
        scaffoldBackgroundColor: C.bg,
        appBarTheme: const AppBarTheme(
          backgroundColor: C.surface,
          foregroundColor: C.textPri,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
        ),
      ),
      child: const StudentManagementScreen(),
    );
  }
}

// ── Main Screen with two tabs ────────────────────────────────
class StudentManagementScreen extends StatefulWidget {
  const StudentManagementScreen({super.key});
  @override
  State<StudentManagementScreen> createState() =>
      _StudentManagementScreenState();
}

class _StudentManagementScreenState extends State<StudentManagementScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(
        title: Row(children: [
          const Text('Student Management',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, letterSpacing: -.3)),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [C.brand, C.brandLight]),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text('ChakoraHub',
                style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
          ),
        ]),
        bottom: TabBar(
          controller: _tabs,
          labelColor: C.brand,
          unselectedLabelColor: C.textSec,
          indicatorColor: C.brand,
          indicatorWeight: 2.5,
          tabs: const [
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.table_chart_outlined, size: 16),
                  SizedBox(width: 6),
                  Text('Student Reports', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.workspace_premium_outlined, size: 16),
                  SizedBox(width: 6),
                  Text('Certificate', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [
          StudentReportsTab(),
          CertificateTab(),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════
// TAB 1 — STUDENT REPORTS
// ════════════════════════════════════════════════════════════
class StudentReportsTab extends StatefulWidget {
  const StudentReportsTab({super.key});
  @override
  State<StudentReportsTab> createState() => _StudentReportsTabState();
}

class _StudentReportsTabState extends State<StudentReportsTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  List<Map<String, dynamic>> _all      = [];
  List<Map<String, dynamic>> _filtered = [];
  bool    _loading = true;
  String? _error;
  final   _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    final res = await fetchStudents();
    if (!mounted) return;
    if (res['success'] == true) {
      final list = (res['students'] ?? res['data'] ?? []) as List;
      final cast = list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      setState(() { _all = cast; _filtered = cast; _loading = false; });
    } else {
      setState(() { _error = res['message'] ?? 'Failed to load students'; _loading = false; });
    }
  }

  void _search(String q) {
    final lower = q.toLowerCase();
    setState(() {
      _filtered = q.isEmpty
          ? _all
          : _all.where((s) {
              final name  = '${s['first_name'] ?? ''} ${s['last_name'] ?? ''}'.toLowerCase();
              final email = (s['email'] ?? '').toString().toLowerCase();
              final reg   = (s['registration_id'] ?? '').toString().toLowerCase();
              final phone = (s['phone'] ?? '').toString().toLowerCase();
              return name.contains(lower) ||
                     email.contains(lower) ||
                     reg.contains(lower) ||
                     phone.contains(lower);
            }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: C.brand));
    }
    if (_error != null) {
      return _ErrorView(message: _error!, onRetry: _load);
    }

    return Column(
      children: [
        // ── Stats + Search bar
        Container(
          color: C.surface,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              // Stat chip
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: C.brand.withOpacity(.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: C.brand.withOpacity(.15)),
                ),
                child: Row(children: [
                  const Icon(Icons.people_rounded, color: C.brand, size: 16),
                  const SizedBox(width: 6),
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${_filtered.length}',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: C.textPri)),
                    const Text('Students', style: TextStyle(fontSize: 10, color: C.textSec)),
                  ]),
                ]),
              ),
              const SizedBox(width: 12),
              // Search field
              Expanded(
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: _search,
                  style: const TextStyle(fontSize: 13.5),
                  decoration: InputDecoration(
                    hintText: 'Search name, email, reg ID…',
                    hintStyle: const TextStyle(color: C.textMuted, fontSize: 13),
                    prefixIcon: const Icon(Icons.search_rounded, color: C.textMuted, size: 18),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded, size: 16, color: C.textMuted),
                            onPressed: () { _searchCtrl.clear(); _search(''); })
                        : null,
                    filled: true,
                    fillColor: C.surface2,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(50),
                        borderSide: const BorderSide(color: C.border)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(50),
                        borderSide: const BorderSide(color: C.border)),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(50),
                        borderSide: const BorderSide(color: C.brand, width: 1.5)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded, color: C.brand, size: 20),
                tooltip: 'Refresh',
              ),
            ],
          ),
        ),

        const Divider(height: 1, color: C.border),

        // ── Table list
        Expanded(
          child: _filtered.isEmpty
              ? Center(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.people_outline_rounded, size: 52, color: C.border),
                    const SizedBox(height: 12),
                    const Text('No students found.',
                        style: TextStyle(color: C.textSec, fontSize: 14)),
                  ]),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  color: C.brand,
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: _filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (ctx, i) {
                      final s = _filtered[i];
                      return _StudentCard(
                        index: i + 1,
                        student: s,
                        onViewReport: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => StudentReportDetailScreen(student: s),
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
}

// ── Student list card
class _StudentCard extends StatelessWidget {
  const _StudentCard({
    required this.index,
    required this.student,
    required this.onViewReport,
  });
  final int index;
  final Map<String, dynamic> student;
  final VoidCallback onViewReport;

  @override
  Widget build(BuildContext context) {
    final firstName = student['first_name'] ?? '';
    final lastName  = student['last_name']  ?? '';
    final fullName  = '$firstName $lastName'.trim();
    final regId     = student['registration_id'] ?? '—';
    final email     = student['email'] ?? '—';
    final phone     = student['phone'] ?? '—';
    final address   = student['address'] ?? '—';
    final initial   = firstName.isNotEmpty ? firstName[0].toUpperCase() : '?';

    return Container(
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: C.border),
        boxShadow: [
          BoxShadow(color: C.brand.withOpacity(.05), blurRadius: 10, offset: const Offset(0, 3)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // Header row
          Row(children: [
            // Index
            Text('$index',
                style: const TextStyle(fontSize: 12, color: C.textMuted, fontWeight: FontWeight.w500)),
            const SizedBox(width: 10),
            // Avatar
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [C.brand, C.brandLight]),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Center(
                child: Text(initial,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
              ),
            ),
            const SizedBox(width: 10),
            // Name
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(fullName,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: C.textPri)),
                const SizedBox(height: 1),
                // Reg ID badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: C.brand.withOpacity(.08),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: C.brand.withOpacity(.15)),
                  ),
                  child: Text(regId,
                      style: const TextStyle(
                          color: C.brandDark, fontSize: 11, fontWeight: FontWeight.w600,
                          fontFamily: 'monospace')),
                ),
              ]),
            ),
          ]),

          const SizedBox(height: 10),
          const Divider(height: 1, color: C.border),
          const SizedBox(height: 10),

          // Details
          _detailRow(Icons.email_outlined,       email),
          const SizedBox(height: 5),
          _detailRow(Icons.phone_outlined,        phone),
          const SizedBox(height: 5),
          _detailRow(Icons.location_on_outlined,  address),

          const SizedBox(height: 12),

          // View Report button
          SizedBox(
            width: double.infinity,
            height: 40,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [C.brand, C.brandLight]),
                borderRadius: BorderRadius.circular(50),
                boxShadow: [
                  BoxShadow(color: C.brand.withOpacity(.25), blurRadius: 10, offset: const Offset(0, 3)),
                ],
              ),
              child: ElevatedButton.icon(
                onPressed: onViewReport,
                icon: const Icon(Icons.description_outlined, size: 15),
                label: const Text('View Report',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.transparent,
                  shadowColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _detailRow(IconData icon, String value) => Row(
        children: [
          Icon(icon, size: 14, color: C.textMuted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(value,
                style: const TextStyle(fontSize: 12.5, color: C.textSec),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ),
        ],
      );
}

// ════════════════════════════════════════════════════════════
// STUDENT REPORT DETAIL SCREEN
// ════════════════════════════════════════════════════════════
class StudentReportDetailScreen extends StatelessWidget {
  const StudentReportDetailScreen({super.key, required this.student});
  final Map<String, dynamic> student;

  @override
  Widget build(BuildContext context) {
    final firstName = student['first_name'] ?? '';
    final lastName  = student['last_name']  ?? '';
    final fullName  = '$firstName $lastName'.trim();
    final regId     = student['registration_id'] ?? '—';
    final email     = student['email']    ?? '—';
    final phone     = student['phone']    ?? '—';
    final address   = student['address']  ?? '—';
    final course    = student['course_name']       ?? student['course'] ?? '—';
    final status    = student['status']   ?? '—';
    final regDate   = student['registration_date'] ?? student['created_at'] ?? '—';
    final initial   = firstName.isNotEmpty ? firstName[0].toUpperCase() : '?';

    final isCompleted = status.toString().toLowerCase() == 'completed';

    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(
        title: const Text('Student Report',
            style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Profile card
          _Card(
            child: Column(children: [
              // Avatar
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [C.brand, C.brandLight]),
                  borderRadius: BorderRadius.circular(36),
                  boxShadow: [
                    BoxShadow(color: C.brand.withOpacity(.25), blurRadius: 16, offset: const Offset(0, 6)),
                  ],
                ),
                child: Center(
                  child: Text(initial,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 28)),
                ),
              ),
              const SizedBox(height: 12),
              Text(fullName,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: C.textPri)),
              const SizedBox(height: 6),
              // Reg ID badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: C.brand.withOpacity(.08),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: C.brand.withOpacity(.2)),
                ),
                child: Text(regId,
                    style: const TextStyle(
                        color: C.brandDark, fontWeight: FontWeight.w700, fontSize: 12.5,
                        fontFamily: 'monospace')),
              ),
              const SizedBox(height: 10),
              // Status badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                decoration: BoxDecoration(
                  color: (isCompleted ? C.success : C.warning).withOpacity(.1),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: (isCompleted ? C.success : C.warning).withOpacity(.3),
                  ),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(
                    isCompleted ? Icons.check_circle_rounded : Icons.schedule_rounded,
                    size: 13,
                    color: isCompleted ? C.success : C.warning,
                  ),
                  const SizedBox(width: 5),
                  Text(status,
                      style: TextStyle(
                          color: isCompleted ? C.success : C.warning,
                          fontWeight: FontWeight.w700,
                          fontSize: 12)),
                ]),
              ),
            ]),
          ),

          const SizedBox(height: 16),

          // Details card
          _Card(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const _SectionLabel(label: 'Contact Information'),
              const SizedBox(height: 12),
              _InfoRow(icon: Icons.email_outlined,      label: 'Email',   value: email),
              _InfoRow(icon: Icons.phone_outlined,       label: 'Phone',   value: phone),
              _InfoRow(icon: Icons.location_on_outlined, label: 'Address', value: address),
              const SizedBox(height: 14),
              const _SectionLabel(label: 'Course Information'),
              const SizedBox(height: 12),
              _InfoRow(icon: Icons.menu_book_rounded,           label: 'Course',            value: course),
              _InfoRow(icon: Icons.calendar_today_outlined,     label: 'Registration Date', value: regDate),
              _InfoRow(icon: Icons.verified_outlined,           label: 'Status',            value: status,
                  valueColor: isCompleted ? C.success : C.warning),
            ]),
          ),

          const SizedBox(height: 16),

          // Certificate CTA (only if completed)
          if (isCompleted) ...[
            _Card(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const _SectionLabel(label: 'Certificate'),
                const SizedBox(height: 10),
                const Text('This student has completed the course and is eligible for a certificate.',
                    style: TextStyle(fontSize: 13, color: C.textSec, height: 1.5)),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                          colors: [C.success, Color(0xFF34D399)]),
                      borderRadius: BorderRadius.circular(50),
                      boxShadow: [
                        BoxShadow(color: C.success.withOpacity(.25), blurRadius: 10, offset: const Offset(0, 3)),
                      ],
                    ),
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.workspace_premium_outlined, size: 18),
                      label: const Text('View Certificate',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
                      ),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => CertificatePreviewScreen(student: student),
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: C.warning.withOpacity(.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: C.warning.withOpacity(.25)),
              ),
              child: Row(children: [
                const Icon(Icons.info_outline_rounded, color: C.warning, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Certificate cannot be generated — status is "$status". Only Completed students are eligible.',
                    style: const TextStyle(fontSize: 13, color: Color(0xFF92400E), height: 1.4),
                  ),
                ),
              ]),
            ),
          ],
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════
// TAB 2 — GENERATE CERTIFICATE
// ════════════════════════════════════════════════════════════
class CertificateTab extends StatefulWidget {
  const CertificateTab({super.key});
  @override
  State<CertificateTab> createState() => _CertificateTabState();
}

class _CertificateTabState extends State<CertificateTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final _regCtrl  = TextEditingController();
  bool  _loading  = false;
  Map<String, dynamic>? _student;
  String? _error;

  @override
  void dispose() {
    _regCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    final regId = _regCtrl.text.trim();
    if (regId.isEmpty) return;
    setState(() { _loading = true; _error = null; _student = null; });
    final res = await fetchStudentByRegId(regId);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (res['success'] == true) {
        _student = Map<String, dynamic>.from(
            (res['student'] ?? res['data'] ?? res) as Map);
      } else {
        _error = res['message'] ?? 'Student not found for this Registration ID.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final isCompleted =
        (_student?['status'] ?? '').toString().toLowerCase() == 'completed';

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // Lookup form card
        _Card(
          padding: const EdgeInsets.all(20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icon(Icons.badge_outlined, color: C.brand, size: 18),
              SizedBox(width: 8),
              Text('Enter Student Details',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.textPri)),
            ]),
            const SizedBox(height: 4),
            const Text('Enter a Registration ID to look up the student and generate their certificate.',
                style: TextStyle(fontSize: 12.5, color: C.textSec, height: 1.5)),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _regCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    hintText: 'e.g. CHADMGS0011902',
                    hintStyle: const TextStyle(color: C.textMuted, fontSize: 13),
                    prefixIcon: const Icon(Icons.qr_code_rounded, color: C.textSec, size: 20),
                    filled: true,
                    fillColor: C.surface2,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: C.border)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: C.border)),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: C.brand, width: 1.5)),
                  ),
                  onSubmitted: (_) => _fetch(),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 48,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [C.brand, C.brandLight]),
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(color: C.brand.withOpacity(.25), blurRadius: 10, offset: const Offset(0, 3)),
                    ],
                  ),
                  child: ElevatedButton.icon(
                    onPressed: _loading ? null : _fetch,
                    icon: _loading
                        ? const SizedBox(
                            width: 16, height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.search_rounded, size: 18),
                    label: const Text('Fetch', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                    ),
                  ),
                ),
              ),
            ]),
          ]),
        ),

        const SizedBox(height: 16),

        // Error banner
        if (_error != null)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: C.warning.withOpacity(.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: C.warning.withOpacity(.25)),
            ),
            child: Row(children: [
              const Icon(Icons.warning_amber_rounded, color: C.warning, size: 18),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(_error!,
                      style: const TextStyle(fontSize: 13, color: Color(0xFF92400E)))),
            ]),
          ),

        // Student found — show certificate card
        if (_student != null) ...[
          if (!isCompleted) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: C.warning.withOpacity(.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: C.warning.withOpacity(.25)),
              ),
              child: Row(children: [
                const Icon(Icons.info_outline_rounded, color: C.warning, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Certificate cannot be generated — student status is "${_student!['status']}". Only Completed students are eligible.',
                    style: const TextStyle(fontSize: 13, color: Color(0xFF92400E), height: 1.4),
                  ),
                ),
              ]),
            ),
          ],
          if (isCompleted) ...[
            const SizedBox(height: 4),
            // Certificate preview card
            _CertificateCard(student: _student!, regId: _regCtrl.text.trim()),
            const SizedBox(height: 14),
            // Action buttons
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.share_outlined, size: 16),
                  label: const Text('Share', style: TextStyle(fontWeight: FontWeight.w600)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: C.brand,
                    side: const BorderSide(color: C.brand),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  onPressed: () => _showSnack(context, 'Share coming soon'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                        colors: [C.success, Color(0xFF34D399)]),
                    borderRadius: BorderRadius.circular(50),
                    boxShadow: [
                      BoxShadow(color: C.success.withOpacity(.25), blurRadius: 10, offset: const Offset(0, 3)),
                    ],
                  ),
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.download_rounded, size: 16),
                    label: const Text('Download PDF', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: () => _showSnack(context,
                        'PDF download requires the printing_and_sharing plugin'),
                  ),
                ),
              ),
            ]),
          ],
        ],

        // Idle placeholder
        if (_student == null && _error == null && !_loading) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: C.accent.withOpacity(.06),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: C.accent.withOpacity(.15)),
            ),
            child: Row(children: [
              const Icon(Icons.info_outline_rounded, color: C.accent, size: 18),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('Enter a Registration ID above to load certificate details.',
                    style: TextStyle(fontSize: 13, color: C.textSec, height: 1.4)),
              ),
            ]),
          ),
        ],
      ],
    );
  }

  void _showSnack(BuildContext ctx, String msg) =>
      ScaffoldMessenger.of(ctx).showSnackBar(
          SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
}

// ── Certificate Preview Card (pixel-faithful to the HTML design)
class _CertificateCard extends StatelessWidget {
  const _CertificateCard({required this.student, required this.regId});
  final Map<String, dynamic> student;
  final String regId;

  @override
  Widget build(BuildContext context) {
    final firstName = student['first_name'] ?? '';
    final lastName  = student['last_name']  ?? '';
    final fullName  = '$firstName $lastName'.trim();
    final course    = student['course_name'] ?? student['course'] ?? '—';
    final regDate   = student['registration_date'] ?? student['created_at'] ?? '—';

    return Container(
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: C.border, width: 1.5),
        boxShadow: [
          BoxShadow(
              color: C.brand.withOpacity(.10), blurRadius: 24, offset: const Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top colour bar (matches ::before in CSS)
          Container(
            height: 5,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                  colors: [C.brand, C.accent, C.brandLight]),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
            child: Column(
              children: [
                // Org icon placeholder (replace with Image.network when logo URL is available)
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [C.brand, C.brandLight]),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.school_rounded, color: Colors.white, size: 28),
                ),
                const SizedBox(height: 18),

                // Title
                const Text('Certificate of Completion',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: C.textPri,
                        letterSpacing: -.3)),
                const SizedBox(height: 18),

                // Body text
                RichText(
                  textAlign: TextAlign.center,
                  text: TextSpan(
                    style: const TextStyle(fontSize: 13.5, color: C.textSec, height: 1.8),
                    children: [
                      const TextSpan(text: 'This is to certify that\n'),
                      TextSpan(
                        text: fullName,
                        style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: C.brandDark,
                            fontSize: 16),
                      ),
                      const TextSpan(text: '\nhas successfully completed the\n'),
                      TextSpan(
                        text: course,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, color: C.brand),
                      ),
                      const TextSpan(
                          text:
                              ',\nconducted by Chakora Hub through live online\ninstructor-led sessions, bearing Registration ID\n'),
                      TextSpan(
                        text: regId,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: C.textPri,
                            fontFamily: 'monospace',
                            fontSize: 12.5),
                      ),
                      const TextSpan(text: '\nand dated '),
                      TextSpan(
                        text: regDate,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, color: C.textPri),
                      ),
                      const TextSpan(text: '.'),
                    ],
                  ),
                ),

                const SizedBox(height: 22),
                const Divider(color: C.border),
                const SizedBox(height: 16),

                // Footer
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Chakora Hub Pvt. Ltd.',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: C.textPri)),
                      const SizedBox(height: 2),
                      const Text('Innovation • Education • Technology',
                          style: TextStyle(fontSize: 10.5, color: C.textSec)),
                      const SizedBox(height: 1),
                      const Text('www.chakorahub.com',
                          style: TextStyle(fontSize: 10.5, color: C.brand, fontWeight: FontWeight.w500)),
                    ]),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Container(
                        width: 100,
                        height: 1.5,
                        color: C.brand,
                      ),
                      const SizedBox(height: 4),
                      const Text('Authorized Signatory',
                          style: TextStyle(
                              fontSize: 11,
                              color: C.brand,
                              fontWeight: FontWeight.w700)),
                    ]),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════
// CERTIFICATE FULL PREVIEW (from Student Report Detail)
// ════════════════════════════════════════════════════════════
class CertificatePreviewScreen extends StatelessWidget {
  const CertificatePreviewScreen({super.key, required this.student});
  final Map<String, dynamic> student;

  @override
  Widget build(BuildContext context) {
    final regId = student['registration_id'] ?? '—';
    return Scaffold(
      backgroundColor: C.bg,
      appBar: AppBar(
        title: const Text('Certificate Preview',
            style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            icon: const Icon(Icons.download_rounded),
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                  content: Text(
                      'PDF download requires the printing_and_sharing plugin'),
                  behavior: SnackBarBehavior.floating),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          _CertificateCard(student: student, regId: regId),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [C.success, Color(0xFF34D399)]),
                  borderRadius: BorderRadius.circular(50),
                  boxShadow: [
                    BoxShadow(
                        color: C.success.withOpacity(.25),
                        blurRadius: 10,
                        offset: const Offset(0, 3)),
                  ],
                ),
                child: ElevatedButton.icon(
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: const Text('Download PDF',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Add printing_and_sharing plugin for PDF export'),
                        behavior: SnackBarBehavior.floating),
                  ),
                ),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════
// SHARED SMALL WIDGETS
// ════════════════════════════════════════════════════════════

class _Card extends StatelessWidget {
  const _Card({required this.child, this.padding});
  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: C.border),
        boxShadow: [
          BoxShadow(
              color: C.brand.withOpacity(.05),
              blurRadius: 12,
              offset: const Offset(0, 3)),
        ],
      ),
      child: child,
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(label,
        style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: C.textMuted,
            letterSpacing: .6));
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
  });
  final IconData icon;
  final String   label;
  final String   value;
  final Color?   valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 16, color: C.textMuted),
        const SizedBox(width: 10),
        SizedBox(
          width: 110,
          child: Text(label,
              style: const TextStyle(fontSize: 12.5, color: C.textSec)),
        ),
        Expanded(
          child: Text(value,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: valueColor ?? C.textPri)),
        ),
      ]),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.wifi_off_rounded, size: 52, color: C.textMuted),
          const SizedBox(height: 16),
          Text(message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: C.textSec)),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 16),
            label: const Text('Retry', style: TextStyle(fontWeight: FontWeight.w600)),
            style: ElevatedButton.styleFrom(
              backgroundColor: C.brand,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
            ),
          ),
        ]),
      ),
    );
  }
}

// ============================================================
//  pubspec.yaml — only one extra dependency needed:
//
//  dependencies:
//    flutter:
//      sdk: flutter
//    http: ^1.2.0
// ============================================================
