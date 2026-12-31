import 'package:Yadhava/core/data/company_session.dart';
import 'dart:io';
import 'dart:math' as math;

import 'package:Yadhava/core/constants/color.dart';
import 'package:Yadhava/core/services/invoice_balance_service.dart';
import 'package:Yadhava/core/util/format_rupees.dart';
import 'package:Yadhava/features/auth/data/login_model.dart';
import 'package:Yadhava/features/auth/domain/login_repo.dart';
import 'package:Yadhava/features/customer/model/mobile_app_sales_Invoice_all.dart';
import 'package:Yadhava/features/customer/presentation/bloc/update_invoice/update_invoice_state.dart';
import 'package:Yadhava/features/customer/presentation/pages/Invoice_pages/widgets/CustomAlert.dart';
import 'package:Yadhava/features/customer/presentation/pages/Invoice_pages/widgets/discount_field.dart';
import 'package:Yadhava/features/customer/presentation/pages/customer_details/model/product_master.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../splash/data/getall_company_model.dart';
import '../../../../splash/domain/repository.dart';
import '../../bloc/update_invoice/update_invoice_bloc.dart';
import '../../bloc/update_invoice/update_invoice_event.dart';
import '../customer_details/bloc/add_item_bloc.dart';
import '../customer_details/widget/custom_dropdown.dart';
import '../customer_details/widget/custom_feild.dart';

import 'package:pdf/widgets.dart' as pw;

class InvoiceDetailsPage extends StatefulWidget {
  final MobileAppSalesInvoiceMaster invoiceModel;
  final String fromDate;
  final String endDate;
  final int partyId;
  final int vehicleId;
  final int companyId;

  const InvoiceDetailsPage({
    super.key,
    required this.invoiceModel,
    required this.fromDate,
    required this.endDate,
    required this.partyId,
    required this.vehicleId,
    required this.companyId,
  });

  @override
  _InvoiceDetailsPageState createState() => _InvoiceDetailsPageState();
}

class _InvoiceDetailsPageState extends State<InvoiceDetailsPage> {
  final CompanySession _companyScope = CompanySession.require();
  TextEditingController discountAmount = TextEditingController(text: '0');
  TextEditingController discountPercentage = TextEditingController();
  TextEditingController paidAmount = TextEditingController();
  final TextEditingController textController = TextEditingController();
  late String selectedOption; // = "Cash";
  final _formKey = GlobalKey<FormState>();
  final _formKeyAlert = GlobalKey<FormState>();

  final TextEditingController qtyController = TextEditingController(text: '1');
  final TextEditingController focController = TextEditingController(text: '0');
  final TextEditingController srtController = TextEditingController(text: '0');
  final TextEditingController unitRateController = TextEditingController(
    text: '0',
  );
  final TextEditingController sellingController = TextEditingController();
  final TextEditingController totalController = TextEditingController();
  final TextEditingController gstPercentageController = TextEditingController(
    text: '0',
  );

  String? selectedItem;
  String? selectedUOM;
  String? uomInitialValue;

  List<String> uomItems = [];
  List<GetAllCompanyModel> companyList = [];
  late ProductMaster selectedItemData;

  late String endDate;
  late String fromDate;

  late List<MobileAppSalesInvoiceMasterDt> details;
  late String invoiceType;
  double grossTotal = 0.0;
  double totalTaxableAmount = 0.0;
  double totalSgstAmount = 0.0;
  double totalCgstAmount = 0.0;
  double totalIgstAmount = 0.0;
  double totalCessAmount = 0.0;
  double roundOf = 0.0;
  double totalNet = 0.0;
  bool credit = true;
  final bool _isUpdatingDiscount = false;
  int vehicleId = 0;
  int companyId = 0;
  bool _loadingDialogShown = false;

  bool get isTaxInvoice => invoiceType == 'TAX_INVOICE';

  double _round4(double value) =>
      value.isFinite ? double.parse(value.toStringAsFixed(4)) : 0.0;

  double _computeRoundOf(double amount) {
    return _round4(amount.roundToDouble() - amount);
  }

  @override
  void initState() {
    fromDate = _getFromDate(15);
    endDate = _getEndDate();

    credit = widget.invoiceModel.payType == 'CREDIT'
        ? credit = false
        : credit = true;
    getAllCompany();
    _getLoginResponse();

    discountAmount.addListener(() {
      String text = discountAmount.text.trim();

      if (text.isEmpty) {
        discountAmount.text = '0';
      }
    });

    super.initState();
    paidAmount.text = widget.invoiceModel.paidAmount.toString().isNotEmpty
        ? widget.invoiceModel.paidAmount.toString()
        : '0';
    context.read<AddItemBloc>().add(FetchItems());
    srtController.text = '0';
    discountAmount.text = widget.invoiceModel.totalDiscountVal.toString();
    details = List.from(widget.invoiceModel.details);
    invoiceType = widget.invoiceModel.invoiceType;
    selectedOption = widget.invoiceModel.payType.isNotEmpty
        ? convertPaymentType(widget.invoiceModel.payType)
        : "Cash";
    _recalculateInvoiceTotals();
  }

  String _getEndDate() {
    return DateFormat('yyyy-MM-dd').format(DateTime.now());
  }

  String _getFromDate(int daysAgo) {
    return DateFormat('yyyy-MM-dd')
        .format(DateTime.now().subtract(Duration(days: daysAgo)));
  }

  Future getAllCompany() async {
    List<GetAllCompanyModel> storedResponse = await GetCompanyListRepo()
        .getStoredCompanyDetails();
    setState(() {
      companyList = storedResponse;
    });
  }

  Future<GetAllCompanyModel?> _companyForPrint(int selectedCompanyId) async {
    final repository = GetCompanyListRepo();
    try {
      final refreshed = await repository.refreshCompanyDetails(
        selectedCompanyId,
      );
      if (refreshed != null) return refreshed;
    } catch (_) {
      // Use the previous local company details when the device is offline.
    }
    final cached = await repository.getStoredCompanyDetails();
    for (final company in cached) {
      if (company.companyId == selectedCompanyId) return company;
    }
    return null;
  }

