// lib/screens/home/employee_home_dashboard_screen.dart
//
// Employee Home Dashboard Screen
// The main authenticated landing page for the ChakoraHub Employee App.
// Navigates to Resources and other employee modules.

import 'package:flutter/material.dart';
import '../../services/login_service.dart';
import '../../services/employee_api_service.dart';

class EmployeeHomeDashboardScreen extends StatefulWidget {
  const EmployeeHomeDashboardScreen({super.key});

  @override
  State<EmployeeHomeDashboardScreen> createState() =>
      _EmployeeHomeDashboardScreenState();
}

class _EmployeeHomeDashboardScreenState
    extends State<EmployeeHomeDashboardScreen> {
  String _employeeName = 'Employee';
  String _department = '';
  String _designation = '';
  String? _profilePhotoUrl;
  String _leaveBalance = '--';
  String _daysAttended = '--';
  bool _isLoadingMetrics = true;

  @override
  void initState() {
    super.initState();
    _loadSession();
  }

  Future<void> _loadSession() async {
    final session = await LoginService().getSession();
    if (session != null && mounted) {
      setState(() {
        _employeeName = session.employeeName.isNotEmpty ? session.employeeName : 'Employee';
        _department = session.department;
        _designation = session.designation;
      });
    }
    final profile = await EmployeeApiService().getProfile();
    if (profile != null && mounted) {
      final fullName = (profile['full_name'] ?? '').toString().trim();
      final dept = (profile['department'] ?? '').toString().trim();
      final desig = (profile['designation'] ?? '').toString().trim();
      final resolvedPhoto = EmployeeApiService.resolvePhotoUrl(profile['profile_pic']);
      setState(() {
        if (fullName.isNotEmpty) _employeeName = fullName;
        if (dept.isNotEmpty) _department = dept;
        if (desig.isNotEmpty) _designation = desig;
        _profilePhotoUrl = resolvedPhoto;
      });
    }
    _loadMetrics();
  }

  Future<void> _loadMetrics() async {
    try {
      final leaveData = await EmployeeApiService().getLeaveData();
      if (leaveData != null && mounted) {
        final bal = leaveData['balance'] as Map<String, dynamic>? ?? {};
        final c = (bal['casualLeave'] as num?)?.toDouble() ?? 0.0;
        final s = (bal['sickLeave'] as num?)?.toDouble() ?? 0.0;
        final p = (bal['privilegeLeave'] as num?)?.toDouble() ?? 0.0;
        final total = c + s + p;
        setState(() {
          _leaveBalance = total.toInt().toString();
        });
      }

      final logs = await EmployeeApiService().getTimesheet();
      if (logs.isNotEmpty && mounted) {
        final now = DateTime.now();
        final currentMonthStr = '${now.year}-${now.month.toString().padLeft(2, '0')}';
        final attended = logs.where((item) {
          final d = (item['date'] ?? '').toString();
          final hasTime = (item['login_time'] ?? '').toString().isNotEmpty;
          return d.startsWith(currentMonthStr) && hasTime;
        }).length;
        setState(() {
          _daysAttended = attended.toString();
        });
      } else if (mounted) {
        setState(() {
          _daysAttended = '0';
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isLoadingMetrics = false);
    }
  }
  static const LinearGradient _headerGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF667EEA), Color(0xFF764BA2)],
  );

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  final List<Map<String, dynamic>> _quickItems = const [
    {
      'label': 'Appraisal',
      'icon': Icons.assessment_rounded,
      'color': Color(0xFF0078D7),
      'route': '/appraisal',
    },
    {
      'label': 'Leave Tracker',
      'icon': Icons.calendar_month_rounded,
      'color': Color(0xFF16A34A),
      'route': '/leave',
    },
    {
      'label': 'Time Sheet',
      'icon': Icons.access_time_rounded,
      'color': Color(0xFFF59E0B),
      'route': '/timesheet',
    },
    {
      'label': 'Salary',
      'icon': Icons.receipt_long_rounded,
      'color': Color(0xFF6C5CE7),
      'route': '/salary',
    },
    {
      'label': 'My Profile',
      'icon': Icons.person_rounded,
      'color': Color(0xFF2563EB),
      'route': '/personal-details',
    },
    {
      'label': 'Hierarchy',
      'icon': Icons.account_tree_rounded,
      'color': Color(0xFFEC4899),
      'route': '/hierarchy',
    },
    {
      'label': 'ID Card',
      'icon': Icons.badge_rounded,
      'color': Color(0xFF0EA5E9),
      'route': '/id-card',
    },
    {
      'label': 'All Resources',
      'icon': Icons.grid_view_rounded,
      'color': Color(0xFF764BA2),
      'route': '/resources',
    },
  ];

  // -----------------------------------------------------------------------
  // Logout
  // -----------------------------------------------------------------------

  static Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Logout', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await LoginService().logout();
      if (context.mounted) {
        Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6FA),
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 200,
            pinned: true,
            backgroundColor: const Color(0xFF667EEA),
            automaticallyImplyLeading: false,
            flexibleSpace: FlexibleSpaceBar(
              background: Container(
                decoration: const BoxDecoration(gradient: _headerGradient),
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header Row (left-aligned so top-right AppBar actions never clash)
                        Padding(
                          padding: const EdgeInsets.only(right: 132),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                padding: const EdgeInsets.all(4),
                                child: Image.asset(
                                  'assets/images/logo.png',
                                  fit: BoxFit.contain,
                                  errorBuilder: (c, e, s) => const Icon(
                                    Icons.favorite_rounded,
                                    size: 20,
                                    color: Color(0xFF00BFA5),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Flexible(
                                child: Text(
                                  'ChakoraHub',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                        // Greeting + Profile Avatar Row
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _greeting,
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.85),
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Welcome, $_employeeName!',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    _designation.isNotEmpty
                                        ? '$_designation • $_department'
                                        : 'Employee Portal',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.75),
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            GestureDetector(
                              onTap: () async {
                                await Navigator.pushNamed(context, '/personal-details');
                                _loadSession();
                              },
                              child: Tooltip(
                                message: 'View / Update Profile',
                                child: CircleAvatar(
                                  radius: 26,
                                  backgroundColor: Colors.white.withOpacity(0.25),
                                  backgroundImage: (_profilePhotoUrl != null &&
                                          _profilePhotoUrl!.isNotEmpty)
                                      ? NetworkImage(_profilePhotoUrl!)
                                      : null,
                                  child: (_profilePhotoUrl == null ||
                                          _profilePhotoUrl!.isEmpty)
                                      ? Text(
                                          _employeeName.trim().isNotEmpty
                                              ? _employeeName.trim()[0].toUpperCase()
                                              : 'E',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 18,
                                          ),
                                        )
                                      : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.person_outline_rounded, color: Colors.white),
                tooltip: 'My Profile',
                onPressed: () async {
                  await Navigator.pushNamed(context, '/personal-details');
                  _loadSession();
                },
              ),
              IconButton(
                icon: const Icon(Icons.notifications_outlined,
                    color: Colors.white),
                onPressed: () {},
              ),
              IconButton(
                icon: const Icon(Icons.logout_rounded, color: Colors.white),
                tooltip: 'Logout',
                onPressed: () => _confirmLogout(context),
              ),
            ],
          ),
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // Quick Access Section
                _SectionHeader(title: 'Quick Access'),
                const SizedBox(height: 12),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    childAspectRatio: 0.85,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: _quickItems.length,
                  itemBuilder: (context, index) {
                    final item = _quickItems[index];
                    return _QuickAccessTile(
                      label: item['label'] as String,
                      icon: item['icon'] as IconData,
                      color: item['color'] as Color,
                      onTap: () => Navigator.pushNamed(
                          context, item['route'] as String),
                    );
                  },
                ),
                const SizedBox(height: 24),

                // Resources Banner
                _ResourcesBanner(
                  onTap: () => Navigator.pushNamed(context, '/resources'),
                ),
                const SizedBox(height: 16),

                // Status Cards Row
                Row(
                  children: [
                    Expanded(
                      child: _StatusCard(
                        title: 'Leave Balance',
                        value: _isLoadingMetrics ? '...' : _leaveBalance,
                        subtitle: 'Days remaining',
                        icon: Icons.calendar_today_rounded,
                        color: const Color(0xFF16A34A),
                        onTap: () =>
                            Navigator.pushNamed(context, '/leave').then((_) => _loadMetrics()),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _StatusCard(
                        title: 'This Month',
                        value: _isLoadingMetrics ? '...' : _daysAttended,
                        subtitle: 'Days attended',
                        icon: Icons.access_time_rounded,
                        color: const Color(0xFF0078D7),
                        onTap: () =>
                            Navigator.pushNamed(context, '/timesheet').then((_) => _loadMetrics()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 32),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Helper Widgets
// ============================================================================

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title.toUpperCase(),
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w800,
        color: Colors.black54,
        letterSpacing: 0.8,
      ),
    );
  }
}

class _QuickAccessTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _QuickAccessTile({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _ResourcesBanner extends StatelessWidget {
  final VoidCallback onTap;
  const _ResourcesBanner({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF0078D7), Color(0xFF42A5F5)],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            const Icon(Icons.folder_open_rounded,
                color: Colors.white, size: 36),
            const SizedBox(width: 16),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Employee Resources',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Access your profile, leave, salary, ID card & more',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios_rounded,
                color: Colors.white70, size: 16),
          ],
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _StatusCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Colors.black54,
                      fontWeight: FontWeight.w600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(icon, color: color, size: 18),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 11, color: Colors.black45),
            ),
          ],
        ),
      ),
    );
  }
}
