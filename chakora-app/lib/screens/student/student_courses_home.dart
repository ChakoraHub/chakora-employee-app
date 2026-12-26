import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../config/app_config.dart';
import '../../services/login_service.dart';

class HomeScreen1 extends StatelessWidget {
  const HomeScreen1({super.key});
  @override
  Widget build(BuildContext context) {
    return Theme(
      data: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0078D7),
          primary: const Color(0xFF0078D7),
          secondary: const Color(0xFF6C5CE7),
        ),
        useMaterial3: true,
        fontFamily: 'Roboto',
      ),
      child: const HomeScreen(),
    );
  }
}



// ─────────────────────────────────────────────
// CONSTANTS
// ─────────────────────────────────────────────

const List<String> _courses = [
  'Informatica',
  'Unix',
  'Oracle (SQL & PLSQL)',
  'Advanced PLSQL',
  'IICS',
  'Informatica MDM',
  'Informatica BDM',
  'Python for Web Dev',
  'Informatica & IICS',
  'Python for Automation',
  'Snowflake',
  'Bootcamp Program',
  'JAVA',
  'AWS',
  'Github',
  'Microsoft Excel',
  'Redis',
  'System Design',
];

const List<String> _courseTabs = ['All', 'Data', 'Cloud', 'Dev', 'Tools'];

const Map<String, String> _courseCategory = {
  'Informatica': 'Data',
  'Unix': 'Tools',
  'Oracle (SQL & PLSQL)': 'Data',
  'Advanced PLSQL': 'Data',
  'IICS': 'Data',
  'Informatica MDM': 'Data',
  'Informatica BDM': 'Data',
  'Python for Web Dev': 'Dev',
  'Informatica & IICS': 'Data',
  'Python for Automation': 'Dev',
  'Snowflake': 'Cloud',
  'Bootcamp Program': 'All',
  'JAVA': 'Dev',
  'AWS': 'Cloud',
  'Github': 'Tools',
  'Microsoft Excel': 'Tools',
  'Redis': 'Cloud',
  'System Design': 'Dev',
};

const Map<String, IconData> _courseIcons = {
  'Informatica': Icons.device_hub,
  'Unix': Icons.terminal,
  'Oracle (SQL & PLSQL)': Icons.storage,
  'Advanced PLSQL': Icons.table_chart,
  'IICS': Icons.cloud_sync,
  'Informatica MDM': Icons.manage_accounts,
  'Informatica BDM': Icons.data_object,
  'Python for Web Dev': Icons.web,
  'Informatica & IICS': Icons.hub,
  'Python for Automation': Icons.smart_toy,
  'Snowflake': Icons.ac_unit,
  'Bootcamp Program': Icons.fitness_center,
  'JAVA': Icons.coffee,
  'AWS': Icons.cloud,
  'Github': Icons.code,
  'Microsoft Excel': Icons.grid_on,
  'Redis': Icons.memory,
  'System Design': Icons.architecture,
};

// ─────────────────────────────────────────────
// DATA MODEL (Handles Snowflake/FastAPI JSON)
// ─────────────────────────────────────────────
class BatchItem {
  final int id;
  final String courseName;
  final String batchType;
  final String language;
  final String startDate;
  final String status;
  final String? notes;

  const BatchItem({
    required this.id,
    required this.courseName,
    required this.batchType,
    required this.language,
    required this.startDate,
    required this.status,
    this.notes,
  });

  factory BatchItem.fromJson(Map<String, dynamic> j) => BatchItem(
        id: j['ID'] ?? j['id'] ?? 0,
        courseName: (j['COURSE_NAME'] ??
                j['course_name'] ??
                j['DISPLAY_NAME'] ??
                'New Course')
            .toString(),
        batchType: (j['BATCH_TYPE'] ?? j['batch_type'] ?? 'Regular').toString(),
        language:
            (j['LANGUAGE'] ?? j['language_name'] ?? 'Telugu').toString(),
        startDate: (j['START_DATE'] ?? j['start_date'] ?? '').toString(),
        status: (j['STATUS'] ?? j['status'] ?? 'upcoming').toString(),
        notes: (j['NOTES'] ?? j['notes'])?.toString(),
      );
}

