// ============================================================
//  ChakoraHub Flutter Mobile App — resources_admin.dart
//  Tabs: Admin Dashboard, Manage Batches, Active Users,
//        Syllabus, Asset Tracker, Resources Report, Student Report
//  Backend: FastAPI microservices on EC2 → Snowflake
// ============================================================

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../../config/app_config.dart';

// ══════════════════════════════════════════════════════════════
//  CONFIG  –  Update these URLs to your EC2 service addresses
// ══════════════════════════════════════════════════════════════

const String kHomeService    = AppConfig.homeservice;   // home-service
const String kStudentService = AppConfig.studentservice;   // student-service
const String kAssetService   = AppConfig.assetsservice;   // assets-service

// ══════════════════════════════════════════════════════════════
//  COLOURS
// ══════════════════════════════════════════════════════════════

class AppColors {
  static const Color primary   = Color(0xFF1A6FD4);
  static const Color primaryDk = Color(0xFF0E4FA0);
  static const Color accent    = Color(0xFF63B3ED);
  static const Color success   = Color(0xFF10B981);
  static const Color warning   = Color(0xFFF6AD55);
  static const Color danger    = Color(0xFFFC8181);
  static const Color bg        = Color(0xFFF4F6FB);
  static const Color textPrim  = Color(0xFF1F2937);
  static const Color textMuted = Color(0xFF6B7280);
  static const Color border    = Color(0xFFE5EAF2);
}

const LinearGradient kHeaderGradient = LinearGradient(
  colors: [Color(0xFF1A6FD4), Color(0xFF0E4FA0)],
  begin: Alignment.centerLeft,
  end: Alignment.centerRight,
);

// ══════════════════════════════════════════════════════════════
//  API SERVICE
//  Replaces Flask proxy — calls FastAPI microservices directly.
//
//  Route selection mirrors Flask app.py logic:
//    /student* /course* /syllabus* → student-service
//    /asset*  /submit              → assets-service
//    everything else               → home-service
// ══════════════════════════════════════════════════════════════

class ApiService {
  static String? _sessionCookie;

  static String _base(String path) {
    if (path.contains('student') || path.contains('course') || path.contains('syllabus')) {
      return kStudentService;
    }
    if (path.contains('asset') || path.contains('submit')) {
      return kAssetService;
    }
    return kHomeService;
  }

  static Map<String, String> _headers() {
    final h = <String, String>{'Accept': 'application/json'};
    if (_sessionCookie != null) h['Cookie'] = _sessionCookie!;
    return h;
  }

  static void _saveCookie(http.Response resp) {
    final cookie = resp.headers['set-cookie'];
    if (cookie != null) _sessionCookie = cookie;
  }

  static dynamic _parse(http.Response resp) {
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return jsonDecode(resp.body);
    }
    throw Exception('HTTP ${resp.statusCode}: ${resp.body}');
  }

  static Future<dynamic> get(String path) async {
    final resp = await http
        .get(Uri.parse('${_base(path)}$path'), headers: _headers())
        .timeout(const Duration(seconds: 10));
    _saveCookie(resp);
    return _parse(resp);
  }

  static Future<dynamic> post(String path, Map<String, dynamic> body) async {
    final resp = await http
        .post(
          Uri.parse('${_base(path)}$path'),
          headers: {..._headers(), 'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 10));
    _saveCookie(resp);
    return _parse(resp);
  }

  static Future<dynamic> delete(String path) async {
    final resp = await http
        .delete(Uri.parse('${_base(path)}$path'), headers: _headers())
        .timeout(const Duration(seconds: 10));
    _saveCookie(resp);
    return _parse(resp);
  }
}

// ══════════════════════════════════════════════════════════════
//  ENTRY WIDGET  (used by main.dart via AppRoutes.resourcesAdmin)
//  This is the public surface — import this class in main.dart.
// ══════════════════════════════════════════════════════════════

class ResourcesAdmin extends StatelessWidget {
  const ResourcesAdmin({super.key});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.bg,
        body: const MainShell(),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════
//  MAIN SHELL  —  7-tab bottom navigation
// ══════════════════════════════════════════════════════════════

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;

  static const _tabs = [
    _TabItem(icon: Icons.dashboard_rounded,      label: 'Dashboard'),
    _TabItem(icon: Icons.calendar_month_rounded, label: 'Batches'),
    _TabItem(icon: Icons.people_rounded,         label: 'Users'),
    _TabItem(icon: Icons.menu_book_rounded,      label: 'Syllabus'),
    _TabItem(icon: Icons.devices_rounded,        label: 'Assets'),
    _TabItem(icon: Icons.bar_chart_rounded,      label: 'Resources'),
    _TabItem(icon: Icons.school_rounded,         label: 'Students'),
  ];

  static const _pages = <Widget>[
    AdminDashboardPage(),
    ManageBatchesPage(),
    ActiveUsersPage(),
    SyllabusPage(),
    AssetTrackerPage(),
    ResourcesReportPage(),
    StudentReportPage(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _currentIndex, children: _pages),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.08), blurRadius: 16, offset: const Offset(0, -4))],
        ),
        child: SafeArea(
          child: SizedBox(
            height: 64,
            child: Row(
              children: List.generate(_tabs.length, (i) {
                final sel = i == _currentIndex;
                return Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _currentIndex = i),
                    behavior: HitTestBehavior.opaque,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(_tabs[i].icon, size: 22,
                            color: sel ? AppColors.primary : AppColors.textMuted),
                        const SizedBox(height: 3),
                        Text(_tabs[i].label,
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                              color: sel ? AppColors.primary : AppColors.textMuted,
                            )),
                        const SizedBox(height: 2),
                        if (sel)
                          Container(width: 20, height: 3,
                              decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(2))),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

class _TabItem {
  final IconData icon;
  final String   label;
  const _TabItem({required this.icon, required this.label});
}

// ══════════════════════════════════════════════════════════════
//  SHARED WIDGETS
// ══════════════════════════════════════════════════════════════

class PageHeader extends StatelessWidget {
  final String        title;
  final List<Widget>? actions;
  const PageHeader({super.key, required this.title, this.actions});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: kHeaderGradient),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 16, 20),
          child: Row(children: [
            Expanded(child: Text(title,
                style: const TextStyle(color: Colors.white, fontSize: 20,
                    fontWeight: FontWeight.w800, letterSpacing: -0.3))),
            if (actions != null) ...actions!,
          ]),
        ),
      ),
    );
  }
}

