import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:csv/csv.dart';
import '../../services/login_service.dart';
import '../../services/employee_api_service.dart';
import '../../services/csv_downloader.dart';

// ============================================================================
// THEME & COLORS
// ============================================================================

class AppColors {
  static const Color navy = Color(0xFF1A2744);
  static const Color navyLight = Color(0xFF2E3F6E);
  static const Color gold = Color(0xFFF0A500);
  static const Color teal = Color(0xFF0F8080);
  static const Color background = Color(0xFFF3F5FB);
  static const Color border = Color(0xFFDDE3EF);
  static const Color success = Color(0xFF16A34A);
  static const Color danger = Color(0xFFDC2626);
  static const Color warning = Color(0xFFD97706);
  static const Color white = Color(0xFFFFFFFF);
  static const Color gray = Color(0xFF6B7280);
}

// ============================================================================
// TIMESHEET MODEL
// ============================================================================

class TimesheetEntry {
  final String date;
  final String dayName;
  TimeOfDay? loginTime;
  TimeOfDay? logoutTime;
  String notes;
  String? leaveStatus;
  String? leaveType;
  String? leaveId;

  TimesheetEntry({
    required this.date,
    required this.dayName,
    this.loginTime,
    this.logoutTime,
    this.notes = '',
    this.leaveStatus,
    this.leaveType,
    this.leaveId,
  });

  bool get isOnLeave => (leaveStatus ?? '').trim().isNotEmpty;
  bool get isApprovedLeave =>
      (leaveStatus ?? '').trim().toLowerCase() == 'approved';

  String getDuration() {
    if (loginTime == null || logoutTime == null) return '--';
    
    final loginMinutes = loginTime!.hour * 60 + loginTime!.minute;
    final logoutMinutes = logoutTime!.hour * 60 + logoutTime!.minute;
    
    int durationMinutes = logoutMinutes - loginMinutes;
    if (durationMinutes < 0) durationMinutes += 24 * 60;
    
    final hours = durationMinutes ~/ 60;
    final minutes = durationMinutes % 60;
    
    return '${hours}h ${minutes.toString().padLeft(2, '0')}m';
  }

  int getDurationMinutes() {
    if (loginTime == null || logoutTime == null) return 0;
    
    final loginMinutes = loginTime!.hour * 60 + loginTime!.minute;
    final logoutMinutes = logoutTime!.hour * 60 + logoutTime!.minute;
    
    int durationMinutes = logoutMinutes - loginMinutes;
    if (durationMinutes < 0) durationMinutes += 24 * 60;
    
    return durationMinutes;
  }

  String getStatus(DateTime entryDate, DateTime today) {
    final entryMidnight = DateTime(entryDate.year, entryDate.month, entryDate.day);
    final todayMidnight = DateTime(today.year, today.month, today.day);
    if (entryMidnight.isBefore(todayMidnight)) {
      return 'LOCKED';
    } else if (entryMidnight.isAtSameMomentAs(todayMidnight)) {
      return 'TODAY';
    } else {
      return 'FUTURE';
    }
  }
}

// ============================================================================
// TIMESHEET SCREEN
// ============================================================================

class TimesheetScreen extends StatefulWidget {
  final String employeeName;
  final String employeeId;

  const TimesheetScreen({
    Key? key,
    this.employeeName = 'John Doe',
    this.employeeId = 'EMP001',
  }) : super(key: key);

  @override
  State<TimesheetScreen> createState() => _TimesheetScreenState();
}

class _TimesheetScreenState extends State<TimesheetScreen> {
  late DateTime weekStart;
  late List<TimesheetEntry> entries;
  late DateTime today;
  String _employeeName = '';
  String _employeeId = '';
  bool _isLoading = false;
  bool _isSaving = false;
  String? _savingDate;
  int _loadVersion = 0;
  List<Map<String, dynamic>> _remoteLogs = [];

  @override
  void initState() {
    super.initState();
    today = DateTime.now();
    weekStart = _getMonday(today);
    _initializeEntries();
    _loadDynamicData();
  }

  Future<void> _loadDynamicData() async {
    final session = await LoginService().getSession();
    if (session != null && mounted) {
      setState(() {
        _employeeName = session.employeeName;
        _employeeId = session.employeeId;
      });
    }
    await _fetchRemoteTimesheet();
  }

