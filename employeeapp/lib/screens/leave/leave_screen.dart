// lib/screens/leave/leave_screen.dart
//
// Employee Leave Tracker screen.
// Ported from the "Employee Leave Tracker — ChakoraHub" HTML reference
// (Leave Balance cards, Leave Statistics, Apply for Leave form, Leave
// History, empty state, and status badges).
//
// This file is self-contained: models, colors, and small sub-widgets are
// included below for convenience. In a larger app you'd likely split
// LeaveBalance/LeaveApplication into lib/models/leave_model.dart and the
// API calls into lib/services/leave_service.dart (see TODOs below).

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/employee_api_service.dart';

// ─────────────────────────────────────────────────────────────────────────
// COLORS — mirrors the CSS custom properties in the HTML reference
// ─────────────────────────────────────────────────────────────────────────
class LeaveColors {
  static const primary = Color(0xFF0078D7);
  static const primaryDark = Color(0xFF0E4FA0);
  static const primaryGlow = Color(0x1F0078D7); // rgba(0,120,215,0.12)
  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFD97706);
  static const danger = Color(0xFFDC2626);
  static const bg = Color(0xFFF0F4F9);
  static const card = Color(0xFFFFFFFF);
  static const border = Color(0xFFE2E8F0);
  static const text = Color(0xFF1A2340);
  static const muted = Color(0xFF64748B);
  static const label = Color(0xFF475569);

  static const leaveBg = Color(0xFFF0FDF4);
  static const leaveBorder = Color(0xFFBBF7D0);
  static const leaveText = Color(0xFF15803D);

  static const pendingBg = Color(0xFFFFFBEB);
  static const pendingBorder = Color(0xFFFDE68A);
  static const pendingText = Color(0xFFB45309);

  static const rejectedBg = Color(0xFFFFF1F2);
  static const rejectedBorder = Color(0xFFFECDD3);
  static const rejectedText = Color(0xFFBE123C);
}

// ─────────────────────────────────────────────────────────────────────────
// MODELS
// ─────────────────────────────────────────────────────────────────────────

class LeaveBalance {
  final double casualLeave;
  final double sickLeave;
  final double privilegeLeave;

  const LeaveBalance({
    required this.casualLeave,
    required this.sickLeave,
    required this.privilegeLeave,
  });

  factory LeaveBalance.fromJson(Map<String, dynamic> json) {
    return LeaveBalance(
      casualLeave: (json['casualLeave'] ?? 0).toDouble(),
      sickLeave: (json['sickLeave'] ?? 0).toDouble(),
      privilegeLeave: (json['privilegeLeave'] ?? 0).toDouble(),
    );
  }

  static const empty = LeaveBalance(casualLeave: 0, sickLeave: 0, privilegeLeave: 0);
}

enum LeaveStatus { pending, approved, rejected }

extension LeaveStatusX on LeaveStatus {
  String get label {
    switch (this) {
      case LeaveStatus.approved:
        return 'Approved';
      case LeaveStatus.rejected:
        return 'Rejected';
      case LeaveStatus.pending:
        return 'Pending';
    }
  }

  static LeaveStatus fromString(String? value) {
    switch ((value ?? 'pending').toLowerCase()) {
      case 'approved':
        return LeaveStatus.approved;
      case 'rejected':
        return LeaveStatus.rejected;
      default:
        return LeaveStatus.pending;
    }
  }
}

class LeaveApplication {
  final String id;
  final String employeeId;
  final String leaveType;
  final DateTime startDate;
  final DateTime endDate;
  final int days;
  final String reason;
  final LeaveStatus status;
  final DateTime appliedOn;

  const LeaveApplication({
    required this.id,
    required this.employeeId,
    required this.leaveType,
    required this.startDate,
    required this.endDate,
    required this.days,
    required this.reason,
    required this.status,
    required this.appliedOn,
  });