class StatCard extends StatelessWidget {
  final String  label, value;
  final IconData icon;
  final Color   color;
  const StatCard({super.key, required this.label, required this.value,
      required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 12, offset: const Offset(0, 4))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(height: 12),
        Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: color)),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textMuted, fontWeight: FontWeight.w500)),
      ]),
    );
  }
}

class StatusBadge extends StatelessWidget {
  final String label;
  final Color  bg, fg;
  const StatusBadge({super.key, required this.label, required this.bg, required this.fg});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }
}

class LoadingState extends StatelessWidget {
  const LoadingState({super.key});
  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator(color: AppColors.primary));
}

class ErrorState extends StatelessWidget {
  final String       message;
  final VoidCallback onRetry;
  const ErrorState({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.wifi_off_rounded, size: 52, color: AppColors.textMuted),
          const SizedBox(height: 16),
          Text(message, textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted)),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Retry'),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary, foregroundColor: Colors.white),
          ),
        ]),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════
//  1. ADMIN DASHBOARD  —  Applicants & status updates
// ══════════════════════════════════════════════════════════════

class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({super.key});
  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic> _stats = {};
  List<dynamic> _applications = [];
  String _statusFilter = 'All';

  final List<String> _statusOptions =
      ['All', 'Uploaded', 'Under Review', 'Interview', 'Selected', 'Rejected'];

  @override
  void initState() { super.initState(); _fetchData(); }

  Future<void> _fetchData() async {
    setState(() { _loading = true; _error = null; });
    try {
      final data = await ApiService.get('/admin/dashboard');
      setState(() {
        _stats        = data['stats']        ?? {};
        _applications = data['applications'] ?? [];
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _updateStatus(dynamic appId, String status) async {
    await ApiService.post('/admin/update_status', {'application_id': appId, 'status': status});
    _fetchData();
  }

  List<dynamic> get _filtered {
    if (_statusFilter == 'All') return _applications;
    return _applications
        .where((a) => (a['status'] ?? '').toString().toLowerCase() == _statusFilter.toLowerCase())
        .toList();
  }

  Color _statusColor(String s) {
    switch (s.toLowerCase()) {
      case 'selected':    return AppColors.success;
      case 'rejected':    return AppColors.danger;
      case 'interview':   return Colors.purple;
      case 'under review':return AppColors.warning;
      default:            return AppColors.accent;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      PageHeader(title: '📊 Admin Dashboard', actions: [
        IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            onPressed: _fetchData),
      ]),
      Expanded(
        child: _loading
            ? const LoadingState()
            : _error != null
                ? ErrorState(message: _error!, onRetry: _fetchData)
                : RefreshIndicator(
                    onRefresh: _fetchData,
                    child: CustomScrollView(slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            const Text('Overview',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrim)),
                            const SizedBox(height: 12),
                            GridView.count(
                              crossAxisCount: 2, shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 1.4,
                              children: [
                                StatCard(label: 'Total Applications', value: '${_stats['total'] ?? 0}',
                                    icon: Icons.folder_rounded,       color: AppColors.primary),
                                StatCard(label: 'Selected', value: '${_stats['selected'] ?? 0}',
                                    icon: Icons.check_circle_rounded,  color: AppColors.success),
                                StatCard(label: 'Under Review', value: '${_stats['review'] ?? 0}',
                                    icon: Icons.pending_rounded,       color: AppColors.warning),
                                StatCard(label: 'Rejected', value: '${_stats['rejected'] ?? 0}',
                                    icon: Icons.cancel_rounded,        color: AppColors.danger),
                              ],
                            ),
                            const SizedBox(height: 20),
                            const Text('Applications',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.textPrim)),
                            const SizedBox(height: 10),
                            SizedBox(
                              height: 36,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                children: _statusOptions.map((s) {
                                  final sel = s == _statusFilter;
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: GestureDetector(
                                      onTap: () => setState(() => _statusFilter = s),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                                        decoration: BoxDecoration(
                                          color: sel ? AppColors.primary : Colors.white,
                                          borderRadius: BorderRadius.circular(20),
                                          border: Border.all(color: sel ? AppColors.primary : AppColors.border),
                                        ),
                                        child: Text(s,
                                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
                                                color: sel ? Colors.white : AppColors.textMuted)),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ]),
                        ),
                      ),
                      SliverList(
                        delegate: SliverChildBuilderDelegate((ctx, i) {
                          final app    = _filtered[i];
                          final status = app['status'] ?? 'Uploaded';
                          return Container(
                            margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12),
                                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8)]),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Expanded(child: Text(app['name'] ?? 'N/A',
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
                                StatusBadge(label: status,
                                    bg: _statusColor(status).withOpacity(0.12),
                                    fg: _statusColor(status)),
                              ]),
                              const SizedBox(height: 6),
                              Text(app['email'] ?? '',
                                  style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
                              Text('Course: ${app['course'] ?? 'N/A'}',
                                  style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                              const SizedBox(height: 10),
                              Row(children: [
                                _actionBtn('Review', AppColors.warning,  () => _updateStatus(app['id'], 'Under Review')),
                                const SizedBox(width: 6),
                                _actionBtn('Select', AppColors.success,  () => _updateStatus(app['id'], 'Selected')),
                                const SizedBox(width: 6),
                                _actionBtn('Reject', AppColors.danger,   () => _updateStatus(app['id'], 'Rejected')),
                              ]),
                            ]),
                          );
                        }, childCount: _filtered.length),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 20)),
                    ]),
                  ),
      ),
    ]);
  }

  Widget _actionBtn(String label, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(7)),
        child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════
//  2. MANAGE BATCHES
// ══════════════════════════════════════════════════════════════

