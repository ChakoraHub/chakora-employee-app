// lib/main.dart
//
// ChakoraHub Unified Mobile App — Student & Employee Portals.
//
// Navigation flow:
//   / (Splash — checks active role & saved session)
//     → /home               (if Employee logged in)
//     → /student/dashboard  (if Student logged in)
//     → /portal             (if not logged in — choose Student or Employee)

import 'package:flutter/material.dart';

import 'theme/app_theme.dart';
import 'screens/splash/splash_screen.dart';
import 'screens/portal/portal_select_screen.dart';

// Employee Portal Screens
import 'screens/home/employee_home_dashboard_screen.dart';
import 'screens/resources/resources_screen.dart';
import 'screens/personal_details/personal_details_screen.dart';
import 'screens/leave/leave_screen.dart';
import 'screens/timesheet/timesheet_screen.dart';
import 'screens/salary/salary_screen.dart';
import 'screens/hierarchy/hierarchy_screen.dart' hide EmployeeProfileCard;
import 'screens/id_card/id_card_screen.dart';
import 'screens/appraisal/appraisal_screen.dart';

// Student & Shared Portal Screens
import 'screens/student/student_portal_screen.dart' as student_portal;
import 'screens/student/student_courses_home.dart' as student_courses;
import 'screens/student/student_resources_screen.dart' as student_res;
import 'screens/student/blogger_screen.dart' as blogger;
import 'screens/student/meeting_screen.dart' as meeting;
import 'screens/student/student_report_screen.dart' as student_report;
import 'screens/student/admin_dashboard.dart' as admin_dashboard;
import 'screens/student/batch_schedule.dart' as batch_schedule;
import 'screens/student/resources_admin.dart' as resources_admin;

void main() {
  runApp(const ChakoraHubUnifiedApp());
}

class ChakoraHubUnifiedApp extends StatelessWidget {
  const ChakoraHubUnifiedApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ChakoraHub',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      initialRoute: '/',
      routes: {
        // Unified Startup & Tabbed Login (Student / Employee)
        '/':       (context) => const EmployeeSplashScreen(),
        '/portal': (context) => const PortalSelectScreen(initialTab: 0),

        // Employee Portal Routes
        '/login':            (context) => const PortalSelectScreen(initialTab: 1),
        '/home':             (context) => const EmployeeHomeDashboardScreen(),
        '/resources':        (context) => const ResourcesScreen(),
        '/personal-details': (context) => const PersonalDetailsScreen(),
        '/leave':            (context) => const LeaveScreen(),
        '/timesheet':        (context) => const TimesheetScreen(),
        '/salary':           (context) => const SalaryScreen(),
        '/hierarchy':        (context) => const HierarchyScreen(),
        '/id-card':          (context) => const IdCardScreen(),
        '/appraisal':        (context) => const AppraisalScreen(),

        // Student & Public Portal Routes
        '/student':           (context) => const student_portal.StudentPortalEntry(),
        '/student/login':     (context) => const student_portal.LoginScreen(),
        '/student/register':  (context) => const student_portal.RegisterScreen(),
        '/student/about':     (context) => const student_portal.AboutScreen(),
        '/student/forgot':    (context) => const student_portal.ForgotPasswordScreen(),
        '/student/dashboard': (context) => const student_courses.HomeScreen1(),
        '/student/courses':   (context) => const student_courses.HomeScreen1(),
        '/student/resources': (context) => const student_res.StudentResourcesEntry(),
        '/student/report':    (context) => const student_report.StudentReportApp(),
        '/blogger':           (context) => const blogger.BloggerService(),
        '/meeting':           (context) => const meeting.MeetingPortalEntry(),
        '/admin/dashboard':   (context) => const admin_dashboard.AdminDashboardScreen(),
        '/admin/batch-schedule': (context) => const batch_schedule.BatchScheduleScreen(),
        '/admin/resources':   (context) => const resources_admin.ResourcesAdmin(),
      },
    );
  }
}
