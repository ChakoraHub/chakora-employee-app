// lib/screens/resources/resources_screen.dart
//
// Employee Resources Screen - Navigation hub to all employee modules.
// Quick access cards navigate to the real screen implementations.

import 'package:flutter/material.dart';

import '../personal_details/personal_details_screen.dart';
import '../leave/leave_screen.dart';
import '../timesheet/timesheet_screen.dart';
import '../salary/salary_screen.dart';
import '../hierarchy/hierarchy_screen.dart' hide EmployeeProfileCard;
import '../id_card/id_card_screen.dart';
import '../appraisal/appraisal_screen.dart';
import '../../services/login_service.dart';
import '../../services/employee_api_service.dart';

// ============================================================================
// MODEL
// ============================================================================

class EmployeeResourceModel {
  final String employeeId;
  final String employeeName;
  final String? profileImage;
  final String designation;
  final String department;
  final String email;
  final String status;

  const EmployeeResourceModel({
    required this.employeeId,
    required this.employeeName,
    this.profileImage,
    required this.designation,
    required this.department,
    required this.email,
    required this.status,
  });
}

// ============================================================================
// SCREEN
// ============================================================================

class ResourcesScreen extends StatefulWidget {
  const ResourcesScreen({super.key});

  @override
  State<ResourcesScreen> createState() => _ResourcesScreenState();
}

class _ResourcesScreenState extends State<ResourcesScreen> {
  EmployeeResourceModel _employee = const EmployeeResourceModel(
    employeeId: '',
    employeeName: 'Employee',
    designation: 'Staff',
    department: 'Operations',
    email: '',
    status: 'Active',
  );

  @override
  void initState() {
    super.initState();
    _loadEmployee();
  }

  Future<void> _loadEmployee() async {
    final session = await LoginService().getSession();
    final profile = await EmployeeApiService().getProfile();
    if (!mounted) return;

    final empId = (profile?['employee_id'] ?? session?.employeeId ?? '').toString();
    final empName = (profile?['full_name'] ?? session?.employeeName ?? 'Employee').toString();
    final desig = (profile?['designation'] ?? session?.designation ?? '').toString();
    final dept = (profile?['department'] ?? session?.department ?? '').toString();
    final email = (profile?['email'] ?? '').toString();
    final rawPic = profile?['profile_pic']?.toString().trim();
    String? picUrl;
    if (rawPic != null && rawPic.isNotEmpty) {
      if (rawPic.startsWith('http://') || rawPic.startsWith('https://')) {
        picUrl = rawPic;
      } else if (rawPic.startsWith('/')) {
        picUrl = '$kApiBaseUrl$rawPic';
      } else {
        picUrl = '$kApiBaseUrl/static/$rawPic';
      }
    }

    if (session != null || profile != null) {
      setState(() {
        _employee = EmployeeResourceModel(
          employeeId: empId,
          employeeName: empName.isNotEmpty ? empName : 'Employee',
          profileImage: picUrl,
          designation: desig.isNotEmpty ? desig : 'Developer',
          department: dept.isNotEmpty ? dept : 'DEVELOPMENT',
          email: email.isNotEmpty
              ? email
              : (empId.isNotEmpty ? '${empId.toLowerCase()}@chakorahub.com' : ''),
          status: 'Active',
        );
      });
    }
  }

  static final ThemeData _lightResourcesTheme = ThemeData.light(
    useMaterial3: true,
  ).copyWith(
    brightness: Brightness.light,
    scaffoldBackgroundColor: const Color(0xFFF5F6FA),
    colorScheme: ThemeData.light().colorScheme.copyWith(
          brightness: Brightness.light,
          surface: Colors.white,
          onSurface: Colors.black87,
          primary: const Color(0xFF4C6FFF),
        ),
    cardColor: Colors.white,
    dialogTheme: const DialogThemeData(backgroundColor: Colors.white),
    canvasColor: Colors.white,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: Colors.black87,
      elevation: 0.5,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: _lightResourcesTheme,
      child: Builder(builder: (context) => _buildScaffold(context)),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6FA),
      appBar: ResourceHeader(employeeName: _employee.employeeName),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              WelcomeCard(employee: _employee),
              const SizedBox(height: 16),
              EmployeeProfileCard(employee: _employee),
              const SizedBox(height: 24),
              const _SectionLabel('Quick Access'),
              const SizedBox(height: 12),
              _buildQuickAccessGrid(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickAccessGrid(BuildContext context) {
    final items = <_QuickAccessItem>[
      _QuickAccessItem(
        icon: Icons.person_outline,
        title: 'Personal Details',
        description: 'View your profile & contact information',
        builder: () => const PersonalDetailsScreen(),
      ),
      _QuickAccessItem(
        icon: Icons.calendar_month_outlined,
        title: 'Leave Tracker',
        description: 'Check your leave balance and requests',
        builder: () => const LeaveScreen(),
      ),
      _QuickAccessItem(
        icon: Icons.access_time_outlined,
        title: 'Time Sheet',
        description: 'View and manage your weekly working hours',
        builder: () => const TimesheetScreen(),
      ),
      _QuickAccessItem(
        icon: Icons.assessment_outlined,
        title: 'Appraisal',
        description: 'View performance and appraisal information',
        builder: () => const AppraisalScreen(),
      ),
      _QuickAccessItem(
        icon: Icons.account_tree_outlined,
        title: 'Organization Hierarchy',
        description: 'View your reporting structure',
        builder: () => const HierarchyScreen(),
      ),
      _QuickAccessItem(
        icon: Icons.receipt_long_outlined,
        title: 'Pay Slip',
        description: 'View and download your salary pay slips',
        builder: () => const SalaryScreen(),
      ),
      _QuickAccessItem(
        icon: Icons.miscellaneous_services_outlined,
        title: 'Employee Services',
        description: 'Access available employee services',
        builder: () => const _PlaceholderScreen(title: 'Employee Services'),
      ),
      _QuickAccessItem(
        icon: Icons.badge_outlined,
        title: 'ID Card',
        description: 'View your digital employee ID card',
        builder: () => const IdCardScreen(),
      ),
    ];

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
      childAspectRatio: 0.98,
      children: items
          .map(
            (item) => ResourceQuickCard(
              icon: item.icon,
              title: item.title,
              description: item.description,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => item.builder()),
                );
              },
            ),
          )
          .toList(),
    );
  }
}

