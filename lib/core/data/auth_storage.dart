import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/data/login_model.dart';
import '../../features/auth/data/refresh_model.dart';
import 'company_session.dart';

class AuthStorage {
  static const String _userLoginResponseKey = 'USER_LOGIN_RESPONSE';
  static const String _tokenResponseKey = 'TOKEN_RESPONSE';
  static LoginModel? _login;
  static Future<void> _writes = Future.value();
  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  static LoginModel _copy(LoginModel login) =>
      LoginModel.fromJson(Map<String, dynamic>.from(login.toJson()));

  static Future<void> _serialize(Future<void> Function() work) {
    final task = _writes.then((_) => work());
    _writes = task.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return task;
  }

  /// Called before widgets start. Snapshot the OLD install owner once;
  /// only it is eligible for automatic migration of attributable old orders.
  static Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    LoginModel? saved;
    try {
      final raw = prefs.getString(_userLoginResponseKey);
      if (raw != null) {
        saved = LoginModel.fromJson(jsonDecode(raw) as Map<String, dynamic>);
        CompanySession.validateLogin(saved, saved.companyId);
      }
    } catch (_) {
      saved = null;
    }
    if (!prefs.containsKey('legacy_company_scope_recorded')) {
      if (saved != null) {
        await prefs.setString(
          'legacy_company_scope',
          jsonEncode({
            'companyId': saved.companyId,
            'userId': saved.userId,
            'employeeId': saved.employeeId,
            'routeId': saved.routeId,
            'vehicleId': saved.vehicleId,
          }),
        );
      }
      await prefs.setBool('legacy_company_scope_recorded', true);
    }
    if (saved != null) {
      _login = saved;
      CompanySession.activate(saved);
    } else {
      _login = null;
      CompanySession.deactivate();
    }
    // The refreshed tokens are persisted in the same login record now.
    await prefs.remove(_tokenResponseKey);
    await prefs.remove('USER_PSD');
  }

  Future<void> storeLogin(LoginModel userData) => _serialize(() async {
    CompanySession.validateLogin(userData, userData.companyId);
    final prefs = await _prefs;
    // A new login never inherits the old session's refresh token.
    await prefs.remove(_tokenResponseKey);
    final safe = _copy(userData)..userPassword = null;
    if (!await prefs.setString(
      _userLoginResponseKey,
      json.encode(safe.toJson()),
    )) {
      throw StateError('Could not persist the authenticated session.');
    }
    _login = safe;
    CompanySession.activate(safe);
  });

  Future<void> updateLoginMetadata(CompanySession scope, LoginModel updated) =>
      _serialize(() async {
        scope.checkCompany(updated.companyId);
        if (updated.userId != scope.userId) throw StateError('User changed.');
        final current = _login!;
        final safe = _copy(updated)
          ..tokken = current.tokken
          ..refreshToken = current.refreshToken
          ..userPassword = null;
        final prefs = await _prefs;
        scope.check();
        if (!await prefs.setString(
          _userLoginResponseKey,
          json.encode(safe.toJson()),
        )) {
          throw StateError('Could not save session details.');
        }
        scope.check();
        _login = safe;
      });

  Future<LoginModel?> getLogin() async {
    final scope = CompanySession.captured;
    if (scope == null) return null;
    scope.check();
    final login = _login;
    if (login == null ||
        login.companyId != scope.companyId ||
        login.userId != scope.userId) {
      return null;
    }
    return _copy(login);
  }

  Future<void> clearLogin() => clearSessionData();

  Future<void> replaceTokens(CompanySession scope, RefreshModel token) =>
      _serialize(() async {
        scope.check();
        CompanySession.validateToken(
          token.accessToken,
          scope.companyId,
          scope.userId,
        );
        if (token.refreshToken.isEmpty)
          throw StateError('Missing refresh token.');
        final updated = _copy(_login!)
          ..tokken = token.accessToken
          ..refreshToken = token.refreshToken;
        final prefs = await _prefs;
        scope.check();
        if (!await prefs.setString(
          _userLoginResponseKey,
          json.encode(updated.toJson()),
        )) {
          throw StateError('Could not persist refreshed session.');
        }
        scope.check();
        _login = updated;
      });

  Future<void> storeRefreshToken(RefreshModel tokenData) =>
      replaceTokens(CompanySession.require(), tokenData);

  Future<RefreshModel?> getRefreshToken() async => null;
  Future<void> clearRefreshToken() async {
    final prefs = await _prefs;
    await prefs.remove(_tokenResponseKey);
  }

  Future<void> storeString(String key, String value) async {
    final scope = CompanySession.require();
    final prefs = await _prefs;
    scope.check();
    await prefs.setString(scope.key(key), value);
  }

  Future<String?> getString(String key) async {
    final scope = CompanySession.require();
    final prefs = await _prefs;
    scope.check();
    return prefs.getString(scope.key(key));
  }

  Future<void> clearString(String key) async {
    final scope = CompanySession.require();
    final prefs = await _prefs;
    scope.check();
    await prefs.remove(scope.key(key));
  }

  Future<void> clearSessionData() {
    // Invalidate in-flight events immediately, before waiting for storage.
    CompanySession.deactivate();
    _login = null;
    return _serialize(() async {
      final prefs = await _prefs;
      await prefs.remove(_userLoginResponseKey);
      await prefs.remove(_tokenResponseKey);
    });
  }
}
