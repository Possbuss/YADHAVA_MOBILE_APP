import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../features/auth/data/login_model.dart';

/// A session lifetime and storage boundary derived only from a successful login.
/// Company/user IDs select the partition; session identity invalidates stale work
/// even when logging in again as the very same user.
class CompanySession {
  CompanySession._(
    this.companyId,
    this.userId,
    this.employeeId,
    this.routeId,
    this.vehicleId,
  );
  final int companyId;
  final int userId;
  final int employeeId;
  final int routeId;
  final int vehicleId;
  static final Object _zoneKey = Object();
  static CompanySession? _active;
  static final uiEpoch = ValueNotifier<int>(0);

  static CompanySession? get active => _active;
  static CompanySession? get captured =>
      Zone.current[_zoneKey] as CompanySession? ?? _active;

  static CompanySession require() {
    final current = captured;
    if (current == null) throw StateError('Sign in to a company first.');
    current.check();
    return current;
  }

  bool get isCurrent => identical(_active, this);

  void check() {
    if (!isCurrent) throw StateError('The company session has changed.');
  }

  void checkCompany(int? id) {
    check();
    if (id != companyId) throw StateError('Company does not match the login.');
  }

  String get suffix => 'c${companyId}_u$userId';
  String key(String base) => '${base}_$suffix';
  String get databaseName => 'clients_$suffix.db';

  T run<T>(T Function() work) => runZoned(work, zoneValues: {_zoneKey: this});

  static void activate(LoginModel login) {
    validateLogin(login, login.companyId);
    _active = CompanySession._(
      login.companyId,
      login.userId,
      login.employeeId,
      login.routeId,
      login.vehicleId,
    );
  }

  static void deactivate() => _active = null;
  static void refreshUi() => uiEpoch.value++;

  /// The current MSAPI issues a signed JWT with nameid, but not companyId.
  /// Check subject and (when available) company claim; the server remains the
  /// authority for token signature, tenant permissions, and login acceptance.
  static void validateLogin(LoginModel login, int requestedCompany) {
    if (login.companyId <= 0 ||
        login.companyId != requestedCompany ||
        login.userId <= 0 ||
        login.loginMessage.trim().toUpperCase() != 'SUCCESS') {
      throw StateError('Login company or user did not match the selection.');
    }
    validateToken(login.tokken, login.companyId, login.userId);
  }

  static void validateToken(String token, int companyId, int userId) {
    try {
      final parts = token.split('.');
      if (parts.length != 3 || parts[2].isEmpty) throw const FormatException();
      final data = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (data is! Map) throw const FormatException();
      final subject =
          data['nameid'] ??
          data['sub'] ??
          data['http://schemas.xmlsoap.org/ws/2005/05/identity/claims/nameidentifier'];
      if (int.tryParse(subject.toString()) != userId)
        throw const FormatException();
      final company =
          data['companyId'] ?? data['CompanyId'] ?? data['company_id'];
      if (company != null && int.tryParse(company.toString()) != companyId) {
        throw const FormatException();
      }
    } catch (_) {
      throw StateError('The login token identity could not be verified.');
    }
  }
}