class ManageBatchesPage extends StatefulWidget {
  const ManageBatchesPage({super.key});
  @override
  State<ManageBatchesPage> createState() => _ManageBatchesPageState();
}

class _ManageBatchesPageState extends State<ManageBatchesPage>
    with SingleTickerProviderStateMixin {
  late TabController _tab;
  bool _loading = true;
  String? _error;
  List<dynamic> _batches = [];

  final _nameCtrl     = TextEditingController();
  final _courseCtrl   = TextEditingController();
  final _trainerCtrl  = TextEditingController();
  final _startCtrl    = TextEditingController();
  final _endCtrl      = TextEditingController();
  final _capacityCtrl = TextEditingController();
  String _batchType   = 'Upcoming';

  final List<String> _types = ['Upcoming', 'Current', 'Workshop', 'Completed'];

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    _fetchBatches();
  }

  @override
  void dispose() { _tab.dispose(); super.dispose(); }

  Future<void> _fetchBatches() async {
    setState(() { _loading = true; _error = null; });
    try {
      final data = await ApiService.get('/get_batches');
      setState(() => _batches = data is List ? data : (data['batches'] ?? []));
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _createBatch() async {
    final body = {
      'batch_name': _nameCtrl.text.trim(),
      'course':     _courseCtrl.text.trim(),
      'trainer':    _trainerCtrl.text.trim(),
      'start_date': _startCtrl.text.trim(),
      'end_date':   _endCtrl.text.trim(),
      'capacity':   int.tryParse(_capacityCtrl.text) ?? 0,
      'type':       _batchType,
    };
    final res = await ApiService.post('/create_batch', body);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res['message'] ?? 'Done')));
    for (final c in [_nameCtrl, _courseCtrl, _trainerCtrl, _startCtrl, _endCtrl, _capacityCtrl]) c.clear();
    _tab.animateTo(1);
    _fetchBatches();
  }

  Future<void> _deleteBatch(dynamic id) async {
    final res = await ApiService.delete('/delete_batch/$id');
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res['message'] ?? 'Deleted')));
    _fetchBatches();
  }

  Color _typeColor(String t) {
    switch (t.toLowerCase()) {
      case 'current':  return AppColors.success;
      case 'upcoming': return AppColors.primary;
      case 'workshop': return const Color(0xFFF59E0B);
      default:         return AppColors.textMuted;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      PageHeader(title: '📅 Manage Batches', actions: [
        IconButton(icon: const Icon(Icons.refresh_rounded, color: Colors.white), onPressed: _fetchBatches),
      ]),
      Container(
        color: AppColors.primaryDk,
        child: TabBar(
          controller: _tab,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          indicatorColor: Colors.white,
          tabs: const [Tab(text: 'Create Batch'), Tab(text: 'All Batches')],
        ),
      ),
      Expanded(
        child: TabBarView(controller: _tab, children: [
          // ── Create Form ──────────────────────────────────────
          SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _formSection('Batch Details', [
                _formField('Batch Name', _nameCtrl,    Icons.badge_rounded),
                _formField('Course',     _courseCtrl,  Icons.menu_book_rounded),
                _formField('Trainer',    _trainerCtrl, Icons.person_rounded),
              ]),
              const SizedBox(height: 16),
              _formSection('Schedule & Capacity', [
                _datePicker('Start Date', _startCtrl),
                _datePicker('End Date',   _endCtrl),
                _formField('Capacity',    _capacityCtrl, Icons.group_rounded, numeric: true),
              ]),
              const SizedBox(height: 16),
              _formSection('Batch Type', [
                DropdownButtonFormField<String>(
                  value: _batchType,
                  decoration: _inputDeco('Type', Icons.category_rounded),
                  items: _types.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                  onChanged: (v) => setState(() => _batchType = v!),
                ),
              ]),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _createBatch,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Create Batch'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary, foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ]),
          ),

          // ── Batch List ───────────────────────────────────────
          _loading
              ? const LoadingState()
              : _error != null
                  ? ErrorState(message: _error!, onRetry: _fetchBatches)
                  : RefreshIndicator(
                      onRefresh: _fetchBatches,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _batches.length,
                        itemBuilder: (ctx, i) {
                          final b    = _batches[i];
                          final type = b['type'] ?? b['batch_type'] ?? 'Upcoming';
                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
                                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 10)]),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Expanded(child: Text(b['batch_name'] ?? 'Batch',
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
                                StatusBadge(label: type,
                                    bg: _typeColor(type).withOpacity(0.12), fg: _typeColor(type)),
                              ]),
                              const SizedBox(height: 6),
                              _infoRow(Icons.menu_book_rounded,  b['course']   ?? ''),
                              _infoRow(Icons.person_rounded,     b['trainer']  ?? ''),
                              _infoRow(Icons.date_range_rounded, '${b['start_date'] ?? ''} → ${b['end_date'] ?? ''}'),
                              _infoRow(Icons.group_rounded,      'Capacity: ${b['capacity'] ?? ''}'),
                              const SizedBox(height: 6),
                              Align(
                                alignment: Alignment.centerRight,
                                child: IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
                                  onPressed: () => _confirmDelete(context, () => _deleteBatch(b['id'])),
                                ),
                              ),
                            ]),
                          );
                        },
                      ),
                    ),
        ]),
      ),
    ]);
  }

  Widget _infoRow(IconData icon, String text) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(children: [
      Icon(icon, size: 13, color: AppColors.textMuted),
      const SizedBox(width: 6),
      Expanded(child: Text(text, style: const TextStyle(fontSize: 12, color: AppColors.textMuted))),
    ]),
  );

  Widget _formSection(String title, List<Widget> fields) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.textPrim)),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8)]),
        child: Column(
          children: fields.map((f) => Padding(padding: const EdgeInsets.only(bottom: 12), child: f)).toList(),
        ),
      ),
    ],
  );

  Widget _formField(String label, TextEditingController ctrl, IconData icon, {bool numeric = false}) =>
      TextFormField(
        controller: ctrl,
        keyboardType: numeric ? TextInputType.number : TextInputType.text,
        decoration: _inputDeco(label, icon),
      );

  Widget _datePicker(String label, TextEditingController ctrl) => TextFormField(
    controller: ctrl,
    readOnly: true,
    decoration: _inputDeco(label, Icons.calendar_today_rounded),
    onTap: () async {
      final d = await showDatePicker(
          context: context, initialDate: DateTime.now(),
          firstDate: DateTime(2020), lastDate: DateTime(2030));
      if (d != null) ctrl.text = DateFormat('yyyy-MM-dd').format(d);
    },
  );

  InputDecoration _inputDeco(String label, IconData icon) => InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon, size: 18, color: AppColors.primary),
    border:        OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.border)),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.border)),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.primary, width: 2)),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    filled: true, fillColor: AppColors.bg,
  );

  void _confirmDelete(BuildContext ctx, VoidCallback onConfirm) {
    showDialog(
      context: ctx,
      builder: (_) => AlertDialog(
        title: const Text('Delete Batch'),
        content: const Text('Are you sure you want to delete this batch?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () { Navigator.pop(ctx); onConfirm(); },
            child: const Text('Delete', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════
//  3. ACTIVE USERS
// ══════════════════════════════════════════════════════════════

class ActiveUsersPage extends StatefulWidget {
  const ActiveUsersPage({super.key});
  @override
  State<ActiveUsersPage> createState() => _ActiveUsersPageState();
}

class _ActiveUsersPageState extends State<ActiveUsersPage> {
  bool _loading = true;
  String? _error;
  List<dynamic> _users = [];
  String _search = '';

  @override
  void initState() { super.initState(); _fetchUsers(); }

  Future<void> _fetchUsers() async {
    setState(() { _loading = true; _error = null; });
    try {
      final data = await ApiService.get('/admin/active_users');
      setState(() => _users = data is List ? data : (data['users'] ?? []));
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  List<dynamic> get _filtered => _users.where((u) {
    final name  = (u['name']  ?? u['FIRST_NAME'] ?? '').toString().toLowerCase();
    final email = (u['email'] ?? u['EMAIL']      ?? '').toString().toLowerCase();
    return name.contains(_search.toLowerCase()) || email.contains(_search.toLowerCase());
  }).toList();

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      PageHeader(title: '👥 Active Users', actions: [
        Padding(
          padding: const EdgeInsets.only(right: 4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: AppColors.success, borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              Container(width: 7, height: 7,
                  decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)),
              const SizedBox(width: 5),
              Text('${_users.length} Live',
                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
        IconButton(icon: const Icon(Icons.refresh_rounded, color: Colors.white), onPressed: _fetchUsers),
      ]),
      Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        child: TextField(
          onChanged: (v) => setState(() => _search = v),
          decoration: InputDecoration(
            hintText: 'Search users…',
            prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textMuted, size: 20),
            filled: true, fillColor: AppColors.bg,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
          ),
        ),
      ),
      Expanded(
        child: _loading
            ? const LoadingState()
            : _error != null
                ? ErrorState(message: _error!, onRetry: _fetchUsers)
                : RefreshIndicator(
                    onRefresh: _fetchUsers,
                    child: ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _filtered.length,
                      itemBuilder: (ctx, i) {
                        final u       = _filtered[i];
                        final name    = u['name']     ?? u['FIRST_NAME'] ?? 'Unknown';
                        final email   = u['email']    ?? u['EMAIL']      ?? '';
                        final role    = u['role']     ?? u['ROLE']       ?? 'User';
                        final lastSeen= u['last_seen']?? u['LAST_SEEN']  ?? '';
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
                              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8)]),
                          child: Row(children: [
                            Container(
                              width: 46, height: 46,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(colors: [Color(0xFF63B3ED), Color(0xFF4F46E5)]),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Center(child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18))),
                            ),
                            const SizedBox(width: 12),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                              Text(email, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                              if (lastSeen.isNotEmpty)
                                Text('Last seen: $lastSeen',
                                    style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                            ])),
                            StatusBadge(
                              label: role,
                              bg: role.toLowerCase() == 'admin'
                                  ? AppColors.primary.withOpacity(0.12)
                                  : AppColors.success.withOpacity(0.12),
                              fg: role.toLowerCase() == 'admin' ? AppColors.primary : AppColors.success,
                            ),
                          ]),
                        );
                      },
                    ),
                  ),
      ),
    ]);
  }
}

