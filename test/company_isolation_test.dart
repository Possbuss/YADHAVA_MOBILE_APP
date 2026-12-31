import 'package:Yadhava/features/customer/data/local/sales_quotation_local_data_source.dart';
import 'package:Yadhava/features/customer/data/sales_quotation_model.dart';
import 'package:Yadhava/features/auth/data/refresh_model.dart';
import 'package:Yadhava/core/data/company_bloc.dart';
import 'package:Yadhava/features/splash/domain/repository.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:Yadhava/core/data/auth_storage.dart';
import 'package:Yadhava/core/data/company_session.dart';
import 'package:Yadhava/core/network/api_client.dart';
import 'package:Yadhava/core/util/api_query.dart';
import 'package:Yadhava/core/util/local_db_helper.dart';
import 'package:Yadhava/features/auth/domain/login_repo.dart';
import 'package:Yadhava/features/customer/data/client_model.dart';
import 'package:Yadhava/features/customer/model/cash_receipt_model.dart';
import 'package:Yadhava/features/customer/presentation/pages/customer_details/model/order_model.dart';
import 'package:Yadhava/features/customer/presentation/pages/customer_details/model/product_master.dart';
import 'package:Yadhava/features/home/data/sales_summery.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' as sqlite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import 'package:path/path.dart' as path;

import 'company_test_fixture.dart';

