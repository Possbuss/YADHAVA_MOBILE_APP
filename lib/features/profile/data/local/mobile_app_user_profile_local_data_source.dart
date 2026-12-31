import 'package:Yadhava/core/data/company_session.dart';

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../mobile_app_user_profile.dart';

class MobileAppUserProfileLocalDataSource {
  final CompanySession _scope = CompanySession.require();
  String get _storageKey => _scope.key('MOBILE_APP_USER_PROFILE');

  Future<SharedPreferences> get _prefs async => SharedPreferences.getInstance();

  Future<MobileAppUserProfile?> getProfile() async {
    final SharedPreferences prefs = await _prefs;
    _scope.check();
    final String? storedValue = prefs.getString(_storageKey);
    if (storedValue == null || storedValue.isEmpty) {
      return null;
    }

    try {
      final profile = MobileAppUserProfile.fromJson(
        json.decode(storedValue) as Map<String, dynamic>,
      );
      _scope.checkCompany(profile.companyId);
      if (profile.userId != null && profile.userId != _scope.userId)
        return null;
      if (profile.employeeId != _scope.employeeId) return null;
      return profile;
    } catch (_) {
      return null;
    }
  }

  Future<void> storeProfile(MobileAppUserProfile profile) async {
    final SharedPreferences prefs = await _prefs;
    _scope.checkCompany(profile.companyId);
    if (profile.userId != null && profile.userId != _scope.userId ||
        profile.employeeId != _scope.employeeId)
      throw StateError('Profile does not match login.');
    await prefs.setString(
      _storageKey,
      json.encode(profile.copyWith(userPassword: '').toJson()),
    );
  }
}
