// lib/screens/hierarchy/hierarchy_screen.dart
//
// Organization Hierarchy Screen
// Converted from the "Organization Hierarchy" HTML reference into a
// mobile-first Flutter screen with:
//   1. Employee header (app bar)
//   2. My Position card
//   3. My Supervisor card(s)
//   4. Organization Structure tree
//   5. My Team Members list (tap for details)
//
// Packages required (add to pubspec.yaml):
//   intl: ^0.19.0
//   http: ^1.2.0   (wire up hierarchy_service.dart separately)
//
// Forced to a light/white theme regardless of system brightness, matching
// appraisal_screen.dart.

import 'package:flutter/material.dart';
import '../../services/employee_api_service.dart';

// ============================================================================
// MODELS
// (Move these into lib/models/hierarchy_model.dart when wiring up the API.)
// ============================================================================

class HierarchyEmployee {
  final String employeeId;
  final String employeeName;
  final String department;
  final String designation;

  const HierarchyEmployee({
    required this.employeeId,
    required this.employeeName,
    required this.department,
    required this.designation,
  });

  factory HierarchyEmployee.fromJson(Map<String, dynamic> json) {
    return HierarchyEmployee(
      employeeId: (json['employee_id'] ?? json['employeeId'] ?? '').toString(),
      employeeName: (json['employee_name'] ?? json['employeeName'] ?? '').toString(),
      department: (json['department'] ?? '').toString(),
      designation: (json['designation'] ?? '').toString(),
    );
  }
}

class Supervisor {
  final String employeeId;
  final String employeeName;
  final String department;
  final String designation;
  final String email;
  final String phone;

  const Supervisor({
    required this.employeeId,
    required this.employeeName,
    required this.department,
    required this.designation,
    required this.email,
    required this.phone,
  });