  Future<void> _fetchRemoteTimesheet() async {
    try {
      final logs = await EmployeeApiService().getTimesheet();
      if (mounted) {
        setState(() {
          _remoteLogs = logs;
          _applyRemoteLogs();
          _loadVersion++;
        });
      }
    } catch (_) {}
  }

  void _applyRemoteLogs() {
    for (final log in _remoteLogs) {
      final dateStr = (log['date'] ?? '').toString();
      final loginStr = (log['login_time'] ?? '').toString();
      final logoutStr = (log['logout_time'] ?? '').toString();
      final notesStr = (log['notes'] ?? '').toString();
      final leaveStatusStr = (log['leave_status'] ?? '').toString().trim();
      final leaveTypeStr = (log['leave_type'] ?? '').toString().trim();
      final leaveIdStr = (log['leave_id'] ?? '').toString().trim();

      final idx = entries.indexWhere((e) => e.date == dateStr);
      if (idx != -1) {
        if (loginStr.isNotEmpty && loginStr.contains(':')) {
          final parts = loginStr.split(':');
          entries[idx].loginTime = TimeOfDay(
            hour: int.tryParse(parts[0]) ?? 0,
            minute: int.tryParse(parts[1]) ?? 0,
          );
        }
        if (logoutStr.isNotEmpty && logoutStr.contains(':')) {
          final parts = logoutStr.split(':');
          entries[idx].logoutTime = TimeOfDay(
            hour: int.tryParse(parts[0]) ?? 0,
            minute: int.tryParse(parts[1]) ?? 0,
          );
        }
        if (leaveStatusStr.isNotEmpty) {
          entries[idx].leaveStatus = leaveStatusStr;
          entries[idx].leaveType = leaveTypeStr.isNotEmpty ? leaveTypeStr : 'Leave';
          entries[idx].leaveId = leaveIdStr.isNotEmpty ? leaveIdStr : null;
        }
        if (notesStr.isNotEmpty) {
          entries[idx].notes = notesStr;
        }
      }
    }
  }

  DateTime _getMonday(DateTime date) {
    return date.subtract(Duration(days: date.weekday - 1));
  }

  void _initializeEntries() {
    entries = [];
    for (int i = 0; i < 7; i++) {
      final date = weekStart.add(Duration(days: i));
      entries.add(
        TimesheetEntry(
          date: DateFormat('yyyy-MM-dd').format(date),
          dayName: DateFormat('EEEE').format(date),
        ),
      );
    }
  }

  void _previousWeek() {
    setState(() {
      weekStart = weekStart.subtract(const Duration(days: 7));
      _initializeEntries();
      _applyRemoteLogs();
      _loadVersion++;
    });
  }

  void _nextWeek() {
    setState(() {
      weekStart = weekStart.add(const Duration(days: 7));
      _initializeEntries();
      _applyRemoteLogs();
      _loadVersion++;
    });
  }

  void _clearToday() {
    final todayIndex = entries.indexWhere(
      (e) => e.date == DateFormat('yyyy-MM-dd').format(today),
    );

    if (todayIndex != -1) {
      setState(() {
        entries[todayIndex].loginTime = null;
        entries[todayIndex].logoutTime = null;
        entries[todayIndex].notes = '';
      });
    }
  }