  factory LeaveApplication.fromJson(Map<String, dynamic> json) {
    final start = DateTime.tryParse((json['start_date'] ?? '').toString()) ?? DateTime.now();
    final end = DateTime.tryParse((json['end_date'] ?? '').toString()) ?? start;
    return LeaveApplication(
      id: (json['leave_id'] ?? '').toString(),
      employeeId: (json['employee_id'] ?? '').toString(),
      leaveType: (json['leave_type'] ?? '').toString(),
      startDate: start,
      endDate: end,
      days: (json['total_days'] as num?)?.toInt() ?? (end.difference(start).inDays + 1),
      reason: (json['reason'] ?? '').toString(),
      status: LeaveStatusX.fromString(json['status']?.toString()),
      appliedOn: DateTime.tryParse((json['applied_on'] ?? '').toString()) ?? DateTime.now(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// SCREEN
// ─────────────────────────────────────────────────────────────────────────

class LeaveScreen extends StatefulWidget {
  final String employeeId;

  const LeaveScreen({super.key, this.employeeId = ''});

  @override
  State<LeaveScreen> createState() => _LeaveScreenState();
}

class _LeaveScreenState extends State<LeaveScreen> {
  static const _leaveTypes = ['Casual', 'Sick', 'Privilege', 'Emergency'];

  final _formKey = GlobalKey<FormState>();
  final _reasonController = TextEditingController();

  String? _selectedLeaveType;
  DateTime? _startDate;
  DateTime? _endDate;

  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  LeaveBalance _balance = LeaveBalance.empty;
  List<LeaveApplication> _history = [];

  @override
  void initState() {
    super.initState();
    _loadLeaveData();
  }

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  // ── Derived leave statistics ─────────────────────────────────────────
  int get _approvedCount =>
      _history.where((a) => a.status == LeaveStatus.approved).length;
  int get _pendingCount =>
      _history.where((a) => a.status == LeaveStatus.pending).length;
  int get _rejectedCount =>
      _history.where((a) => a.status == LeaveStatus.rejected).length;
  int get _totalCount => _history.length;

  // ── Data loading ─────────────────────────────────────────────────────
  Future<void> _loadLeaveData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final data = await EmployeeApiService().getLeaveData();
      if (data != null && mounted) {
        final balanceMap = data['balance'] as Map<String, dynamic>? ?? {};
        final appList = data['applications'] as List<dynamic>? ?? [];

        final balance = LeaveBalance.fromJson(balanceMap);
        final history = appList
            .map((a) => LeaveApplication.fromJson(Map<String, dynamic>.from(a as Map)))
            .toList();

        setState(() {
          _balance = balance;
          _history = history;
          _isLoading = false;
        });
        return;
      }
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Could not load leave data. Pull down to retry.';
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Could not load leave data. Pull down to retry.';
        _isLoading = false;
      });
    }
  }

