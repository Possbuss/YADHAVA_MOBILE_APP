import 'package:Yadhava/core/data/company_bloc.dart';
import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../domain/last_invoice_repo.dart';
import '../../pages/customer_details/model/addItem_model.dart';

part 'lastinvoice_event.dart';
part 'lastinvoice_state.dart';

class LastInvoiceBloc extends CompanyBloc<LastInvoiceEvent, LastInvoiceState> {
  final LastInvoiceRepository repo;
  int _fetchGeneration = 0;

  LastInvoiceBloc(this.repo) : super(LastInvoiceInitial()) {
    on<FetchLastInvoice>(_onFetchLastInvoice);

    on<SyncLastInvoices>(_onSyncLastInvoice);
  }

  Future<void> _onSyncLastInvoice(
      SyncLastInvoices event, Emitter<LastInvoiceState> emit) async {
    try {
      emit(LastInvoiceSyncing());
      await repo.syncLastInvoiceAll(event.partyId);
      emit(LastInvoiceSynced());
      return;
    } catch (e) {
      emit(
          LastInvoiceSyncError("Failed to Sync Last Invoice: ${e.toString()}"));
    }
  }

  Future<void> _onFetchLastInvoice(
      FetchLastInvoice event, Emitter<LastInvoiceState> emit) async {
    final generation = ++_fetchGeneration;
    emit(LastInvoiceLoading(event.partyId));
    try {
      final invoiceDet = await repo.fetchLastInvoice(event.partyId);
      if (generation != _fetchGeneration) return;
      final data = invoiceDet;
      List<ProductItem> details = [];
      final displayedItems = <String>{};
      for (var item in data) {
        final key = '${item.companyId}:${item.clientId}:'
            '${item.productId}:${item.packingId}';
        if (!displayedItems.add(key)) {
          continue;
        }
        ProductItem selectedItem = ProductItem(
          fac: 0,
          srt: 0,
          productName: item.productName ?? '',
          quantity: 0,
          sell: item.unitRate?.toString() ?? '0',
          totalRate: 0.0,
          uom: item.packingName ?? '0',
          packingDescription: item.packingDescription ?? '',
          packingId: item.packingId,
          packingName: item.packingName ?? '',
          partNumber: item.partNumber?.toString() ?? "0",
          productId: item.productId,
        );

        details.add(selectedItem);
      }

      emit(LastInvoiceLoaded(event.partyId, details));
    } catch (e) {
      if (generation != _fetchGeneration) return;
      emit(LastInvoiceError(
          event.partyId, "Failed to load invoice: ${e.toString()}"));
    }
  }
}