// ══════════════════════════════════════════════════════════════
//  4. SYLLABUS
// ══════════════════════════════════════════════════════════════

class SyllabusPage extends StatefulWidget {
  const SyllabusPage({super.key});
  @override
  State<SyllabusPage> createState() => _SyllabusPageState();
}

class _SyllabusPageState extends State<SyllabusPage> {
  bool _loading = true;
  String? _error;
  List<dynamic> _courses = [];
  dynamic _selected;
  Map<String, dynamic>? _syllabusDetail;
  bool _detailLoading = false;

  @override
  void initState() { super.initState(); _fetchCourses(); }

  Future<void> _fetchCourses() async {
    setState(() { _loading = true; _error = null; });
    try {
      final data = await ApiService.get('/courses');
      setState(() => _courses = data is List ? data : (data['courses'] ?? []));
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _loadSyllabus(dynamic courseId) async {
    setState(() { _detailLoading = true; _syllabusDetail = null; });
    try {
      final data = await ApiService.get('/syllabus/$courseId');
      setState(() => _syllabusDetail = data is Map ? Map<String, dynamic>.from(data) : null);
    } catch (_) {
      setState(() => _syllabusDetail = null);
    } finally {
      setState(() => _detailLoading = false);
    }
  }

  Future<void> _deleteSyllabus(dynamic courseId) async {
    final res = await ApiService.post('/syllabus/delete/$courseId', {});
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res['message'] ?? 'Deleted')));
    setState(() { _syllabusDetail = null; _selected = null; });
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      const PageHeader(title: '📚 Course Syllabus'),
      Expanded(
        child: _loading
            ? const LoadingState()
            : _error != null
                ? ErrorState(message: _error!, onRetry: _fetchCourses)
                : Row(children: [
                    // Course list panel
                    Container(
                      width: 140,
                      color: const Color(0xFF1E2940),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Padding(
                          padding: EdgeInsets.fromLTRB(14, 16, 14, 10),
                          child: Text('Courses',
                              style: TextStyle(color: Colors.white70, fontSize: 11,
                                  fontWeight: FontWeight.w700, letterSpacing: 0.5)),
                        ),
                        Expanded(
                          child: ListView.builder(
                            itemCount: _courses.length,
                            itemBuilder: (ctx, i) {
                              final c   = _courses[i];
                              final cid = c['ID'] ?? c['id'];
                              final sel = _selected == cid;
                              return GestureDetector(
                                onTap: () { setState(() => _selected = cid); _loadSyllabus(cid); },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: sel ? AppColors.primary.withOpacity(0.2) : Colors.transparent,
                                    border: sel ? const Border(left: BorderSide(color: AppColors.accent, width: 3)) : null,
                                  ),
                                  child: Text(c['COURSE_NAME'] ?? c['name'] ?? 'Course $i',
                                      style: TextStyle(
                                          color: sel ? AppColors.accent : Colors.white70,
                                          fontSize: 12,
                                          fontWeight: sel ? FontWeight.w700 : FontWeight.w400)),
                                ),
                              );
                            },
                          ),
                        ),
                      ]),
                    ),
                    // Syllabus detail panel
                    Expanded(
                      child: _selected == null
                          ? const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.menu_book_rounded, size: 60, color: AppColors.textMuted),
                              SizedBox(height: 16),
                              Text('Select a course', style: TextStyle(color: AppColors.textMuted)),
                            ]))
                          : _detailLoading
                              ? const LoadingState()
                              : _syllabusDetail == null
                                  ? const Center(child: Text('No syllabus uploaded yet.',
                                        style: TextStyle(color: AppColors.textMuted)))
                                  : SingleChildScrollView(
                                      padding: const EdgeInsets.all(20),
                                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                        Text(_syllabusDetail!['course_name'] ?? 'Syllabus',
                                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.textPrim)),
                                        const SizedBox(height: 16),
                                        _detailCard('Duration', _syllabusDetail!['duration'] ?? 'N/A', Icons.timer_rounded),
                                        const SizedBox(height: 10),
                                        _detailCard('Content', _syllabusDetail!['content'] ?? 'N/A', Icons.subject_rounded),
                                        if (_syllabusDetail!['pdf_url'] != null) ...[
                                          const SizedBox(height: 16),
                                          Container(
                                            padding: const EdgeInsets.all(14),
                                            decoration: BoxDecoration(
                                                color: AppColors.primary.withOpacity(0.08),
                                                borderRadius: BorderRadius.circular(12)),
                                            child: Row(children: [
                                              const Icon(Icons.picture_as_pdf_rounded, color: AppColors.danger),
                                              const SizedBox(width: 10),
                                              const Expanded(child: Text('PDF Syllabus Available',
                                                  style: TextStyle(fontWeight: FontWeight.w600))),
                                              TextButton(onPressed: () {}, child: const Text('View')),
                                            ]),
                                          ),
                                        ],
                                        const SizedBox(height: 20),
                                        if (_syllabusDetail!['is_admin'] == true)
                                          SizedBox(
                                            width: double.infinity,
                                            child: ElevatedButton.icon(
                                              onPressed: () => _deleteSyllabus(_selected),
                                              icon: const Icon(Icons.delete_rounded),
                                              label: const Text('Delete Syllabus'),
                                              style: ElevatedButton.styleFrom(
                                                  backgroundColor: AppColors.danger, foregroundColor: Colors.white,
                                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                                            ),
                                          ),
                                      ]),
                                    ),
                    ),
                  ]),
      ),
    ]);
  }

  Widget _detailCard(String label, String value, IconData icon) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8)]),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 18, color: AppColors.primary),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(value, style: const TextStyle(fontSize: 14, color: AppColors.textPrim)),
      ])),
    ]),
  );
}