class SyntheticAdapter implements HttpClientAdapter {
  SyntheticAdapter(this.reply);
  final Future<ResponseBody> Function(RequestOptions) reply;
  final requests = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    return reply(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonBody(Object data) => ResponseBody.fromString(
  jsonEncode(data),
  200,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

OrderModel order(int company, String uuid, double amount) =>
    OrderModel.fromJson({
      'CompanyId': company,
      'ClientId': 42,
      'ClientName': 'C$company',
      'DriverId': 7,
      'VehicleId': 4,
      'RouteId': 2,
      'PayType': 'CASH',
      'Total': amount,
      'NetTotal': amount,
      'uuid': uuid,
      'mobileAppSalesInvoiceDetails': [
        {
          'CompanyId': company,
          'ClientId': 42,
          'ProductId': 9,
          'SiNo': 1,
          'PackingId': 1,
          'Quantity': 1,
          'TotalQty': 1,
          'UnitRate': amount,
          'TotalRate': amount,
          'NetAmount': amount,
        },
      ],
    });

ProductMaster product(int company, String name) => ProductMaster.fromJson({
  'companyId': company,
  'productId': 9,
  'productName': name,
});

class StaleProbeBloc extends CompanyBloc<int, int> {
  StaleProbeBloc(this.started, this.gate) : super(0) {
    on<int>((event, emit) async {
      started.complete();
      await gate.future;
      final scope = CompanySession.require();
      emit(scope.companyId);
    });
  }
  final Completer<void> started;
  final Completer<void> gate;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  final auth = AuthStorage();
  setUpAll(() async {
    ffi.sqfliteFfiInit();
    sqlite.databaseFactory = ffi.databaseFactoryFfi;
    directory = await Directory.systemTemp.createTemp('yd_company_test_');
    await sqlite.databaseFactory.setDatabasesPath(directory.path);
    SharedPreferences.setMockInitialValues({});
  });

  test('legacy upgrade: only attributable pending UUID + lines copied; originals unchanged', () async {
    final fixture = fixtureLogin(100, 10);
    await auth.storeLogin(fixtureLogin(999, 999));
    final template = await LocalDbHelper().database;
    final defs = await template.rawQuery(
      "SELECT sql FROM sqlite_master WHERE type='table' AND name IN ('orders','order_details','product_list')",
    );
    final legacy = await sqlite.openDatabase(
      path.join(directory.path, 'clients.db'),
    );
    for (final def in defs) {
      await legacy.execute(def['sql'] as String);
    }
    for (final company in [100, 200]) {
      final id = await legacy.insert('orders', {
        'company_id': company,
        'uuid': 'legacy-$company',
        'status': 'pending',
        'invoice_id': 1,
        'client_id': 42,
        'client_name': 'Original',
        'driver_id': 7,
        'driver_name': 'Tester',
        'pay_type': 'CASH',
        'invoice_no': '',
        'invoice_date': '2026-12-31',
        'route_id': 2,
        'vehicle_id': 4,
        'vehicle_no': 'TEST',
        'invoice_type': 'SALES_INVOICE',
        'total': 22.0,
        'discount_percentage': 0.0,
        'discount_amount': 0.0,
        'net_total': 22.0,
        'transaction_year': 2026,
        'latitude': 0.0,
        'longitude': 0.0,
        'paid_amount': 0.0,
      });
      await legacy.insert('order_details', {
        'order_id': id,
        'si_no': 1,
        'product_id': 9,
        'part_number': 'P',
        'product_name': 'Legacy item',
        'packing_description': '',
        'packing_id': 1,
        'packing_name': 'Each',
        'quantity': 1,
        'foc': 0,
        'srt_qty': 0,
        'total_qty': 1,
        'unit_rate': 22.0,
        'total_rate': 22.0,
      });
    }
    await legacy.insert('product_list', product(100, 'Legacy A').toJson());
    await legacy.close();
    await auth.clearSessionData();
    SharedPreferences.setMockInitialValues({
      'USER_LOGIN_RESPONSE': jsonEncode(fixture.toJson()),
    });
    await AuthStorage.restore();
    final db = LocalDbHelper();
    final recovered = await db.getPendingOrders();
    expect(recovered.map((o) => o.uuid), ['legacy-100']);
    expect(recovered.single.mobileAppSalesInvoiceDetails.single.productId, 9);
    expect((await db.getProductMaster(100)).single.productName, 'Legacy A');
    final original = await sqlite.openReadOnlyDatabase(
      path.join(directory.path, 'clients.db'),
    );
    expect((await original.query('orders')).length, 2);
    expect((await original.query('order_details')).length, 2);
    await original.close();
    await auth.clearSessionData();
    await auth.storeLogin(fixtureLogin(200, 10));
    expect(await LocalDbHelper().getPendingOrders(), isEmpty);
    await auth.clearSessionData();
    await auth.storeLogin(fixture);
    expect(
      (await LocalDbHelper().getPendingOrders()).single.uuid,
      'legacy-100',
    );
  });

  test('SQLite company/user partitions isolate colliding IDs, cache clears and pending entries', () async {
    await auth.clearSessionData();
    final a = fixtureLogin(301, 7);
    final b = fixtureLogin(302, 7);
    await auth.storeLogin(a);
    final adb = LocalDbHelper();
    final aScope = CompanySession.require();
    await adb.insertClients([
      ClientModel(companyId: 301, id: 42, routeId: 2, name: 'Company A'),
    ]);
    await adb.refreshProductList([product(301, 'A product')]);
    await adb.insertOrder(order(301, 'pending-A', 17));
    await adb.insertReceipts([
      CashReceiptModel(
        companyId: 301,
        customerId: 42,
        customerName: 'A',
        voucherNo: 'SAME',
        voucherDate: '2026-12-31',
        payMode: 'CASH',
        voucherType: 'RECEIPT',
        paidAmount: 11,
        transactionYear: '2026',
        userId: 7,
        vehicleId: 4,
        routeId: 2,
        driverId: 7,
      ),
    ]);
    await adb.insertSalesSummary([
      SalesSummery.fromJson({'invoiceNo': 'SAME', 'netTotal': 17}),
    ]);
    await auth.clearSessionData();
    await auth.storeLogin(b);
    final bdb = LocalDbHelper();
    expect(await bdb.getPendingOrders(), isEmpty);
    expect(await bdb.getClientById(42), isNull);
    expect(await bdb.getCashReceipts(42), isEmpty);
    expect(await bdb.getSalesSummary(), isEmpty);
    expect(await bdb.shouldRefreshProductList(), isTrue);
    await bdb.insertClients([
      ClientModel(companyId: 302, id: 42, routeId: 2, name: 'Company B'),
    ]);
    await bdb.refreshProductList([product(302, 'B product')]);
    await bdb.insertOrder(order(302, 'pending-B', 29));
    await bdb.clearReceiptsPaymentsAll();
    await bdb.clearSalesSummary();
    expect((await bdb.getPendingOrders()).single.uuid, 'pending-B');
    await expectLater(adb.getPendingOrders(), throwsStateError);
    await expectLater(
      aScope.run(() async => LocalDbHelper().getPendingOrders()),
      throwsStateError,
    );
    await expectLater(
      bdb.refreshProductList([product(301, 'invalid')]),
      throwsStateError,
    );
    expect((await bdb.getProductMaster(302)).single.productName, 'B product');

    await auth.clearSessionData();
    await auth.storeLogin(a);
    final restored = LocalDbHelper();
    expect((await restored.getClientById(42))!.name, 'Company A');
    expect((await restored.getPendingOrders()).single.uuid, 'pending-A');
    expect((await restored.getCashReceipts(42)).single.paidAmount, 11);
    expect((await restored.getSalesSummary()).single.netTotal, 17);
    expect(
      (await restored.getProductMaster(301)).single.productName,
      'A product',
    );
    await restored.markOrderAsSynced(
      (await restored.getPendingOrders()).single.id,
    );
    expect(await restored.getPendingOrders(), isEmpty);
    await auth.clearSessionData();
    await auth.storeLogin(fixtureLogin(301, 8)); // same company, different user
    expect(await LocalDbHelper().getClientById(42), isNull);
    expect(await LocalDbHelper().getCashReceipts(42), isEmpty);
    await auth.clearSessionData();
    await auth.storeLogin(b);
    expect((await LocalDbHelper().getPendingOrders()).single.uuid, 'pending-B');
  });

  test(
    'login mismatch, nested company and stale HTTP reply are rejected',
    () async {
      await auth.clearSessionData();
      final a = fixtureLogin(501, 5);
      final b = fixtureLogin(502, 5);
      expect(() => CompanySession.validateLogin(a, 502), throwsStateError);
      expect(
        () => CompanySession.validateToken(syntheticToken(6), 501, 5),
        throwsStateError,
      );
      await auth.storeLogin(a);

      final gate = Completer<ResponseBody>();
      final reached = Completer<void>();
      final adapter = SyntheticAdapter((options) {
        reached.complete();
        return gate.future;
      });
      ApiClient().dio.httpClientAdapter = adapter;
      final api = ApiQuery();
      await expectLater(
        api.postQuery('synthetic', {
          'CompanyId': 501,
          'rows': [
            {'CompanyId': 502},
          ],
        }),
        throwsException,
      );
      expect(adapter.requests, isEmpty);
      final rejected = expectLater(
        api.getQuery('synthetic?companyId=501'),
        throwsException,
      );
      await reached.future;
      expect(adapter.requests.single.headers['companyId'], 501);
      expect(adapter.requests.single.headers['userId'], 5);
      await auth.clearSessionData();
      await auth.storeLogin(b);
      gate.complete(jsonBody({'companyId': 501, 'amount': 90}));
      await rejected;
      await expectLater(
        api.getQuery('synthetic?companyId=502'),
        throwsStateError,
      );
      expect(adapter.requests.length, 1);

      final mismatch = SyntheticAdapter(
        (options) async => jsonBody(a.toJson()),
      );
      ApiClient().dio.httpClientAdapter = mismatch;
      await expectLater(
        GetLoginRepo().loginRepo({'companyId': 502}),
        throwsException,
      );
      expect(CompanySession.active!.companyId, 502);
    },
  );
  test('authoritative empty directory supersedes stale companies; denial is not offline', () async {
    await auth.clearSessionData();
    SharedPreferences.setMockInitialValues({
      'GET_ALL_COMPANY_RESPONSE': jsonEncode([{'companyId': 9, 'companyName': 'Legacy disabled'}]),
    });
    final repo = GetCompanyListRepo();
    ApiClient().dio.httpClientAdapter = SyntheticAdapter((_) async => jsonBody([]));
    expect(await repo.refreshDirectory(), isEmpty);
    expect(await repo.getDirectory(), isEmpty);
    ApiClient().dio.httpClientAdapter = SyntheticAdapter((options) async =>
      throw DioException(requestOptions: options, type: DioExceptionType.connectionError));
    expect(await repo.refreshDirectory(), isEmpty);
    ApiClient().dio.httpClientAdapter = SyntheticAdapter((_) async =>
      ResponseBody.fromString('forbidden',403));
    await expectLater(repo.refreshDirectory(), throwsA(isA<DioException>()));
    expect(await repo.getDirectory(), isEmpty);
  });

  test('old refresh token and suspended bloc event cannot mutate the new session', () async {
    await auth.clearSessionData();
    final original = fixtureLogin(601, 4);
    final next = fixtureLogin(602, 4);
    // Current production JWT may omit company claim; identity still has to match.
    CompanySession.validateToken(syntheticToken(4), 601, 4);
    await auth.storeLogin(original);
    final old = CompanySession.require();
    final started = Completer<void>(), gate = Completer<void>();
    final probe = StaleProbeBloc(started, gate);
    probe.add(1);
    await started.future;
    await auth.clearSessionData();
    await auth.storeLogin(next);
    await expectLater(auth.replaceTokens(old, RefreshModel(
      accessToken: syntheticToken(4, company:601), refreshToken:'old-test-only')),
      throwsStateError);
    gate.complete();
    await probe.close();
    expect(probe.state,0);
    final active = await auth.getLogin();
    expect(active!.companyId,602);
    expect(active.tokken,next.tokken);
  });

  test('old quotation draft recovered only by matching original owner and assignment', () async {
    await auth.clearSessionData();
    final raw = jsonEncode(SalesQuotation.fromJson({
      'CompanyId':701, 'CustomerAccountId':42, 'InvoiceId':1,
      'SalesManId':7, 'BranchId':4, 'Remarks':'Legacy draft'
    }).toJson());
    SharedPreferences.setMockInitialValues({
      'legacy_company_scope': jsonEncode({'companyId':701,'userId':9,'employeeId':7,'vehicleId':4}),
      'sales_quotation_draft_701_42_1': raw,
    });
    await auth.storeLogin(fixtureLogin(701,8));
    final other = SalesQuotationLocalDataSource();
    expect(await other.getDraft(companyId:701,customerId:42,invoiceId:1), isNull);
    await auth.clearSessionData();
    await auth.storeLogin(fixtureLogin(701,9));
    final store = SalesQuotationLocalDataSource();
    expect((await store.getDraft(companyId:701,customerId:42,invoiceId:1))!.remarks,'Legacy draft');
    await store.clearDraft(companyId:701,customerId:42,invoiceId:1);
    expect(await store.getDraft(companyId:701,customerId:42,invoiceId:1),isNull);
    expect((await SharedPreferences.getInstance()).getString('sales_quotation_draft_701_42_1'),raw);
  });

}
