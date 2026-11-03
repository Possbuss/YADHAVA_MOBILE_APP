part of 'add_item_bloc.dart';

sealed class AddItemEvent extends Equatable {
  const AddItemEvent();

  @override
  List<Object> get props => [];
}

/// Refreshes the local catalogue from the server.  A normal launch honours the
/// daily cache policy; login/manual sync must always request the current list.
final class FetchProductMaster extends AddItemEvent {
  final bool forceRefresh;

  const FetchProductMaster({this.forceRefresh = false});

  @override
  List<Object> get props => [forceRefresh];
}

final class FetchItems extends AddItemEvent {}

final class SubmitAddItem extends AddItemEvent {
  final ProductMaster item;
  const SubmitAddItem({
    required this.item,
  });

  @override
  List<Object> get props => [item];
}

class RemoveItem extends AddItemEvent {
  final ProductMaster items;

  const RemoveItem(this.items);

  @override
  List<Object> get props => [items];
}

final class PostAddedItems extends AddItemEvent {
  final OrderModel order;
  // final ClientListBloc clientListBloc;
  // final HomeBloc homeBloc;
  const PostAddedItems(this.order);

  @override
  List<Object> get props => [order];
}

class FetchSalesInvoice extends AddItemEvent {
  final String invoiceNo;
  const FetchSalesInvoice(this.invoiceNo);
  @override
  List<Object> get props => [invoiceNo];
}

class GeneratePdfEvent extends AddItemEvent {
  final List<SalesInvoiceDetail> details;
  final String name;
  final dynamic date;
  final String invoiceNo;
  const GeneratePdfEvent({
    required this.details,
    required this.name,
    required this.date,
    required this.invoiceNo,
  });

  @override
  List<Object> get props => [details];
}

class UpdateItem extends AddItemEvent {
  final ProductMaster item;
  final int index;

  const UpdateItem({required this.item, required this.index});

  @override
  List<Object> get props => [item, index];
}

class RemoveAllItem extends AddItemEvent {}

class SyncInvoices extends AddItemEvent {
  /// True only when the sync action was started from the Home app bar.
  /// This lets other visible routes ignore its UI feedback.
  final bool initiatedFromHome;

  const SyncInvoices({this.initiatedFromHome = false});

  @override
  List<Object> get props => [initiatedFromHome];
}

/// Raised after a locally-created invoice reaches the server in the background.
/// Widgets listening to [SalesInvoicesSynced] can then refresh their totals.
class LocalInvoiceSynced extends AddItemEvent {}