  Future<void> _saveEntry(TimesheetEntry entry) async {
    if (entry.date.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No editable entry selected for today.'),
          backgroundColor: AppColors.warning,
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    if (entry.loginTime == null && entry.logoutTime == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter login or logout time before saving.'),
          backgroundColor: AppColors.warning,
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    setState(() {
      _isSaving = true;
      _savingDate = entry.date;
    });

    final loginFormatted = entry.loginTime != null
        ? '${entry.loginTime!.hour.toString().padLeft(2, '0')}:${entry.loginTime!.minute.toString().padLeft(2, '0')}'
        : '';
    final logoutFormatted = entry.logoutTime != null
        ? '${entry.logoutTime!.hour.toString().padLeft(2, '0')}:${entry.logoutTime!.minute.toString().padLeft(2, '0')}'
        : '';

    final res = await EmployeeApiService().saveTimesheet({
      'work_date': entry.date,
      'login_time': loginFormatted,
      'logout_time': logoutFormatted,
      'notes': entry.notes,
    });

    if (!mounted) return;
    setState(() {
      _isSaving = false;
      _savingDate = null;
    });

    if (res.isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message.isNotEmpty ? res.message : 'Timesheet saved successfully'),
          backgroundColor: AppColors.success,
          duration: const Duration(seconds: 2),
        ),
      );
      await _fetchRemoteTimesheet();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message.isNotEmpty ? res.message : 'Past dates are locked and cannot be modified.'),
          backgroundColor: AppColors.danger,
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  Future<void> _exportCSV([List<TimesheetEntry>? subset, String? suffix]) async {
    final targetEntries = subset ?? entries;
    final List<List<String>> csvData = [
      ['Date', 'Day', 'Login', 'Logout', 'Duration', 'Note'],
      for (final entry in targetEntries)
        [
          entry.date,
          entry.dayName,
          entry.loginTime?.format(context) ?? '--',
          entry.logoutTime?.format(context) ?? '--',
          entry.getDuration(),
          entry.notes,
        ],
    ];

    final csv = const ListToCsvConverter().convert(csvData);
    final empTag = (_employeeId.isNotEmpty ? _employeeId : widget.employeeId)
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    final dateTag = suffix ?? DateFormat('yyyy-MM-dd').format(weekStart);
    final filename = 'timesheet_${empTag}_$dateTag.csv';

    String? savedLocation;
    try {
      savedLocation = await downloadCsvFile(filename, csv);
    } catch (_) {}

    try {
      await Clipboard.setData(ClipboardData(text: csv));
    } catch (_) {}

    if (!mounted) return;
    final message = savedLocation != null
        ? 'Exported $filename (${targetEntries.length} day${targetEntries.length == 1 ? '' : 's'})'
        : 'CSV copied to clipboard (${targetEntries.length} day${targetEntries.length == 1 ? '' : 's'})';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: AppColors.teal,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  int _getTotalMinutes() {
    int total = 0;
    for (var entry in entries) {
      total += entry.getDurationMinutes();
    }
    return total;
  }

  String _getTotalHours() {
    final totalMinutes = _getTotalMinutes();
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;
    return '${hours}h ${minutes.toString().padLeft(2, '0')}m';
  }

  int _getDaysAttended() {
    return entries.where((e) => e.loginTime != null).length;
  }

  String _getAverageHours() {
    final daysAttended = _getDaysAttended();
    if (daysAttended == 0) return '0h 0m';
    
    final totalMinutes = _getTotalMinutes();
    final avgMinutes = totalMinutes ~/ daysAttended;
    final hours = avgMinutes ~/ 60;
    final minutes = avgMinutes % 60;
    
    return '${hours}h ${minutes.toString().padLeft(2, '0')}m';
  }

  int _getEntriesFilled() {
    return entries.where((e) => e.loginTime != null && e.logoutTime != null).length;
  }

  String _getWeekRange() {
    final weekEnd = weekStart.add(const Duration(days: 6));
    return '${DateFormat('dd MMM').format(weekStart)} - ${DateFormat('dd MMM').format(weekEnd)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _buildAppBar(),
      body: SingleChildScrollView(
        child: Column(
          children: [
            _buildAppBarSubtitle(),
            // Week Navigator
            _buildWeekNavigator(),
            
            // Weekly Summary
            _buildWeeklySummary(),
            
            // Weekly Attendance Log
            _buildWeeklyAttendanceLog(),
            
            // Today Summary
            _buildTodayFooter(),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      backgroundColor: AppColors.navy,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back, color: AppColors.white),
        onPressed: () => Navigator.pop(context),
      ),
      title: const Text(
        'ChakoraHub',
        style: TextStyle(
          color: AppColors.white,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
      actions: [
        CircleAvatar(
          backgroundColor: AppColors.gold,
          child: const Icon(Icons.person, color: AppColors.navy),
        ),
        const SizedBox(width: 16),
      ],
      elevation: 0,
    );
  }

  Widget _buildAppBarSubtitle() {
    final name = _employeeName.isNotEmpty ? _employeeName : widget.employeeName;
    final id = _employeeId.isNotEmpty ? _employeeId : widget.employeeId;
    return Container(
      width: double.infinity,
      color: AppColors.navy,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Employee Portal',
            style: TextStyle(
              color: AppColors.white,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$name • $id',
            style: const TextStyle(
              color: Color(0xFFB0B9D4),
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWeekNavigator() {
    return Container(
      color: AppColors.white,
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'Weekly Time Sheet',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: AppColors.navy,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.access_time, size: 14, color: AppColors.gray),
                    SizedBox(width: 4),
                    Text(
                      '24-hour',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.gray,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          
          // Month/Year
          Text(
            DateFormat('MMMM yyyy').format(weekStart),
            style: const TextStyle(
              fontSize: 14,
              color: AppColors.gray,
            ),
          ),
          const SizedBox(height: 16),
          
          // Week Navigation
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                onPressed: _previousWeek,
                icon: const Icon(Icons.chevron_left, color: AppColors.navy),
              ),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _getWeekRange(),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.navy,
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                onPressed: _nextWeek,
                icon: const Icon(Icons.chevron_right, color: AppColors.navy),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWeeklySummary() {
    return Container(
      color: AppColors.background,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              'WEEKLY SUMMARY',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.gray,
                letterSpacing: 0.5,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildSummaryCard(
                  icon: Icons.timer_outlined,
                  value: _getTotalHours(),
                  label: 'Total Hours',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildSummaryCard(
                  icon: Icons.today_outlined,
                  value: '${_getDaysAttended()} / 7',
                  label: 'Days Worked',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildSummaryCard(
                  icon: Icons.trending_up_outlined,
                  value: _getAverageHours(),
                  label: 'Avg / Day',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildSummaryCard(
                  icon: Icons.check_circle_outline,
                  value: '${_getEntriesFilled()} / 7',
                  label: 'Filled',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard({
    required IconData icon,
    required String value,
    required String label,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 24, color: AppColors.navy),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.navy,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.gray,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildWeeklyAttendanceLog() {
    return Container(
      color: AppColors.white,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'WEEKLY ATTENDANCE LOG',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.gray,
                    letterSpacing: 0.5,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => _exportCSV(),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.teal),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                icon: const Icon(Icons.download_rounded, size: 15, color: AppColors.teal),
                label: const Text(
                  'Export CSV',
                  style: TextStyle(
                    color: AppColors.teal,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: entries.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final entry = entries[index];
              final entryDate = DateTime.parse(entry.date);
              final status = entry.getStatus(entryDate, today);
              final isToday = status == 'TODAY';
              final isFuture = status == 'FUTURE';
              
              return _buildDayCard(
                entry: entry,
                status: status,
                isToday: isToday,
                isFuture: isFuture,
                onLoginChanged: () {
                  setState(() {});
                },
                onLogoutChanged: () {
                  setState(() {});
                },
                onNotesChanged: () {
                  setState(() {});
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDayCard({
    required TimesheetEntry entry,
    required String status,
    required bool isToday,
    required bool isFuture,
    required VoidCallback onLoginChanged,
    required VoidCallback onLogoutChanged,
    required VoidCallback onNotesChanged,
  }) {
    final isLocked = status == 'LOCKED';
    final isLeaveLocked = entry.isApprovedLeave;
    final canEdit = isToday && !isLocked && !isFuture && !isLeaveLocked;
    final statusColor = isLocked
        ? AppColors.danger
        : isLeaveLocked
            ? AppColors.success
            : entry.isOnLeave
                ? AppColors.warning
                : status == 'TODAY'
                    ? AppColors.teal
                    : AppColors.warning;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isLocked
              ? const Color(0xFFFCA5A5)
              : entry.isOnLeave
                  ? (isLeaveLocked ? const Color(0xFF86EFAC) : const Color(0xFFFCD34D))
                  : AppColors.border,
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Day Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.dayName.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.navy,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      DateFormat('dd MMM').format(DateTime.parse(entry.date)),
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.gray,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Export day CSV',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                icon: const Icon(Icons.download_outlined, size: 18, color: AppColors.teal),
                onPressed: () => _exportCSV([entry], entry.date),
              ),
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isLocked) ...[
                      const Icon(Icons.lock_rounded, size: 12, color: AppColors.danger),
                      const SizedBox(width: 4),
                    ],
                    Text(
                      status,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Date Lock Notice for past dates
          if (isLocked) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFFCA5A5)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.lock_outline_rounded, size: 14, color: Color(0xFFDC2626)),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Past dates are locked and cannot be modified.',
                      style: TextStyle(
                        fontSize: 11,
                        color: Color(0xFFDC2626),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          
          // Leave link notice (Approved / Pending leave on this date)
          if (entry.isOnLeave) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: isLeaveLocked ? const Color(0xFFF0FDF4) : const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: isLeaveLocked ? const Color(0xFF86EFAC) : const Color(0xFFFCD34D),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isLeaveLocked ? Icons.event_available_rounded : Icons.event_note_rounded,
                    size: 15,
                    color: isLeaveLocked ? AppColors.success : AppColors.warning,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      isLeaveLocked
                          ? 'On Approved ${entry.leaveType ?? "Leave"} Leave — timesheet entry is locked.'
                          : '${entry.leaveType ?? "Leave"} Leave (${entry.leaveStatus}) applied on this date.',
                      style: TextStyle(
                        fontSize: 11,
                        color: isLeaveLocked ? const Color(0xFF15803D) : const Color(0xFFB45309),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Login/Logout Row
          Row(
            children: [
              Expanded(
                child: _buildTimeField(
                  label: 'CHECK IN',
                  time: entry.loginTime,
                  isDisabled: isLocked || isFuture || isLeaveLocked,
                  onChanged: (time) {
                    entry.loginTime = time;
                    onLoginChanged();
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildTimeField(
                  label: 'CHECK OUT',
                  time: entry.logoutTime,
                  isDisabled: isLocked || isFuture || isLeaveLocked,
                  onChanged: (time) {
                    entry.logoutTime = time;
                    onLogoutChanged();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          
          // Duration
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.access_time_rounded, size: 14, color: AppColors.navy),
                  const SizedBox(width: 6),
                  Text(
                    entry.getDuration(),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.navy,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          
          // Notes
          TextFormField(
            key: ValueKey('${entry.date}_$_loadVersion'),
            initialValue: entry.notes,
            enabled: canEdit,
            maxLines: 2,
            onChanged: (value) {
              entry.notes = value;
              onNotesChanged();
            },
            decoration: InputDecoration(
              hintText: isLocked
                  ? 'Past date locked'
                  : isLeaveLocked
                      ? 'Approved leave — locked'
                      : 'Enter note',
              hintStyle: const TextStyle(color: AppColors.gray),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              disabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(6),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              contentPadding: const EdgeInsets.all(12),
            ),
          ),

          if (canEdit) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _isSaving ? null : _clearToday,
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.danger),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    child: const Text(
                      'Clear',
                      style: TextStyle(
                        color: AppColors.danger,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: _isSaving ? null : () => _saveEntry(entry),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.teal,
                      foregroundColor: AppColors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    icon: _savingDate == entry.date
                        ? const SizedBox(
                            height: 16,
                            width: 16,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : const Icon(Icons.cloud_upload, size: 16),
                    label: Text(
                      _savingDate == entry.date ? 'Saving...' : 'Save Day',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTimeField({
    required String label,
    required TimeOfDay? time,
    required bool isDisabled,
    required Function(TimeOfDay?) onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.navy,
          ),
        ),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: isDisabled
              ? null
              : () async {
                  final pickedTime = await showTimePicker(
                    context: context,
                    initialTime: time ?? TimeOfDay.now(),
                  );
                  if (pickedTime != null) {
                    onChanged(pickedTime);
                  }
                },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: isDisabled ? AppColors.background : AppColors.white,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: isDisabled ? AppColors.border : AppColors.border,
              ),
            ),
            child: Text(
              time?.format(context) ?? '--:--',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isDisabled ? AppColors.gray : AppColors.navy,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTodayFooter() {
    final todayEntry = entries.firstWhere(
      (e) => e.date == DateFormat('yyyy-MM-dd').format(today),
      orElse: () => TimesheetEntry(date: '', dayName: ''),
    );

    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'TODAY',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.gray,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '🟢 Login',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    todayEntry.loginTime?.format(context) ?? '--:--',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.teal,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '🟣 Logout',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    todayEntry.logoutTime?.format(context) ?? '--:--',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.danger,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '🕐 Duration',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppColors.navy,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    todayEntry.getDuration(),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.navy,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
