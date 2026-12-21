// lib/models/login_model.dart
// Data models for the Employee Login / Auth flow.

// ---------------------------------------------------------------------------
// Request
// ---------------------------------------------------------------------------

class LoginRequest {
  final String employeeId;
  final String pin;

  const LoginRequest({required this.employeeId, required this.pin});

  Map<String, dynamic> toJson() => {
        'employee_id': employeeId,
        'pin': pin,
      };
}

// ---------------------------------------------------------------------------
// Response — nested employee object
// ---------------------------------------------------------------------------

class EmployeeInfo {
  final String employeeId;
  final String name;
  final String department;
  final String designation;

  const EmployeeInfo({
    required this.employeeId,
    required this.name,
    required this.department,
    required this.designation,
  });

  factory EmployeeInfo.fromJson(Map<String, dynamic> json) {
    return EmployeeInfo(
      employeeId: (json['employee_id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      department: (json['department'] ?? '').toString(),
      designation: (json['designation'] ?? '').toString(),
    );
  }
}

class LoginResponse {
  final bool success;
  final String message;
  final EmployeeInfo? employee;
  final String? accessToken;

  const LoginResponse({
    required this.success,
    required this.message,
    this.employee,
    this.accessToken,
  });

  factory LoginResponse.fromJson(Map<String, dynamic> json) {
    return LoginResponse(
      success: json['success'] as bool? ?? false,
      message: (json['message'] ?? '').toString(),
      employee: json['employee'] != null
          ? EmployeeInfo.fromJson(
              Map<String, dynamic>.from(json['employee'] as Map))
          : null,
      accessToken: json['access_token']?.toString(),
    );
  }
}

// ---------------------------------------------------------------------------
// Session — stored locally in SharedPreferences after login
// ---------------------------------------------------------------------------

class EmployeeSession {
  final String employeeId;
  final String employeeName;
  final String department;
  final String designation;
  final String accessToken;

  const EmployeeSession({
    required this.employeeId,
    required this.employeeName,
    required this.department,
    required this.designation,
    required this.accessToken,
  });

  factory EmployeeSession.fromLoginResponse(LoginResponse resp) {
    final emp = resp.employee!;
    return EmployeeSession(
      employeeId: emp.employeeId,
      employeeName: emp.name,
      department: emp.department,
      designation: emp.designation,
      accessToken: resp.accessToken!,
    );
  }
}
