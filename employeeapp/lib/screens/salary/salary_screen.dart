import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/employee_api_service.dart';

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
  static const Color warning = Color(0xFFD97706);
  static const Color danger = Color(0xFFDC2626);
  static const Color white = Color(0xFFFFFFFF);
  static const Color gray = Color(0xFF6B7280);
  static const Color lightGray = Color(0xFFE5E7EB);
  static const Color purple1 = Color(0xFF667eea);
  static const Color purple2 = Color(0xFF764ba2);
}

// ============================================================================
// MODELS
// ============================================================================

class EmployeeInfo {
  final String employeeId;
  final String name;
  final String department;
  final String status;

  EmployeeInfo({
    required this.employeeId,
    required this.name,
    required this.department,
    required this.status,
  });
}

class SalaryBreakdown {
  final double basic;
  final double hra;
  final double allowances;
  final double deductions;
  final double? _netSalaryOverride;

  SalaryBreakdown({
    required this.basic,
    required this.hra,
    required this.allowances,
    required this.deductions,
    double? netSalary,
  }) : _netSalaryOverride = netSalary;

  double get netSalary =>
      _netSalaryOverride ?? (basic + hra + allowances - deductions);
}

class SalarySlip {
  final String slipId;
  final String month;
  final int year;
  final DateTime? generatedDate;
  final String? downloadUrl;

  SalarySlip({
    required this.slipId,
    required this.month,
    required this.year,
    this.generatedDate,
    this.downloadUrl,
  });

  bool get isAvailable => downloadUrl != null && downloadUrl!.isNotEmpty;
}

class SalaryData {
  final EmployeeInfo employeeInfo;
  final SalaryBreakdown salaryBreakdown;
  final List<SalarySlip> salarySlips;

  SalaryData({
    required this.employeeInfo,
    required this.salaryBreakdown,
    required this.salarySlips,
  });
}

// ============================================================================
// SALARY SCREEN
// ============================================================================

class SalaryScreen extends StatefulWidget {
  final String employeeId;

  const SalaryScreen({
    Key? key,
    this.employeeId = 'EMP001',
  }) : super(key: key);

  @override
  State<SalaryScreen> createState() => _SalaryScreenState();
}

