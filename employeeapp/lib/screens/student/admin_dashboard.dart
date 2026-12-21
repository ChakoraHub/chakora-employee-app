import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../config/app_config.dart';

// ─────────────────────────────────────────────
//  ENTRY POINT
// ─────────────────────────────────────────────
void main() {
  runApp(const AdminApp());
}

// ─────────────────────────────────────────────
//  ROOT APP
// ─────────────────────────────────────────────
class AdminApp extends StatelessWidget {
  const AdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Chakora Admin',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF3E70D6)),
      ),
      home: const AdminDashboardScreen(),
    );
  }
}

// ─────────────────────────────────────────────
//  CONSTANTS  –  replace base URL with your
//  microservice gateway / API base URL
// ─────────────────────────────────────────────
class ApiConfig {
  // ⚠️  Point this to your microservice base URL
  static const String baseUrl = AppConfig.onboardingservice;

  static Uri get applications => Uri.parse('$baseUrl/applications');
  static Uri updateStatus() => Uri.parse('$baseUrl/update-status');
  static Uri deleteApplication() => Uri.parse('$baseUrl/delete-application');
  static Uri downloadResume(String appId) =>
      Uri.parse('$baseUrl/download-resume/${Uri.encodeComponent(appId)}');
  static Uri viewApplication(String appId) =>
      Uri.parse('$baseUrl/track-application?id=${Uri.encodeComponent(appId)}');
}

// ─────────────────────────────────────────────
//  STATUS OPTIONS  (matches HTML dropdown)
// ─────────────────────────────────────────────
const List<String> kStatusOptions = [
  'Pending for Review',
  '1st Round Interview',
  '2nd Round Interview',
  'Selected',
  'Rejected',
  'Evaluation in Progress',
  'Consent from Applicant',
  'Offer Letter Sent',
];

// ─────────────────────────────────────────────
//  MODEL
// ─────────────────────────────────────────────
class Application {
  final String applicationId;
  final String name;
  final String email;
  final DateTime appliedDate;
  String status;
  final String? notes;

  Application({
    required this.applicationId,
    required this.name,
    required this.email,
    required this.appliedDate,
    required this.status,
    this.notes,
  });

  factory Application.fromJson(Map<String, dynamic> json) {
    return Application(
      applicationId: json['application_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      appliedDate: DateTime.tryParse(json['applied_date']?.toString() ?? '') ??
          DateTime.now(),
      status: json['status']?.toString() ?? '',
      notes: json['notes']?.toString(),
    );
  }
}

// ─────────────────────────────────────────────
//  API SERVICE
// ─────────────────────────────────────────────
class ApplicationService {
  static Future<List<Application>> fetchApplications() async {
    final response = await http.get(ApiConfig.applications);
    if (response.statusCode != 200) {
      throw Exception('Failed to load applications (${response.statusCode})');
    }
    final decoded = jsonDecode(response.body);
    final dynamic raw = decoded is Map && decoded['body'] is String
        ? jsonDecode(decoded['body'])
        : decoded;
    final List<dynamic> list =
        (raw is Map ? raw['applications'] : raw) as List<dynamic>;
    return list.map((e) => Application.fromJson(e as Map<String, dynamic>)).toList();
  }

  static Future<void> updateStatus({
    required String applicationId,
    required String status,
    String notes = '',
    String adminUsername = 'ADMIN',
  }) async {
    final response = await http.put(
      ApiConfig.updateStatus(),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'application_id': applicationId,
        'status': status,
        'admin_username': adminUsername,
        'notes': notes,
      }),
    );
    if (response.statusCode != 200) {
      throw Exception('Failed to update status (${response.statusCode})');
    }
  }

  static Future<void> deleteApplication(String applicationId) async {
    final response = await http.delete(
      ApiConfig.deleteApplication(),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'action': 'delete',
        'application_id': applicationId,
      }),
    );
    if (response.statusCode != 200) {
      final body = jsonDecode(response.body);
      throw Exception(body['message'] ?? 'Failed to delete application');
    }
  }
}

