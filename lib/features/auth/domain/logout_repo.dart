import 'package:flutter/material.dart';

import '../../../core/data/auth_storage.dart';
import '../../../core/data/company_session.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/util/api_query.dart';
import '../data/logout_model.dart';

class Logoutrepo {
  Future<void> logout(BuildContext context) async {
    final scope = CompanySession.require();
    final auth = AuthStorage();
    final login = await auth.getLogin();
    if (login == null) return;
    // Do not delete pending rows, drafts, or caches. Offline logout also
    // invalidates the local token and permits signing into another company.
    try {
      final logout = LogoutModel(
        userId: login.userId,
        routeId: login.routeId,
        vehicleId: login.vehicleId,
        deviceId: login.deviceId,
        companyId: login.companyId,
      );
      await scope
          .run(() => ApiQuery().postQuery(ApiConstants.logout, logout.toJson()))
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // The server still controls old-session expiry. Local state is closed.
    }
    if (!scope.isCurrent) return;
    await auth.clearSessionData();
    CompanySession.refreshUi();
  }
}