class _QuickAccessItem {
  final IconData icon;
  final String title;
  final String description;
  final Widget Function() builder;

  _QuickAccessItem({
    required this.icon,
    required this.title,
    required this.description,
    required this.builder,
  });
}

// ============================================================================
// resource_header.dart
// ============================================================================

class ResourceHeader extends StatelessWidget implements PreferredSizeWidget {
  final String employeeName;
  const ResourceHeader({super.key, this.employeeName = 'Employee'});

  @override
  Widget build(BuildContext context) {
    final initial = employeeName.trim().isNotEmpty
        ? employeeName.trim()[0].toUpperCase()
        : 'E';
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0.5,
      foregroundColor: Colors.black87,
      leading: Builder(
        builder: (context) => IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      titleSpacing: 0,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: const [
          Text(
            'ChakoraHub',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          Text(
            'Employee Portal',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: CircleAvatar(
            radius: 18,
            backgroundColor: const Color(0xFF4C6FFF).withOpacity(0.15),
            child: Text(
              initial,
              style: const TextStyle(
                color: Color(0xFF4C6FFF),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}

// ============================================================================
// welcome_card.dart
// ============================================================================

class WelcomeCard extends StatelessWidget {
  final EmployeeResourceModel employee;

  const WelcomeCard({super.key, required this.employee});

  String get _greeting {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  String get _firstName => employee.employeeName.split(' ').first;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.wb_sunny_outlined, size: 18, color: Color(0xFFBA7517)),
            const SizedBox(width: 6),
            Text(
              _greeting,
              style: const TextStyle(fontSize: 13, color: Colors.black54),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Welcome, $_firstName!',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        const Text(
          'Access all your employee information and resources in one place.',
          style: TextStyle(fontSize: 13, color: Colors.black54, height: 1.4),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _pill(employee.designation),
            _pill(employee.department),
          ],
        ),
      ],
    );
  }

  Widget _pill(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF4C6FFF).withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Color(0xFF4C6FFF),
        ),
      ),
    );
  }
}

// ============================================================================
// employee_profile_card.dart (ResourcesScreen-specific, prefixed to avoid conflict)
// ============================================================================

class EmployeeProfileCard extends StatelessWidget {
  final EmployeeResourceModel employee;

  const EmployeeProfileCard({super.key, required this.employee});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: const Color(0xFF4C6FFF).withOpacity(0.12),
              backgroundImage:
                  employee.profileImage != null ? NetworkImage(employee.profileImage!) : null,
              child: employee.profileImage == null
                  ? Text(
                      employee.employeeName.isNotEmpty
                          ? employee.employeeName.trim()[0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF4C6FFF),
                      ),
                    )
                  : null,
            ),
            const SizedBox(height: 12),
            Text(
              employee.employeeName,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              employee.designation,
              style: const TextStyle(fontSize: 13, color: Colors.black54),
            ),
            Text(
              employee.department,
              style: const TextStyle(fontSize: 13, color: Colors.black54),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _statBox(
                    label: 'Employee ID',
                    child: Text(
                      employee.employeeId,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _statBox(
                    label: 'Status',
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Color(0xFF3B6D11),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          employee.status,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF3B6D11),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _statBox({required String label, required Widget child}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F6FA),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(fontSize: 10, color: Colors.black45, letterSpacing: 0.4),
          ),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
  }
}

// ============================================================================
// resource_quick_card.dart
// ============================================================================

class ResourceQuickCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  const ResourceQuickCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey.shade200),
        ),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFF4C6FFF).withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: const Color(0xFF4C6FFF), size: 20),
            ),
            const Spacer(),
            Text(
              title,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              description,
              style: const TextStyle(fontSize: 11, color: Colors.black54, height: 1.3),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// SHARED WIDGETS
// ============================================================================

class _SectionLabel extends StatelessWidget {
  final String label;
  const _SectionLabel(this.label);

  @override
  Widget build(BuildContext context) {
    return Text(
      label.toUpperCase(),
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: Colors.black54,
        letterSpacing: 0.5,
      ),
    );
  }
}

/// Placeholder for modules not yet implemented (Appraisal, Employee Services).
class _PlaceholderScreen extends StatelessWidget {
  final String title;
  const _PlaceholderScreen({required this.title});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        foregroundColor: Colors.black87,
        title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ),
      body: Center(
        child: Text(
          '$title screen coming soon',
          style: const TextStyle(fontSize: 14, color: Colors.black54),
        ),
      ),
    );
  }
}