// ══════════════════════════════════════════════════════════════
//  5. ASSET TRACKER
// ══════════════════════════════════════════════════════════════

class AssetTrackerPage extends StatefulWidget {
  const AssetTrackerPage({super.key});
  @override
  State<AssetTrackerPage> createState() => _AssetTrackerPageState();
}

class _AssetTrackerPageState extends State<AssetTrackerPage>
    with SingleTickerProviderStateMixin {
  late TabController _tab;
  bool _loading = true;
  String? _error;
  List<dynamic> _assets = [];

  final _idCtrl       = TextEditingController();
  final _ownerCtrl    = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _priceCtrl    = TextEditingController();
  String? _assetType, _modelNo, _serialNo, _vendorName, _condition, _status;
  DateTime? _purchaseDate, _warrantyExpiry;

  final Map<String, List<String>> _models  = {
    'Laptop':  ['HP-245G8','Dell-Inspiron15','Lenovo-V14','Acer-Aspire3'],
    'Monitor': ['Dell-U2419H','HP-24mh','LG-24MP59G','Samsung-LS24R350'],
    'Mobile':  ['iPhone 15','Samsung S23','OnePlus 11','Xiaomi 13'],
    'Printer': ['HP-LaserJet M507','Canon MF244dw','Epson-L3150','Brother-HL-L2350DW'],
    'Router':  ['TP-Link-Archer C6','Netgear-R7000','Cisco-RV340','D-Link-DIR-825'],
  };
  final Map<String, List<String>> _serials = {
    'Laptop': ['SN9845371','SN9845372','SN9845373','SN9845374'],
    'Monitor':['SN9945371','SN9945372','SN9945373','SN9945374'],
    'Mobile': ['SN8745371','SN8745372','SN8745373','SN8745374'],
    'Printer':['SN8645371','SN8645372','SN8645373','SN8645374'],
    'Router': ['SN8545371','SN8545372','SN8545373','SN8545374'],
  };
  final Map<String, List<String>> _vendors = {
    'Laptop': ['HP','Dell','Lenovo','Acer'],
    'Monitor':['Dell','HP','LG','Samsung'],
    'Mobile': ['Apple','Samsung','OnePlus','Xiaomi'],
    'Printer':['HP','Canon','Epson','Brother'],
    'Router': ['TP-Link','Netgear','Cisco','D-Link'],
  };

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    _fetchAssets();
  }

  @override
  void dispose() { _tab.dispose(); super.dispose(); }

  Future<void> _fetchAssets() async {
    setState(() { _loading = true; _error = null; });
    try {
      final data = await ApiService.get('/get_assets');
      setState(() => _assets = data is List ? data : []);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  Future<void> _submitAsset() async {
    final body = {
      'assetId':       _idCtrl.text.trim(),
      'assetType':     _assetType,
      'modelNo':       _modelNo,
      'serialNo':      _serialNo,
      'ownedBy':       _ownerCtrl.text.trim(),
      'purchaseDate':  _purchaseDate != null ? DateFormat('yyyy-MM-dd').format(_purchaseDate!) : '',
      'warrantyExpiry':_warrantyExpiry != null ? DateFormat('yyyy-MM-dd').format(_warrantyExpiry!) : '',
      'vendorName':    _vendorName,
      'location':      _locationCtrl.text.trim(),
      'condition':     _condition,
      'status':        _status,
      'price':         double.tryParse(_priceCtrl.text) ?? 0,
    };
    final res = await ApiService.post('/submit', body);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res['message'] ?? 'Asset added')));
    _tab.animateTo(1);
    _fetchAssets();
  }

  Future<void> _deleteAsset(String id) async {
    final res = await ApiService.delete('/delete_asset/$id');
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(res['message'] ?? 'Deleted')));
    _fetchAssets();
  }

  Color _conditionColor(String c) {
    switch (c.toLowerCase()) {
      case 'working':     return AppColors.success;
      case 'under repair':return AppColors.warning;
      default:            return AppColors.danger;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      const PageHeader(title: '🖥️ Asset Tracker'),
      Container(
        color: AppColors.primaryDk,
        child: TabBar(
          controller: _tab,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          indicatorColor: Colors.white,
          tabs: const [Tab(text: 'Add Asset'), Tab(text: 'Asset Report')],
        ),
      ),
      Expanded(
        child: TabBarView(controller: _tab, children: [
          // ── Add Asset Form ──
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              _assetFormSection(),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _submitAsset,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add Asset'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary, foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ]),
          ),

          // ── Asset Report ──
          _loading
              ? const LoadingState()
              : _error != null
                  ? ErrorState(message: _error!, onRetry: _fetchAssets)
                  : RefreshIndicator(
                      onRefresh: _fetchAssets,
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _assets.length,
                        itemBuilder: (ctx, i) {
                          final a         = _assets[i];
                          final condition = a['condition'] ?? '';
                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white, borderRadius: BorderRadius.circular(14),
                              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8)],
                              border: Border(left: BorderSide(color: _conditionColor(condition), width: 4)),
                            ),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Expanded(child: Text('${a['asset_id'] ?? ''} — ${a['asset_type'] ?? ''}',
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
                                StatusBadge(label: condition,
                                    bg: _conditionColor(condition).withOpacity(0.12),
                                    fg: _conditionColor(condition)),
                              ]),
                              const SizedBox(height: 6),
                              Text('${a['model_no'] ?? ''}  |  ${a['serial_no'] ?? ''}',
                                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                              Text('Owner: ${a['owned_by'] ?? ''}',
                                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                              Text('Vendor: ${a['vendor_name'] ?? ''}  |  ${a['location'] ?? ''}',
                                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                              Text('Purchase: ${a['purchase_date'] ?? ''}  |  Warranty: ${a['warranty_expiry'] ?? ''}',
                                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                              Row(children: [
                                StatusBadge(label: a['status'] ?? '',
                                    bg: AppColors.primary.withOpacity(0.1), fg: AppColors.primary),
                                const Spacer(),
                                Text('₹${a['price'] ?? ''}',
                                    style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary, fontSize: 15)),
                                const SizedBox(width: 10),
                                GestureDetector(
                                  onTap: () => _deleteAsset('${a['asset_id']}'),
                                  child: const Icon(Icons.delete_outline_rounded, color: AppColors.danger, size: 22),
                                ),
                              ]),
                            ]),
                          );
                        },
                      ),
                    ),
        ]),
      ),
    ]);
  }

  Widget _assetFormSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8)]),
      child: Column(children: [
        _field(_idCtrl, 'Asset ID', Icons.qr_code_rounded),
        const SizedBox(height: 12),
        _dropdown('Asset Type', ['Laptop','Monitor','Mobile','Printer','Router'], _assetType, (v) {
          setState(() { _assetType = v; _modelNo = null; _serialNo = null; _vendorName = null; });
        }),
        const SizedBox(height: 12),
        _dropdown('Model No',  _assetType != null ? (_models[_assetType]  ?? []) : [], _modelNo,   (v) => setState(() => _modelNo   = v)),
        const SizedBox(height: 12),
        _dropdown('Serial No', _assetType != null ? (_serials[_assetType] ?? []) : [], _serialNo,  (v) => setState(() => _serialNo  = v)),
        const SizedBox(height: 12),
        _field(_ownerCtrl, 'Owned By', Icons.person_rounded),
        const SizedBox(height: 12),
        _datePick('Purchase Date',   _purchaseDate,   (d) => setState(() => _purchaseDate   = d)),
        const SizedBox(height: 12),
        _datePick('Warranty Expiry', _warrantyExpiry, (d) => setState(() => _warrantyExpiry = d)),
        const SizedBox(height: 12),
        _dropdown('Vendor',    _assetType != null ? (_vendors[_assetType]  ?? []) : [], _vendorName, (v) => setState(() => _vendorName = v)),
        const SizedBox(height: 12),
        _field(_locationCtrl, 'Location', Icons.location_on_rounded),
        const SizedBox(height: 12),
        _dropdown('Condition', ['Working','Under Repair','Scrap'],       _condition, (v) => setState(() => _condition = v)),
        const SizedBox(height: 12),
        _dropdown('Status',    ['Allocated','In Stock','Returned'],      _status,    (v) => setState(() => _status    = v)),
        const SizedBox(height: 12),
        _field(_priceCtrl, 'Price (₹)', Icons.currency_rupee_rounded, numeric: true),
      ]),
    );
  }

  Widget _field(TextEditingController ctrl, String label, IconData icon, {bool numeric = false}) =>
      TextFormField(
        controller: ctrl,
        keyboardType: numeric ? TextInputType.number : TextInputType.text,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon, size: 18, color: AppColors.primary),
          border:        OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.border)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.border)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.primary, width: 2)),
          filled: true, fillColor: AppColors.bg,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
      );

  Widget _dropdown(String label, List<String> items, String? value, ValueChanged<String?> onChanged) =>
      DropdownButtonFormField<String>(
        value: items.contains(value) ? value : null,
        decoration: InputDecoration(
          labelText: label,
          border:        OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.border)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.border)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: AppColors.primary, width: 2)),
          filled: true, fillColor: AppColors.bg,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
        items: items.map((e) => DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(fontSize: 14)))).toList(),
        onChanged: onChanged,
      );

  Widget _datePick(String label, DateTime? val, ValueChanged<DateTime> onPicked) => GestureDetector(
    onTap: () async {
      final d = await showDatePicker(
          context: context, initialDate: DateTime.now(),
          firstDate: DateTime(2015), lastDate: DateTime(2040));
      if (d != null) onPicked(d);
    },
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border)),
      child: Row(children: [
        const Icon(Icons.calendar_today_rounded, size: 18, color: AppColors.primary),
        const SizedBox(width: 10),
        Text(val != null ? DateFormat('yyyy-MM-dd').format(val) : label,
            style: TextStyle(color: val != null ? AppColors.textPrim : AppColors.textMuted, fontSize: 14)),
      ]),
    ),
  );
}

