import '../../../core/constants/api_constants.dart';
import '../../../core/util/api_query.dart';
import '../data/vehicle_model.dart';
import '../../../core/data/company_session.dart';

class VehicleRepository {
  final ApiQuery apiQuery = ApiQuery();

  Future<List<VehicleModel>> getVehicleDetails() async {
    try {
      final companyId = CompanySession.require().companyId;

      final response = await apiQuery.getQuery(
        "${ApiConstants.getVehicle}companyId=$companyId",
      );
      final dynamic data = response?.data;
      if (data is! List) {
        throw Exception('Invalid vehicle response format.');
      }

      return data
          .whereType<Map<String, dynamic>>()
          .map(VehicleModel.fromJson)
          .toList();
    } catch (ex) {
      throw Exception('Failed to fetch vehicle list: $ex');
    }
  }
}
