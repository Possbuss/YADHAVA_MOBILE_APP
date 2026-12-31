import 'package:dio/dio.dart';

import '../../core/network/api_client.dart';
import '../data/company_session.dart';

class ApiQuery {
  final Dio _dio;
  final ApiClient _apiClient;

  final CompanySession? _scope = CompanySession.captured;
  ApiQuery() : _apiClient = ApiClient(), _dio = ApiClient().dio;

  Future<Options> authOptions({
    String? token,
    Map<String, dynamic>? extraHeaders,
    bool requiresAuth = true,
  }) async {
    final scope = requiresAuth ? (_scope ?? CompanySession.require()) : null;
    scope?.check();
    return Options(
      headers: {
        if (token != null) 'Authorization': 'Bearer $token',
        ...?extraHeaders,
      },
      extra: {
        'requiresAuth': requiresAuth,
        if (scope != null) 'companySession': scope,
      },
    );
  }

  Future<Response?> getQuery(String routeUrl, [String? token]) async {
    return _performGet(routeUrl, token: token);
  }

  Future<Response?> _performGet(
    String routeUrl, {
    String? token,
    Map<String, dynamic>? extraHeaders,
    bool requiresAuth = true,
  }) async {
    final String url = routeUrl;
    try {
      final Options options = await authOptions(
        token: token,
        extraHeaders: extraHeaders,
        requiresAuth: requiresAuth,
      );
      final Response response = await _dio.get(url, options: options);

      if (response.statusCode == 200 || response.statusCode == 201) {
        return response;
      } else {
        throw Exception(' status code ${response.statusCode}');
      }
    } on DioException catch (e) {
      throw _apiClient.mapDioException(e);
    } catch (e) {
      rethrow;
    }
  }

  Future<Response?> getWithOutQuery(String routeUrl) async {
    final String url = routeUrl;
    try {
      final Response response = await _dio.get(
        url,
        options: await authOptions(requiresAuth: false),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        return response;
      } else {
        throw Exception(' status code ${response.statusCode}');
      }
    } on DioException catch (e) {
      rethrow;
    } catch (e) {
      rethrow;
    }
  }

  Future<Response?> postQuery(
    String routeUrl,
    dynamic tokenOrData, [
    Map<String, dynamic>? maybeData,
  ]) async {
    final Map<String, dynamic> data;
    String? token;

    if (tokenOrData is Map<String, dynamic> && maybeData == null) {
      data = tokenOrData;
    } else if (tokenOrData is String && maybeData != null) {
      token = tokenOrData;
      data = maybeData;
    } else {
      throw ArgumentError(
        'postQuery expects (routeUrl, data) or (routeUrl, token, data).',
      );
    }

    return _performPost(routeUrl, data, token: token);
  }

  Future<Response?> postQueryWithTimeout(
    String routeUrl,
    String token,
    Map<String, dynamic> data, {
    required Duration receiveTimeout,
    required Duration sendTimeout,
  }) {
    return _performPost(
      routeUrl,
      data,
      token: token,
      receiveTimeout: receiveTimeout,
      sendTimeout: sendTimeout,
    );
  }

  Future<Response?> _performPost(
    String routeUrl,
    Map<String, dynamic> data, {
    String? token,
    Map<String, dynamic>? extraHeaders,
    bool requiresAuth = true,
    Duration? receiveTimeout,
    Duration? sendTimeout,
  }) async {
    final String url = routeUrl;

    try {
      final Options options = await authOptions(
        token: token,
        extraHeaders: extraHeaders,
        requiresAuth: requiresAuth,
      );

      final Response response = await _dio.post(
        url,
        data: data,
        options: options.copyWith(
          receiveTimeout: receiveTimeout,
          sendTimeout: sendTimeout,
        ),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        return response;
      } else {
        throw Exception('Status code ${response.statusCode}');
      }
    } on DioException catch (e) {
      throw _apiClient.mapDioException(e);
    } catch (e) {
      rethrow;
    }
  }

  Future<Response?> postQueryWithoutToken(
    String routeUrl,
    Map<String, dynamic> data,
  ) async {
    final String url = routeUrl;
    try {
      final Response response = await _dio.post(
        url,
        data: data,
        options: await authOptions(requiresAuth: false),
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return response;
      } else {
        throw Exception('Status code ${response.statusCode}');
      }
    } on DioException catch (e) {
      throw _apiClient.mapDioException(e);
    } catch (e) {
      rethrow;
    }
  }

  Future<Response?> updateQuery(
    String routeUrl,
    dynamic tokenOrData, [
    Map<String, dynamic>? maybeData,
  ]) async {
    final Map<String, dynamic> data;
    String? token;

    if (tokenOrData is Map<String, dynamic> && maybeData == null) {
      data = tokenOrData;
    } else if (tokenOrData is String && maybeData != null) {
      token = tokenOrData;
      data = maybeData;
    } else {
      throw ArgumentError(
        'updateQuery expects (routeUrl, data) or (routeUrl, token, data).',
      );
    }

    return _performUpdate(routeUrl, data, token: token);
  }

  Future<Response?> _performUpdate(
    String routeUrl,
    Map<String, dynamic> data, {
    String? token,
    Map<String, dynamic>? extraHeaders,
    bool requiresAuth = true,
  }) async {
    final String url = routeUrl;
    try {
      final Options options = await authOptions(
        token: token,
        extraHeaders: extraHeaders,
        requiresAuth: requiresAuth,
      );

      final Response response = await _dio.put(
        url,
        data: data,
        options: options,
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        return response;
      } else {
        throw Exception('Status code ${response.statusCode}');
      }
    } on DioException catch (e) {
      throw _apiClient.mapDioException(e);
    } catch (e) {
      rethrow;
    }
  }

  Future<Response?> deleteQuery(String routeUrl, [String? token]) async {
    return _performDelete(routeUrl, token: token);
  }

  Future<Response?> _performDelete(
    String routeUrl, {
    String? token,
    Map<String, dynamic>? data,
    Map<String, dynamic>? extraHeaders,
    bool requiresAuth = true,
  }) async {
    final String url = routeUrl;
    try {
      final Options options = await authOptions(
        token: token,
        extraHeaders: extraHeaders,
        requiresAuth: requiresAuth,
      );

      final Response response = await _dio.delete(
        url,
        data: data,
        options: options,
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        return response;
      } else {
        throw Exception('Status code ${response.statusCode}');
      }
    } on DioException catch (e) {
      throw _apiClient.mapDioException(e);
    } catch (e) {
      rethrow;
    }
  }
}