// ══════════════════════════════════════════════════════════════
//  6. RESOURCES REPORT
// ══════════════════════════════════════════════════════════════

class ResourcesReportPage extends StatefulWidget {
  const ResourcesReportPage({super.key});
  @override
  State<ResourcesReportPage> createState() => _ResourcesReportPageState();
}

class _ResourcesReportPageState extends State<ResourcesReportPage> {
  bool _loading = true;
  String? _error;
  List<dynamic> _resources = [];
  String _filter = 'All';
  final List<String> _filters = ['All', 'Allocated', 'In Stock', 'Returned'];

  @override
  void initState() { super.initState(); _fetch(); }

  Future<void> _fetch() async {
    setState(() { _loading = true; _error = null; });
    try {
      final data = await ApiService.get('/get_assets');
      setState(() => _resources = data is List ? data : []);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  List<dynamic> get _filtered => _filter == 'All'
      ? _resources
      : _resources.where((r) => (r['status'] ?? '').toString() == _filter).toList();

  Map<String, int> get _summary {
    final m = <String, int>{'Total': _resources.length, 'Allocated': 0, 'In Stock': 0, 'Returned': 0};
    for (final r in _resources) {
      final s = r['status'] ?? '';
      if (m.containsKey(s)) m[s] = m[s]! + 1;
    }
    return m;
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      PageHeader(title: '📊 Resources Report', actions: [
        IconButton(icon: const Icon(Icons.refresh_rounded, color: Colors.white), onPressed: _fetch),
      ]),
      Expanded(
        child: _loading
            ? const LoadingState()
            : _error != null
                ? ErrorState(message: _error!, onRetry: _fetch)
                : RefreshIndicator(
                    onRefresh: _fetch,
                    child: CustomScrollView(slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            GridView.count(
                              crossAxisCount: 2, shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.6,
                              children: [
                                StatCard(label: 'Total Assets', value: '${_summary['Total']}',
                                    icon: Icons.devices_rounded,           color: AppColors.primary),
                                StatCard(label: 'Allocated',    value: '${_summary['Allocated']}',
                                    icon: Icons.assignment_ind_rounded,    color: AppColors.warning),
                                StatCard(label: 'In Stock',     value: '${_summary['In Stock']}',
                                    icon: Icons.inventory_2_rounded,       color: AppColors.success),
                                StatCard(label: 'Returned',     value: '${_summary['Returned']}',
                                    icon: Icons.keyboard_return_rounded,   color: AppColors.textMuted),
                              ],
                            ),
                            const SizedBox(height: 16),
                            SizedBox(
                              height: 36,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                children: _filters.map((f) {
                                  final sel = f == _filter;
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: GestureDetector(
                                      onTap: () => setState(() => _filter = f),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                                        decoration: BoxDecoration(
                                          color: sel ? AppColors.primary : Colors.white,
                                          borderRadius: BorderRadius.circular(20),
                                          border: Border.all(color: sel ? AppColors.primary : AppColors.border),
                                        ),
                                        child: Text(f,
                                            style: TextStyle(
                                                color: sel ? Colors.white : AppColors.textMuted,
                                                fontSize: 12, fontWeight: FontWeight.w600)),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ]),
                        ),
                      ),
                      SliverList(
                        delegate: SliverChildBuilderDelegate((ctx, i) {
                          final r = _filtered[i];
                          return Container(
                            margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12),
                                boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 8)]),
                            child: Row(children: [
                              Container(
                                width: 44, height: 44,
                                decoration: BoxDecoration(
                                    color: AppColors.primary.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(10)),
                                child: const Icon(Icons.devices_rounded, color: AppColors.primary, size: 22),
                              ),
                              const SizedBox(width: 12),
                              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${r['asset_id'] ?? ''} — ${r['asset_type'] ?? ''}',
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                                Text('${r['model_no'] ?? ''}  ·  ${r['owned_by'] ?? ''}',
                                    style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                                Text('${r['location'] ?? ''}',
                                    style: const TextStyle(color: AppColors.textMuted, fontSize: 11)),
                              ])),
                              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                Text('₹${r['price'] ?? ''}',
                                    style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary, fontSize: 14)),
                                const SizedBox(height: 4),
                                StatusBadge(label: r['status'] ?? '',
                                    bg: AppColors.success.withOpacity(0.1), fg: AppColors.success),
                              ]),
                            ]),
                          );
                        }, childCount: _filtered.length),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 20)),
                    ]),
                  ),
      ),
    ]);
  }
}

