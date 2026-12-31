import 'package:Yadhava/core/data/company_session.dart';

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../client_model.dart';
import '../../presentation/pages/customer_details/model/addItem_model.dart';

class InvoiceDraft {
  final ClientModel client;
  final List<ProductItem> items;
  final DateTime savedAt;

  const InvoiceDraft({
    required this.client,
    required this.items,
    required this.savedAt,
  });

  factory InvoiceDraft.fromJson(Map<String, dynamic> json) {
    final clientJson = Map<String, dynamic>.from(json['client'] as Map);
    final itemJson = (json['items'] as List? ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();

    return InvoiceDraft(
      client: ClientModel.fromJson(clientJson),
      items: itemJson.map(ProductItem.fromMap).toList(),
      savedAt:
          DateTime.tryParse(json['savedAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'client': client.toJson(),
      'items': items.map((item) => item.toMap()).toList(),
      'savedAt': savedAt.toIso8601String(),
    };
  }
}

class InvoiceDraftLocalDataSource {
  static const String _legacyKey = 'unfinished_sales_invoice_draft';
  final CompanySession _scope = CompanySession.require();
  String get _draftKey => _scope.key(_legacyKey);

  Future<SharedPreferences> get _prefs async => SharedPreferences.getInstance();

  Future<void> save({
    required ClientModel client,
    required List<ProductItem> items,
  }) async {
    _scope.checkCompany(client.companyId);
    final prefs = await _prefs;
    _scope.check();
    final draft = InvoiceDraft(
      client: client,
      items: List<ProductItem>.from(items),
      savedAt: DateTime.now(),
    );
    await prefs.setString(_draftKey, jsonEncode(draft.toJson()));
  }

  Future<InvoiceDraft?> load() async {
    final prefs = await _prefs;
    _scope.check();
    var encoded = prefs.getString(_draftKey);
    // Old drafts were shared across all companies. A single migration is
    // allowed only for the pre-upgrade authenticated owner and matching client.
    final marker = _scope.key('legacy_invoice_draft_checked');
    if (!prefs.containsKey(marker)) {
      if (encoded == null) {
        try {
          final owner = jsonDecode(
            prefs.getString('legacy_company_scope') ?? '{}',
          ) as Map;
          final raw = prefs.getString(_legacyKey);
          if (raw != null &&
              owner['companyId'] == _scope.companyId &&
              owner['userId'] == _scope.userId &&
              owner['employeeId'] == _scope.employeeId) {
            final draft = InvoiceDraft.fromJson(
              Map<String, dynamic>.from(jsonDecode(raw) as Map),
            );
            if (draft.client.companyId == _scope.companyId &&
                draft.client.routeId == owner['routeId']) {
              _scope.check();
              await prefs.setString(_draftKey, raw);
              encoded = raw;
            }
          }
        } catch (_) {}
      }
      _scope.check();
      await prefs.setBool(marker, true);
    }
    if (encoded == null || encoded.isEmpty) {
      return null;
    }

    try {
      final draft = InvoiceDraft.fromJson(
        Map<String, dynamic>.from(jsonDecode(encoded) as Map),
      );
      _scope.checkCompany(draft.client.companyId);
      return draft;
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async {
    final prefs = await _prefs;
    _scope.check();
    await prefs.setBool(_scope.key('legacy_invoice_draft_checked'), true);
    await prefs.remove(_draftKey);
  }
}
