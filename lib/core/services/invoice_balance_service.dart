import '../data/company_session.dart';
import '../util/local_db_helper.dart';
import '../../features/customer/data/client_model.dart';
import '../../features/customer/domain/client_repo.dart';
import '../../features/customer/model/mobile_app_sales_Invoice_all.dart';

/// Resolves the balance displayed on every version of a sales invoice.
class InvoiceBalance {
  final String label;
  final double amount;

  const InvoiceBalance({required this.label, required this.amount});
}

class InvoiceBalanceService {
  /// Uses the current server balance when available and the saved customer
  /// balance when the device is offline.
  static Future<InvoiceBalance> forInvoice(
    MobileAppSalesInvoiceMaster invoice,
  ) async {
    final scope = CompanySession.require();
    scope.checkCompany(invoice.companyId);
    final db = scope.run(() => LocalDbHelper());
    try {
      final response = await GetClientListRepo().getClientListAllRepo(
        invoice.companyId,
        invoice.routeId,
        0,
      );
      final data = response?.data;
      if (response != null &&
          (response.statusCode == 200 || response.statusCode == 201) &&
          data is List<dynamic>) {
        for (final item in data) {
          if (item is Map<String, dynamic>) {
            final client = ClientModel.fromJson(item);
            if (client.id == invoice.clientId) {
              return InvoiceBalance(
                label: 'Current Balance',
                amount: client.amount ?? 0,
              );
            }
          }
        }
      }
    } catch (_) {
      // Use the last locally saved balance if the live request is unavailable.
    }

    scope.check();
    final cachedCustomer = await db.getClientById(invoice.clientId);
    return InvoiceBalance(
      label: 'Previous Balance',
      amount: cachedCustomer?.amount ?? 0,
    );
  }
}