// ══════════════════════════════════════════════════════════════
//  7. STUDENT REPORT
// ══════════════════════════════════════════════════════════════

class StudentReportPage extends StatefulWidget {
  const StudentReportPage({super.key});
  @override
  State<StudentReportPage> createState() => _StudentReportPageState();
}

class _StudentReportPageState extends State<StudentReportPage> {
  bool _loading = false;
  String? _error;
  List<dynamic> _students = [];
  final _searchCtrl = TextEditingController();
  bool _searched = false;

  Future<void> _search() async {
    final q = _searchCtrl.text.trim();
    setState(() { _loading = true; _error = null; _searched = true; });
    try {
      final data = await ApiService.get('/student_report?q=${Uri.encodeComponent(q)}');
      setState(() => _students = data is List ? data : (data['students'] ?? []));
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      const PageHeader(title: '🎓 Student Report'),
      Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _searchCtrl,
              decoration: InputDecoration(
                hintText: 'Search by name, ID or email…',
                prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textMuted, size: 20),
                filled: true, fillColor: AppColors.bg,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
              onSubmitted: (_) => _search(),
            ),
          ),
          const SizedBox(width: 10),
          ElevatedButton(
            onPressed: _search,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary, foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            ),
            child: const Text('Search'),
          ),
        ]),
      ),
      Expanded(
        child: !_searched
            ? const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.school_rounded, size: 64, color: AppColors.textMuted),
                SizedBox(height: 16),
                Text('Search for a student above', style: TextStyle(color: AppColors.textMuted)),
              ]))
            : _loading
                ? const LoadingState()
                : _error != null
                    ? ErrorState(message: _error!, onRetry: _search)
                    : _students.isEmpty
                        ? const Center(child: Text('No students found.', style: TextStyle(color: AppColors.textMuted)))
                        : ListView.builder(
                            padding: const EdgeInsets.all(16),
                            itemCount: _students.length,
                            itemBuilder: (ctx, i) {
                              final s = _students[i];
                              return GestureDetector(
                                onTap: () => _showStudentDetail(context, s),
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14),
                                      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 10)]),
                                  child: Row(children: [
                                    Container(
                                      width: 48, height: 48,
                                      decoration: BoxDecoration(
                                        gradient: const LinearGradient(colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)]),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Center(child: Text(
                                          (s['FIRST_NAME'] ?? s['name'] ?? '?')[0].toUpperCase(),
                                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 20))),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text('${s['FIRST_NAME'] ?? ''} ${s['LAST_NAME'] ?? s['name'] ?? ''}',
                                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                                      Text(s['EMAIL'] ?? s['email'] ?? '',
                                          style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
                                      Text('ID: ${s['REGISTRATION_ID'] ?? s['id'] ?? ''}',
                                          style: const TextStyle(color: AppColors.primary, fontSize: 12, fontWeight: FontWeight.w600)),
                                    ])),
                                    const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
                                  ]),
                                ),
                              );
                            },
                          ),
      ),
    ]);
  }

  void _showStudentDetail(BuildContext context, Map<dynamic, dynamic> s) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _StudentDetailSheet(student: s),
    );
  }
}

