// lib/services/login_service.dart
//
// Handles authentication against the FastAPI / Oracle backend.
// Stores the authenticated session in SharedPreferences.
// NEVER stores PIN or plain-text secrets.

import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../models/login_model.dart';

// ---------------------------------------------------------------------------
// API Base URL — change this one constant to point at your server.
// ---------------------------------------------------------------------------
//
//  AWS Production              : http://13.62.242.164:8040
//  Development (same machine)  : http://localhost:8040
//  Android emulator            : http://10.0.2.2:8040
//  Physical device / LAN       : http://192.168.x.x:8040
//
const String kApiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://13.62.242.164:8040',
);

// ---------------------------------------------------------------------------
// SharedPreferences keys
// ---------------------------------------------------------------------------

const String _kEmployeeId         = 'employee_id';
const String _kEmployeeName       = 'employee_name';
const String _kEmployeeDept       = 'employee_department';
const String _kEmployeeDesig      = 'employee_designation';
const String _kAccessToken        = 'access_token';
const String _kIsLoggedIn         = 'is_logged_in';
const String _kDeviceId           = 'employee_device_id';
const String _kLastPinEmployeeId  = 'last_pin_employee_id';

// Unified Portal Role & Student session keys
const String _kLoginType              = 'login_type'; // 'employee' | 'student'
const String _kEmployeeProfilePrefix  = 'employee_profile_cache_';
const String _kStudentLoggedIn    = 'student_logged_in';
const String _kStudentUserId      = 'student_user_id';
const String _kStudentUserName    = 'user_name';
const String _kStudentUserEmail   = 'student_user_email';
const String _kStudentUserType        = 'student_user_type';
const String _kLastStudentPinUserId   = 'last_student_pin_user_id';
const String _kLastStudentPinIdentity = 'last_student_pin_identifier';

// ---------------------------------------------------------------------------
// LoginResult — typed result returned to the UI layer
// ---------------------------------------------------------------------------

enum LoginStatus {
  success,
  invalidCredentials,  // 401
  inactive,            // 403
  notFound,            // 404
  serverError,         // 500
  networkError,
  timeout,
  unknown,
}

class LoginResult {
  final LoginStatus status;
  final String message;
  final EmployeeSession? session;

  const LoginResult({
    required this.status,
    required this.message,
    this.session,
  });

  bool get isSuccess => status == LoginStatus.success;
}

class StudentAuthResult {
  final bool success;
  final String message;
  final bool pinNotFound;
  final Map<String, dynamic> user;

  const StudentAuthResult({
    required this.success,
    required this.message,
    this.pinNotFound = false,
    this.user = const {},
  });
}

// ---------------------------------------------------------------------------
// LoginService
// ---------------------------------------------------------------------------

class LoginService {
  late final Dio _dio;

  LoginService() {
    _dio = Dio(
      BaseOptions(
        baseUrl: kApiBaseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
        headers: {'Content-Type': 'application/json'},
      ),
    );
  }

  // -------------------------------------------------------------------------
  // login — POST /api/auth/login
  // -------------------------------------------------------------------------

  Future<LoginResult> login({
    required String employeeId,
    required String pin,
  }) async {
    // Client-side validation before hitting the network
    final idTrimmed  = employeeId.trim();
    final pinTrimmed = pin.trim();

    if (idTrimmed.isEmpty) {
      return const LoginResult(
        status: LoginStatus.unknown,
        message: 'Please enter your Employee ID or Email.',
      );
    }
    if (pinTrimmed.isEmpty) {
      return const LoginResult(
        status: LoginStatus.unknown,
        message: 'Please enter your password.',
      );
    }

    try {
      final response = await _dio.post(
        '/api/auth/login',
        data: LoginRequest(employeeId: idTrimmed, pin: pinTrimmed).toJson(),
      );

      if (response.statusCode == 200 && response.data is Map) {
        final resp = LoginResponse.fromJson(
          Map<String, dynamic>.from(response.data as Map),
        );

        if (!resp.success || resp.employee == null || resp.accessToken == null) {
          return LoginResult(
            status: LoginStatus.invalidCredentials,
            message: resp.message.isNotEmpty
                ? resp.message
                : 'Invalid Employee ID/Email or password.',
          );
        }

        final session = EmployeeSession.fromLoginResponse(resp);
        await _persistSession(session);
        await saveLastPinIdentifier(session.employeeId);

        return LoginResult(
          status: LoginStatus.success,
          message: resp.message,
          session: session,
        );
      }

      return const LoginResult(
        status: LoginStatus.unknown,
        message: 'Something went wrong. Please try again.',
      );
    } on DioException catch (e) {
      return _mapDioError(e);
    } catch (_) {
      return const LoginResult(
        status: LoginStatus.unknown,
        message: 'Something went wrong. Please try again.',
      );
    }
  }

