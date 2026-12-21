// lib/models/timesheet_model.dart

class TimesheetRecord {
  final String date;
  final String? loginTime;
  final String? logoutTime;
  final String notes;

  const TimesheetRecord({
    required this.date,
    this.loginTime,
    this.logoutTime,
    this.notes = '',
  });

  factory TimesheetRecord.fromJson(Map<String, dynamic> json) {
    return TimesheetRecord(
      date: (json['date'] ?? json['work_date'] ?? '').toString(),
      loginTime: json['login_time']?.toString(),
      logoutTime: json['logout_time']?.toString(),
      notes: (json['notes'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'work_date': date,
        'login_time': loginTime ?? '',
        'logout_time': logoutTime ?? '',
        'notes': notes,
      };
}
