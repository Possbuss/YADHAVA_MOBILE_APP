import 'dart:convert';

import 'package:Yadhava/features/auth/data/login_model.dart';

String syntheticToken(int user, {int? company}) {
  final encode = (Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${encode({'alg': 'HS256'})}.${encode({'nameid': '$user', if (company != null) 'companyId': company, 'exp': DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000})}.c3ludGhldGlj';
}

LoginModel fixtureLogin(
  int company,
  int user, {
  int employee = 7,
  int route = 2,
  int vehicle = 4,
}) => LoginModel.fromJson({
  'companyId': company,
  'userId': user,
  'employeeId': employee,
  'routeId': route,
  'vehicleId': vehicle,
  'deviceId': 'TEST',
  'userName': 'Synthetic',
  'employeeName': 'Test Staff',
  'loginMessage': 'SUCCESS',
  'userType': 'EMPLOYEE',
  'tokken': syntheticToken(user, company: company),
  'refreshToken': 'TEST_ONLY',
});
