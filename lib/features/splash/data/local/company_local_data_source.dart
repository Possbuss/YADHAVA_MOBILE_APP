import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/data/company_session.dart';
import '../getall_company_model.dart';

class CompanyLocalDataSource {
  static const String _directoryKey = 'PUBLIC_COMPANY_DIRECTORY_v2';
  static const String _legacyKey = 'GET_ALL_COMPANY_RESPONSE';

  static GetAllCompanyModel directoryEntry(GetAllCompanyModel company) =>
      GetAllCompanyModel.fromJson({
        'companyId': company.companyId,
        'companyName': company.companyName,
        'companyCode': company.companyCode,
        'isActive': company.isActive,
      });

  Future<void> storeCompanyDetails(List<GetAllCompanyModel> companies) async {
    final prefs = await SharedPreferences.getInstance();
    final safe = companies
        .where((c) => c.companyId > 0)
        .map(directoryEntry)
        .map((c) => c.toJson())
        .toList();
    await prefs.setString(_directoryKey, jsonEncode(safe));
  }

  Future<List<GetAllCompanyModel>> getDirectory() async {
    final prefs = await SharedPreferences.getInstance();
    // Read the old cache only as directory labels. Never use old bank details,
    // logo or credentials from a previous unknown user.
    final raw = prefs.getString(_directoryKey) ?? prefs.getString(_legacyKey);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .whereType<Map>()
          .map(
            (m) => directoryEntry(
              GetAllCompanyModel.fromJson(Map<String, dynamic>.from(m)),
            ),
          )
          .where((c) => c.companyId > 0)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> storeAuthenticatedCompany(
    GetAllCompanyModel company,
    CompanySession scope,
  ) async {
    scope.checkCompany(company.companyId);
    final prefs = await SharedPreferences.getInstance();
    scope.check();
    await prefs.setString(
      scope.key('AUTH_COMPANY_DETAILS'),
      jsonEncode(company.toJson()),
    );
  }

  Future<List<GetAllCompanyModel>> getStoredCompanyDetails() async {
    final scope = CompanySession.captured;
    if (scope == null) return getDirectory();
    scope.check();
    final prefs = await SharedPreferences.getInstance();
    scope.check();
    final raw = prefs.getString(scope.key('AUTH_COMPANY_DETAILS'));
    if (raw != null) {
      try {
        final company = GetAllCompanyModel.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        if (company.companyId == scope.companyId) return [company];
      } catch (_) {}
    }
    final directory = await getDirectory();
    scope.check();
    return directory
        .where((company) => company.companyId == scope.companyId)
        .toList();
  }
}
