import 'dart:convert';

import 'package:path/path.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'company_session.dart';

/// Never mutate clients.db. Its caches predate user isolation, so records
/// without provable origin remain in the original file for manual recovery.
/// Only attributable, pending invoice orders are copied, including their
/// immutable UUID, in one destination transaction.
class LegacyCompanyMigration {
  static const table = 'company_partition_upgrade';
  static const marker = 'legacy-orders-v1';

  static Future<void> migrate(Database target, CompanySession scope) async {
    scope.check();
    await target.execute(
      'CREATE TABLE IF NOT EXISTS $table (name TEXT PRIMARY KEY, imported INTEGER NOT NULL, archived INTEGER NOT NULL)',
    );
    if ((await target.query(
      table,
      where: 'name = ?',
      whereArgs: [marker],
    )).isNotEmpty)
      return;
    final legacyPath = join(await getDatabasesPath(), 'clients.db');
    if (!await databaseExists(legacyPath)) {
      await target.insert(table, {
        'name': marker,
        'imported': 0,
        'archived': 0,
      });
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('legacy_company_scope');
    Map? origin;
    try {
      if (raw != null) origin = jsonDecode(raw) as Map;
    } catch (_) {}
    final matches =
        origin != null &&
        origin['companyId'] == scope.companyId &&
        origin['userId'] == scope.userId &&
        scope.employeeId > 0 &&
        origin['employeeId'] == scope.employeeId;
    // A missing origin cannot be inferred from a company or driver ID alone.
    // The previous file remains intact even when all rows are unassignable.
    final source = await openReadOnlyDatabase(legacyPath);
    try {
      final ordersTable = await source.rawQuery(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='orders'",
      );
      final pending = ordersTable.isEmpty
          ? <Map<String, Object?>>[]
          : await source.query(
              'orders',
              where: "status IS NULL OR status <> 'synced'",
            );
      final orders = <Map<String, Object?>>[];
      final details = <Map<String, Object?>>[];
      if (matches) {
        for (final row in pending) {
          // In the old writer driver_id was the selected employeeId. Require
          // the persisted pre-upgrade login to agree on company, user, route,
          // vehicle and employee, not just a possibly reused document ID.
          if (row['status'] != 'pending' ||
              row['company_id'] != scope.companyId ||
              row['driver_id'] != scope.employeeId ||
              row['route_id'] != origin!['routeId'] ||
              row['vehicle_id'] != origin['vehicleId'] ||
              row['uuid'] is! String ||
              (row['uuid'] as String).isEmpty)
            continue;
          final lines = await source.query(
            'order_details',
            where: 'order_id = ?',
            whereArgs: [row['id']],
          );
          if (lines.isEmpty) continue;
          orders.add(row);
          details.addAll(lines);
        }
      }
      // Restore cache rows only when the prior authenticated owner and
      // record-level company/employee/route evidence agree. Derived summaries
      // without identity columns stay in the read-only old database.
      final caches = <String, List<Map<String, Object?>>>{};
      Future<List<Map<String, Object?>>> oldRows(
        String name,
        String where,
        List<Object?> args,
      ) async {
        final tables = await source.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
          [name],
        );
        if (tables.isEmpty) return [];
        final cols = await source.rawQuery('PRAGMA table_info($name)');
        final known = cols.map((r) => r['name']).toSet();
        // Old schema versions may omit identity columns. Fail closed for that cache.
        if (!known.contains('companyId')) return [];
        try {
          return await source.query(name, where: where, whereArgs: args);
        } catch (_) {
          return [];
        }
      }

      if (matches) {
        final company = scope.companyId, employee = scope.employeeId;
        final route = origin!['routeId'];
        caches['product_list'] = await oldRows(
          'product_list',
          'companyId = ?',
          [company],
        );
        caches['cash_receipt'] = await oldRows(
          'cash_receipt',
          'companyId = ? AND userId = ? AND driverId = ? AND routeId = ?',
          [company, scope.userId, employee, route],
        );
        caches['clients'] =
            (await oldRows(
                  'clients',
                  'companyId = ? AND salesmanId = ? AND routeId = ?',
                  [company, employee, route],
                ))
                .map(
                  (row) =>
                      Map<String, Object?>.from(row)
                        ..remove('localProfileImagePath'),
                )
                .toList();
        caches['route_history'] = await oldRows(
          'route_history',
          'companyId = ? AND salesManId = ? AND routeId = ?',
          [company, employee, route],
        );
        caches['route_history_details'] = await oldRows(
          'route_history_details',
          'companyId = ? AND salesManId = ? AND routeId = ?',
          [company, employee, route],
        );
        caches['mobile_app_sales_invoice_master'] = await oldRows(
          'mobile_app_sales_invoice_master',
          'companyId = ? AND salesManId = ? AND routeId = ?',
          [company, employee, route],
        );
        final invoiceIds = caches['mobile_app_sales_invoice_master']!
            .map((row) => row['invoiceId'])
            .toSet();
        caches['mobile_app_sales_invoice_master_dt'] = (await oldRows(
          'mobile_app_sales_invoice_master_dt',
          'companyId = ? AND salesManId = ? AND routeId = ?',
          [company, employee, route],
        )).where((row) => invoiceIds.contains(row['invoiceId'])).toList();
      }
      final cacheColumns = <String, Set<String>>{};
      for (final name in caches.keys) {
        cacheColumns[name] = (await target.rawQuery('PRAGMA table_info($name)'))
            .map((row) => row['name'] as String)
            .toSet();
      }
      final orderColumns = (await target.rawQuery('PRAGMA table_info(orders)'))
          .map((r) => r['name'] as String)
          .toSet();
      final lineColumns = (await target.rawQuery(
        'PRAGMA table_info(order_details)',
      )).map((r) => r['name'] as String).toSet();
      scope.check();
      await target.transaction((txn) async {
        if ((await txn.query(
          table,
          where: 'name = ?',
          whereArgs: [marker],
        )).isNotEmpty)
          return;
        var imported = 0;
        for (final row in orders) {
          // Preserve UUID, never replay migration as a fresh invoice.
          if ((await txn.query(
            'orders',
            where: 'uuid = ?',
            whereArgs: [row['uuid']],
          )).isNotEmpty)
            continue;
          final newId = await txn.insert('orders', {
            for (final e in row.entries)
              if (e.key != 'id' && orderColumns.contains(e.key)) e.key: e.value,
          });
          for (final line in details.where(
            (line) => line['order_id'] == row['id'],
          )) {
            await txn.insert('order_details', {
              for (final e in line.entries)
                if (e.key != 'id' &&
                    e.key != 'order_id' &&
                    lineColumns.contains(e.key))
                  e.key: e.value,
              'order_id': newId,
            });
          }
          imported++;
        }
        for (final entry in caches.entries) {
          // Never overwrite more recent scoped data already on disk.
          if ((await txn.rawQuery('SELECT COUNT(*) AS n FROM ${entry.key}'))
                  .first['n'] !=
              0)
            continue;
          for (final row in entry.value) {
            await txn.insert(entry.key, {
              for (final e in row.entries)
                if (cacheColumns[entry.key]!.contains(e.key)) e.key: e.value,
            }, conflictAlgorithm: ConflictAlgorithm.ignore);
          }
        }
        await txn.insert(table, {
          'name': marker, 'imported': imported,
          // No cross-company counts or record details are exposed in the UI.
          'archived': 1,
        });
      });
    } finally {
      await source.close();
    }
  }
}
