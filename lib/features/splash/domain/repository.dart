import 'package:dio/dio.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/util/api_query.dart';
import '../../../core/data/company_session.dart';
import '../data/getall_company_model.dart';
import '../data/local/company_local_data_source.dart';

class GetCompanyListRepo {
  GetCompanyListRepo({
    ApiQuery? apiQuery,
    CompanyLocalDataSource? localDataSource,
  }) : apiQuery = apiQuery ?? ApiQuery(),
       _localDataSource = localDataSource ?? CompanyLocalDataSource();

  final ApiQuery apiQuery;
  final CompanyLocalDataSource _localDataSource;

  Future<List<GetAllCompanyModel>> getCompanyListRepo() async {
    try {
      final response = await apiQuery.getWithOutQuery(
        ApiConstants.companyGetAll,
      );
      final dynamic data = response?.data;
      if (data is! List) {
        throw Exception('Invalid company list response format.');
      }

      return data
          .whereType<Map<String, dynamic>>()
          .map(GetAllCompanyModel.fromJson)
          .toList();
    } on DioException {
      rethrow;
    }
  }

  Future<void> storeCompanyDetails(List<GetAllCompanyModel> companies) =>
      _localDataSource.storeCompanyDetails(companies);

  Future<List<GetAllCompanyModel>> getDirectory() =>
      _localDataSource.getDirectory();

  Future<List<GetAllCompanyModel>> refreshDirectory() async {
    try {
      final companies = await getCompanyListRepo();
      final unique = <int, GetAllCompanyModel>{
        for (final company in companies)
          if (company.companyId > 0)
            company.companyId: CompanyLocalDataSource.directoryEntry(company),
      }.values.toList();
      await storeCompanyDetails(unique);
      return unique;
    } on DioException catch (error) {
      // An explicit server response (including 403), malformed response or
      // certificate problem must never silently resurrect a cached company.
      const offline = {
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
        DioExceptionType.connectionError,
      };
      if (error.response == null && offline.contains(error.type)) {
        return getDirectory();
      }
      rethrow;
    }
  }

  Future<List<GetAllCompanyModel>> getStoredCompanyDetails() =>
      _localDataSource.getStoredCompanyDetails();

  /// Refreshes the logged-in company's printable bank/UPI details and saves
  /// them to both company caches used by the app.
  Future<GetAllCompanyModel?> refreshCompanyDetails(int companyId) async {
    final scope = CompanySession.require();
    scope.checkCompany(companyId);
    final response = await apiQuery.getQuery(
      '${ApiConstants.companyGet}CompanyId=$companyId',
    );
    dynamic data = response?.data;
    if (data is Map && data['data'] is Map) data = data['data'];
    if (data is List) data = data.isEmpty ? null : data.first;
    if (data is! Map) throw Exception('Invalid GetCompany response format.');

    final company = GetAllCompanyModel.fromJson(
      Map<String, dynamic>.from(data),
    );
    scope.checkCompany(company.companyId);
    await _localDataSource.storeAuthenticatedCompany(company, scope);
    scope.check();
    return company;
  }
}
