// lib/models/leave_model.dart

class LeaveBalanceModel {
  final double casualLeave;
  final double sickLeave;
  final double privilegeLeave;

  const LeaveBalanceModel({
    this.casualLeave = 0.0,
    this.sickLeave = 0.0,
    this.privilegeLeave = 0.0,
  });

  double get totalAvailable => casualLeave + sickLeave + privilegeLeave;

  factory LeaveBalanceModel.fromJson(Map<String, dynamic> json) {
    return LeaveBalanceModel(
      casualLeave: (json['casualLeave'] as num?)?.toDouble() ?? 0.0,
      sickLeave: (json['sickLeave'] as num?)?.toDouble() ?? 0.0,
      privilegeLeave: (json['privilegeLeave'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() => {
        'casualLeave': casualLeave,
        'sickLeave': sickLeave,
        'privilegeLeave': privilegeLeave,
      };
}

class LeaveApplicationModel {
  final String leaveId;
  final String employeeId;
  final String leaveType;
  final String startDate;
  final String endDate;
  final double totalDays;
  final String reason;
  final String status;
  final String appliedOn;

  const LeaveApplicationModel({
    required this.leaveId,
    required this.employeeId,
    required this.leaveType,
    required this.startDate,
    required this.endDate,
    required this.totalDays,
    required this.reason,
    required this.status,
    required this.appliedOn,
  });

  factory LeaveApplicationModel.fromJson(Map<String, dynamic> json) {
    return LeaveApplicationModel(
      leaveId: (json['leave_id'] ?? '').toString(),
      employeeId: (json['employee_id'] ?? '').toString(),
      leaveType: (json['leave_type'] ?? 'Casual').toString(),
      startDate: (json['start_date'] ?? '').toString(),
      endDate: (json['end_date'] ?? '').toString(),
      totalDays: (json['total_days'] as num?)?.toDouble() ?? 1.0,
      reason: (json['reason'] ?? '').toString(),
      status: (json['status'] ?? 'Pending').toString(),
      appliedOn: (json['applied_on'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'leave_id': leaveId,
        'employee_id': employeeId,
        'leave_type': leaveType,
        'start_date': startDate,
        'end_date': endDate,
        'total_days': totalDays,
        'reason': reason,
        'status': status,
        'applied_on': appliedOn,
      };
}