  String _upiPaymentUri(
    GetAllCompanyModel company,
    MobileAppSalesInvoiceMaster invoice,
    double amount,
  ) => Uri(
    scheme: 'upi',
    host: 'pay',
    queryParameters: {
      'pa': company.upiId.trim(),
      'pn': company.companyName,
      'am': amount.toStringAsFixed(2),
      'cu': 'INR',
      'tn': 'Invoice ${invoice.invoiceNo}',
    },
  ).toString();

  Future<void> _getLoginResponse() async {
    try {
      LoginModel? storedResponse = await GetLoginRepo().getUserLoginResponse();
      if (storedResponse != null) {
        vehicleId = storedResponse.vehicleId;
        companyId = storedResponse.companyId;
      }
    } catch (e) {
      // setState(() {
      //   locationStatus = "Error fetching storedResponse: $e";
      // });
    }
  }

  @override
  void dispose() {
    discountAmount.dispose();
    paidAmount.dispose();
    gstPercentageController.dispose();
    super.dispose();
  }

  void _recalculateInvoiceTotals() {
    grossTotal = 0.0;
    totalTaxableAmount = 0.0;
    totalSgstAmount = 0.0;
    totalCgstAmount = 0.0;
    totalIgstAmount = 0.0;
    totalCessAmount = 0.0;
    roundOf = 0.0;

    for (final item in details) {
      grossTotal += item.totalRate;
    }
    grossTotal = _round4(grossTotal);

    final double discount = _round4(
      double.tryParse(discountAmount.text) ?? 0.0,
    );
    final double discountedSubtotal = _round4(
      math.max(0.0, grossTotal - discount),
    );

    final List<MobileAppSalesInvoiceMasterDt> recalculated = [];
    for (final item in details) {
      final double taxableAmount = grossTotal == 0
          ? 0.0
          : (item.totalRate / grossTotal) * discountedSubtotal;
      final double gstPercentage = _round4(item.gstPercentage);
      final double sgstPercentage = isTaxInvoice
          ? _round4(gstPercentage / 2)
          : 0.0;
      final double cgstPercentage = isTaxInvoice
          ? _round4(gstPercentage / 2)
          : 0.0;
      final double igstPercentage = 0.0;
      final double roundedTaxableAmount = _round4(taxableAmount);
      final double sgstAmount = _round4(
        roundedTaxableAmount * sgstPercentage / 100,
      );
      final double cgstAmount = _round4(
        roundedTaxableAmount * cgstPercentage / 100,
      );
      final double igstAmount = 0.0;
      final double netAmount = _round4(
        roundedTaxableAmount + sgstAmount + cgstAmount,
      );

      recalculated.add(
        item.copyWith(
          gstPercentage: gstPercentage,
          sgstPercentage: sgstPercentage,
          cgstPercentage: cgstPercentage,
          igstPercentage: igstPercentage,
          taxableAmount: roundedTaxableAmount,
          sgstAmount: sgstAmount,
          cgstAmount: cgstAmount,
          igstAmount: igstAmount,
          netAmount: isTaxInvoice ? netAmount : roundedTaxableAmount,
          netRate: isTaxInvoice ? netAmount : roundedTaxableAmount,
        ),
      );

      totalTaxableAmount += roundedTaxableAmount;
      totalSgstAmount += sgstAmount;
      totalCgstAmount += cgstAmount;
      totalIgstAmount += igstAmount;
    }
    totalTaxableAmount = _round4(totalTaxableAmount);
    totalSgstAmount = _round4(totalSgstAmount);
    totalCgstAmount = _round4(totalCgstAmount);
    totalIgstAmount = _round4(totalIgstAmount);
    totalCessAmount = _round4(totalCessAmount);

    setState(() {
      details = recalculated;
      final double subtotal = _round4(
        totalTaxableAmount +
            totalSgstAmount +
            totalCgstAmount +
            totalIgstAmount +
            totalCessAmount,
      );
      roundOf = _computeRoundOf(subtotal);
      totalNet = _round4(subtotal + roundOf);
    });
  }

  String convertPaymentType(String payType) {
    if (payType == "CASH") {
      return "Cash";
    } else if (payType == "BANK") {
      return "Bank";
    } else if (payType == "CREDIT") {
      return "Credit";
    } else {
      return "Bank";
    }
  }

  String reConvertPaymentType(String payType) {
    if (payType == "Cash") {
      return "CASH";
    } else if (payType == "Bank") {
      return "BANK";
    } else if (payType == 'Credit') {
      return "CREDIT";
    } else {
      return "Bank";
    }
  }

  void editItem(int index, MobileAppSalesInvoiceMasterDt updatedItem) {
    setState(() {
      details[index] = updatedItem;
    });
    _recalculateInvoiceTotals();
  }

  void deleteItem(MobileAppSalesInvoiceMasterDt item) {
    setState(() {
      details.remove(item);
    });
    _recalculateInvoiceTotals();
  }

  void saveOrder(BuildContext context) {
    if (_formKey.currentState!.validate()) {
      showPopup(context);
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Enter paid amount')));
    }
  }