  // ── Date pickers ─────────────────────────────────────────────────────
  Future<void> _pickStartDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = (_startDate != null && !_startDate!.isBefore(today))
        ? _startDate!
        : today;

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today, // STRICT: No past dates allowed
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked == null) return;

    if (picked.isBefore(today)) {
      _showSnack('Leave cannot be applied for past dates.', isError: true);
      return;
    }

    setState(() {
      _startDate = picked;
      // End date minimum follows start date
      if (_endDate != null && _endDate!.isBefore(picked)) {
        _endDate = picked;
      }
    });
  }

  Future<void> _pickEndDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final minDate = _startDate ?? today;

    final picked = await showDatePicker(
      context: context,
      initialDate: _endDate != null && !_endDate!.isBefore(minDate)
          ? _endDate!
          : minDate,
      firstDate: minDate, // Cannot be before start date
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked == null) return;

    if (picked.isBefore(minDate)) {
      _showSnack('End date cannot be before start date.', isError: true);
      return;
    }

    setState(() => _endDate = picked);
  }

  // ── Submit ───────────────────────────────────────────────────────────
  Future<void> _submitLeaveRequest() async {
    final formOk = _formKey.currentState?.validate() ?? false;
    if (!formOk || _selectedLeaveType == null) {
      if (_selectedLeaveType == null) {
        _showSnack('Please select a leave type.', isError: true);
      }
      return;
    }

    if (_startDate == null || _endDate == null) {
      _showSnack('Please select both start and end date.', isError: true);
      return;
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (_startDate!.isBefore(today)) {
      _showSnack('Leave cannot be applied for past dates.', isError: true);
      return;
    }

    if (_endDate!.isBefore(_startDate!)) {
      _showSnack('End date cannot be before start date.', isError: true);
      return;
    }

    final totalDays = _endDate!.difference(_startDate!).inDays + 1;

    // Check available balance
    double available = 0.0;
    if (_selectedLeaveType == 'Casual') {
      available = _balance.casualLeave;
    } else if (_selectedLeaveType == 'Sick') {
      available = _balance.sickLeave;
    } else if (_selectedLeaveType == 'Privilege') {
      available = _balance.privilegeLeave;
    } else {
      available = _balance.casualLeave + _balance.sickLeave + _balance.privilegeLeave;
    }

    if (totalDays > available) {
      _showSnack('Insufficient $_selectedLeaveType leave balance. Available: ${available.toInt()}, Requested: $totalDays.', isError: true);
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final res = await EmployeeApiService().applyLeave({
        'leave_type': _selectedLeaveType,
        'start_date': DateFormat('yyyy-MM-dd').format(_startDate!),
        'end_date': DateFormat('yyyy-MM-dd').format(_endDate!),
        'total_days': totalDays.toDouble(),
        'reason': _reasonController.text.trim(),
      });

      if (!mounted) return;
      if (res.isSuccess) {
        _showSnack(res.message.isNotEmpty ? res.message : 'Leave application submitted successfully.');
        _formKey.currentState?.reset();
        setState(() {
          _selectedLeaveType = null;
          _startDate = null;
          _endDate = null;
          _reasonController.clear();
        });
        await _loadLeaveData();
      } else {
        _showSnack(res.message.isNotEmpty ? res.message : 'Failed to submit leave request.', isError: true);
      }
    } catch (e) {
      if (!mounted) return;
      _showSnack('Failed to submit leave request. Please try again.', isError: true);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? LeaveColors.danger : LeaveColors.success,
      ),
    );
  }

  // ── Build ────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: LeaveColors.bg,
      appBar: AppBar(
        backgroundColor: LeaveColors.primaryDark,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Text('Leave Tracker'),
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _loadLeaveData,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHeaderBlurb(),
                      const SizedBox(height: 20),
                      if (_errorMessage != null) ...[
                        _buildErrorBanner(_errorMessage!),
                        const SizedBox(height: 16),
                      ],
                      _sectionTitle('Leave Balance'),
                      const SizedBox(height: 10),
                      _buildBalanceCards(),
                      const SizedBox(height: 24),
                      _sectionTitle('Leave Statistics'),
                      const SizedBox(height: 10),
                      _buildStatisticsGrid(),
                      const SizedBox(height: 24),
                      _buildApplyForm(),
                      const SizedBox(height: 24),
                      _sectionTitle('Leave History'),
                      const SizedBox(height: 10),
                      _buildHistorySection(),
                      const SizedBox(height: 24),
                      Center(
                        child: OutlinedButton.icon(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.arrow_back, size: 18),
                          label: const Text('Back to Employee Resources'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: LeaveColors.primary,
                            side: const BorderSide(color: LeaveColors.border),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 20, vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildHeaderBlurb() {
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: LeaveColors.primaryGlow,
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(Icons.calendar_month, color: LeaveColors.primary),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Leave Tracker',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: LeaveColors.text,
                ),
              ),
              Text(
                'Apply for leave and track your requests',
                style: TextStyle(fontSize: 13, color: LeaveColors.muted),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: LeaveColors.rejectedBg,
        border: Border.all(color: LeaveColors.rejectedBorder),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: LeaveColors.rejectedText, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message,
                style: const TextStyle(color: LeaveColors.rejectedText, fontSize: 13)),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: LeaveColors.text,
      ),
    );
  }

  // ── Leave balance cards ─────────────────────────────────────────────
  Widget _buildBalanceCards() {
    final cards = [
      _BalanceCardData('CASUAL LEAVE', _balance.casualLeave, Icons.wb_sunny_outlined, LeaveColors.primary),
      _BalanceCardData('SICK LEAVE', _balance.sickLeave, Icons.local_hospital_outlined, LeaveColors.danger),
      _BalanceCardData('PRIVILEGE LEAVE', _balance.privilegeLeave, Icons.star_border, LeaveColors.success),
    ];

    return Column(
      children: cards
          .map((c) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _LeaveBalanceCard(data: c),
              ))
          .toList(),
    );
  }

  // ── Statistics grid ─────────────────────────────────────────────────
  Widget _buildStatisticsGrid() {
    final stats = [
      _StatCardData('Approved Leaves', _approvedCount, Icons.event_available, LeaveColors.primary, LeaveColors.primaryGlow),
      _StatCardData('Pending Requests', _pendingCount, Icons.hourglass_bottom, LeaveColors.warning, LeaveColors.pendingBg),
      _StatCardData('Rejected', _rejectedCount, Icons.cancel_outlined, LeaveColors.danger, LeaveColors.rejectedBg),
      _StatCardData('Total Applications', _totalCount, Icons.checklist_rtl, LeaveColors.success, LeaveColors.leaveBg),
    ];

    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 2.2,
      children: stats.map((s) => _StatCard(data: s)).toList(),
    );
  }

  // ── Apply for leave form ────────────────────────────────────────────
  Widget _buildApplyForm() {
    final dateFmt = DateFormat('dd MMM yyyy');

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: LeaveColors.card,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: const [
                Icon(Icons.send_outlined, color: LeaveColors.primary, size: 18),
                SizedBox(width: 8),
                Text(
                  'Apply for Leave',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: LeaveColors.text,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            _fieldLabel('Leave Type', required: true),
            const SizedBox(height: 6),
            DropdownButtonFormField<String>(
              initialValue: _selectedLeaveType,
              decoration: _inputDecoration(hint: 'Select leave type'),
              items: _leaveTypes
                  .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                  .toList(),
              onChanged: (v) => setState(() => _selectedLeaveType = v),
              validator: (v) => v == null ? 'Please select a leave type' : null,
            ),
            const SizedBox(height: 16),

            _fieldLabel('Reason', required: true),
            const SizedBox(height: 6),
            TextFormField(
              controller: _reasonController,
              decoration: _inputDecoration(
                  hint: 'e.g. Medical appointment, Family function…'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Please enter a reason' : null,
            ),
            const SizedBox(height: 16),

            _fieldLabel('Start Date', required: true),
            const SizedBox(height: 6),
            _DatePickerField(
              hint: 'Select start date',
              value: _startDate == null ? null : dateFmt.format(_startDate!),
              onTap: _pickStartDate,
            ),
            const SizedBox(height: 16),

            _fieldLabel('End Date', required: true),
            const SizedBox(height: 6),
            _DatePickerField(
              hint: 'Select end date',
              value: _endDate == null ? null : dateFmt.format(_endDate!),
              onTap: _pickEndDate,
            ),
            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _submitLeaveRequest,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation(Colors.white),
                        ),
                      )
                    : const Icon(Icons.check, size: 18),
                label: Text(_isSubmitting ? 'Submitting…' : 'Submit Leave Request'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: LeaveColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fieldLabel(String text, {bool required = false}) {
    return RichText(
      text: TextSpan(
        text: text.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: LeaveColors.label,
          letterSpacing: 0.5,
        ),
        children: required
            ? const [
                TextSpan(
                  text: ' *',
                  style: TextStyle(color: LeaveColors.danger),
                ),
              ]
            : null,
      ),
    );
  }

  InputDecoration _inputDecoration({required String hint}) {
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: LeaveColors.border, width: 1.5),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: LeaveColors.border, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: LeaveColors.primary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: LeaveColors.danger, width: 1.5),
      ),
    );
  }

  // ── History ──────────────────────────────────────────────────────────
  Widget _buildHistorySection() {
    if (_history.isEmpty) {
      return const _LeaveEmptyState();
    }
    return Column(
      children: _history
          .map((a) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _LeaveHistoryCard(application: a),
              ))
          .toList(),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// SMALL DATA CARRIERS
// ─────────────────────────────────────────────────────────────────────────

class _BalanceCardData {
  final String label;
  final double days;
  final IconData icon;
  final Color color;
  const _BalanceCardData(this.label, this.days, this.icon, this.color);
}

class _StatCardData {
  final String label;
  final int value;
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  const _StatCardData(this.label, this.value, this.icon, this.iconColor, this.iconBg);
}

// ─────────────────────────────────────────────────────────────────────────
// leave_balance_card.dart (as a widget in this file)
// ─────────────────────────────────────────────────────────────────────────

class _LeaveBalanceCard extends StatelessWidget {
  final _BalanceCardData data;
  const _LeaveBalanceCard({required this.data});

  @override
  Widget build(BuildContext context) {
    final days = data.days == data.days.roundToDouble()
        ? data.days.toInt().toString()
        : data.days.toStringAsFixed(1);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
      decoration: BoxDecoration(
        color: LeaveColors.card,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: data.color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(data.icon, color: data.color, size: 20),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data.label,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: LeaveColors.label,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  days,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: LeaveColors.text,
                    height: 1,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Days Remaining',
                  style: TextStyle(fontSize: 12, color: LeaveColors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// leave_statistics_card.dart (as a widget in this file)
// ─────────────────────────────────────────────────────────────────────────

class _StatCard extends StatelessWidget {
  final _StatCardData data;
  const _StatCard({required this.data});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: LeaveColors.card,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: data.iconBg,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(data.icon, color: data.iconColor, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${data.value}',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: LeaveColors.text,
                    height: 1,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  data.label,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: LeaveColors.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// leave_date_field.dart (as a widget in this file)
// ─────────────────────────────────────────────────────────────────────────

class _DatePickerField extends StatelessWidget {
  final String hint;
  final String? value;
  final VoidCallback onTap;

  const _DatePickerField({
    required this.hint,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: InputDecoration(
          filled: true,
          fillColor: const Color(0xFFF8FAFC),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: LeaveColors.border, width: 1.5),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: LeaveColors.border, width: 1.5),
          ),
        ),
        child: Row(
          children: [
            const Icon(Icons.calendar_today_outlined,
                size: 16, color: LeaveColors.muted),
            const SizedBox(width: 10),
            Text(
              value ?? hint,
              style: TextStyle(
                fontSize: 14,
                color: value == null ? LeaveColors.muted : LeaveColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// leave_status_badge.dart (as a widget in this file)
// ─────────────────────────────────────────────────────────────────────────

class LeaveStatusBadge extends StatelessWidget {
  final LeaveStatus status;
  const LeaveStatusBadge({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    late final Color bg, border, fg;
    late final IconData icon;

    switch (status) {
      case LeaveStatus.approved:
        bg = LeaveColors.leaveBg;
        border = LeaveColors.leaveBorder;
        fg = LeaveColors.success;
        icon = Icons.check_circle;
        break;
      case LeaveStatus.rejected:
        bg = LeaveColors.rejectedBg;
        border = LeaveColors.rejectedBorder;
        fg = LeaveColors.danger;
        icon = Icons.cancel;
        break;
      case LeaveStatus.pending:
        bg = LeaveColors.pendingBg;
        border = LeaveColors.pendingBorder;
        fg = LeaveColors.pendingText;
        icon = Icons.hourglass_bottom;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 5),
          Text(
            status.label,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// leave_history_card.dart (as a widget in this file)
// ─────────────────────────────────────────────────────────────────────────

class _LeaveHistoryCard extends StatelessWidget {
  final LeaveApplication application;
  const _LeaveHistoryCard({required this.application});

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('dd MMM yyyy');
    final a = application;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: LeaveColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: LeaveColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  '${a.leaveType} Leave',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: LeaveColors.text,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              LeaveStatusBadge(status: a.status),
            ],
          ),
          const SizedBox(height: 12),
          _historyRow('From', dateFmt.format(a.startDate)),
          _historyRow('To', dateFmt.format(a.endDate)),
          _historyRow('Days', '${a.days}'),
          if (a.reason.isNotEmpty) _historyRow('Reason', a.reason),
          _historyRow('Applied', dateFmt.format(a.appliedOn)),
        ],
      ),
    );
  }

  Widget _historyRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: LeaveColors.muted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, color: LeaveColors.text),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────
// leave_empty_state.dart (as a widget in this file)
// ─────────────────────────────────────────────────────────────────────────

class _LeaveEmptyState extends StatelessWidget {
  const _LeaveEmptyState();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      decoration: BoxDecoration(
        color: LeaveColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: LeaveColors.border),
      ),
      child: Column(
        children: const [
          Icon(Icons.event_busy, size: 36, color: Color(0xFFC7D2E7)),
          SizedBox(height: 12),
          Text(
            'No leave applications found.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: LeaveColors.muted,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Use the form above to apply for leave.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: LeaveColors.muted),
          ),
        ],
      ),
    );
  }
}