// ─────────────────────────────────────────────
//  STATUS HELPERS
// ─────────────────────────────────────────────
Color _statusBgColor(String status) {
  if (status.contains('Upload')) return const Color(0xFFE3F2FD);
  if (status.contains('Review') || status.contains('Evaluation'))
    return const Color(0xFFFFF3E0);
  if (status.contains('Interview') || status.contains('Consent'))
    return const Color(0xFFF3E5F5);
  if (status == 'Selected' || status.contains('Offer'))
    return const Color(0xFFE8F5E9);
  if (status == 'Rejected') return const Color(0xFFFFEBEE);
  return const Color(0xFFFFF3E0);
}

Color _statusTextColor(String status) {
  if (status.contains('Upload')) return const Color(0xFF1976D2);
  if (status.contains('Review') || status.contains('Evaluation'))
    return const Color(0xFFF57C00);
  if (status.contains('Interview') || status.contains('Consent'))
    return const Color(0xFF7B1FA2);
  if (status == 'Selected' || status.contains('Offer'))
    return const Color(0xFF388E3C);
  if (status == 'Rejected') return const Color(0xFFD32F2F);
  return const Color(0xFFF57C00);
}

IconData _statusIcon(String status) {
  if (status.contains('Upload')) return Icons.upload_file;
  if (status.contains('Review')) return Icons.rate_review;
  if (status.contains('Interview')) return Icons.mic;
  if (status == 'Selected') return Icons.check_circle;
  if (status == 'Rejected') return Icons.cancel;
  if (status.contains('Offer')) return Icons.description;
  if (status.contains('Consent')) return Icons.handshake;
  if (status.contains('Evaluation')) return Icons.pending_actions;
  return Icons.info;
}

