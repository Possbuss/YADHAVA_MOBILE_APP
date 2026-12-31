import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:Yadhava/core/data/company_session.dart';

import '../sales_quotation_model.dart';

class SalesQuotationLocalDataSource {
  final CompanySession _scope = CompanySession.require();
  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  String _legacyKey(int companyId, int customerId, int invoiceId) =>
      'sales_quotation_draft_${companyId}_${customerId}_$invoiceId';

  String draftKey({
    required int companyId,
    required int customerId,
    required int invoiceId,
  }) {
    _scope.checkCompany(companyId);
    return _scope.key(_legacyKey(companyId, customerId, invoiceId));
  }

  bool _matches(SalesQuotation value, int company, int customer, int invoice) =>
      value.companyId == company &&
      value.customerAccountId == customer &&
      value.invoiceId == invoice &&
      value.salesManId == _scope.employeeId &&
      value.branchId == _scope.vehicleId;

  Future<void> saveDraft(SalesQuotation quotation) async {
    final prefs = await _prefs;
    final key = draftKey(companyId: quotation.companyId,
      customerId: quotation.customerAccountId, invoiceId: quotation.invoiceId);
    if (!_matches(quotation, _scope.companyId, quotation.customerAccountId,
        quotation.invoiceId)) throw StateError('Quotation assignment changed.');
    await prefs.setBool(_scope.key('legacy_checked_$key'), true);
    _scope.check();
    await prefs.setString(key, jsonEncode(quotation.toJson()));
  }

  Future<SalesQuotation?> getDraft({
    required int companyId,
    required int customerId,
    required int invoiceId,
  }) async {
    final prefs = await _prefs;
    final key = draftKey(companyId: companyId, customerId: customerId, invoiceId: invoiceId);
    final marker = _scope.key('legacy_checked_$key');
    var raw = prefs.getString(key);
    if (!prefs.containsKey(marker)) {
      if (raw == null) {
        try {
          final owner = jsonDecode(prefs.getString('legacy_company_scope') ?? '{}') as Map;
          final old = prefs.getString(_legacyKey(companyId, customerId, invoiceId));
          if (old != null && owner['companyId'] == companyId &&
              owner['userId'] == _scope.userId && owner['employeeId'] == _scope.employeeId &&
              owner['vehicleId'] == _scope.vehicleId) {
            final draft = SalesQuotation.fromJson(jsonDecode(old) as Map<String,dynamic>);
            if (_matches(draft, companyId, customerId, invoiceId)) {
              _scope.check();
              await prefs.setString(key, old);
              raw = old;
            }
          }
        } catch (_) { _scope.check(); }
      }
      _scope.check();
      await prefs.setBool(marker, true);
    }
    if (raw == null || raw.isEmpty) return null;
    try {
      final draft = SalesQuotation.fromJson(jsonDecode(raw) as Map<String,dynamic>);
      _scope.check();
      return _matches(draft, companyId, customerId, invoiceId) ? draft : null;
    } catch (_) { return null; }
  }

  Future<void> clearDraft({
    required int companyId,
    required int customerId,
    required int invoiceId,
  }) async {
    final prefs = await _prefs;
    final key = draftKey(companyId: companyId, customerId: customerId, invoiceId: invoiceId);
    await prefs.setBool(_scope.key('legacy_checked_$key'), true);
    _scope.check();
    await prefs.remove(key);
  }
}
