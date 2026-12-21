// lib/screens/portal/portal_select_screen.dart
//
// Unified Tabbed Login / Entry Page — hosts the original Student Portal/Login
// screen and the original Employee Secure PIN / Password Login screen in two
// clean tabs without inventing separate custom screens.

import 'package:flutter/material.dart';

import '../login/employee_login_secure_pin_screen.dart';
import '../student/student_portal_screen.dart' as student_portal;

class PortalSelectScreen extends StatefulWidget {
  final int initialTab;

  const PortalSelectScreen({super.key, this.initialTab = 0});

  @override
  State<PortalSelectScreen> createState() => _PortalSelectScreenState();
}

class _PortalSelectScreenState extends State<PortalSelectScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 1),
    );
  }

  @override
  void didUpdateWidget(covariant PortalSelectScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      _tabController.animateTo(widget.initialTab.clamp(0, 1));
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Material(
            color: Colors.white,
            elevation: 2,
            child: SafeArea(
              bottom: false,
              child: TabBar(
                controller: _tabController,
                labelColor: const Color(0xFF0078D7),
                unselectedLabelColor: const Color(0xFF64748B),
                indicatorColor: const Color(0xFF0078D7),
                indicatorWeight: 3,
                labelStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
                tabs: const [
                  Tab(
                    icon: Icon(Icons.school_rounded, size: 20),
                    text: 'Student Login',
                  ),
                  Tab(
                    icon: Icon(Icons.badge_rounded, size: 20),
                    text: 'Employee Login',
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                student_portal.StudentPortalEntry(
                  onSwitchToEmployee: () => _tabController.animateTo(1),
                ),
                EmployeeLoginSecurePinScreen(
                  onSwitchToStudent: () => _tabController.animateTo(0),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
