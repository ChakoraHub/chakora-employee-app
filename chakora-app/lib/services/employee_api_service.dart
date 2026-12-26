import 'package:dio/dio.dart';
import 'login_service.dart';
import '../models/leave_model.dart';

class ApiResult<T> {
  final bool isSuccess;
  final T? data;
  final String message;
  final int? statusCode;

  const ApiResult({
    required this.isSuccess,
    this.data,
    this.message = '',
    this.statusCode,
  });

  factory ApiResult.success(T data, [String message = '']) => ApiResult(
        isSuccess: true,
        data: data,
        message: message,
        statusCode: 200,
      );

  factory ApiResult.failure(String message, [int? statusCode]) => ApiResult(
        isSuccess: false,
        data: null,
        message: message,
        statusCode: statusCode,
      );
}

class EmployeeApiService {
  static final EmployeeApiService _instance = EmployeeApiService._internal();
  factory EmployeeApiService() => _instance;
  EmployeeApiService._internal();

  final LoginService _loginService = LoginService();

  // Helper to extract clean error message from DioException
  String _extractErrorMessage(DioException e) {
    if (e.response?.data is Map) {
      final map = e.response!.data as Map;
      final detail = map['detail'] ?? map['message'];
      if (detail != null && detail.toString().trim().isNotEmpty) {
        return detail.toString().trim();
      }
    }
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'Connection timed out. Please check your network.';
      case DioExceptionType.connectionError:
        return 'Cannot connect to backend server.';
      default:
        return e.message ?? 'An unexpected network error occurred.';
    }
  }

  // ---------------------------------------------------------------------------
  // Profile
  // ---------------------------------------------------------------------------

  Future<ApiResult<Map<String, dynamic>>> fetchProfileResult({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh) {
      final cached = await _loginService.getCachedProfile();
      if (cached != null && cached.isNotEmpty) {
        return ApiResult.success(cached, 'Loaded saved profile');
      }
    }

    try {
      final dio = await _loginService.buildAuthenticatedDio();
      final response = await dio.get('/api/employee/profile/me');
      if (response.statusCode == 200 && response.data is Map) {
        final profile = Map<String, dynamic>.from(response.data as Map);
        await _loginService.saveCachedProfile(profile);
        final fullName = (profile['full_name'] ?? '').toString().trim();
        if (fullName.isNotEmpty) {
          await _loginService.updateCachedEmployeeName(fullName);
        }
        return ApiResult.success(profile, 'Profile loaded');
      }
      return ApiResult.failure('Failed to load profile', response.statusCode);
    } on DioException catch (e) {
      return ApiResult.failure(_extractErrorMessage(e), e.response?.statusCode);
    } catch (e) {
      return ApiResult.failure(e.toString());
    }
  }

  Future<Map<String, dynamic>?> getProfile({bool forceRefresh = false}) async {
    final res = await fetchProfileResult(forceRefresh: forceRefresh);
    return res.isSuccess ? res.data : null;
  }

  Future<ApiResult<Map<String, dynamic>>> updateProfile(
    Map<String, dynamic> profileData,
  ) async {
    try {
      final dio = await _loginService.buildAuthenticatedDio();
      final response = await dio.post('/api/employee/profile/me', data: profileData);
      if (response.statusCode == 200 && response.data is Map) {
        final body = Map<String, dynamic>.from(response.data as Map);
        final rawProfile = body['profile'] is Map
            ? Map<String, dynamic>.from(body['profile'] as Map)
            : body;
        await _loginService.saveCachedProfile(rawProfile);
        final fullName = (rawProfile['full_name'] ?? '').toString().trim();
        if (fullName.isNotEmpty) {
          await _loginService.updateCachedEmployeeName(fullName);
        }
        return ApiResult.success(
          rawProfile,
          body['message']?.toString() ?? 'Profile updated successfully',
        );
      }
      return ApiResult.failure('Failed to update profile', response.statusCode);
    } on DioException catch (e) {
      return ApiResult.failure(_extractErrorMessage(e), e.response?.statusCode);
    } catch (e) {
      return ApiResult.failure(e.toString());
    }
  }

  // ---------------------------------------------------------------------------
  // Hierarchy
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>?> getHierarchy() async {
    try {
      final dio = await _loginService.buildAuthenticatedDio();
      final response = await dio.get('/api/employee/hierarchy/me');
      if (response.statusCode == 200 && response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  // ---------------------------------------------------------------------------
  // Timesheet
  // ---------------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> getTimesheet() async {
    try {
      final dio = await _loginService.buildAuthenticatedDio();
      final response = await dio.get('/api/employee/timesheet/me');
      if (response.statusCode == 200 && response.data is List) {
        return (response.data as List)
            .map((item) => Map<String, dynamic>.from(item as Map))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  Future<Map<String, dynamic>?> getTimesheetByDate(String date) async {
    try {
      final dio = await _loginService.buildAuthenticatedDio();
      final response = await dio.get('/api/employee/timesheet/me', queryParameters: {'date': date});
      if (response.statusCode == 200 && response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  Future<ApiResult<Map<String, dynamic>>> saveTimesheet(Map<String, dynamic> entry) async {
    try {
      final dio = await _loginService.buildAuthenticatedDio();
      // Supports both /api/employee/timesheet/save and /api/employee/timesheet/me
      final response = await dio.post('/api/employee/timesheet/save', data: entry);
      if (response.statusCode == 200) {
        final data = response.data is Map ? Map<String, dynamic>.from(response.data as Map) : <String, dynamic>{};
        return ApiResult.success(data, data['message']?.toString() ?? 'Timesheet saved successfully');
      }
      return ApiResult.failure('Failed to save timesheet', response.statusCode);
    } on DioException catch (e) {
      final msg = _extractErrorMessage(e);
      return ApiResult.failure(msg, e.response?.statusCode);
    } catch (e) {
      return ApiResult.failure(e.toString());
    }
  }

  // ---------------------------------------------------------------------------
  // Leave
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>?> getLeaveData() async {
    try {
      final dio = await _loginService.buildAuthenticatedDio();
      final response = await dio.get('/api/employee/leave/me');
      if (response.statusCode == 200 && response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  Future<LeaveBalanceModel?> getLeaveBalance() async {
    try {
      final dio = await _loginService.buildAuthenticatedDio();
      final response = await dio.get('/api/employee/leave/balance/me');
      if (response.statusCode == 200 && response.data is Map) {
        return LeaveBalanceModel.fromJson(Map<String, dynamic>.from(response.data as Map));
      }
    } catch (_) {}
    return null;
  }

  Future<ApiResult<Map<String, dynamic>>> applyLeave(Map<String, dynamic> leaveData) async {
    try {
      final dio = await _loginService.buildAuthenticatedDio();
      final response = await dio.post('/api/employee/leave/apply', data: leaveData);
      if (response.statusCode == 200) {
        final data = response.data is Map ? Map<String, dynamic>.from(response.data as Map) : <String, dynamic>{};
        return ApiResult.success(data, data['message']?.toString() ?? 'Leave application submitted successfully');
      }
      return ApiResult.failure('Failed to submit leave', response.statusCode);
    } on DioException catch (e) {
      final msg = _extractErrorMessage(e);
      return ApiResult.failure(msg, e.response?.statusCode);
    } catch (e) {
      return ApiResult.failure(e.toString());
    }
  }

  // ---------------------------------------------------------------------------
  // Salary
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>?> getSalaryData() async {
    try {
      final dio = await _loginService.buildAuthenticatedDio();
      final response = await dio.get('/api/employee/salary/me');
      if (response.statusCode == 200 && response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  // ---------------------------------------------------------------------------
  // ID Card
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>?> getIdCard() async {
    try {
      final dio = await _loginService.buildAuthenticatedDio();
      final response = await dio.get('/api/employee/id-card/me');
      if (response.statusCode == 200 && response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }

  // ---------------------------------------------------------------------------
  // Appraisal
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>?> getAppraisal() async {
    try {
      final dio = await _loginService.buildAuthenticatedDio();
      final response = await dio.get('/api/employee/appraisal/me');
      if (response.statusCode == 200 && response.data is Map) {
        return Map<String, dynamic>.from(response.data as Map);
      }
    } catch (_) {}
    return null;
  }
}