// ─────────────────────────────────────────────
// HOME SCREEN
// ─────────────────────────────────────────────
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  int _bottomIndex = 0;
  late TabController _courseTabController;
  List<BatchItem> _batches = [];
  bool _batchLoading = true;
  String? _batchError;
  String _studentName = 'Student';
  String _studentEmail = '';

  static const LinearGradient _headerGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF667EEA), Color(0xFF764BA2)],
  );

  static const List<Map<String, dynamic>> _quickItems = [
    {
      'label': 'Resources',
      'icon': Icons.menu_book_rounded,
      'color': Color(0xFF16A34A),
      'route': '/student/resources',
    },
    {
      'label': 'Blog',
      'icon': Icons.article_rounded,
      'color': Color(0xFF6C5CE7),
      'route': '/blogger',
    },
    {
      'label': 'Meeting',
      'icon': Icons.video_call_rounded,
      'color': Color(0xFF0EA5E9),
      'route': '/meeting',
    },
    {
      'label': 'Report',
      'icon': Icons.assessment_rounded,
      'color': Color(0xFF0078D7),
      'route': '/student/report',
    },
    {
      'label': 'Register',
      'icon': Icons.app_registration_rounded,
      'color': Color(0xFFF59E0B),
      'route': '/student/register',
    },
    {
      'label': 'About Us',
      'icon': Icons.info_outline_rounded,
      'color': Color(0xFFEC4899),
      'route': '/student/about',
    },
    {
      'label': 'Company',
      'icon': Icons.corporate_fare_rounded,
      'color': Color(0xFF2563EB),
      'route': 'about_company',
    },
    {
      'label': 'Founder',
      'icon': Icons.person_outline_rounded,
      'color': Color(0xFF764BA2),
      'route': 'about_founder',
    },
  ];

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  @override
  void initState() {
    super.initState();
    _courseTabController = TabController(length: 5, vsync: this);
    _loadStudentInfo();
    _fetchUpcomingBatches();
  }

  Future<void> _loadStudentInfo() async {
    final name = await LoginService().getStudentName();
    final email = await LoginService().getStudentEmail();
    if (!mounted) return;
    setState(() {
      _studentName = name.trim().isNotEmpty ? name.trim() : 'Student';
      _studentEmail = email.trim();
    });
  }

  @override
  void dispose() {
    _courseTabController.dispose();
    super.dispose();
  }

  // ── API CALL TO LINUX EC2 ──
  Future<void> _fetchUpcomingBatches() async {
    setState(() {
      _batchLoading = true;
      _batchError = null;
    });
    try {
      final res = await http
          .get(Uri.parse('${AppConfig.homeservice}/home/batches'))
          .timeout(const Duration(seconds: 10));

      if (!mounted) return;
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final List raw = [
          ...(data['current_batches'] ?? []),
          ...(data['upcoming_batches'] ?? []),
          ...(data['batches'] ?? data['data'] ?? []),
        ];
        setState(() {
          _batches = raw.map((e) => BatchItem.fromJson(e)).toList();
          _batchLoading = false;
        });
      } else {
        setState(() {
          _batches = [];
          _batchError = 'Unable to load batches (${res.statusCode})';
          _batchLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _batches = [];
        _batchError = 'Unable to connect to server';
        _batchLoading = false;
      });
    }
  }

  Future<void> _logout() async {
    try {
      await http.post(Uri.parse('${AppConfig.homeservice}/home/logout/user'));
    } catch (_) {}
    await LoginService().logoutStudent();
    if (mounted) {
      Navigator.pushNamedAndRemoveUntil(context, '/portal', (_) => false);
    }
  }

  List<String> _filteredCourses(String tab) {
    if (tab == 'All') return _courses;
    return _courses.where((c) => _courseCategory[c] == tab).toList();
  }

  // ─────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F6FA),
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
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
                        // Header Row (left-aligned so top-right actions never clash)
                        Padding(
                          padding: const EdgeInsets.only(right: 96),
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
                                    Icons.school_rounded,
                                    size: 20,
                                    color: Color(0xFF0078D7),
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
                        // Greeting + Student Avatar Row
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _greeting,
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.85),
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Welcome, $_studentName!',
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
                                    _studentEmail.isNotEmpty
                                        ? 'Student Portal • $_studentEmail'
                                        : 'Student Portal • Learn · Grow · Excel',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.78),
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            CircleAvatar(
                              radius: 26,
                              backgroundColor:
                                  Colors.white.withValues(alpha: 0.25),
                              child: Text(
                                _studentName.trim().isNotEmpty
                                    ? _studentName.trim()[0].toUpperCase()
                                    : 'S',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 18,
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
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, color: Colors.white),
                color: Colors.white,
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                ),
                onSelected: _handleMenuAction,
                itemBuilder: (_) => [
                  _popupItem(
                      value: 'about_us',
                      icon: Icons.info_outline,
                      label: 'About Us'),
                  _popupItem(
                      value: 'about_company',
                      icon: Icons.corporate_fare,
                      label: 'About Company'),
                  _popupItem(
                      value: 'about_founder',
                      icon: Icons.person_outline,
                      label: 'About Founder'),
                  _popupItem(
                      value: 'student_report',
                      icon: Icons.analytics_outlined,
                      label: 'Student Report'),
                  const PopupMenuDivider(),
                  _popupItem(
                      value: 'logout',
                      icon: Icons.logout,
                      label: 'Logout',
                      color: Colors.red),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.logout_rounded, color: Colors.white),
                tooltip: 'Logout',
                onPressed: () => _showLogoutDialog(context),
              ),
            ],
          ),
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // Quick Access Section
                _buildSectionTitle('Quick Access'),
                const SizedBox(height: 12),
                _buildQuickAccessGrid(),
                const SizedBox(height: 20),

                // Overview Cards (matching Employee Portal metrics)
                _buildSectionTitle('Portal Overview'),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _StudentSummaryCard(
                        title: 'Courses Offered',
                        value: '${_courses.length}',
                        icon: Icons.school_rounded,
                        color: const Color(0xFF0078D7),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _StudentSummaryCard(
                        title: 'Active & Upcoming Batches',
                        value: _batchLoading ? '...' : '${_batches.length}',
                        icon: Icons.calendar_month_rounded,
                        color: const Color(0xFF6C5CE7),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Upcoming Batches
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _buildSectionTitle('Upcoming Batches'),
                    IconButton(
                      tooltip: 'Refresh batches',
                      onPressed: _fetchUpcomingBatches,
                      icon: const Icon(Icons.refresh_rounded,
                          size: 20, color: Color(0xFF0078D7)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                _buildUpcomingBatches(cs),
                const SizedBox(height: 20),

                // Courses We Offer
                _buildSectionTitle('Courses We Offer'),
                const SizedBox(height: 8),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: _buildCoursesSection(cs),
                ),
                const SizedBox(height: 24),
              ]),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _buildBottomNavBar(cs),
    );
  }

  void _handleMenuAction(String value) {
    switch (value) {
      case 'about_company':
        _showInfoSheet(
          context,
          title: 'About ChakoraHub',
          content: 'ChakoraHub Academy is a premier IT training institute '
              'offering industry-grade courses in Data Integration, '
              'Cloud, Python, and more. We bridge the gap between '
              'fresh graduates and the IT industry with practical, '
              'job-focused training in Telugu & English.',
          icon: Icons.corporate_fare,
        );
        break;
      case 'about_founder':
        _showInfoSheet(
          context,
          title: 'About the Founder',
          content: 'Our founder brings 13+ years of experience in '
              'the IT industry with deep expertise in Informatica, '
              'Snowflake, Oracle, and Cloud technologies. '
              'Passionate about quality education, the founder '
              'started ChakoraHub to empower students with '
              'real-world skills and placement support.',
          icon: Icons.person,
        );
        break;
      case 'about_us':
        Navigator.pushNamed(context, '/student/about');
        break;
      case 'student_report':
        Navigator.pushNamed(context, '/student/report');
        break;
      case 'logout':
        _showLogoutDialog(context);
        break;
    }
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: Color(0xFF1E293B),
      ),
    );
  }

  Widget _buildQuickAccessGrid() {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        childAspectRatio: 0.85,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: _quickItems.length,
      itemBuilder: (context, index) {
        final item = _quickItems[index];
        final color = item['color'] as Color;
        final route = item['route'] as String;
        return Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          elevation: 0,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () {
              if (route.startsWith('/')) {
                Navigator.pushNamed(context, route);
              } else {
                _handleMenuAction(route);
              }
            },
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade100),
              ),
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(item['icon'] as IconData, color: color, size: 22),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    item['label'] as String,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF334155),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildUpcomingBatches(ColorScheme cs) {
    if (_batchLoading) {
      return const SizedBox(
          height: 160, child: Center(child: CircularProgressIndicator()));
    }
    if (_batchError != null) {
      return SizedBox(
        height: 100,
        child: Center(
            child: Text(_batchError!,
                style: const TextStyle(color: Colors.red))),
      );
    }
    if (_batches.isEmpty) {
      return const SizedBox(
        height: 100,
        child: Center(child: Text('No upcoming batches at the moment.')),
      );
    }
    return SizedBox(
      height: 170,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: _batches.length,
        itemBuilder: (ctx, i) =>
            SizedBox(width: 220, child: _buildBatchCard(_batches[i], cs)),
      ),
    );
  }

  Widget _buildBatchCard(BatchItem batch, ColorScheme cs) {
    Color chipColor;
    switch (batch.status.toLowerCase()) {
      case 'running':
        chipColor = Colors.green;
        break;
      case 'upcoming':
        chipColor = cs.secondary;
        break;
      default:
        chipColor = Colors.grey;
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${batch.courseName} – tap to register!'),
            action: SnackBarAction(
                label: 'Register', onPressed: () => _navigateBottomTab(0)),
          ));
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(Icons.menu_book, color: cs.primary, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(batch.courseName,
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13.5,
                          color: cs.primary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ),
              ]),
              const SizedBox(height: 6),
              _batchRow(Icons.calendar_today, 'Start: ${batch.startDate}'),
              const SizedBox(height: 3),
              _batchRow(Icons.category, batch.batchType),
              const SizedBox(height: 3),
              _batchRow(Icons.language, batch.language),
              const Spacer(),
              Align(
                alignment: Alignment.bottomRight,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    // ✅ Fixed: withOpacity → withValues(alpha:)
                    color: chipColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: chipColor),
                  ),
                  child: Text(batch.status.toUpperCase(),
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: chipColor)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _batchRow(IconData icon, String text) => Row(
        children: [
          Icon(icon, size: 12, color: Colors.grey[600]),
          const SizedBox(width: 4),
          Expanded(
            child: Text(text,
                style: TextStyle(fontSize: 11.5, color: Colors.grey[700]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ),
        ],
      );

  Widget _buildCoursesSection(ColorScheme cs) {
    return Column(
      children: [
        TabBar(
          controller: _courseTabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelColor: cs.primary,
          unselectedLabelColor: Colors.grey,
          indicatorColor: cs.secondary,
          indicatorWeight: 3,
          labelStyle:
              const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          tabs: _courseTabs.map((t) => Tab(text: t)).toList(),
        ),
        SizedBox(
          height: 340,
          child: TabBarView(
            controller: _courseTabController,
            children: _courseTabs.map((tab) {
              final courses = _filteredCourses(tab);
              return GridView.builder(
                padding: const EdgeInsets.all(12),
                physics: const BouncingScrollPhysics(),
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 0.95,
                ),
                itemCount: courses.length,
                itemBuilder: (ctx, i) =>
                    _buildCourseGridItem(courses[i], cs),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildCourseGridItem(String courseName, ColorScheme cs) {
    final icon = _courseIcons[courseName] ?? Icons.book;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => Navigator.pushNamed(context, '/student/resources'),
      child: Container(
        decoration: BoxDecoration(
          // ✅ Fixed: withOpacity → withValues(alpha:)
          color: cs.primary.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cs.primary.withValues(alpha: 0.15)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 22,
              // ✅ Fixed: withOpacity → withValues(alpha:)
              backgroundColor: cs.secondary.withValues(alpha: 0.15),
              child: Icon(icon, color: cs.secondary, size: 22),
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                courseName,
                style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: cs.primary),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomNavBar(ColorScheme cs) {
    return BottomNavigationBar(
      currentIndex: _bottomIndex,
      onTap: _navigateBottomTab,
      type: BottomNavigationBarType.fixed,
      selectedItemColor: cs.primary,
      unselectedItemColor: Colors.grey,
      selectedFontSize: 11,
      unselectedFontSize: 10,
      elevation: 12,
      items: const [
        BottomNavigationBarItem(
            icon: Icon(Icons.menu_book_outlined), label: 'Resources'),
        BottomNavigationBarItem(
            icon: Icon(Icons.article_outlined), label: 'Blog'),
        BottomNavigationBarItem(
            icon: Icon(Icons.video_call_outlined), label: 'Meeting'),
        BottomNavigationBarItem(
            icon: Icon(Icons.app_registration), label: 'Register'),
      ],
    );
  }

  void _navigateBottomTab(int index) {
    setState(() => _bottomIndex = index);
    switch (index) {
      case 0:
        Navigator.pushNamed(context, '/student/resources');
        break;
      case 1:
        Navigator.pushNamed(context, '/blogger');
        break;
      case 2:
        Navigator.pushNamed(context, '/meeting');
        break;
      case 3:
        Navigator.pushNamed(context, '/student/register');
        break;
    }
  }

  PopupMenuItem<String> _popupItem({
    required String value,
    required IconData icon,
    required String label,
    Color? color,
  }) {
    return PopupMenuItem<String>(
      value: value,
      child: Row(children: [
        Icon(icon, size: 18, color: color ?? Colors.black87),
        const SizedBox(width: 10),
        Text(label,
            style: TextStyle(color: color ?? Colors.black87, fontSize: 14)),
      ]),
    );
  }

  void _showInfoSheet(
    BuildContext context, {
    required String title,
    required String content,
    required IconData icon,
  }) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) {
        final sheetCs = Theme.of(context).colorScheme;
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              CircleAvatar(
                radius: 28,
                // ✅ Fixed: withOpacity → withValues(alpha:)
                backgroundColor: sheetCs.primary.withValues(alpha: 0.12),
                child: Icon(icon, color: sheetCs.primary, size: 30),
              ),
              const SizedBox(height: 12),
              Text(title,
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: sheetCs.primary)),
              const SizedBox(height: 12),
              Text(content,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 14,
                      height: 1.55,
                      color: Colors.grey[700])),
              const SizedBox(height: 20),
            ],
          ),
        );
      },
    );
  }

  void _showLogoutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              Navigator.pop(context);
              _logout();
            },
            child: const Text('Logout', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}

class _StudentSummaryCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _StudentSummaryCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}