import 'dart:convert';
import 'dart:typed_data';

import 'package:Yadhava/core/data/company_session.dart';
import 'package:Yadhava/core/network/api_client.dart';
import 'package:Yadhava/features/auth/domain/login_repo.dart';
import 'package:Yadhava/features/auth/presentation/bloc/login_bloc/login_bloc.dart';
import 'package:Yadhava/features/auth/presentation/pages/login_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DirectoryAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancelFuture,
  ) async {
    expect(options.path, 'Company/GetMobileAppCompanies');
    return ResponseBody.fromString(
      jsonEncode([
        {'companyId': 11, 'companyName': 'Updated Company A'},
        {'companyId': 22, 'companyName': 'New Company B'},
      ]),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  testWidgets(
    'Login selector refreshes the company list even with old cached names',
    (tester) async {
      CompanySession.deactivate();
      SharedPreferences.setMockInitialValues({
        'GET_ALL_COMPANY_RESPONSE': jsonEncode([
          {'companyId': 11, 'companyName': 'Old Cached Company'},
        ]),
      });
      ApiClient().dio.httpClientAdapter = DirectoryAdapter();
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider(
            create: (_) => LoginBloc(GetLoginRepo()),
            child: const LoginScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      expect(find.text('Updated Company A'), findsOneWidget);
      expect(find.text('New Company B'), findsOneWidget);
      expect(find.text('Old Cached Company'), findsNothing);
      await tester.tap(find.text('New Company B'));
      await tester.pumpAndSettle();
      expect(find.text('New Company B'), findsOneWidget);
    },
  );
}