  void showPopup(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text("Save Invoice"),
          content: const Text("Do you want to update this invoice?"),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
              },
              child: const Text(
                "Cancel",
                style: TextStyle(color: Colour.pDeepDarkBlue),
              ),
            ),
            BlocListener<UpdateInvoiceBloc, UpdateInvoiceState>(
              listener: (context, state) {
                if (state is UpdateInvoiceLoading) {
                  _loadingDialogShown = true;
                  showDialog(
                    barrierDismissible: false,
                    context: context,
                    builder: (context) =>
                        const Center(child: CircularProgressIndicator()),
                  );
                } else if (state is UpdateInvoiceSuccess) {
                  if (_loadingDialogShown) {
                    Navigator.of(context).pop();
                    _loadingDialogShown = false;
                  }
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text("Invoice updated successfully!"),
                    ),
                  );

                  Future.delayed(const Duration(seconds: 1), () {
                    Navigator.pop(context);
                    Navigator.pop(context, true);
                  });

                  setState(() {
                    discountAmount.text =
                        widget.invoiceModel.totalDiscountVal.toString() ??
                        '0.0';
                    details = List.from(widget.invoiceModel.details);
                    invoiceType = widget.invoiceModel.invoiceType;
                    _recalculateInvoiceTotals();
                  });
                } else if (state is UpdateInvoiceFailure) {
                  if (_loadingDialogShown) {
                    Navigator.of(context).pop();
                    _loadingDialogShown = false;
                  }
                  Navigator.of(context).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text("Failed to update invoice: ${state.error}"),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              },
              child: TextButton(
                onPressed: () {
                  // Logic to update the invoice
                  if (totalNet != 0 &&
                      totalNet - double.parse(discountAmount.text) != 0) {
                    var updatedInvoice = widget.invoiceModel;
                    updatedInvoice = updatedInvoice.copyWith(
                      details: details,
                      paidAmount: paidAmount.text.isEmpty
                          ? 0
                          : _round4(double.parse(paidAmount.text)),
                      invoiceType: invoiceType,
                      discountAmount: discountAmount.text == ''
                          ? 0.0
                          : _round4(double.parse(discountAmount.text)),
                      payType: reConvertPaymentType(selectedOption),
                      total: _round4(grossTotal),
                      totalTaxableAmount: _round4(totalTaxableAmount),
                      totalSgstAmount: _round4(totalSgstAmount),
                      totalCgstAmount: _round4(totalCgstAmount),
                      totalIgstAmount: _round4(totalIgstAmount),
                      totalCessAmount: _round4(totalCessAmount),
                      roundOf: _round4(roundOf),
                      netTotal: _round4(totalNet),
                    );

                    context.read<UpdateInvoiceBloc>().add(
                      SubmitUpdateInvoice(updatedInvoice: updatedInvoice),
                    );

                    // Close the popup
                    // Navigator.of(context).pop();
                  } else {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(" Cannot save without any item"),
                      ),
                    );
                  }
                },
                child: const Text(
                  "Update",
                  style: TextStyle(color: Colour.pDeepDarkBlue),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<File> generateInvoicePdf(BuildContext context) async {
    _companyScope.checkCompany(widget.invoiceModel.companyId);
    final pdf = pw.Document();

    // Example data access, replace with your actual data sources
    final invoice = widget.invoiceModel; // Your invoice model
    final company = await _companyForPrint(invoice.companyId);
    final balance = await InvoiceBalanceService.forInvoice(invoice);
    final List detailsList = details; // Your list of product details
    final String paymentType = widget.invoiceModel.payType;
    final double discount = double.tryParse(discountAmount.text) ?? 0;
    final double total = double.tryParse(invoice.totalAmount.toString()) ?? 0;
    final double netTotal = totalNet;
    final Uint8List logoBytes = await rootBundle
        .load('assets/images/appLogo-removebg-preview.png')
        .then((value) => value.buffer.asUint8List());
    final pw.ImageProvider logoImage = pw.MemoryImage(logoBytes);

    // Create table data rows
    final tableData = detailsList.map((e) {
      return [
        e.productName,
        e.partNumber,
        e.quantity.toStringAsFixed(2),
        e.foc.toStringAsFixed(2),
        e.srtQty.toStringAsFixed(2),
        e.packingName,
        e.unitRate.toStringAsFixed(2),
        "  ${e.totalRate.toStringAsFixed(2)}",
      ];
    }).toList();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: pw.EdgeInsets.all(24),
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        build: (pw.Context context) => [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    flex: 6,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Row(
                          children: [
                            pw.SizedBox(
                              height: 54,
                              width: 70,
                              child: pw.Image(
                                logoImage,
                                fit: pw.BoxFit.contain,
                              ),
                            ),
                            pw.SizedBox(width: 7),
                            pw.Expanded(
                              child: pw.Column(
                                crossAxisAlignment: pw.CrossAxisAlignment.start,
                                children: [
                                  pw.Text(
                                    company?.companyName ?? '',
                                    style: pw.TextStyle(
                                      fontSize: 16,
                                      fontWeight: pw.FontWeight.bold,
                                    ),
                                  ),
                                  pw.Text(
                                    [
                                          company?.address,
                                          company?.street,
                                          company?.city,
                                          company?.stateProvince,
                                          company?.pincode,
                                        ]
                                        .where(
                                          (value) =>
                                              value != null &&
                                              value.trim().isNotEmpty,
                                        )
                                        .join(', '),
                                    style: const pw.TextStyle(fontSize: 8),
                                  ),
                                  pw.Text(
                                    'Mobile : ${company?.mobile ?? ''}   GST No : ${company?.taxRegistrationNo ?? ''}',
                                    style: const pw.TextStyle(fontSize: 8),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        pw.SizedBox(height: 7),
                        pw.Text(
                          'BILL TO :',
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                        pw.Container(
                          padding: const pw.EdgeInsets.all(6),
                          decoration: pw.BoxDecoration(border: pw.Border.all()),
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text(
                                invoice.clientName,
                                style: pw.TextStyle(
                                  fontWeight: pw.FontWeight.bold,
                                ),
                              ),
                              pw.Text('Mobile : ${invoice.mobile}'),
                              pw.Text(
                                'Pay Type : $paymentType',
                                style: pw.TextStyle(
                                  fontWeight: pw.FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 12),
                  pw.Expanded(
                    flex: 4,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.center,
                      children: [
                        pw.Text(
                          isTaxInvoice ? 'TAX INVOICE' : 'SALES INVOICE',
                          style: pw.TextStyle(
                            fontSize: 16,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 6),
                        pw.Container(
                          width: double.infinity,
                          padding: const pw.EdgeInsets.all(6),
                          decoration: pw.BoxDecoration(border: pw.Border.all()),
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text(
                                'INVOICE DATE : ${invoice.invoiceDate}',
                                style: pw.TextStyle(
                                  fontWeight: pw.FontWeight.bold,
                                ),
                              ),
                              pw.Text(
                                'INVOICE NO   : ${invoice.invoiceNo}',
                                style: pw.TextStyle(
                                  fontWeight: pw.FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                        pw.SizedBox(height: 6),
                        pw.BarcodeWidget(
                          barcode: pw.Barcode.code128(),
                          data: invoice.invoiceNo,
                          width: 150,
                          height: 32,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                'Salesman : ${invoice.salesManName}',
                style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 8),

              // Product Table
              pw.Table.fromTextArray(
                headers: [
                  'Product',
                  'Code',
                  'Qty',
                  'FOC',
                  'SRT',
                  'UOM',
                  'Unit Rate',
                  'Total',
                ],
                data: tableData,
                headerStyle: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 12,
                  color: PdfColors.white,
                ),
                headerDecoration: const pw.BoxDecoration(
                  color: PdfColors.deepPurple,
                ),
                cellStyle: pw.TextStyle(fontSize: 10),
                cellAlignment: pw.Alignment.centerLeft,
                headerAlignments: {
                  1: pw.Alignment.center,
                  2: pw.Alignment.centerRight,
                  3: pw.Alignment.centerRight,
                  4: pw.Alignment.centerRight,
                  5: pw.Alignment.center,
                  6: pw.Alignment.centerRight,
                  7: pw.Alignment.centerRight,
                },
                cellAlignments: {
                  1: pw.Alignment.center,
                  2: pw.Alignment.centerRight,
                  3: pw.Alignment.centerRight,
                  4: pw.Alignment.centerRight,
                  5: pw.Alignment.center,
                  6: pw.Alignment.centerRight,
                  7: pw.Alignment.centerRight,
                },
                columnWidths: {
                  0: pw.FlexColumnWidth(3),
                  1: pw.FlexColumnWidth(2),
                  2: pw.FlexColumnWidth(1),
                  3: pw.FlexColumnWidth(1),
                  4: pw.FlexColumnWidth(1),
                  5: pw.FlexColumnWidth(1),
                  6: pw.FlexColumnWidth(2),
                  7: pw.FlexColumnWidth(2),
                },
                border: pw.TableBorder.all(
                  width: 0.5,
                  color: PdfColors.grey300,
                ),
              ),
            ],
          ),
          pw.Container(
            padding: const pw.EdgeInsets.all(9),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(width: 0.8, color: PdfColors.black),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Flash : PLEASE OBTAIN THE CASH RECEIPT AGAINST CASH PAYMENT',
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 11,
                  ),
                ),
                pw.Divider(color: PdfColors.black),
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(
                            'Items : ${detailsList.length}',
                            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                          ),
                          pw.SizedBox(height: 28),
                          pw.Text(
                            '${balance.label} : ${balance.amount.toStringAsFixed(2)}',
                            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                    if (company != null && company.upiId.trim().isNotEmpty)
                      pw.Column(
                        children: [
                          pw.Text(
                            'SCAN & PAY :',
                            style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                          ),
                          pw.SizedBox(height: 4),
                          pw.BarcodeWidget(
                            barcode: pw.Barcode.qrCode(),
                            data: _upiPaymentUri(company, invoice, netTotal),
                            width: 72,
                            height: 72,
                          ),
                        ],
                      ),
                    pw.SizedBox(width: 18),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text('Sub Total : ${total.toStringAsFixed(2)}'),
                        pw.Text('Discount  : ${discount.toStringAsFixed(2)}'),
                        pw.Text('Round Off : ${roundOf.toStringAsFixed(2)}'),
                        pw.SizedBox(height: 8),
                        pw.Text(
                          'GRAND TOTAL : ${netTotal.toStringAsFixed(2)}',
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                pw.Divider(color: PdfColors.black),
                pw.Text(
                  'Amount in Words : INR ${netTotal.toStringAsFixed(2)} Only',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
                pw.Divider(color: PdfColors.black),
                if (company != null)
                  pw.Row(
                    children: [
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              'BANK: ${company.bankAccountName}',
                              style: pw.TextStyle(
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                            pw.Text(
                              'IFSC CODE: ${company.bankIfscCode}',
                              style: pw.TextStyle(
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      pw.Expanded(
                        child: pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              'A/C NO.: ${company.bankAccountNumber}',
                              style: pw.TextStyle(
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                            pw.Text(
                              'BRANCH: ${company.bankBranch}',
                              style: pw.TextStyle(
                                fontWeight: pw.FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                pw.Divider(color: PdfColors.black),
                pw.Text(
                  'Declaration : Goods once sold will not be taken back or exchanged.',
                  style: const pw.TextStyle(fontSize: 9),
                ),
                pw.Text(
                  '1) Interest will be charged if payment is not made within due days.',
                  style: const pw.TextStyle(fontSize: 9),
                ),
                pw.Text(
                  '2) We are not responsible for breakage and shortage in transit.',
                  style: const pw.TextStyle(fontSize: 9),
                ),
                pw.SizedBox(height: 12),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'E. & O.E.',
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                    ),
                    pw.Column(
                      children: [
                        pw.Text(
                          'For ${company?.companyName ?? ''}',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                        ),
                        pw.Text(
                          'Authorised Signatory',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );

    final scope = _companyScope;
    scope.check();
    final outputDir = await getTemporaryDirectory();
    scope.check();
    final file = File('${outputDir.path}/${scope.suffix}_invoice_${invoice.invoiceNo}.pdf');
    await file.writeAsBytes(await pdf.save());

    return file;
  }

  Widget _buildRadioButton(String value) {
    return Row(
      children: [
        Radio<String>(
          activeColor: Colour.pWhite,
          focusColor: Colour.pWhite,
          value: value,
          groupValue: selectedOption,
          onChanged: (newValue) {
            setState(() {
              newValue == 'Credit' ? credit = false : credit = true;
              selectedOption = newValue!;
            });
          },
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
        ),
        Text(value, style: const TextStyle(fontSize: 14, color: Colour.pWhite)),
      ],
    );
  }

  addItemPopup() {
    // Reset controllers and state variables when opening the popup
    qtyController.text = '0';
    focController.text = '0';
    srtController.text = '0';
    sellingController.clear();
    totalController.clear();
    gstPercentageController.text = '0';
    // setState(() {
    //   selectedItem = null;
    //   selectedItemData = {};
    //   uomInitialValue = 'N/A';
    //   uomItems = ['N/A'];
    // });

    return AlertDialog(
      backgroundColor: Colour.pWhite,
      title: const Text("Add Item", style: TextStyle(color: Colour.blackgery)),
      content: SingleChildScrollView(
        child: Form(
          key: _formKeyAlert,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BlocBuilder<AddItemBloc, AddItemState>(
                builder: (context, state) {
                  if (state is ItemsFetchedState) {
                    // Get product IDs of already added items
                    final addedProductIds = details
                        .map((e) => e.productId)
                        .toSet();

                    // Filter out items already in the `details` list
                    final availableItems = state.items
                        .where(
                          (item) => !addedProductIds.contains(item.productId),
                        )
                        .toList();

                    // Map filtered items to product names
                    final items = availableItems
                        .map((item) => item.productName.toString())
                        .toList();

                    return ReusableDropdown(
                      label: "Item",
                      hintText: "Select Item",
                      items: items,
                      onChanged: (value) {
                        setState(() {
                          selectedItem = value;
                          selectedItemData = availableItems.firstWhere(
                            (item) => item.productName == value,
                            //orElse: () => {},
                          );
                          sellingController.text =
                              selectedItemData.sellingPrice.toString() ?? '0';
                          totalController.text = sellingController.text;
                          uomInitialValue =
                              selectedItemData.packingName.toString() ?? 'N/A';
                          uomItems = [uomInitialValue!];
                        });
                      },
                    );
                  } else if (state is ItemsFetchErrorState) {
                    return Text(
                      state.error,
                      style: const TextStyle(color: Colors.red),
                    );
                  } else {
                    return const Center(child: CircularProgressIndicator());
                  }
                },
              ),
              const SizedBox(height: 16),
              ReusableVoucherTextField(
                // inputFormatters: [
                //   FilteringTextInputFormatter.allow(RegExp(r'^[1-9][0-9]*$'))
                // ],
                onChanged: (qt) {
                  int srtCount = int.tryParse(srtController.text) ?? 0;
                  double totalPrice =
                      (double.tryParse(sellingController.text) ?? 0) *
                          (double.tryParse(qt) ?? 0) -
                      (srtCount *
                          (double.tryParse(sellingController.text) ?? 0));
                  totalController.text = totalPrice.toStringAsFixed(2);
                },
                keyboardType: TextInputType.number,
                label: "Quantity",
                controller: qtyController,
                validator: (value) =>
                    value!.isEmpty ? 'Please enter quantity' : null,
                hintText: '',
              ),
              const SizedBox(height: 16),
              ReusableVoucherTextField(
                keyboardType: TextInputType.number,
                label: "FOC",
                controller: focController,
                // inputFormatters: [
                //   FilteringTextInputFormatter.allow(RegExp(r'^[0-9][0-9]*$'))
                // ],
                validator: (value) =>
                    value!.isEmpty ? 'Please enter FOC' : null,
                hintText: '',
              ),
              const SizedBox(height: 16),
              ReusableVoucherTextField(
                onChanged: (srt) {
                  int quantity = int.tryParse(qtyController.text) ?? 0;
                  double totalPrice =
                      ((double.tryParse(sellingController.text) ?? 0) *
                          quantity) -
                      ((double.tryParse(sellingController.text) ?? 0) *
                          (double.tryParse(srt) ?? 0));
                  totalController.text = totalPrice.toStringAsFixed(2);
                },
                keyboardType: TextInputType.number,
                label: "SRT",
                controller: srtController,
                validator: (value) =>
                    value!.isEmpty ? 'Please enter SRT' : null,
                hintText: '',
              ),
              const SizedBox(height: 16),
              ReusableVoucherTextField(
                onChanged: (price) {
                  int srtCount = int.tryParse(srtController.text) ?? 0;
                  double totalPrice =
                      (double.tryParse(qtyController.text) ?? 0) *
                          (double.tryParse(price) ?? 0) -
                      (srtCount * (double.tryParse(price) ?? 0));
                  totalController.text = totalPrice.toStringAsFixed(2);
                },
                // inputFormatters: [
                //   FilteringTextInputFormatter.allow(RegExp(r'^[0-9][0-9]*$'))
                // ],
                keyboardType: TextInputType.number,
                label: "Unit Rate",
                controller: sellingController,
                validator: (value) =>
                    value!.isEmpty ? 'Please enter Unit Price' : null,
                hintText: '',
              ),
              const SizedBox(height: 16),
              ReusableVoucherTextField(
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                label: "GST %",
                controller: gstPercentageController,
                hintText: '',
              ),
              ReusableVoucherTextField(
                readOnly: true,
                onChanged: (srt) {
                  int quantity = int.tryParse(qtyController.text) ?? 0;
                  double totalPrice =
                      ((double.tryParse(sellingController.text) ?? 0) *
                          quantity) -
                      ((double.tryParse(sellingController.text) ?? 0) *
                          (double.tryParse(srt) ?? 0));
                  totalController.text = totalPrice.toStringAsFixed(2);
                },
                // inputFormatters: [
                //   FilteringTextInputFormatter.allow(RegExp(r'^[0-9][0-9]*$'))
                // ],
                keyboardType: TextInputType.number,
                label: "Total",
                controller: totalController,
                validator: (value) =>
                    value!.isEmpty ? 'Please enter SRT' : null,
                hintText: '',
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            // Reset form and controllers when canceling
            _formKey.currentState?.reset();
            qtyController.text = '0';
            focController.text = '0';
            srtController.text = '0';
            sellingController.clear();
            totalController.clear();
            gstPercentageController.text = '0';
            setState(() {
              selectedItem = null;
              selectedItemData;
              uomInitialValue = 'N/A';
              uomItems = ['N/A'];
            });
            Navigator.pop(context);
          },
          child: const Text("Cancel", style: TextStyle(color: Colors.red)),
        ),
        TextButton(
          onPressed: () {
            int index = details.length;

            if (_formKeyAlert.currentState!.validate()) {
              MobileAppSalesInvoiceMasterDt newItem =
                  MobileAppSalesInvoiceMasterDt(
                    productName: selectedItem ?? '',
                    quantity: double.tryParse(qtyController.text) ?? 0,
                    foc: double.tryParse(focController.text) ?? 0.0,
                    srtQty: double.tryParse(srtController.text) ?? 0.0,
                    totalRate: double.tryParse(totalController.text) ?? 0.0,
                    siNo: index,
                    companyId: selectedItemData.companyId,
                    clientId: 0,
                    productId: selectedItemData.productId,
                    partNumber: selectedItemData.partNumber,
                    //packingDescription: selectedItemData.packingDescription,
                    packingId: selectedItemData.packingId,
                    packingName: selectedItemData.packingName,
                    totalQty: double.tryParse(totalController.text) ?? 0.0,
                    unitRate: double.tryParse(sellingController.text) ?? 0.0,
                    gstPercentage:
                        double.tryParse(gstPercentageController.text) ?? 0.0,
                    sgstPercentage: 0.0,
                    cgstPercentage: 0.0,
                    igstPercentage: 0.0,
                    cessPercentage: 0.0,
                    taxableAmount: double.tryParse(totalController.text) ?? 0.0,
                    sgstAmount: 0.0,
                    cgstAmount: 0.0,
                    igstAmount: 0.0,
                    cessAmount: 0.0,
                    netAmount: double.tryParse(totalController.text) ?? 0.0,
                    salesManName: "",
                    packQty: 1,
                    netRate: double.tryParse(totalController.text) ?? 0.0,
                    invoiceNo: "",
                    invoiceId: 0,
                    invoiceDate: "",
                    clientName: "",
                    branchName: "",
                    branchId: widget.vehicleId,
                    salesManId: 0,
                    packingOrder: 1,
                    packMultiplyQty: 1,
                    routeId: 0,
                    mobile: "",
                  );

              // Check if the item is already present in the list
              bool isDuplicate = details.any(
                (item) => item.productId == newItem.productId,
              );

              if (!isDuplicate) {
                setState(() {
                  details.add(newItem);
                  qtyController.text = '0';
                  focController.text = '0';
                  srtController.text = '0';
                  totalController.clear();
                  sellingController.clear();
                  gstPercentageController.text = '0';
                });

                _recalculateInvoiceTotals();

                print("Item added. Total items: ${details.length}");
                Navigator.pop(context);
              } else {
                print("Item already exists in the list!");
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text("Item already added!")));
              }
            }
          },
          child: const Text("Add", style: TextStyle(color: Colors.green)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colour.pBackgroundBlack,
      appBar: AppBar(
        actions: [
          IconButton(
            onPressed: () {
              showDialog(
                context: context,
                builder: (BuildContext context) {
                  return addItemPopup();
                },
              );
            },
            icon: Icon(Icons.add, color: Colour.pWhite),
          ),
          IconButton(
            onPressed: () async {
              // final pdfFile = await _generateInvoicePdf(context); // define this method
              final pdfFile = await generateInvoicePdf(
                context,
              ); // define this method
              if (await File(pdfFile.path).exists()) {
                await Share.shareXFiles([
                  XFile(pdfFile.path),
                ], text: "Sharing Invoice PDF");
              }
            },
            icon: Icon(Icons.picture_as_pdf, color: Colour.pWhite),
          ),
          SizedBox(width: 10),
        ],
        centerTitle: true,
        backgroundColor: Colour.pDeepLightBlue,
        title: Text(
          widget.invoiceModel.branchName.isNotEmpty
              ? widget.invoiceModel.branchName
              : "No Vehicle Info",
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              color: Colour.pDeepLightBlue,
              child: Column(
                spacing: 3,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.invoiceModel.clientName.isNotEmpty) ...[
                    Text(
                      "Customer: ${widget.invoiceModel.clientName}",
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    spacing: 6,
                    children: [
                      Text(
                        "Branch:",
                        style: const TextStyle(color: Colors.white),
                      ),
                      SizedBox(width: MediaQuery.of(context).size.width * .13),
                      Expanded(
                        child: Text(
                          " ${widget.invoiceModel.branchName}",
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                      Text('|', style: TextStyle(color: Colour.pWhite)),
                      Expanded(
                        child: Text(
                          widget.invoiceModel.branchName.isNotEmpty
                              ? widget.invoiceModel.branchName
                              : 'N/A',
                          style: const TextStyle(color: Colors.white),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    spacing: 6,
                    children: [
                      Text(
                        "Invoice No:",
                        style: const TextStyle(color: Colors.white),
                      ),
                      SizedBox(width: MediaQuery.of(context).size.width * .08),
                      Text(
                        "${widget.invoiceModel.invoiceNo} | ${widget.invoiceModel.invoiceDate}",
                        style: const TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                  Row(
                    spacing: 7,
                    children: [
                      const Text(
                        "Amount:",
                        style: TextStyle(color: Colour.pWhite),
                      ),
                      SizedBox(width: MediaQuery.of(context).size.width * .09),
                      CustomDiscountTextField(
                        controller: discountAmount,
                        label: "discount",
                        onChanged: (value) {
                          if (value.trim().isNotEmpty) {
                            _recalculateInvoiceTotals();
                          }
                        },
                      ),
                      Visibility(
                        visible: credit,
                        child: CustomDiscountTextField(
                          validator: (value) {
                            if (credit) {
                              if (value == null ||
                                  value.trim().isEmpty ||
                                  value == '0.0') {
                                return "Paid amount is required";
                              }
                            }
                            return null;
                          },
                          controller: paidAmount,
                          label: "paid",
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text(
                        "Invoice type:",
                        style: TextStyle(color: Colour.pWhite),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SegmentedButton<String>(
                          style: ButtonStyle(
                            backgroundColor: WidgetStateProperty.resolveWith((
                              states,
                            ) {
                              if (states.contains(WidgetState.selected)) {
                                return Colour.plightpurple;
                              }
                              return Colour.blackgery;
                            }),
                            foregroundColor: WidgetStateProperty.all(
                              Colour.pWhite,
                            ),
                          ),
                          segments: const [
                            ButtonSegment<String>(
                              value: 'SALES_INVOICE',
                              label: Text('Sales'),
                            ),
                            ButtonSegment<String>(
                              value: 'TAX_INVOICE',
                              label: Text('Tax'),
                            ),
                          ],
                          selected: <String>{invoiceType},
                          onSelectionChanged: (selection) {
                            setState(() {
                              invoiceType = selection.first;
                            });
                            _recalculateInvoiceTotals();
                          },
                        ),
                      ),
                    ],
                  ),
                  Row(
                    spacing: 6,
                    children: [
                      const Text(
                        "Payment type:",
                        style: TextStyle(color: Colour.pWhite),
                      ),
                      _buildRadioButton("Cash"),
                      _buildRadioButton("Bank"),
                      _buildRadioButton("Credit"),
                    ],
                  ),
                  Row(
                    spacing: 6,
                    children: [
                      if (isTaxInvoice)
                        Expanded(
                          child: Text(
                            "SGST: ${formatRupees(totalSgstAmount)}",
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                      if (isTaxInvoice)
                        Expanded(
                          child: Text(
                            "CGST: ${formatRupees(totalCgstAmount)}",
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                    ],
                  ),
                  if (isTaxInvoice)
                    Row(
                      spacing: 6,
                      children: [
                        Text(
                          "Taxable:",
                          style: const TextStyle(color: Colors.white),
                        ),
                        Text(
                          formatRupees(totalTaxableAmount),
                          style: const TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                  Row(
                    spacing: 6,
                    children: [
                      Text(
                        "Round Off:",
                        style: const TextStyle(color: Colors.white),
                      ),
                      Text(
                        formatRupees(roundOf),
                        style: const TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                  Row(
                    spacing: 6,
                    children: [
                      Text(
                        "Net Total:",
                        style: const TextStyle(color: Colors.white),
                      ),
                      SizedBox(width: MediaQuery.of(context).size.width * .09),
                      Text(
                        "₹${totalNet.toStringAsFixed(2)}",
                        style: const TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView.builder(
                itemCount: details.length,
                itemBuilder: (context, index) {
                  final detail = details[index];
                  return ItemTile(
                    detail: detail,
                    isTaxInvoice: isTaxInvoice,
                    onEdit: (updatedDetail) => editItem(index, updatedDetail),
                    onDelete: () {
                      deleteItem(detail);
                      Navigator.pop(context);
                    },
                  );
                },
              ),
            ),
            Container(
              margin: const EdgeInsets.all(16),
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colour.pDeepLightBlue,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                onPressed: () => saveOrder(context),
                child: const Text(
                  "Save Invoice",
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ItemTile extends StatelessWidget {
  final MobileAppSalesInvoiceMasterDt detail;
  final bool isTaxInvoice;
  final Function(MobileAppSalesInvoiceMasterDt) onEdit;
  final VoidCallback onDelete;

  const ItemTile({
    super.key,
    required this.detail,
    required this.isTaxInvoice,
    required this.onEdit,
    required this.onDelete,
  });

  double _displayTaxPercentage(MobileAppSalesInvoiceMasterDt item) {
    final double combinedLocalTax = item.sgstPercentage + item.cgstPercentage;
    if (combinedLocalTax > 0) {
      return combinedLocalTax;
    }
    return item.gstPercentage;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey[900],
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  "Product: ${detail.productName}",
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                ),
              ),
              Text(
                "Code: ${detail.partNumber}",
                style: const TextStyle(color: Colors.white70),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _buildDetailColumn("Qty", detail.quantity.toStringAsFixed(2)),
              const SizedBox(width: 10),
              _buildDetailColumn("FOC", detail.foc.toStringAsFixed(2)),
              const SizedBox(width: 10),
              _buildDetailColumn("SRT", detail.srtQty.toStringAsFixed(2)),
              const SizedBox(width: 10),
              _buildDetailColumn("UOM", detail.packingName),
              const SizedBox(width: 10),
              _buildDetailColumn(
                "Unit Rate",
                detail.unitRate.toStringAsFixed(2),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildDetailColumn(
                  "Total",
                  formatRupees(detail.totalRate),
                ),
              ),
            ],
          ),
          if (isTaxInvoice) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                _buildDetailColumn(
                  "GST %",
                  _displayTaxPercentage(detail).toStringAsFixed(2),
                ),
                const SizedBox(width: 10),
                _buildDetailColumn("SGST", formatRupees(detail.sgstAmount)),
                const SizedBox(width: 10),
                _buildDetailColumn("CGST", formatRupees(detail.cgstAmount)),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildDetailColumn(
                    "Net",
                    formatRupees(detail.netAmount),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              IconButton(
                icon: const Icon(Icons.edit, color: Colors.white),
                onPressed: () async {
                  final updatedItem =
                      await showDialog<MobileAppSalesInvoiceMasterDt>(
                        context: context,
                        builder: (context) => _EditItemDialog(
                          item: detail,
                          isTaxInvoice: isTaxInvoice,
                        ),
                      );
                  if (updatedItem != null) onEdit(updatedItem);
                },
              ),
              IconButton(
                icon: const Icon(Icons.delete, color: Colors.red),
                onPressed: () {
                  showCustomAlert(
                    context: context,
                    button1Text: 'No',
                    button2Text: 'Yes',
                    onButton1Press: () => Navigator.pop(context),
                    onButton2Press: onDelete,
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDetailColumn(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 12),
        ),
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 14)),
      ],
    );
  }
}

class _EditItemDialog extends StatefulWidget {
  final MobileAppSalesInvoiceMasterDt item;
  final bool isTaxInvoice;

  const _EditItemDialog({required this.item, required this.isTaxInvoice});

  @override
  __EditItemDialogState createState() => __EditItemDialogState();
}

class __EditItemDialogState extends State<_EditItemDialog> {
  late TextEditingController quantityController;
  late TextEditingController unitRateController;
  late TextEditingController focController;
  late TextEditingController srtController;
  late TextEditingController packingNameController;
  late TextEditingController gstPercentageController;

  double _round4(double value) =>
      value.isFinite ? double.parse(value.toStringAsFixed(4)) : 0.0;

  double _displayTaxPercentage() {
    final double combinedLocalTax = _round4(
      widget.item.sgstPercentage + widget.item.cgstPercentage,
    );
    if (combinedLocalTax > 0) {
      return combinedLocalTax;
    }
    return _round4(widget.item.gstPercentage);
  }

  @override
  void initState() {
    super.initState();
    quantityController = TextEditingController(
      text: widget.item.quantity.toString(),
    );
    unitRateController = TextEditingController(
      text: widget.item.unitRate.toString(),
    );
    focController = TextEditingController(text: widget.item.foc.toString());
    srtController = TextEditingController(text: widget.item.srtQty.toString());
    packingNameController = TextEditingController(
      text: widget.item.packingName,
    );
    gstPercentageController = TextEditingController(
      text: _displayTaxPercentage().toString(),
    );
  }

  @override
  void dispose() {
    quantityController.dispose();
    unitRateController.dispose();
    focController.dispose();
    srtController.dispose();
    packingNameController.dispose();
    gstPercentageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(
        "Edit Item",
        style: TextStyle(color: Colour.pDeepDarkBlue),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: quantityController,
              decoration: const InputDecoration(labelText: "Quantity"),
              keyboardType: TextInputType.number,
              onChanged: (value) {
                double quantity =
                    double.tryParse(value) ??
                    0; // Defaults to 1 if null/invalid
                // Update the text field with valid value
                quantityController.selection = TextSelection.fromPosition(
                  TextPosition(offset: quantityController.text.length),
                );

                // final totalRate = quantity * double.parse(widget.item.unitRate.toString());
                // unitRateController.text = totalRate.toStringAsFixed(2);
              },
            ),
            TextField(
              controller: focController,
              decoration: const InputDecoration(labelText: "FOC"),
              keyboardType: TextInputType.number,
            ),
            TextField(
              controller: srtController,
              decoration: const InputDecoration(labelText: "SRT"),
              keyboardType: TextInputType.number,
              onChanged: (value) {
                if (value.isNotEmpty) {
                  double quantity =
                      double.tryParse(value) ??
                      0; // Defaults to 1 if null/invalid
                  if (quantity < 0) {
                    quantity = 0; // Ensure quantity is at least 1
                    srtController.text =
                        '0'; // Update the text field with valid value
                    srtController.selection = TextSelection.fromPosition(
                      TextPosition(offset: srtController.text.length),
                    );
                  }
                } else {
                  srtController.text = '0';
                }
              },
            ),
            TextField(
              readOnly: true,
              controller: packingNameController,
              decoration: const InputDecoration(labelText: "UOM"),
            ),
            TextField(
              controller: unitRateController,
              decoration: const InputDecoration(labelText: "Unit Rate"),
              keyboardType: TextInputType.number,
            ),
            TextField(
              controller: gstPercentageController,
              decoration: const InputDecoration(labelText: "GST %"),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            "Cancel",
            style: TextStyle(color: Colour.pDeepDarkBlue),
          ),
        ),
        TextButton(
          onPressed: () {
            final double baseTotal =
                (double.parse(quantityController.text) *
                    double.parse(unitRateController.text)) -
                (double.parse(srtController.text) *
                    double.parse(unitRateController.text));
            final double gstPercentage =
                double.tryParse(gstPercentageController.text) ?? 0.0;
            final double sgstPercentage = widget.isTaxInvoice
                ? gstPercentage / 2
                : 0.0;
            final double cgstPercentage = widget.isTaxInvoice
                ? gstPercentage / 2
                : 0.0;
            final double sgstAmount = baseTotal * sgstPercentage / 100;
            final double cgstAmount = baseTotal * cgstPercentage / 100;
            final double netAmount = widget.isTaxInvoice
                ? baseTotal + sgstAmount + cgstAmount
                : baseTotal;
            final updatedItem = widget.item.copyWith(
              quantity: double.parse(quantityController.text),
              foc: double.parse(focController.text),
              packingName: packingNameController.text,
              unitRate: double.parse(unitRateController.text),
              totalRate: baseTotal,
              srtQty: double.parse(srtController.text),
              gstPercentage: gstPercentage,
              sgstPercentage: sgstPercentage,
              cgstPercentage: cgstPercentage,
              igstPercentage: 0.0,
              cessPercentage: 0.0,
              taxableAmount: baseTotal,
              sgstAmount: sgstAmount,
              cgstAmount: cgstAmount,
              igstAmount: 0.0,
              cessAmount: 0.0,
              netAmount: netAmount,
              netRate: netAmount,
            );
            Navigator.pop(context, updatedItem);
          },
          child: const Text(
            "Save",
            style: TextStyle(color: Colour.pDeepDarkBlue),
          ),
        ),
      ],
    );
  }
}