class _StudentDetailSheet extends StatelessWidget {
  final Map<dynamic, dynamic> student;
  const _StudentDetailSheet({required this.student});

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (_, ctrl) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(children: [
          Center(child: Container(width: 40, height: 4, margin: const EdgeInsets.only(top: 12),
              decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4)))),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Row(children: [
              Container(
                width: 56, height: 56,
                decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)]),
                    borderRadius: BorderRadius.circular(14)),
                child: Center(child: Text(
                    (student['FIRST_NAME'] ?? '?')[0].toUpperCase(),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 24))),
              ),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${student['FIRST_NAME'] ?? ''} ${student['LAST_NAME'] ?? ''}',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                Text(student['EMAIL'] ?? '',
                    style: const TextStyle(color: AppColors.textMuted, fontSize: 13)),
              ])),
              IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(context)),
            ]),
          ),
          const Divider(height: 28),
          Expanded(
            child: DefaultTabController(
              length: 3,
              child: Column(children: [
                const TabBar(
                  labelColor: AppColors.primary,
                  unselectedLabelColor: AppColors.textMuted,
                  indicatorColor: AppColors.primary,
                  tabs: [Tab(text: 'Basic'), Tab(text: 'Professional'), Tab(text: 'Registration')],
                ),
                Expanded(
                  child: TabBarView(children: [
                    _detailPane([
                      _row('First Name', student['FIRST_NAME']),
                      _row('Last Name',  student['LAST_NAME']),
                      _row('Phone',      student['PHONE']),
                      _row('Address',    student['ADDRESS']),
                    ]),
                    _detailPane([
                      _row('Employed',   student['EMPLOYED']   ?? student['employed']),
                      _row('Experience', student['EXPERIENCE'] ?? student['experience']),
                      _row('Location',   student['LOCATION']   ?? student['location']),
                    ]),
                    _detailPane([
                      _row('Registration ID', student['REGISTRATION_ID']),
                      _row('Course',          student['COURSE'] ?? student['course']),
                      _row('Email',           student['EMAIL']),
                      if (student['RESUME_PATH'] != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: ElevatedButton.icon(
                            onPressed: () {},
                            icon: const Icon(Icons.download_rounded, size: 16),
                            label: const Text('Download Resume'),
                            style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary, foregroundColor: Colors.white),
                          ),
                        ),
                    ]),
                  ]),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  static Widget _detailPane(List<Widget> rows) =>
      ListView(padding: const EdgeInsets.all(20), children: rows);

  static Widget _row(String label, dynamic value) => Container(
    padding: const EdgeInsets.symmetric(vertical: 10),
    decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.border))),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(width: 120,
          child: Text(label, style: const TextStyle(color: AppColors.textMuted, fontSize: 13, fontWeight: FontWeight.w600))),
      Expanded(child: Text('${value ?? 'N/A'}',
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrim))),
    ]),
  );
}
