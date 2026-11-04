import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../../../../core/constants/color.dart';
import '../../../../auth/data/login_model.dart';
import '../../../../auth/domain/login_repo.dart';
import '../../../data/client_model.dart';
import '../../bloc/inovice_bloc/invoice_bloc.dart';
import '../customer_details/bloc/add_item_bloc.dart';
//import '../../widgets/invoice/build_appbar.dart';
import '../../widgets/invoice/build_invoicelist.dart';
import '../../widgets/invoice/build_screen.dart';
// import '../cash_recept/cash_recept.dart';
// import '../customer_details/bloc/add_item_bloc.dart';
// import '../customer_details/detail_page.dart';
// import '../new_invoice/invoice_list.dart';

class InvoicePage extends StatefulWidget {
  final int? partyId;
  final ClientModel client;

  const InvoicePage({
    super.key,
    this.partyId,
    required this.client,
  });

  @override
  State<InvoicePage> createState() => _InvoicePageState();
}

class _InvoicePageState extends State<InvoicePage> {
  final GlobalKey<RefreshIndicatorState> refreshIndicatorKey =
      GlobalKey<RefreshIndicatorState>();
  final TextEditingController _searchController = TextEditingController();
  bool isExpanded = false;
  late String fromDate;
  late String endDate;
  int vehicleId = 0;
  int companyId = 0;
  bool isDataFetched = false;
  String invoiceid = "";
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    fromDate = _getFromDate(5);
    endDate = _getEndDate();

