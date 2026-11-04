import '../../../core/constants/api_constants.dart';
import '../../../core/util/api_query.dart';
import '../../../core/util/local_db_helper.dart';
import '../data/getall_company_model.dart';
import '../data/local/company_local_data_source.dart';

class GetCompanyListRepo {
  GetCompanyListRepo({
    ApiQuery? apiQuery,
    CompanyLocalDataSource? localDataSource,
  })  : apiQuery = apiQuery ?? ApiQuery(),
        _localDataSource = localDataSource ?? CompanyLocalDataSource();

  final ApiQuery apiQuery;
  final CompanyLocalDataSource _localDataSource;

  Future<List<GetAllCompanyModel>> getCompanyListRepo() async {
    try {
      final response =
          await apiQuery.getWithOutQuery(ApiConstants.companyGetAll);
      final dynamic data = response?.data;
      if (data is! List) {
        throw Exception('Invalid company list response format.');
      }

      return data
          .whereType<Map<String, dynamic>>()
          .map(GetAllCompanyModel.fromJson)
          .toList();
    } catch (ex) {
      throw Exception('Failed to fetch company list: ${ex.toString()}');
    }
  }

  Future<void> storeCompanyDetails(List<GetAllCompanyModel> companies) =>
      _localDataSource.storeCompanyDetails(companies);

  Future<List<GetAllCompanyModel>> getStoredCompanyDetails() =>
      _localDataSource.getStoredCompanyDetails();

  /// Refreshes the logged-in company's printable bank/UPI details and saves
  /// them to both company caches used by the app.
  Future<GetAllCompanyModel?> refreshCompanyDetails(int companyId) async {
    if (companyId <= 0) return null;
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
    final current = await getStoredCompanyDetails();
    final updated = [
      ...current.where((item) => item.companyId != company.companyId),
      company,
    ];
    await storeCompanyDetails(updated);
    await LocalDbHelper().insertCompany([company]);
    return company;
  }
}
