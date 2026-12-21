// lib/models/salary_model.dart

class SalaryBreakdownModel {
  final double basic;
  final double hra;
  final double allowances;
  final double deductions;
  final double netSalary;

  const SalaryBreakdownModel({
    this.basic = 0.0,
    this.hra = 0.0,
    this.allowances = 0.0,
    this.deductions = 0.0,
    this.netSalary = 0.0,
  });

  factory SalaryBreakdownModel.fromJson(Map<String, dynamic> json) {
    return SalaryBreakdownModel(
      basic: (json['basic'] as num?)?.toDouble() ?? 0.0,
      hra: (json['hra'] as num?)?.toDouble() ?? 0.0,
      allowances: (json['allowances'] as num?)?.toDouble() ?? 0.0,
      deductions: (json['deductions'] as num?)?.toDouble() ?? 0.0,
      netSalary: (json['netSalary'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() => {
        'basic': basic,
        'hra': hra,
        'allowances': allowances,
        'deductions': deductions,
        'netSalary': netSalary,
      };
}