  factory Supervisor.fromJson(Map<String, dynamic> json) {
    return Supervisor(
      employeeId: (json['employee_id'] ?? json['employeeId'] ?? '').toString(),
      employeeName: (json['employee_name'] ?? json['employeeName'] ?? '').toString(),
      department: (json['department'] ?? '').toString(),
      designation: (json['designation'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
    );
  }
}

class HierarchyTeamMember {
  final String employeeId;
  final String employeeName;
  final String department;
  final String designation;
  final String email;
  final String phone;

  const HierarchyTeamMember({
    required this.employeeId,
    required this.employeeName,
    required this.department,
    required this.designation,
    required this.email,
    required this.phone,
  });

  factory HierarchyTeamMember.fromJson(Map<String, dynamic> json) {
    return HierarchyTeamMember(
      employeeId: (json['employee_id'] ?? json['employeeId'] ?? '').toString(),
      employeeName: (json['employee_name'] ?? json['employeeName'] ?? '').toString(),
      department: (json['department'] ?? '').toString(),
      designation: (json['designation'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      phone: (json['phone'] ?? '').toString(),
    );
  }
}

class HierarchyModel {
  final HierarchyEmployee employee;
  final List<Supervisor> supervisors;
  final List<HierarchyTeamMember> teamMembers;

  const HierarchyModel({
    required this.employee,
    required this.supervisors,
    required this.teamMembers,
  });

  factory HierarchyModel.fromJson(Map<String, dynamic> json) {
    final empJson = json['employee'] as Map<String, dynamic>? ?? {};
    final supList = json['supervisors'] as List<dynamic>? ?? [];
    final teamList = json['team_members'] as List<dynamic>? ?? [];

    return HierarchyModel(
      employee: HierarchyEmployee.fromJson(empJson),
      supervisors: supList.map((s) => Supervisor.fromJson(Map<String, dynamic>.from(s as Map))).toList(),
      teamMembers: teamList.map((t) => HierarchyTeamMember.fromJson(Map<String, dynamic>.from(t as Map))).toList(),
    );
  }
}

// ============================================================================
// SCREEN
// ============================================================================

class HierarchyScreen extends StatefulWidget {
  const HierarchyScreen({super.key});

  @override
  State<HierarchyScreen> createState() => _HierarchyScreenState();
}

class _HierarchyScreenState extends State<HierarchyScreen> {
  HierarchyModel? _data;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadHierarchy();
  }

  Future<void> _loadHierarchy() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await EmployeeApiService().getHierarchy();
      if (res != null && mounted) {
        setState(() {
          _data = HierarchyModel.fromJson(res);
          _isLoading = false;
        });
      } else if (mounted) {
        setState(() {
          _errorMessage = 'Could not load organization hierarchy.';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Network error loading hierarchy.';
          _isLoading = false;
        });
      }
    }
  }

  /// Explicit light theme so this screen always renders white, even if the
  /// device is set to system dark mode. Matches appraisal_screen.dart.
  static final ThemeData _lightHierarchyTheme = ThemeData.light(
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
      data: _lightHierarchyTheme,
      child: Builder(builder: (context) => _buildScaffold(context)),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6FA),
      appBar: _buildAppBar(context),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error_outline, size: 48, color: Colors.redAccent),
                      const SizedBox(height: 12),
                      Text(_errorMessage!),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: _loadHierarchy,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : _data == null
                  ? const Center(child: Text('No hierarchy information found.'))
                  : RefreshIndicator(
                      onRefresh: _loadHierarchy,
                      child: SafeArea(
                        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(
                icon: Icons.apartment_outlined,
                title: 'Organization Hierarchy',
                subtitle: 'View your reporting structure',
              ),
              const SizedBox(height: 20),
              const _SubHeader(title: 'My Position'),
              const SizedBox(height: 10),
              EmployeeProfileCard(employee: _data!.employee),
              const SizedBox(height: 8),
              const _ConnectorArrow(),
              const SizedBox(height: 8),
              const _SubHeader(icon: Icons.badge_outlined, title: 'My Supervisor'),
              const SizedBox(height: 10),
              ...(_data?.supervisors ?? []).map(
                (s) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SupervisorCard(supervisor: s),
                ),
              ),
              const SizedBox(height: 12),
              const _SubHeader(title: 'Organization Structure'),
              const SizedBox(height: 12),
              HierarchyTree(
                supervisor: (_data?.supervisors.isNotEmpty ?? false) ? _data!.supervisors.first : null,
                employee: _data!.employee,
                teamMembers: _data?.teamMembers ?? [],
              ),
              const SizedBox(height: 20),
              const _SubHeader(icon: Icons.groups_2_outlined, title: 'My Team Members'),
              const SizedBox(height: 10),
              if (_data?.teamMembers.isEmpty ?? true)
                const _EmptyState(message: 'No team members reporting to you.')
              else
                ...(_data?.teamMembers ?? []).map(
                  (m) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TeamMemberCard(
                      member: m,
                      onTap: () => _showTeamMemberDetails(m),
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              _buildHierarchyStatusChips(),
            ],
          ),
        ),
      ),
    ),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0.5,
      foregroundColor: Colors.black87,
      titleSpacing: 0,
      title: Row(
        children: [
          const Icon(Icons.apartment_outlined, color: Color(0xFF4C6FFF)),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: const [
              Text(
                'Organization Hierarchy',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              Text(
                'Employee Portal',
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
            ],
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
              (_data?.employee.employeeName.isNotEmpty ?? false)
                  ? (_data?.employee.employeeName.trim().isNotEmpty ?? false) ? _data!.employee.employeeName.trim()[0].toUpperCase() : 'E'
                  : '?',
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

  Widget _buildHierarchyStatusChips() {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        _StatusChip(
          icon: Icons.badge_outlined,
          label: 'Supervisor',
          color: const Color(0xFF993C1D),
          background: const Color(0xFFFAECE7),
        ),
        _StatusChip(
          icon: Icons.person_outline,
          label: 'You',
          color: const Color(0xFF185FA5),
          background: const Color(0xFFE6F1FB),
        ),
        _StatusChip(
          icon: Icons.groups_outlined,
          label: 'Team',
          color: const Color(0xFF3B6D11),
          background: const Color(0xFFEAF3DE),
        ),
      ],
    );
  }

  // -------------------------- Team member details --------------------------

  void _showTeamMemberDetails(HierarchyTeamMember member) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => TeamMemberDetailsSheet(member: member),
    );
  }
}

// ============================================================================
// hierarchy_section_header.dart
// ============================================================================

class SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;

  const SectionHeader({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: const Color(0xFF4C6FFF)),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            if (subtitle != null)
              Text(
                subtitle!,
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              ),
          ],
        ),
      ],
    );
  }
}

class _SubHeader extends StatelessWidget {
  final IconData? icon;
  final String title;
  const _SubHeader({this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 16, color: Colors.black54),
          const SizedBox(width: 6),
        ],
        Text(
          title.toUpperCase(),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Colors.black54,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }
}

class _ConnectorArrow extends StatelessWidget {
  const _ConnectorArrow();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Icon(Icons.arrow_downward_rounded, color: Colors.black26, size: 20),
    );
  }
}

// ============================================================================
// hierarchy_employee_card.dart
// ============================================================================

class EmployeeProfileCard extends StatelessWidget {
  final HierarchyEmployee employee;

  const EmployeeProfileCard({super.key, required this.employee});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: const Color(0xFF4C6FFF).withOpacity(0.12),
              child: Text(
                employee.employeeName.isNotEmpty
                    ? employee.employeeName.trim()[0].toUpperCase()
                    : '?',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF4C6FFF),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              employee.employeeName,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Employee ID: ${employee.employeeId}',
              style: const TextStyle(fontSize: 12, color: Colors.black54),
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                _pill(employee.designation),
                _pill(employee.department),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _pill(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F6FA),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.black87),
      ),
    );
  }
}

// ============================================================================
// hierarchy_supervisor_card.dart
// ============================================================================

class SupervisorCard extends StatelessWidget {
  final Supervisor supervisor;