// ─────────────────────────────────────────────
//  DASHBOARD SCREEN
// ─────────────────────────────────────────────
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  List<Application> _applications = [];
  List<Application> _filtered = [];
  bool _loading = true;
  String? _error;
  String _searchQuery = '';
  String _filterStatus = 'All';
  final TextEditingController _searchCtrl = TextEditingController();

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
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final apps = await ApplicationService.fetchApplications();
      setState(() {
        _applications = apps;
        _loading = false;
      });
      _applyFilters();
    } catch (e) {
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _applyFilters() {
    setState(() {
      _filtered = _applications.where((a) {
        final matchSearch = _searchQuery.isEmpty ||
            a.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
            a.email.toLowerCase().contains(_searchQuery.toLowerCase()) ||
            a.applicationId.toLowerCase().contains(_searchQuery.toLowerCase());
        final matchStatus =
            _filterStatus == 'All' || a.status == _filterStatus;
        return matchSearch && matchStatus;
      }).toList();
    });
  }

  // ── stats ──
  int get _total => _applications.length;
  int get _pending =>
      _applications.where((a) => a.status == 'Pending for Review').length;
  int get _interview => _applications
      .where((a) =>
          a.status == '1st Round Interview' || a.status == '2nd Round Interview')
      .length;
  int get _selected =>
      _applications.where((a) => a.status == 'Selected').length;

  // ── update modal ──
  Future<void> _openUpdateModal(Application app) async {
    String selectedStatus = app.status;
    final notesCtrl = TextEditingController(text: app.notes ?? '');

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setModal) {
          return Container(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // drag handle
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey[300],
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Icon(Icons.edit_note,
                          color: Color(0xFF667EEA), size: 28),
                      const SizedBox(width: 10),
                      const Text(
                        'Update Application Status',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // App ID (read-only)
                  _labelText('Application ID'),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F5F5),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Text(app.applicationId,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(height: 16),

                  // Status dropdown
                  _labelText('New Status *'),
                  DropdownButtonFormField<String>(
                    value: kStatusOptions.contains(selectedStatus)
                        ? selectedStatus
                        : null,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                    ),
                    hint: const Text('Select Status'),
                    items: kStatusOptions
                        .map((s) => DropdownMenuItem(
                            value: s,
                            child: Text(s,
                                style: TextStyle(
                                    fontSize: 13,
                                    color: _statusTextColor(s)))))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setModal(() => selectedStatus = v);
                    },
                  ),
                  const SizedBox(height: 16),

                  // Notes
                  _labelText('Notes (Optional)'),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintText: 'Add any notes...',
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Submit button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF667EEA),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () async {
                        if (!kStatusOptions.contains(selectedStatus)) {
                          _showSnack('Please select a status', isError: true);
                          return;
                        }
                        Navigator.pop(ctx);
                        await _doUpdate(
                          app,
                          selectedStatus,
                          notesCtrl.text,
                        );
                      },
                      child: const Text('Update Status',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
          );
        });
      },
    );
  }

  Future<void> _doUpdate(
      Application app, String status, String notes) async {
    try {
      await ApplicationService.updateStatus(
        applicationId: app.applicationId,
        status: status,
        notes: notes,
      );
      _showSnack('Status updated successfully!');
      await _load();
    } catch (e) {
      _showSnack('Error: $e', isError: true);
    }
  }

  Future<void> _confirmDelete(Application app) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red),
            SizedBox(width: 8),
            Text('Delete Application'),
          ],
        ),
        content: Text(
            'Are you sure you want to delete the application of ${app.name}?\n\nThis action cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child:
                const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      try {
        await ApplicationService.deleteApplication(app.applicationId);
        _showSnack('Application deleted successfully!');
        await _load();
      } catch (e) {
        _showSnack('Error: $e', isError: true);
      }
    }
  }

  void _openDetailView(Application app) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ApplicationDetailScreen(
          application: app,
          onUpdate: (a) => _openUpdateModal(a),
          onDelete: (a) => _confirmDelete(a),
        ),
      ),
    );
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor:
            isError ? Colors.red.shade700 : const Color(0xFF388E3C),
        behavior: SnackBarBehavior.floating,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  Widget _labelText(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text,
            style: const TextStyle(
                fontWeight: FontWeight.w600, color: Color(0xFF333333))),
      );

  // ─────────────── BUILD ───────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF3E70D6), Color(0xFF4B8BFF)],
            ),
          ),
        ),
        title: const Text(
          'Admin Dashboard',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
          PopupMenuButton<String>(
            icon: const CircleAvatar(
              radius: 18,
              backgroundColor: Colors.white24,
              child: Icon(Icons.person, color: Colors.white),
            ),
            onSelected: (v) {
              // Wire up to your auth/nav logic
              _showSnack('Tapped: $v');
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'profile', child: Text('Profile')),
              const PopupMenuItem(value: 'settings', child: Text('Settings')),
              const PopupMenuItem(value: 'logout', child: Text('Logout')),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loading
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: Color(0xFF667EEA)),
                  SizedBox(height: 16),
                  Text('Loading applications…',
                      style: TextStyle(color: Colors.grey)),
                ],
              ),
            )
          : _error != null
              ? _buildError()
              : RefreshIndicator(
                  color: const Color(0xFF667EEA),
                  onRefresh: _load,
                  child: CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(child: _buildStats()),
                      SliverToBoxAdapter(child: _buildSearchAndFilter()),
                      _filtered.isEmpty
                          ? const SliverFillRemaining(
                              child: Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.search_off,
                                        size: 64, color: Colors.grey),
                                    SizedBox(height: 12),
                                    Text('No applications found',
                                        style: TextStyle(
                                            color: Colors.grey, fontSize: 16)),
                                  ],
                                ),
                              ),
                            )
                          : SliverList(
                              delegate: SliverChildBuilderDelegate(
                                (ctx, i) =>
                                    _buildApplicationCard(_filtered[i]),
                                childCount: _filtered.length,
                              ),
                            ),
                      const SliverToBoxAdapter(child: SizedBox(height: 20)),
                    ],
                  ),
                ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 64),
            const SizedBox(height: 16),
            Text(
              'Error loading applications',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(color: Colors.red),
            ),
            const SizedBox(height: 8),
            Text(_error ?? '',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey)),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF667EEA),
                  foregroundColor: Colors.white),
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
              onPressed: _load,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStats() {
    final cards = [
      _StatItem('Total', _total, Icons.people, const Color(0xFF667EEA)),
      _StatItem('Pending', _pending, Icons.pending, const Color(0xFFF57C00)),
      _StatItem(
          'Interview', _interview, Icons.mic, const Color(0xFF7B1FA2)),
      _StatItem(
          'Selected', _selected, Icons.check_circle, const Color(0xFF388E3C)),
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 4),
      child: GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 2.1,
        children: cards
            .map((c) => _buildStatCard(c.label, c.count, c.icon, c.color))
            .toList(),
      ),
    );
  }

  Widget _buildStatCard(
      String label, int count, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 6, offset: Offset(0, 2))
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: color.withOpacity(0.1),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(count.toString(),
                  style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: color)),
              Text(label,
                  style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSearchAndFilter() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Search
          TextField(
            controller: _searchCtrl,
            decoration: InputDecoration(
              hintText: 'Search by name, email or ID…',
              prefixIcon: const Icon(Icons.search, color: Color(0xFF667EEA)),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _searchQuery = '');
                        _applyFilters();
                      })
                  : null,
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
            ),
            onChanged: (v) {
              setState(() => _searchQuery = v);
              _applyFilters();
            },
          ),
          const SizedBox(height: 10),
          // Filter chips
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: ['All', ...kStatusOptions].map((s) {
                final selected = _filterStatus == s;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(s,
                        style: TextStyle(
                            fontSize: 12,
                            color: selected
                                ? Colors.white
                                : const Color(0xFF333333))),
                    selected: selected,
                    selectedColor: const Color(0xFF667EEA),
                    backgroundColor: Colors.white,
                    checkmarkColor: Colors.white,
                    side: BorderSide(
                        color: selected
                            ? const Color(0xFF667EEA)
                            : Colors.grey.shade300),
                    onSelected: (_) {
                      setState(() => _filterStatus = s);
                      _applyFilters();
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Showing ${_filtered.length} of $_total applications',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  Widget _buildApplicationCard(Application app) {
    final bgColor = _statusBgColor(app.status);
    final textColor = _statusTextColor(app.status);
    final icon = _statusIcon(app.status);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        color: Colors.white,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _openDetailView(app),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top row: name + status badge
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor:
                          const Color(0xFF667EEA).withOpacity(0.12),
                      child: Text(
                        app.name.isNotEmpty
                            ? app.name[0].toUpperCase()
                            : '?',
                        style: const TextStyle(
                            color: Color(0xFF667EEA),
                            fontWeight: FontWeight.bold,
                            fontSize: 18),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(app.name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 15)),
                          const SizedBox(height: 2),
                          Text(app.email,
                              style: const TextStyle(
                                  color: Colors.grey, fontSize: 13)),
                        ],
                      ),
                    ),
                    // Status badge
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: bgColor,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 12, color: textColor),
                          const SizedBox(width: 4),
                          Text(
                            app.status,
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: textColor),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // App ID + Date
                Row(
                  children: [
                    const Icon(Icons.tag, size: 14, color: Colors.grey),
                    const SizedBox(width: 4),
                    Text(app.applicationId,
                        style:
                            const TextStyle(fontSize: 12, color: Colors.grey)),
                    const Spacer(),
                    const Icon(Icons.calendar_today,
                        size: 14, color: Colors.grey),
                    const SizedBox(width: 4),
                    Text(
                      '${app.appliedDate.day}/${app.appliedDate.month}/${app.appliedDate.year}',
                      style:
                          const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
                const Divider(height: 20),
                // Action buttons
                Row(
                  children: [
                    Expanded(
                      child: _actionButton(
                        label: 'Update',
                        icon: Icons.edit,
                        color: const Color(0xFF667EEA),
                        onTap: () => _openUpdateModal(app),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _actionButton(
                        label: 'View',
                        icon: Icons.visibility,
                        color: const Color(0xFF00A86B),
                        onTap: () => _openDetailView(app),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _actionButton(
                        label: 'Delete',
                        icon: Icons.delete,
                        color: Colors.red,
                        onTap: () => _confirmDelete(app),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _actionButton({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return ElevatedButton.icon(
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: Icon(icon, size: 14),
      label: Text(label, style: const TextStyle(fontSize: 12)),
      onPressed: onTap,
    );
  }
}

// ─────────────────────────────────────────────
//  DETAIL SCREEN
// ─────────────────────────────────────────────
class ApplicationDetailScreen extends StatelessWidget {
  final Application application;
  final void Function(Application) onUpdate;
  final void Function(Application) onDelete;

  const ApplicationDetailScreen({
    super.key,
    required this.application,
    required this.onUpdate,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final app = application;
    final bgColor = _statusBgColor(app.status);
    final textColor = _statusTextColor(app.status);
    final icon = _statusIcon(app.status);

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF3E70D6), Color(0xFF4B8BFF)],
            ),
          ),
        ),
        title: const Text('Application Detail'),
        actions: [
          IconButton(
            tooltip: 'Update Status',
            icon: const Icon(Icons.edit),
            onPressed: () => onUpdate(app),
          ),
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete),
            onPressed: () {
              Navigator.pop(context);
              onDelete(app);
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Profile Header Card
            Card(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 36,
                      backgroundColor:
                          const Color(0xFF667EEA).withOpacity(0.12),
                      child: Text(
                        app.name.isNotEmpty ? app.name[0].toUpperCase() : '?',
                        style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF667EEA)),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(app.name,
                              style: const TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.bold)),
                          const SizedBox(height: 4),
                          Text(app.email,
                              style: const TextStyle(
                                  color: Colors.grey, fontSize: 14)),
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 5),
                            decoration: BoxDecoration(
                              color: bgColor,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(icon, size: 14, color: textColor),
                                const SizedBox(width: 6),
                                Text(app.status,
                                    style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: textColor)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Info Card
            Card(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              elevation: 2,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Application Information',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold)),
                    const Divider(height: 20),
                    _infoRow(Icons.tag, 'Application ID', app.applicationId),
                    _infoRow(Icons.calendar_today, 'Applied Date',
                        '${app.appliedDate.day}/${app.appliedDate.month}/${app.appliedDate.year}'),
                    if (app.notes != null && app.notes!.isNotEmpty)
                      _infoRow(Icons.notes, 'Notes', app.notes!),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Action Buttons
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF667EEA),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.edit),
                label: const Text('Update Status',
                    style: TextStyle(fontSize: 16)),
                onPressed: () => onUpdate(app),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  side: const BorderSide(color: Colors.red),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.delete),
                label: const Text('Delete Application',
                    style: TextStyle(fontSize: 16)),
                onPressed: () {
                  Navigator.pop(context);
                  onDelete(app);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: const Color(0xFF667EEA)),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(
                      fontSize: 12,
                      color: Colors.grey,
                      fontWeight: FontWeight.w500)),
              const SizedBox(height: 2),
              Text(value,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600)),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  HELPER DATA CLASS
// ─────────────────────────────────────────────
class _StatItem {
  final String label;
  final int count;
  final IconData icon;
  final Color color;
  const _StatItem(this.label, this.count, this.icon, this.color);
}
