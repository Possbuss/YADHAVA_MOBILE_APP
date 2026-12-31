import 'package:Yadhava/core/data/company_session.dart';
import 'package:dio/dio.dart';

import '../../../core/data/auth_storage.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/util/api_query.dart';
import '../data/login_model.dart';

class GetLoginRepo {
  GetLoginRepo();
  final CompanySession? _scope = CompanySession.captured;

  final ApiQuery apiQuery = ApiQuery();
  final AuthStorage _authStorage = AuthStorage();

  Future<LoginModel> loginRepo(Map<String, dynamic> data) async {
    try {
      final Response? response = await apiQuery.postQueryWithoutToken(
        ApiConstants.login,
        data,
      );
      if (response == null || response.statusCode != 200) {
        throw Exception('Unexpected login response.');
      }

      final dynamic rawData = response.data;
      final dynamic loginData = rawData is List && rawData.isNotEmpty
          ? rawData.first
          : rawData;
      if (loginData is! Map) {
        throw Exception('Invalid login response format.');
      }

      final login = LoginModel.fromJson(Map<String, dynamic>.from(loginData));
      if (login.loginMessage.trim().toUpperCase() == 'SUCCESS') {
        CompanySession.validateLogin(login, data['companyId'] as int);
      }
      return login;
    } catch (ex) {
      throw Exception('Login failed: $ex');
    }
  }

  /// login

  Future<void> storeUserLoginResponse(LoginModel userData) => _scope == null
      ? _authStorage.storeLogin(userData)
      : _authStorage.updateLoginMetadata(_scope!, userData);

  Future<LoginModel?> getUserLoginResponse() async {
    _scope?.check();
    return _authStorage.getLogin();
  }

  Future<void> clearUserLoginResponse() async {
    await _authStorage.clearLogin();
  }

  /// psd

  Future<void> storeStringValue(String key, String value) =>
      _authStorage.storeString(key, value);

  Future<String?> getStringValue(String key) => _authStorage.getString(key);

  Future<void> clearStringValue(String key) => _authStorage.clearString(key);
}