class _SalaryScreenState extends State<SalaryScreen> {
  late Future<SalaryData> _salaryDataFuture;
  bool _showError = false;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _salaryDataFuture = _fetchSalaryData();
  }

  Future<SalaryData> _fetchSalaryData() async {
    try {
      final json = await EmployeeApiService().getSalaryData();
      if (json != null) {
        final empInfoMap = json['employeeInfo'] as Map<String, dynamic>? ?? {};
        final breakdownMap = json['salaryBreakdown'] as Map<String, dynamic>? ?? {};
        final slipsList = json['salarySlips'] as List<dynamic>? ?? [];

        final employeeInfo = EmployeeInfo(
          employeeId: (empInfoMap['employeeId'] ?? 'N/A').toString(),
          name: (empInfoMap['name'] ?? 'Employee').toString(),
          department: (empInfoMap['department'] ?? 'DEVELOPMENT').toString(),
          status: (empInfoMap['status'] ?? 'ACTIVE').toString(),
        );

        final salaryBreakdown = SalaryBreakdown(
          basic: (breakdownMap['basic'] as num?)?.toDouble() ?? 0.0,
          hra: (breakdownMap['hra'] as num?)?.toDouble() ?? 0.0,
          allowances: (breakdownMap['allowances'] as num?)?.toDouble() ?? 0.0,
          deductions: (breakdownMap['deductions'] as num?)?.toDouble() ?? 0.0,
          netSalary: (breakdownMap['netSalary'] as num?)?.toDouble(),
        );

        final salarySlips = slipsList.map((s) {
          final sm = Map<String, dynamic>.from(s as Map);
          return SalarySlip(
            slipId: (sm['slipId'] ?? '').toString(),
            month: (sm['month'] ?? '').toString(),
            year: int.tryParse(sm['year'].toString()) ?? 2026,
            generatedDate: sm['generatedDate'] != null ? DateTime.tryParse(sm['generatedDate'].toString()) : null,
            downloadUrl: sm['downloadUrl'] != null ? sm['downloadUrl'].toString() : null,
          );
        }).toList();

        return SalaryData(
          employeeInfo: employeeInfo,
          salaryBreakdown: salaryBreakdown,
          salarySlips: salarySlips,
        );
      }
    } catch (e) {
      // fallback
    }

    return SalaryData(
      employeeInfo: EmployeeInfo(
        employeeId: widget.employeeId,
        name: 'Employee',
        department: 'DEVELOPMENT',
        status: 'Active',
      ),
      salaryBreakdown: SalaryBreakdown(
        basic: 0.0,
        hra: 0.0,
        allowances: 0.0,
        deductions: 0.0,
      ),
      salarySlips: [],
    );
  }

  void _retryFetch() {
    setState(() {
      _salaryDataFuture = _fetchSalaryData();
    });
  }

  String _formatCurrency(double amount) {
    final format = NumberFormat.currency(
      locale: 'en_IN',
      symbol: '₹ ',
      decimalDigits: 2,
    );
    return format.format(amount);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _buildAppBar(),
      body: FutureBuilder<SalaryData>(
        future: _salaryDataFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return _buildLoadingState();
          } else if (snapshot.hasError) {
            return _buildErrorState(snapshot.error.toString());
          } else if (snapshot.hasData) {
            final salaryData = snapshot.data!;
            return _buildSalaryContent(salaryData);
          } else {
            return _buildEmptyState();
          }
        },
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
        'Employee Salary',
        style: TextStyle(
          color: AppColors.white,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
      elevation: 0,
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(AppColors.teal),
          ),
          const SizedBox(height: 16),
          const Text(
            'Loading salary details...',
            style: TextStyle(
              color: AppColors.gray,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(String error) {
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(height: 60),
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.danger.withOpacity(0.1),
              ),
              child: const Center(
                child: Icon(
                  Icons.warning_outlined,
                  size: 50,
                  color: AppColors.danger,
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Unable to Load Salary Information',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppColors.navy,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            const Text(
              'There was an error loading your salary details.',
              style: TextStyle(
                fontSize: 14,
                color: AppColors.gray,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            const Text(
              'Please try again later or contact system administrator.',
              style: TextStyle(
                fontSize: 14,
                color: AppColors.gray,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: 200,
              child: ElevatedButton(
                onPressed: _retryFetch,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.teal,
                  foregroundColor: AppColors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.refresh, size: 18),
                    SizedBox(width: 8),
                    Text('Try Again'),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(height: 60),
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.background,
              ),
              child: const Center(
                child: Icon(
                  Icons.info_outlined,
                  size: 50,
                  color: AppColors.gray,
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'No Data Available',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppColors.navy,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            const Text(
              'Salary information is not available at the moment.',
              style: TextStyle(
                fontSize: 14,
                color: AppColors.gray,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSalaryContent(SalaryData salaryData) {
    return SingleChildScrollView(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Error Alert (if applicable)
                if (_showError)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.danger.withOpacity(0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.warning_outlined,
                            color: AppColors.danger, size: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _errorMessage,
                            style: const TextStyle(
                              color: AppColors.danger,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Salary Summary Card
                _buildSalarySummaryCard(salaryData.employeeInfo),
                const SizedBox(height: 24),

                // Salary Breakdown Section
                const Text(
                  'Salary Breakdown',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 12),
                _buildSalaryBreakdownCard(salaryData.salaryBreakdown),
                const SizedBox(height: 16),
                _buildNetSalaryCard(salaryData.salaryBreakdown.netSalary),
                const SizedBox(height: 24),

                // Salary Slips Section
                const Text(
                  'Salary Slips',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 12),
                if (salaryData.salarySlips.isNotEmpty)
                  _buildSalarySlipsList(salaryData.salarySlips)
                else
                  _buildNoSlipsState(),
                const SizedBox(height: 24),

                // Back Navigation
                Center(
                  child: TextButton.icon(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back, size: 18),
                    label: const Text('Back to Employee Resources'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.teal,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSalarySummaryCard(EmployeeInfo info) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.purple1, AppColors.purple2],
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: AppColors.purple1.withOpacity(0.3),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [          Row(
            children: [
              const Icon(Icons.payments_outlined, size: 24, color: Colors.white),
              const SizedBox(width: 10),
              const Text(
                'Salary Summary',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppColors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildSummaryInfoRow('Employee ID', info.employeeId),
          const SizedBox(height: 12),
          _buildSummaryInfoRow('Name', info.name),
          const SizedBox(height: 12),
          _buildSummaryInfoRow('Department', info.department),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Status',
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.white,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.success.withOpacity(0.8),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.circle,
                      size: 7,
                      color: AppColors.white,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      info.status,
                      style: const TextStyle(
                        color: AppColors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryInfoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.white,
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13,
            color: AppColors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildSalaryBreakdownCard(SalaryBreakdown breakdown) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.gray.withOpacity(0.1),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          _buildBreakdownItem(
            'Basic Salary',
            _formatCurrency(breakdown.basic),
            isFirst: true,
          ),
          _buildBreakdownDivider(),
          _buildBreakdownItem('HRA', _formatCurrency(breakdown.hra)),
          _buildBreakdownDivider(),
          _buildBreakdownItem('Allowances', _formatCurrency(breakdown.allowances)),
          _buildBreakdownDivider(),
          _buildBreakdownItem(
            'Deductions',
            _formatCurrency(breakdown.deductions),
            isLast: true,
          ),
        ],
      ),
    );
  }

  Widget _buildBreakdownItem(
    String label,
    String amount, {
    bool isFirst = false,
    bool isLast = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(isFirst ? 12 : 0),
          topRight: Radius.circular(isFirst ? 12 : 0),
          bottomLeft: Radius.circular(isLast ? 12 : 0),
          bottomRight: Radius.circular(isLast ? 12 : 0),
        ),
        color: isLast ? AppColors.background : AppColors.white,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppColors.navy,
            ),
          ),
          Text(
            amount,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.navy,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBreakdownDivider() {
    return Divider(
   height: 1,
   thickness: 1,
   color: AppColors.border,
 );
  }

  Widget _buildNetSalaryCard(double netSalary) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.success.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.success.withOpacity(0.3)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'Net Salary',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.navy,
            ),
          ),
          Text(
            _formatCurrency(netSalary),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.success,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSalarySlipsList(List<SalarySlip> slips) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: slips.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        return _buildSalarySlipCard(slips[index]);
      },
    );
  }

  Widget _buildSalarySlipCard(SalarySlip slip) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.receipt_outlined, size: 20, color: AppColors.navy),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${slip.month} ${slip.year}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.navy,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        slip.generatedDate != null
                            ? 'Generated: ${DateFormat('dd-MM-yyyy').format(slip.generatedDate!)}'
                            : 'Generated: N/A',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.gray,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: slip.isAvailable
                ? ElevatedButton.icon(
                    onPressed: () => _downloadSalarySlip(slip),
                    icon: const Icon(Icons.download, size: 16),
                    label: const Text('Download'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.teal,
                      foregroundColor: AppColors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  )
                : OutlinedButton(
                    onPressed: null,
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: AppColors.lightGray),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    child: const Text(
                      'Not Available',
                      style: TextStyle(
                        color: AppColors.gray,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  void _downloadSalarySlip(SalarySlip slip) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Downloading ${slip.month} ${slip.year} salary slip...',
        ),
        backgroundColor: AppColors.teal,
        duration: const Duration(seconds: 2),
      ),
    );

    // In a real app, you would implement actual download logic here
    // using packages like url_launcher or dio
  }

  Widget _buildNoSlipsState() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      child: Column(
        children: [
          const Icon(
            Icons.description_outlined,
            size: 48,
            color: AppColors.gray,
          ),
          const SizedBox(height: 16),
          const Text(
            'No Salary Slips Available',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Salary slips will appear here once they are generated.',
            style: TextStyle(
              fontSize: 12,
              color: AppColors.gray,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