  // -------------------------------------------------------------------------
  // Secure PIN helpers & APIs
  // -------------------------------------------------------------------------

  Future<String> getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_kDeviceId);
    if (existing != null && existing.trim().isNotEmpty) {
      return existing.trim();
    }
    final platform = getPlatformLabel();
    final generated =
        'chakora-employee-$platform-${DateTime.now().millisecondsSinceEpoch}';
    await prefs.setString(_kDeviceId, generated);
    return generated;
  }

  String getPlatformLabel() {
    if (kIsWeb) return 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.windows:
        return 'windows';
      case TargetPlatform.macOS:
        return 'macos';
      case TargetPlatform.linux:
        return 'linux';
      default:
        return 'unknown';
    }
  }

  String getDeviceNameLabel() {
    if (kIsWeb) return 'Web Browser';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'Android Device';
      case TargetPlatform.iOS:
        return 'iPhone / iPad';
      case TargetPlatform.windows:
        return 'Windows Desktop';
      case TargetPlatform.macOS:
        return 'macOS';
      case TargetPlatform.linux:
        return 'Linux';
      default:
        return 'Mobile Device';
    }
  }

  Future<String?> getLastPinIdentifier() async {
    final prefs = await SharedPreferences.getInstance();
    final val = prefs.getString(_kLastPinEmployeeId);
    return (val != null && val.trim().isNotEmpty) ? val.trim() : null;
  }

  Future<void> saveLastPinIdentifier(String identifier) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLastPinEmployeeId, identifier.trim());
  }

  Future<Map<String, dynamic>> checkPinStatus({
    String identifier = '',
    required String deviceId,
  }) async {
    try {
      final response = await _dio.post(
        '/api/auth/pin/status',
        data: {
          'identifier': identifier.trim(),
          'device_id': deviceId,
        },
      );
      if (response.statusCode == 200 && response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return {'pin_exists': false};
  }

  Future<LoginResult> setupPin({
    required String deviceId,
    required String pin,
  }) async {
    try {
      final dio = await buildAuthenticatedDio();
      final response = await dio.post(
        '/api/auth/pin/setup',
        data: {
          'device_id': deviceId,
          'device_name': getDeviceNameLabel(),
          'platform': getPlatformLabel(),
          'pin': pin.trim(),
        },
      );
      if (response.statusCode == 200 && response.data is Map) {
        final data = Map<String, dynamic>.from(response.data as Map);
        if (data['success'] == true) {
          return LoginResult(
            status: LoginStatus.success,
            message: (data['message'] ?? 'Secure PIN saved.').toString(),
          );
        }
      }
      return const LoginResult(
        status: LoginStatus.unknown,
        message: 'Could not save Secure PIN.',
      );
    } on DioException catch (e) {
      return _mapDioError(e);
    } catch (_) {
      return const LoginResult(
        status: LoginStatus.unknown,
        message: 'Could not save Secure PIN.',
      );
    }
  }

  Future<LoginResult> loginWithPin({
    String identifier = '',
    required String deviceId,
    required String pin,
  }) async {
    final pinTrimmed = pin.trim();
    if (pinTrimmed.length != 6) {
      return const LoginResult(
        status: LoginStatus.unknown,
        message: 'Please enter all 6 digits.',
      );
    }

    try {
      final response = await _dio.post(
        '/api/auth/pin/login',
        data: {
          'identifier': identifier.trim(),
          'device_id': deviceId,
          'pin': pinTrimmed,
        },
      );

      if (response.statusCode == 200 && response.data is Map) {
        final resp = LoginResponse.fromJson(
          Map<String, dynamic>.from(response.data as Map),
        );
        if (!resp.success || resp.employee == null || resp.accessToken == null) {
          return LoginResult(
            status: LoginStatus.invalidCredentials,
            message: resp.message.isNotEmpty
                ? resp.message
                : 'Invalid Secure PIN.',
          );
        }
        final session = EmployeeSession.fromLoginResponse(resp);
        await _persistSession(session);
        await saveLastPinIdentifier(session.employeeId);
        return LoginResult(
          status: LoginStatus.success,
          message: resp.message,
          session: session,
        );
      }

      return const LoginResult(
        status: LoginStatus.unknown,
        message: 'Something went wrong. Please try again.',
      );
    } on DioException catch (e) {
      return _mapDioError(e);
    } catch (_) {
      return const LoginResult(
        status: LoginStatus.unknown,
        message: 'Something went wrong. Please try again.',
      );
    }
  }

  // -------------------------------------------------------------------------
  // logout — clears all session data
  // -------------------------------------------------------------------------

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    final empId = (prefs.getString(_kEmployeeId) ?? '').trim().toUpperCase();
    if (empId.isNotEmpty) {
      await prefs.remove('$_kEmployeeProfilePrefix$empId');
    }
    await prefs.remove(_kEmployeeId);
    await prefs.remove(_kEmployeeName);
    await prefs.remove(_kEmployeeDept);
    await prefs.remove(_kEmployeeDesig);
    await prefs.remove(_kAccessToken);
    await prefs.setBool(_kIsLoggedIn, false);
    if (prefs.getString(_kLoginType) == 'employee') {
      await prefs.remove(_kLoginType);
    }
  }

  Future<void> saveCachedProfile(Map<String, dynamic> profile) async {
    final prefs = await SharedPreferences.getInstance();
    final rawId = (profile['employee_id'] ?? prefs.getString(_kEmployeeId) ?? '')
        .toString()
        .trim()
        .toUpperCase();
    if (rawId.isEmpty) return;
    await prefs.setString('$_kEmployeeProfilePrefix$rawId', jsonEncode(profile));
  }

  Future<Map<String, dynamic>?> getCachedProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final empId = (prefs.getString(_kEmployeeId) ?? '').trim().toUpperCase();
    if (empId.isEmpty) return null;
    final raw = prefs.getString('$_kEmployeeProfilePrefix$empId');
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } catch (_) {}
    return null;
  }

  Future<void> updateCachedEmployeeName(String fullName) async {
    final trimmed = fullName.trim();
    if (trimmed.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kEmployeeName, trimmed);
  }

  // -------------------------------------------------------------------------
  // Student session persistence (stays logged in until Student clicks Logout)
  // -------------------------------------------------------------------------

  Future<void> setStudentSession({
    String? userId,
    required String userName,
    String? email,
    String userType = 'student',
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLoginType, 'student');
    await prefs.setBool(_kStudentLoggedIn, true);
    await prefs.setString(_kStudentUserId, userId ?? '');
    await prefs.setString(_kStudentUserName, userName);
    await prefs.setString(_kStudentUserEmail, email ?? '');
    await prefs.setString(_kStudentUserType, userType);
  }

  Future<bool> isStudentLoggedIn() async {
    final prefs = await SharedPreferences.getInstance();
    final studentFlag = prefs.getBool(_kStudentLoggedIn) ?? false;
    final name = prefs.getString(_kStudentUserName) ?? '';
    return studentFlag && name.isNotEmpty;
  }

  Future<String> getStudentName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kStudentUserName) ?? 'Student';
  }

  Future<String> getStudentEmail() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kStudentUserEmail) ?? '';
  }

  Future<void> logoutStudent() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kStudentLoggedIn, false);
    await prefs.remove(_kStudentUserId);
    await prefs.remove(_kStudentUserName);
    await prefs.remove(_kStudentUserEmail);
    await prefs.remove(_kStudentUserType);
    if (prefs.getString(_kLoginType) == 'student') {
      await prefs.remove(_kLoginType);
    }
  }

  Future<String?> getActiveRole() async {
    if (await isLoggedIn()) return 'employee';
    if (await isStudentLoggedIn()) return 'student';
    return null;
  }

  // -------------------------------------------------------------------------
  // Student Password & Secure PIN authentication (no OTP)
  // -------------------------------------------------------------------------

  Future<Map<String, String>?> getLastStudentPinInfo() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = (prefs.getString(_kLastStudentPinUserId) ?? '').trim();
    final identifier = (prefs.getString(_kLastStudentPinIdentity) ?? '').trim();
    if (userId.isEmpty) return null;
    return {'userId': userId, 'identifier': identifier};
  }

  Future<void> saveLastStudentPinInfo({
    required String userId,
    required String identifier,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLastStudentPinUserId, userId.trim());
    await prefs.setString(_kLastStudentPinIdentity, identifier.trim());
  }

  Dio _buildStudentDio(String baseUrl) {
    return Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 15),
        headers: {'Content-Type': 'application/json'},
      ),
    );
  }

  Future<StudentAuthResult> loginStudentWithPassword({
    required String identifier,
    required String password,
  }) async {
    final idTrimmed = identifier.trim();
    final pwdTrimmed = password.trim();
    if (idTrimmed.isEmpty) {
      return const StudentAuthResult(
        success: false,
        message: 'Please enter your Email or Phone.',
      );
    }
    if (pwdTrimmed.isEmpty) {
      return const StudentAuthResult(
        success: false,
        message: 'Please enter your password.',
      );
    }

    try {
      final dio = _buildStudentDio(AppConfig.studentservice);
      final response = await dio.post(
        '/api/student/login',
        data: {
          'username': idTrimmed,
          'password': pwdTrimmed,
          'login_type': 'user',
        },
      );

      if (response.statusCode == 200 && response.data is Map) {
        final data = Map<String, dynamic>.from(response.data as Map);
        if (data['success'] != true || data['user_id'] == null) {
          return StudentAuthResult(
            success: false,
            message: (data['message'] ?? data['detail'] ?? 'Invalid credentials.')
                .toString(),
          );
        }

        final email = (data['email'] ?? idTrimmed).toString();
        final displayName =
            (data['username'] ?? data['email'] ?? idTrimmed).toString();
        final userIdStr = data['user_id'].toString();
        final userType = (data['usertype'] ?? 'student').toString();

        await setStudentSession(
          userId: userIdStr,
          userName: displayName,
          email: email,
          userType: userType,
        );

        return StudentAuthResult(
          success: true,
          message: (data['message'] ?? 'Login successful').toString(),
          user: {
            'id': data['user_id'],
            'username': displayName,
            'email': email,
            'phone': (data['phone'] ?? '').toString(),
            'usertype': userType,
            'profile_pic': (data['profile_pic'] ?? '').toString(),
          },
        );
      }

      return const StudentAuthResult(
        success: false,
        message: 'Unexpected response from server.',
      );
    } on DioException catch (e) {
      return _mapStudentDioError(e, fallback: 'Unable to sign in.');
    } catch (_) {
      return const StudentAuthResult(
        success: false,
        message: 'Something went wrong. Please try again.',
      );
    }
  }

  Future<bool> checkStudentPinStatus({
    required int userId,
    required String deviceId,
  }) async {
    try {
      final dio = _buildStudentDio(AppConfig.homeservice);
      final response = await dio.get(
        '/home/pin/status',
        queryParameters: {'user_id': userId, 'device_id': deviceId},
      );
      if (response.statusCode == 200 && response.data is Map) {
        final data = Map<String, dynamic>.from(response.data as Map);
        return data['pin_exists'] == true;
      }
    } catch (_) {}
    return false;
  }

  Future<StudentAuthResult> setupStudentPin({
    required int userId,
    required String identifier,
    required String deviceId,
    required String pin,
  }) async {
    try {
      final dio = _buildStudentDio(AppConfig.homeservice);
      final response = await dio.post(
        '/home/pin/setup',
        data: {
          'user_id': userId,
          'device_id': deviceId,
          'device_name': getDeviceNameLabel(),
          'platform': getPlatformLabel(),
          'pin': pin.trim(),
        },
      );
      if (response.statusCode == 200 && response.data is Map) {
        final data = Map<String, dynamic>.from(response.data as Map);
        if (data['success'] == true) {
          await saveLastStudentPinInfo(
            userId: userId.toString(),
            identifier: identifier,
          );
          return StudentAuthResult(
            success: true,
            message: (data['message'] ?? 'Secure PIN set up successfully').toString(),
          );
        }
        return StudentAuthResult(
          success: false,
          message: (data['message'] ?? 'Could not save Secure PIN.').toString(),
        );
      }
      return const StudentAuthResult(
        success: false,
        message: 'Could not save Secure PIN.',
      );
    } on DioException catch (e) {
      return _mapStudentDioError(e, fallback: 'Could not save Secure PIN.');
    } catch (_) {
      return const StudentAuthResult(
        success: false,
        message: 'Could not save Secure PIN.',
      );
    }
  }

  Future<StudentAuthResult> loginStudentWithPin({
    required int userId,
    required String identifier,
    required String deviceId,
    required String pin,
  }) async {
    final pinTrimmed = pin.trim();
    if (pinTrimmed.length != 6) {
      return const StudentAuthResult(
        success: false,
        message: 'Please enter all 6 digits.',
      );
    }

    try {
      final dio = _buildStudentDio(AppConfig.homeservice);
      final response = await dio.post(
        '/home/pin/login',
        data: {
          'user_id': userId,
          'device_id': deviceId,
          'pin': pinTrimmed,
        },
      );
      if (response.statusCode == 200 && response.data is Map) {
        final data = Map<String, dynamic>.from(response.data as Map);
        if (data['success'] == true && data['user'] is Map) {
          final userMap = Map<String, dynamic>.from(data['user'] as Map);
          final resolvedEmail = (userMap['email'] ?? identifier).toString();
          final displayName =
              (userMap['username'] ?? userMap['email'] ?? identifier).toString();
          final resolvedId = (userMap['id'] ?? userId).toString();
          final userType = (userMap['usertype'] ?? 'student').toString();

          await saveLastStudentPinInfo(
            userId: resolvedId,
            identifier: resolvedEmail.isNotEmpty ? resolvedEmail : identifier,
          );
          await setStudentSession(
            userId: resolvedId,
            userName: displayName,
            email: resolvedEmail,
            userType: userType,
          );
          return StudentAuthResult(
            success: true,
            message: 'Login successful',
            user: userMap,
          );
        }
        return StudentAuthResult(
          success: false,
          message: (data['message'] ?? 'Invalid Secure PIN.').toString(),
        );
      }
      return const StudentAuthResult(
        success: false,
        message: 'Invalid Secure PIN.',
      );
    } on DioException catch (e) {
      return _mapStudentDioError(
        e,
        fallback: 'Invalid Secure PIN.',
        markNotFound: true,
      );
    } catch (_) {
      return const StudentAuthResult(
        success: false,
        message: 'Something went wrong. Please try again.',
      );
    }
  }

  StudentAuthResult _mapStudentDioError(
    DioException e, {
    required String fallback,
    bool markNotFound = false,
  }) {
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return const StudentAuthResult(
        success: false,
        message: 'Connection timed out. Please check your network.',
      );
    }
    if (e.type == DioExceptionType.connectionError) {
      return const StudentAuthResult(
        success: false,
        message: 'Cannot reach the server. Please try again later.',
      );
    }
    final code = e.response?.statusCode;
    final data = e.response?.data;
    String msg = '';
    if (data is Map) {
      final raw = data['message'] ?? data['detail'];
      if (raw != null) msg = raw.toString();
    }
    return StudentAuthResult(
      success: false,
      pinNotFound: markNotFound && code == 404,
      message: msg.isNotEmpty ? msg : fallback,
    );
  }

  // -------------------------------------------------------------------------
  // isLoggedIn — used by Splash to decide the start route
  // -------------------------------------------------------------------------

  Future<bool> isLoggedIn() async {
    final prefs = await SharedPreferences.getInstance();
    final loggedIn = prefs.getBool(_kIsLoggedIn) ?? false;
    final token    = prefs.getString(_kAccessToken) ?? '';
    return loggedIn && token.isNotEmpty;
  }

  // -------------------------------------------------------------------------
  // getSession — restore session from prefs (for dashboard display)
  // -------------------------------------------------------------------------

  Future<EmployeeSession?> getSession() async {
    final prefs = await SharedPreferences.getInstance();
    final id    = prefs.getString(_kEmployeeId)    ?? '';
    final name  = prefs.getString(_kEmployeeName)  ?? '';
    final dept  = prefs.getString(_kEmployeeDept)  ?? '';
    final desig = prefs.getString(_kEmployeeDesig) ?? '';
    final token = prefs.getString(_kAccessToken)   ?? '';

    if (id.isEmpty || token.isEmpty) return null;

    return EmployeeSession(
      employeeId:    id,
      employeeName:  name,
      department:    dept,
      designation:   desig,
      accessToken:   token,
    );
  }

  // -------------------------------------------------------------------------
  // buildAuthenticatedDio — for future protected API calls
  // -------------------------------------------------------------------------

  Future<Dio> buildAuthenticatedDio() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_kAccessToken) ?? '';
    return Dio(
      BaseOptions(
        baseUrl: kApiBaseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
        headers: {
          'Content-Type': 'application/json',
          if (token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Private helpers
  // -------------------------------------------------------------------------

  Future<void> _persistSession(EmployeeSession session) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kEmployeeId,    session.employeeId);
    await prefs.setString(_kEmployeeName,  session.employeeName);
    await prefs.setString(_kEmployeeDept,  session.department);
    await prefs.setString(_kEmployeeDesig, session.designation);
    await prefs.setString(_kAccessToken,   session.accessToken);
    await prefs.setBool  (_kIsLoggedIn,    true);
    await prefs.setString(_kLoginType,     'employee');
  }

  LoginResult _mapDioError(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const LoginResult(
          status: LoginStatus.timeout,
          message: 'Connection timed out. Please check your network.',
        );
      case DioExceptionType.connectionError:
        return const LoginResult(
          status: LoginStatus.networkError,
          message: 'Cannot reach the server. Please try again later.',
        );
      default:
        break;
    }

    final code = e.response?.statusCode;
    final data = e.response?.data;
    String msg = '';
    if (data is Map) {
      final rawDetail = data['detail'] ?? data['message'];
      if (rawDetail is List && rawDetail.isNotEmpty) {
        final first = rawDetail.first;
        msg = (first is Map ? (first['msg'] ?? first) : first).toString();
      } else if (rawDetail != null) {
        msg = rawDetail.toString();
      }
    }

    if (code == 401) {
      return LoginResult(
        status: LoginStatus.invalidCredentials,
        message: msg.isNotEmpty ? msg : 'Invalid Employee ID/Email or PIN.',
      );
    }
    if (code == 403) {
      return LoginResult(
        status: LoginStatus.inactive,
        message: msg.isNotEmpty ? msg : 'Your account is inactive. Contact HR.',
      );
    }
    if (code == 404) {
      return LoginResult(
        status: LoginStatus.notFound,
        message: msg.isNotEmpty ? msg : 'Employee not found.',
      );
    }
    if (code == 422) {
      return LoginResult(
        status: LoginStatus.unknown,
        message: msg.isNotEmpty ? msg : 'Please check your input and try again.',
      );
    }
    if (code != null && code >= 500) {
      return const LoginResult(
        status: LoginStatus.serverError,
        message: 'Server error. Please try again later.',
      );
    }

    return const LoginResult(
      status: LoginStatus.unknown,
      message: 'Something went wrong. Please try again.',
    );
  }
}

