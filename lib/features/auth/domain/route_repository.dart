import '../../../core/constants/api_constants.dart';
import '../../../core/util/api_query.dart';
import '../data/route_model.dart';
import '../../../core/data/company_session.dart';

class GetRouteRepo {
  final ApiQuery apiQuery = ApiQuery();

  Future<List<RouteModel>> getRouteRepo() async {
    try {
      final companyId = CompanySession.require().companyId;
      final response = await apiQuery.getQuery(
        "${ApiConstants.getRoute}companyId=$companyId",
      );
      final dynamic data = response?.data;
      if (data is! List) {
        throw Exception('Invalid route response format.');
      }

      return data
          .whereType<Map<String, dynamic>>()
          .map(RouteModel.fromJson)
          .toList();
    } catch (ex) {
      throw Exception('Failed to fetch company list: ${ex.toString()}');
    }
  }
}
