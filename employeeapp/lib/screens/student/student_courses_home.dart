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

  @override
  void initState() {
    super.initState();
    _courseTabController = TabController(length: 5, vsync: this);
    _fetchUpcomingBatches();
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
      appBar: AppBar(
        backgroundColor: cs.primary,
        foregroundColor: Colors.white,
        title: Row(
          children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Image.asset(
                  'assets/images/logo.png',
                  fit: BoxFit.contain,
                  errorBuilder: (context, error, stackTrace) =>
                      const Icon(Icons.school, color: Color(0xFF0078D7), size: 18),
                ),
              ),
            ),
            const SizedBox(width: 10),
            const Text(
              'ChakoraHub',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.white),
            color: Colors.white,
            // ✅ Fixed: const shape
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(12)),
            ),
            onSelected: (value) {
              switch (value) {
                case 'about_company':
                  _showInfoSheet(
                    context,
                    title: 'About Chakorahub',
                    content: 'Chakorahub Academy is a premier IT training institute '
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
                        'started C to empower students with '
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
            },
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
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildWelcomeBanner(cs),
            _buildSectionHeader('🗓️ Upcoming Batches', cs),
            _buildUpcomingBatches(cs),
            _buildSectionHeader('📚 Courses We Offer', cs),
            _buildCoursesSection(cs),
            const SizedBox(height: 24),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomNavBar(cs),
    );
  }

  // ─────────────────────────────────────────
  // WIDGET BUILDERS
  // ─────────────────────────────────────────

  Widget _buildWelcomeBanner(ColorScheme cs) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          // ✅ Fixed: withOpacity → withValues(alpha:)
          colors: [cs.primary, cs.primary.withValues(alpha: 0.75)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            // ✅ Fixed: withOpacity → withValues(alpha:)
            color: cs.primary.withValues(alpha: 0.35),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Welcome to Chakorahub👋',
            style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text(
            'Explore our upcoming batches and enroll today!',
            style: TextStyle(
              // ✅ Fixed: withOpacity → withValues(alpha:)
              color: Colors.white.withValues(alpha: 0.88),
              fontSize: 13.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Text(
        title,
        style: TextStyle(
            fontSize: 17, fontWeight: FontWeight.w700, color: cs.primary),
      ),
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
        // ✅ Fixed: const shape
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
            child:
                const Text('Logout', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}