    _fetchData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _fetchData(); // Reload invoices every time dependencies change
  }

  Future<void> _fetchData() async {
    final GetLoginRepo userRepo = GetLoginRepo();
    LoginModel? responseModel = await userRepo.getUserLoginResponse();

    if (responseModel != null) {
      setState(() {
        vehicleId = responseModel.vehicleId;
        companyId = responseModel.companyId;
        isDataFetched = true;
      });

      _fetchInvoices();
    } else {
      print("❌ Failed to fetch user data.");
    }
  }

  void _fetchInvoices() async {
    GetLoginRepo loginRepo = GetLoginRepo();
    LoginModel? loginModel = await loginRepo.getUserLoginResponse();
    if (loginModel == null) {
      throw Exception("User login response is null");
    }

    context.read<InvoiceBloc>().add(FetchInvoiceEvent(
        vehicleId: loginModel.vehicleId,
        salesmanId: loginModel.driverId,
        companyId: loginModel.companyId,
        clientId: widget.client.id ?? 0,
        routeId: loginModel.routeId));
  }

  @override
  Widget build(BuildContext context) {
    if (!isDataFetched) return buildLoadingScreen(context);

    final String customerName =
        widget.client.contactPersonName?.trim().isNotEmpty == true
            ? widget.client.contactPersonName!.trim()
            : (widget.client.name?.trim().isNotEmpty == true
                ? widget.client.name!.trim()
                : 'Customer Invoices');

    return MultiBlocListener(
      listeners: [
        BlocListener<InvoiceBloc, InvoiceState>(
          listener: (context, state) {
            if (state is InvoiceLoaded) {
              refreshIndicatorKey.currentState?.show();
            }
          },
        ),
        BlocListener<AddItemBloc, AddItemState>(
          listener: (context, state) {
            if (state is SalesInvoicesSynced && !state.initiatedFromHome) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Invoices synced successfully'),
                  backgroundColor: Colors.green,
                ),
              );
              _fetchInvoices();
            } else if (state is SalesInvoicesSyncError &&
                !state.initiatedFromHome) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(state.error),
                  backgroundColor: Colors.red,
                ),
              );
            }
          },
        ),
      ],
      child: Scaffold(
        backgroundColor: Colour.pBackgroundBlack,
        appBar: AppBar(
          centerTitle: true,
          backgroundColor: Colour.pDeepLightBlue,
          elevation: 0,
          toolbarHeight: 76,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(
              bottom: Radius.circular(12),
            ),
          ),
          title: const Text(
            "Invoices",
            style: TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          leading: GestureDetector(
            // InvoicePage is opened from the active Create Invoice draft.
            // Pop back to that same route so its items remain in memory.
            // Creating a new HomePage here incorrectly triggered the global
            // "Resume unfinished invoice" check.
            onTap: () => Navigator.of(context).pop(),
            child: const Icon(Icons.arrow_back_ios, color: Colors.white70),
          ),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Expanded(
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colour.pDeepLightBlue.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color:
                                  Colour.pDeepLightBlue.withValues(alpha: 0.18),
                              blurRadius: 14,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Text(
                          customerName.toUpperCase(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  BlocBuilder<AddItemBloc, AddItemState>(
                    builder: (context, syncState) {
                      final bool isSyncing = syncState is SyncingSalesInvoices;
                      return Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: isSyncing
                              ? null
                              : () {
                                  context.read<AddItemBloc>().add(
                                        SyncInvoices(),
                                      );
                                },
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            decoration: BoxDecoration(
                              color: Colour.pDeepLightBlue.withValues(
                                alpha: isSyncing ? 0.16 : 0.24,
                              ),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: Colour.pDeepLightBlue.withValues(
                                  alpha: 0.45,
                                ),
                              ),
                            ),
                            child: isSyncing
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        Colors.white,
                                      ),
                                    ),
                                  )
                                : const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.sync,
                                        color: Colors.white,
                                        size: 18,
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        'Sync',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _searchController,
                onChanged: (value) {
                  setState(() => _searchQuery = value.trim().toLowerCase());
                },
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Search invoice, customer, vehicle or salesman',
                  hintStyle: const TextStyle(color: Colors.white54),
                  prefixIcon: const Icon(Icons.search, color: Colors.white70),
                  suffixIcon: _searchQuery.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear, color: Colors.white70),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        ),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.07),
                  contentPadding: const EdgeInsets.symmetric(vertical: 2),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(
                      color: Colors.white.withValues(alpha: 0.16),
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Colour.pDeepLightBlue),
                  ),
                ),
              ),
            ),
            Expanded(
              child: BlocBuilder<InvoiceBloc, InvoiceState>(
                builder: (context, state) {
                  if (state is InvoiceLoading) return _buildLoadingIndicator();
                  if (state is InvoiceLoaded) {
                    final filteredInvoices = state.invoices.where((invoice) {
                      if (_searchQuery.isEmpty) return true;
                      return [
                        invoice.invoiceNo,
                        invoice.clientName,
                        invoice.branchName,
                        invoice.salesManName,
                        invoice.netTotal.toStringAsFixed(2),
                      ].any((value) =>
                          value.toLowerCase().contains(_searchQuery));
                    }).toList();
                    return buildInvoiceList(
                        invoices: filteredInvoices,
                        refreshIndicatorKey: refreshIndicatorKey,
                        onRefresh: _fetchInvoices,
                        context: context,
                        fromDate: fromDate,
                        endDate: endDate,
                        partyId: widget.partyId ?? 0,
                        vehicleId: vehicleId,
                        companyId: companyId);
                  }
                  if (state is InvoiceError) {
                    Future.delayed(const Duration(seconds: 2), () {
                      if (!mounted) return;
                      Navigator.of(context).pop();
                    });
                    return _buildErrorMessage("Something Went Wrong");
                  }
                  return const SizedBox.shrink();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingIndicator() =>
      const Center(child: CircularProgressIndicator());

  Widget _buildErrorMessage(String message) {
    return Center(
      child: Text(
        "Error: $message",
        style: const TextStyle(color: Colors.red, fontSize: 16),
      ),
    );
  }

  String _getEndDate() {
    return DateFormat('yyyy-MM-dd').format(DateTime.now());
  }

  String _getFromDate(int daysAgo) {
    return DateFormat('yyyy-MM-dd')
        .format(DateTime.now().subtract(Duration(days: daysAgo)));
  }
}
