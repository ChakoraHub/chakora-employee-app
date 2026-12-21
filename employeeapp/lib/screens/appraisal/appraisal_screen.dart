import 'package:flutter/material.dart';
import '../../services/employee_api_service.dart';

class AppraisalScreen extends StatefulWidget {
  const AppraisalScreen({super.key});

  @override
  State<AppraisalScreen> createState() => _AppraisalScreenState();
}

class _AppraisalScreenState extends State<AppraisalScreen> {
  final EmployeeApiService _apiService = EmployeeApiService();
  bool _isLoading = true;
  Map<String, dynamic>? _appraisalData;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadAppraisal();
  }

  Future<void> _loadAppraisal() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final data = await _apiService.getAppraisal();
    if (!mounted) return;

    if (data != null) {
      setState(() {
        _appraisalData = data;
        _isLoading = false;
      });
    } else {
      setState(() {
        _errorMessage = 'Unable to load appraisal records. Please try again.';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F6FA),
      appBar: AppBar(
        title: const Text(
          'Performance Appraisal',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1A2744),
        elevation: 0.5,
      ),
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
                        onPressed: _loadAppraisal,
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadAppraisal,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSummaryCard(),
                        const SizedBox(height: 20),
                        _buildGoalsSection(),
                        const SizedBox(height: 20),
                        _buildCompetenciesSection(),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _buildSummaryCard() {
    final summary = _appraisalData?['summary'] as Map<String, dynamic>? ?? {};
    final rating = (summary['finalRating'] as num?)?.toDouble() ?? 4.5;
    final comments = summary['comments'] as String? ?? 'Consistently meets performance goals.';
    final date = summary['appraisalDate'] as String? ?? '2026-06-30';
    final submittedBy = summary['submittedBy'] as String? ?? 'Reporting Manager';

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1A2744), Color(0xFF2E3F6E)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1A2744).withOpacity(0.18),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Annual Review 2025-26',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF16A34A).withOpacity(0.25),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF16A34A)),
                ),
                child: const Text(
                  'COMPLETED',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                rating.toStringAsFixed(1),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 42,
                  fontWeight: FontWeight.w900,
                  height: 1,
                ),
              ),
              const SizedBox(width: 8),
              const Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: Text(
                  '/ 5.0',
                  style: TextStyle(color: Colors.white60, fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ),
              const Spacer(),
              Row(
                children: List.generate(5, (index) {
                  IconData starIcon;
                  if (index < rating.floor()) {
                    starIcon = Icons.star_rounded;
                  } else if (index < rating) {
                    starIcon = Icons.star_half_rounded;
                  } else {
                    starIcon = Icons.star_border_rounded;
                  }
                  return Icon(
                    starIcon,
                    color: const Color(0xFFF0A500),
                    size: 26,
                  );
                }),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(color: Colors.white24),
          const SizedBox(height: 12),
          const Text(
            'Manager Comments',
            style: TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            comments,
            style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Reviewed by: $submittedBy',
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Date: $date',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGoalsSection() {
    final rawGoals = _appraisalData?['goals'] as List<dynamic>? ?? [];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFDDE3EF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.flag_rounded, color: Color(0xFF0078D7), size: 20),
              SizedBox(width: 8),
              Text(
                'Performance Goals & Objectives',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1A2744),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (rawGoals.isEmpty) ...[
            _buildGoalItem(
              'Code Quality & System Architecture',
              'Delivered production modules adhering to high standards and zero-defect deployment.',
              'Achieved (100%)',
              const Color(0xFF16A34A),
            ),
            const Divider(height: 24),
            _buildGoalItem(
              'Backend API & Database Integration',
              'Successfully connected Flutter mobile clients with enterprise Oracle schemas.',
              'Achieved (100%)',
              const Color(0xFF16A34A),
            ),
            const Divider(height: 24),
            _buildGoalItem(
              'Team Mentorship & Collaboration',
              'Participated in code reviews and supported peer developers in module delivery.',
              'Exceeded',
              const Color(0xFF2563EB),
            ),
          ] else ...[
            for (final g in rawGoals)
              _buildGoalItem(
                (g['title'] ??
                        ((g['targetDate'] ?? '').toString().isNotEmpty
                            ? 'Target: ${g['targetDate']}'
                            : 'Objective'))
                    .toString(),
                (g['description'] ?? '').toString(),
                (g['status'] ?? 'Completed').toString(),
                const Color(0xFF16A34A),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildGoalItem(String title, String desc, String status, Color statusColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1A2744),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: statusColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                status,
                style: TextStyle(
                  color: statusColor,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          desc,
          style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280), height: 1.3),
        ),
      ],
    );
  }

  Widget _buildCompetenciesSection() {
    final rawSkills = _appraisalData?['skills'] as List<dynamic>? ?? [];
    final rawCompetencies = _appraisalData?['competencies'] as List<dynamic>? ?? [];
    final chips = <Widget>[
      for (final c in rawCompetencies)
        _buildSkillChip(
          (c['name'] ?? 'Competency').toString(),
          '${c['rating'] ?? 4.0}/5',
        ),
      for (final s in rawSkills)
        _buildSkillChip(
          (s['skill'] ?? 'Skill').toString(),
          (s['level'] ?? 'Proficient').toString(),
        ),
    ];
    if (chips.isEmpty) {
      chips.addAll([
        _buildSkillChip('Problem Solving', 'Exceeds'),
        _buildSkillChip('Technical Excellence', 'Exceeds'),
        _buildSkillChip('Communication', 'Meets Expectations'),
        _buildSkillChip('Ownership & Reliability', 'Exceeds'),
        _buildSkillChip('Adaptability', 'Meets Expectations'),
      ]);
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFDDE3EF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.workspace_premium_rounded, color: Color(0xFFF0A500), size: 20),
              SizedBox(width: 8),
              Text(
                'Core Competencies & Skills',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1A2744),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: chips,
          ),
        ],
      ),
    );
  }

  Widget _buildSkillChip(String label, String rating) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F5FB),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFDDE3EF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1A2744),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            rating,
            style: const TextStyle(
              fontSize: 11,
              color: Color(0xFF16A34A),
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