  const SupervisorCard({super.key, required this.supervisor});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: const Color(0xFF993C1D).withOpacity(0.12),
                  child: const Icon(Icons.badge_outlined, color: Color(0xFF993C1D), size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        supervisor.employeeName,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        supervisor.designation,
                        style: const TextStyle(fontSize: 12, color: Colors.black54),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            _InfoRow('Employee ID', supervisor.employeeId),
            _InfoRow('Department', supervisor.department),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.mail_outline, size: 16, color: Colors.black54),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(supervisor.email, style: const TextStyle(fontSize: 13)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.call_outlined, size: 16, color: Colors.black54),
                const SizedBox(width: 6),
                Text(supervisor.phone, style: const TextStyle(fontSize: 13)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// hierarchy_team_card.dart
// ============================================================================

class TeamMemberCard extends StatelessWidget {
  final HierarchyTeamMember member;
  final VoidCallback onTap;

  const TeamMemberCard({super.key, required this.member, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Card(
        elevation: 0,
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: Colors.grey.shade200),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: const Color(0xFF3B6D11).withOpacity(0.12),
                child: Text(
                  member.employeeName.isNotEmpty
                      ? member.employeeName.trim()[0].toUpperCase()
                      : '?',
                  style: const TextStyle(
                    color: Color(0xFF3B6D11),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.employeeName,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      member.designation,
                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                    Text(
                      '${member.employeeId} · ${member.department}',
                      style: const TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.black38),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// Team member details bottom sheet (section 8)
// ============================================================================

class TeamMemberDetailsSheet extends StatelessWidget {
  final HierarchyTeamMember member;

  const TeamMemberDetailsSheet({super.key, required this.member});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              CircleAvatar(
                radius: 30,
                backgroundColor: const Color(0xFF3B6D11).withOpacity(0.12),
                child: Text(
                  member.employeeName.isNotEmpty
                      ? member.employeeName.trim()[0].toUpperCase()
                      : '?',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF3B6D11),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                member.employeeName,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _InfoRow('Employee ID', member.employeeId),
                    _InfoRow('Department', member.department),
                    _InfoRow('Designation', member.designation),
                    _InfoRow('Email', member.email),
                    _InfoRow('Phone', member.phone),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// hierarchy_tree.dart
// ============================================================================

class HierarchyTree extends StatelessWidget {
  final Supervisor? supervisor;
  final HierarchyEmployee employee;
  final List<HierarchyTeamMember> teamMembers;

  const HierarchyTree({
    super.key,
    required this.supervisor,
    required this.employee,
    required this.teamMembers,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
        child: Column(
          children: [
            if (supervisor != null) ...[
              _treeNode(
                label: 'MANAGER',
                name: supervisor!.employeeName,
                background: const Color(0xFFFAECE7),
                textColor: const Color(0xFF993C1D),
                icon: Icons.badge_outlined,
              ),
              _verticalConnector(),
            ],
            _treeNode(
              label: 'YOU',
              name: employee.employeeName,
              background: const Color(0xFFE6F1FB),
              textColor: const Color(0xFF185FA5),
              icon: Icons.person_outline,
            ),
            if (teamMembers.isNotEmpty) ...[
              _verticalConnector(),
              _horizontalBranchLine(teamMembers.length),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: teamMembers
                    .take(4)
                    .map(
                      (m) => Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: _leafNode(m),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _treeNode({
    required String label,
    required String name,
    required Color background,
    required Color textColor,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Icon(icon, size: 18, color: textColor),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: textColor),
          ),
          Text(
            name,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: textColor),
          ),
        ],
      ),
    );
  }

  Widget _leafNode(HierarchyTeamMember m) {
    return Column(
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: const Color(0xFF3B6D11).withOpacity(0.12),
          child: Text(
            m.employeeName.isNotEmpty ? m.employeeName.trim()[0].toUpperCase() : '?',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Color(0xFF3B6D11),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          m.employeeId,
          style: const TextStyle(fontSize: 10, color: Colors.black54),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _verticalConnector() {
    return Container(
      width: 1.5,
      height: 20,
      color: Colors.grey.shade300,
    );
  }

  Widget _horizontalBranchLine(int branches) {
    if (branches <= 1) return _verticalConnector();
    return Container(
      height: 1.5,
      margin: const EdgeInsets.symmetric(horizontal: 40),
      color: Colors.grey.shade300,
    );
  }
}

// ============================================================================
// SHARED WIDGETS
// ============================================================================

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 13, color: Colors.black54)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 14, color: Colors.black87),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final Color background;

  const _StatusChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.background,
  });

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: Icon(icon, size: 16, color: color),
      label: Text(label),
      backgroundColor: background,
      labelStyle: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12),
      side: BorderSide.none,
    );
  }
}

class _EmptyState extends StatelessWidget {
  final String message;
  const _EmptyState({required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Center(
        child: Text(message, style: const TextStyle(fontSize: 13, color: Colors.black54)),
      ),
    );
  }
}
