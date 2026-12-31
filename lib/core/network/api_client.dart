import 'package:dio/dio.dart';
import 'package:jwt_decode_full/jwt_decode_full.dart';

import '../constants/api_constants.dart';
import '../data/auth_storage.dart';
import '../data/company_session.dart';
import '../../features/auth/data/login_model.dart';
import '../../features/auth/data/refresh_model.dart';

class ApiClient {
  ApiClient._internal()
    : _authStorage = AuthStorage(),
      _refreshDio = Dio(
        BaseOptions(
          baseUrl: ApiConstants.baseUrl,
          connectTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 20),
          sendTimeout: const Duration(seconds: 20),
          headers: const {'Content-Type': 'application/json'},
        ),
      ),
      dio = Dio(
        BaseOptions(
          baseUrl: ApiConstants.baseUrl,
          connectTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 20),
          sendTimeout: const Duration(seconds: 20),
          headers: const {'Content-Type': 'application/json'},
        ),
      ) {
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          try {
            final bool requiresAuth = options.extra['requiresAuth'] != false;
            if (!requiresAuth) {
              handler.next(options);
              return;
            }

            final scope =
                options.extra['companySession'] as CompanySession? ??
                CompanySession.require();
            scope.check();
            options.extra['companySession'] = scope;
            await scope.run(() => _attachAuthHeaders(options, scope));
            scope.check();
            handler.next(options);
          } catch (error) {
            handler.reject(DioException(requestOptions: options, error: error));
          }
        },
        onResponse: (response, handler) {
          try {
            final scope =
                response.requestOptions.extra['companySession']
                    as CompanySession?;
            if (scope != null) {
              scope.check();
              checkCompanyFields(response.data, scope);
            }
            handler.next(response);
          } catch (error) {
            handler.reject(
              DioException(
                requestOptions: response.requestOptions,
                error: error,
              ),
            );
          }
        },
        onError: (error, handler) async {
          if (!_shouldRetryWithRefresh(error)) {
            handler.next(error);
            return;
          }

          try {
            final scope =
                error.requestOptions.extra['companySession'] as CompanySession?;
            if (scope == null) {
              handler.next(error);
              return;
            }
            scope.check();
            final String? token = await scope.run(
              () => getValidAccessToken(forceRefresh: true),
            );
            scope.check();
            if (token == null || token.isEmpty) {
              handler.next(error);
              return;
            }

            error.requestOptions.headers['Authorization'] = 'Bearer $token';
            error.requestOptions.extra['retriedWithFreshToken'] = true;
            final Response<dynamic> response = await dio.fetch(
              error.requestOptions,
            );
            handler.resolve(response);
          } catch (_) {
            handler.next(error);
          }
        },
      ),
    );
  }

  static final ApiClient _instance = ApiClient._internal();

  factory ApiClient() => _instance;

  final Dio dio;
  final Dio _refreshDio;
  final AuthStorage _authStorage;
  final Map<CompanySession, Future<String?>> _refreshInFlight = {};

  Future<String?> getValidAccessToken({bool forceRefresh = false}) async {
    final scope = CompanySession.require();
    final LoginModel? loginModel = await _authStorage.getLogin();
    scope.check();
    if (loginModel == null) return null;
    CompanySession.validateToken(
      loginModel.tokken,
      scope.companyId,
      scope.userId,
    );
    if (!forceRefresh && !_isExpired(loginModel.tokken))
      return loginModel.tokken;
    if (loginModel.refreshToken.isEmpty) return null;
    return _refreshAccessToken(loginModel, loginModel.refreshToken, scope);
  }

  static bool _isCompanyKey(dynamic key) =>
      key.toString().toLowerCase().replaceAll('_', '') == 'companyid';

  /// Do not trust a mismatched company in query, body, nested line or reply.
  static void checkCompanyFields(dynamic value, CompanySession scope) {
    if (value is FormData) {
      for (final field in value.fields) {
        if (_isCompanyKey(field.key))
          scope.checkCompany(int.tryParse(field.value));
      }
    } else if (value is Map) {
      for (final entry in value.entries) {
        if (_isCompanyKey(entry.key)) {
          scope.checkCompany(int.tryParse(entry.value.toString()));
        } else {
          checkCompanyFields(entry.value, scope);
        }
      }
    } else if (value is Iterable) {
      for (final entry in value) {
        checkCompanyFields(entry, scope);
      }
    }
  }

  Future<void> _attachAuthHeaders(
    RequestOptions options,
    CompanySession scope,
  ) async {
    final loginModel = await _authStorage.getLogin();
    scope.check();
    if (loginModel == null) throw StateError('Sign in first.');

    checkCompanyFields(
      options.uri.queryParametersAll.map(
        (key, values) =>
            MapEntry(key, values.length == 1 ? values.single : values),
      ),
      scope,
    );
    checkCompanyFields(options.data, scope);
    if (options.data is Map) {
      for (final entry in (options.data as Map).entries) {
        if (entry.key.toString().toLowerCase() == 'userid' &&
            int.tryParse(entry.value.toString()) != scope.userId) {
          throw StateError('Request user does not match login.');
        }
      }
    }
    checkCompanyFields(options.headers, scope);
    final token = await getValidAccessToken();
    scope.check();
    if (token == null || token.isEmpty) throw StateError('Sign in again.');
    // Use the token of the captured authenticated session, not an arbitrary
    // stale token or a caller-supplied identity header.
    options.headers.removeWhere(
      (key, value) => const [
        'authorization',
        'companyid',
        'userid',
        'routeid',
        'vehicleid',
        'employeeid',
      ].contains(key.toLowerCase()),
    );
    options.headers['Authorization'] = 'Bearer $token';
    options.headers['routeId'] = loginModel.routeId;
    options.headers['vehicleId'] = loginModel.vehicleId;
    options.headers['companyId'] = scope.companyId;
    options.headers['employeeId'] = loginModel.employeeId;
    options.headers['userId'] = scope.userId;
  }

  bool _shouldRetryWithRefresh(DioException error) {
    if (error.response?.statusCode != 401) {
      return false;
    }

    if (error.requestOptions.extra['requiresAuth'] == false) {
      return false;
    }

    if (error.requestOptions.extra['retriedWithFreshToken'] == true) {
      return false;
    }

    if (error.requestOptions.path.contains(ApiConstants.refreshToken)) {
      return false;
    }

    return true;
  }

  bool _isExpired(String token) {
    if (token.isEmpty) {
      return true;
    }

    return jwtDecode(token).isExpired ?? true;
  }

  Future<String?> _refreshAccessToken(
    LoginModel loginModel,
    String refreshToken,
    CompanySession scope,
  ) async {
    scope.check();
    final existing = _refreshInFlight[scope];
    if (existing != null) return existing;
    final refreshFuture = () async {
      final response = await _refreshDio.post(
        ApiConstants.refreshToken,
        data: {
          'userId': scope.userId,
          'userType': loginModel.userType,
          'companyId': scope.companyId,
          'refreshToken': refreshToken,
        },
      );
      scope.check();
      if (response.statusCode != 200 ||
          response.data is! Map<String, dynamic>) {
        throw StateError('Failed to refresh token.');
      }
      final refreshed = RefreshModel.fromJson(
        response.data as Map<String, dynamic>,
      );
      await _authStorage.replaceTokens(scope, refreshed);
      scope.check();
      return refreshed.accessToken;
    }();
    _refreshInFlight[scope] = refreshFuture;
    try {
      return await refreshFuture;
    } finally {
      _refreshInFlight.remove(scope);
    }
  }

  Exception mapDioException(DioException error) {
    final String? serverMessage = _serverErrorMessage(error.response?.data);
    if (serverMessage != null) {
      return Exception(serverMessage);
    }

    final Object? rawError = error.error;
    final String message =
        rawError?.toString() ?? error.message ?? 'Unknown error';

    if (message.contains('Failed host lookup')) {
      return Exception(
        'Could not resolve ${Uri.parse(ApiConstants.baseUrl).host}. '
        'Check the device internet/DNS connection and confirm plain HTTP access is allowed for this app.',
      );
    }

    if (message.contains('CLEARTEXT communication')) {
      return Exception(
        'Plain HTTP traffic is blocked on this device. '
        'Allow cleartext traffic or move the API to HTTPS.',
      );
    }

    return Exception(message);
  }

  String? _serverErrorMessage(dynamic data) {
    if (data is! Map) return null;

    final List<String> messages = <String>[];
    for (final key in const [
      'message',
      'Message',
      'title',
      'Title',
      'detail',
      'Detail',
    ]) {
      final dynamic value = data[key];
      if (value != null && value.toString().trim().isNotEmpty) {
        messages.add(value.toString().trim());
        break;
      }
    }

    final dynamic errors = data['errors'] ?? data['Errors'];
    if (errors is Map) {
      for (final entry in errors.entries) {
        final dynamic value = entry.value;
        final String text = value is Iterable
            ? value.map((item) => item.toString()).join(', ')
            : value?.toString() ?? '';
        if (text.trim().isNotEmpty) {
          messages.add('${entry.key}: ${text.trim()}');
        }
      }
    }

    return messages.isEmpty ? null : messages.join('\n');
  }
}
