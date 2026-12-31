import 'package:Yadhava/core/data/company_session.dart';
import 'dart:io';

import 'package:Yadhava/core/services/invoice_balance_service.dart';
import 'package:Yadhava/features/customer/model/mobile_app_sales_Invoice_all.dart';
import 'package:Yadhava/features/splash/data/getall_company_model.dart';
import 'package:Yadhava/features/splash/domain/repository.dart';
import 'package:flutter/services.dart';
import 'package:open_file/open_file.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class InvoicePrintHelper {
  static Future<void> printInvoice(MobileAppSalesInvoiceMaster invoice) async {
    final scope = CompanySession.require();
    scope.checkCompany(invoice.companyId);
    final file = await scope.run(() => _generateInvoicePdf(invoice));
    scope.check();
    await OpenFile.open(file.path);
  }

  static bool _isTaxInvoice(String invoiceType) {
    final String normalized = invoiceType
        .trim()
        .toUpperCase()
        .replaceAll(' ', '_')
        .replaceAll('-', '_');
    return normalized == 'TAX_INVOICE';
  }

  static double _displayTaxPercentage(MobileAppSalesInvoiceMasterDt item) {
    final double combinedLocalTax = item.sgstPercentage + item.cgstPercentage;
    if (combinedLocalTax > 0) {
      return combinedLocalTax;
    }
    return item.gstPercentage;
  }

  static Future<File> _generateInvoicePdf(
    MobileAppSalesInvoiceMaster invoice,
  ) async {
    final pdf = pw.Document();
    final company = await _companyForInvoice(invoice.companyId);
    final balance = await InvoiceBalanceService.forInvoice(invoice);
    final Uint8List logoBytes = await rootBundle
        .load('assets/images/appLogo-removebg-preview.png')
        .then((value) => value.buffer.asUint8List());
    final pw.ImageProvider logoImage = pw.MemoryImage(logoBytes);
    final bool isTaxInvoice = _isTaxInvoice(invoice.invoiceType);

    final tableData = invoice.details.map((e) {
      final List<String> row = [
        e.productName,
        e.partNumber,
        e.quantity.toStringAsFixed(2),
        e.foc.toStringAsFixed(2),
        e.srtQty.toStringAsFixed(2),
        e.packingName,
        e.unitRate.toStringAsFixed(2),
        e.totalRate.toStringAsFixed(2),
      ];
      if (isTaxInvoice) {
        row.add(_displayTaxPercentage(e).toStringAsFixed(2));
        row.add(e.sgstAmount.toStringAsFixed(2));
        row.add(e.cgstAmount.toStringAsFixed(2));
        row.add(e.netAmount.toStringAsFixed(2));
      }
      return row;
    }).toList();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        footer: (_) => _buildInvoiceFooter(invoice, company, balance),
        build: (context) => [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                flex: 6,
                child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Row(children: [
                        pw.SizedBox(
                            height: 54,
                            width: 70,
                            child: pw.Image(logoImage, fit: pw.BoxFit.contain)),
                        pw.SizedBox(width: 7),
                        pw.Expanded(
                            child: pw.Column(
                                crossAxisAlignment: pw.CrossAxisAlignment.start,
                                children: [
                              pw.Text(company?.companyName ?? '',
                                  style: pw.TextStyle(
                                      fontSize: 16,
                                      fontWeight: pw.FontWeight.bold)),
                              pw.Text(
                                  [
                                    company?.address,
                                    company?.street,
                                    company?.city,
                                    company?.stateProvince,
                                    company?.pincode
                                  ]
                                      .where((value) =>
                                          value != null &&
                                          value.trim().isNotEmpty)
                                      .join(', '),
                                  style: const pw.TextStyle(fontSize: 8)),
                              pw.Text(
                                  'Mobile : ${company?.mobile ?? ''}   GST No : ${company?.taxRegistrationNo ?? ''}',
                                  style: const pw.TextStyle(fontSize: 8)),
                            ])),
                      ]),
                      pw.SizedBox(height: 7),
                      pw.Text('BILL TO :',
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold, fontSize: 12)),
                      pw.Container(
                        padding: const pw.EdgeInsets.all(6),
                        decoration: pw.BoxDecoration(border: pw.Border.all()),
                        child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text(invoice.clientName,
                                  style: pw.TextStyle(
                                      fontWeight: pw.FontWeight.bold)),
                              pw.Text('Mobile : ${invoice.mobile}'),
                              pw.Text('Pay Type : ${invoice.payType}',
                                  style: pw.TextStyle(
                                      fontWeight: pw.FontWeight.bold)),
                            ]),
                      ),
                    ]),
              ),
              pw.SizedBox(width: 12),
              pw.Expanded(
                flex: 4,
                child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.center,
                    children: [
                      pw.Text(isTaxInvoice ? 'TAX INVOICE' : 'SALES INVOICE',
                          style: pw.TextStyle(
                              fontSize: 16, fontWeight: pw.FontWeight.bold)),
                      pw.SizedBox(height: 6),
                      pw.Container(
                        width: double.infinity,
                        padding: const pw.EdgeInsets.all(6),
                        decoration: pw.BoxDecoration(border: pw.Border.all()),
                        child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text('INVOICE DATE : ${invoice.invoiceDate}',
                                  style: pw.TextStyle(
                                      fontWeight: pw.FontWeight.bold)),
                              pw.Text('INVOICE NO   : ${invoice.invoiceNo}',
                                  style: pw.TextStyle(
                                      fontWeight: pw.FontWeight.bold)),
                            ]),
                      ),
                      pw.SizedBox(height: 6),
                      pw.BarcodeWidget(
                          barcode: pw.Barcode.code128(),
                          data: invoice.invoiceNo,
                          width: 150,
                          height: 32),
                    ]),
              ),
            ],
          ),
          pw.SizedBox(height: 4),
          pw.Text('Salesman : ${invoice.salesManName}',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            headers: [
              'Product',
              'Code',
              'Qty',
              'FOC',
              'SRT',
              'UOM',
              'Unit Rate',
              'Total',
              if (isTaxInvoice) 'GST %',
              if (isTaxInvoice) 'SGST',
              if (isTaxInvoice) 'CGST',
              if (isTaxInvoice) 'Net',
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
            cellStyle: const pw.TextStyle(fontSize: 10),
            cellAlignment: pw.Alignment.centerLeft,
            headerAlignments: {
              1: pw.Alignment.center,
              2: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
              4: pw.Alignment.centerRight,
              5: pw.Alignment.center,
              6: pw.Alignment.centerRight,
              7: pw.Alignment.centerRight,
              if (isTaxInvoice) 8: pw.Alignment.centerRight,
              if (isTaxInvoice) 9: pw.Alignment.centerRight,
              if (isTaxInvoice) 10: pw.Alignment.centerRight,
              if (isTaxInvoice) 11: pw.Alignment.centerRight,
            },
            cellAlignments: {
              1: pw.Alignment.center,
              2: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
              4: pw.Alignment.centerRight,
              5: pw.Alignment.center,
              6: pw.Alignment.centerRight,
              7: pw.Alignment.centerRight,
              if (isTaxInvoice) 8: pw.Alignment.centerRight,
              if (isTaxInvoice) 9: pw.Alignment.centerRight,
              if (isTaxInvoice) 10: pw.Alignment.centerRight,
              if (isTaxInvoice) 11: pw.Alignment.centerRight,
            },
            columnWidths: {
              0: const pw.FlexColumnWidth(3),
              1: const pw.FlexColumnWidth(2),
              2: const pw.FlexColumnWidth(1),
              3: const pw.FlexColumnWidth(1),
              4: const pw.FlexColumnWidth(1),
              5: const pw.FlexColumnWidth(1),
              6: const pw.FlexColumnWidth(2),
              7: const pw.FlexColumnWidth(2),
              if (isTaxInvoice) 8: const pw.FlexColumnWidth(1.2),
              if (isTaxInvoice) 9: const pw.FlexColumnWidth(1.6),
              if (isTaxInvoice) 10: const pw.FlexColumnWidth(1.6),
              if (isTaxInvoice) 11: const pw.FlexColumnWidth(1.8),
            },
            border: pw.TableBorder.all(
              width: 0.5,
              color: PdfColors.grey300,
            ),
          ),
        ],
      ),
    );

    final scope = CompanySession.require();
    final outputDir = await getTemporaryDirectory();
    scope.check();
    final file = File('${outputDir.path}/${scope.suffix}_invoice_${invoice.invoiceNo}.pdf');
    await file.writeAsBytes(await pdf.save());
    return file;
  }

  static pw.Widget _buildInvoiceFooter(
    MobileAppSalesInvoiceMaster invoice,
    GetAllCompanyModel? company,
    InvoiceBalance balance,
  ) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 14),
      padding: const pw.EdgeInsets.all(9),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(width: 0.8, color: PdfColors.black),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'Flash : PLEASE OBTAIN THE CASH RECEIPT AGAINST CASH PAYMENT',
            style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11),
          ),
          pw.Divider(color: PdfColors.black),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('Items : ${invoice.details.length}',
                        style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(height: 28),
                    pw.Text(
                        '${balance.label} : ${balance.amount.toStringAsFixed(2)}',
                        style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                  ],
                ),
              ),
              if (company != null && company.upiId.trim().isNotEmpty)
                pw.Column(
                  children: [
                    pw.Text('SCAN & PAY :',
                        style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(height: 4),
                    pw.BarcodeWidget(
                      barcode: pw.Barcode.qrCode(),
                      data: _upiPaymentUri(company, invoice),
                      width: 72,
                      height: 72,
                    ),
                  ],
                ),
              pw.SizedBox(width: 18),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                      'Sub Total : ${invoice.totalAmount.toStringAsFixed(2)}'),
                  pw.Text(
                      'Discount : ${invoice.totalDiscountVal.toStringAsFixed(2)}'),
                  pw.Text('Round Off : ${invoice.roundOf.toStringAsFixed(2)}'),
                  pw.SizedBox(height: 8),
                  pw.Text(
                    'GRAND TOTAL : ${invoice.netTotal.toStringAsFixed(2)}',
                    style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold, fontSize: 12),
                  ),
                ],
              ),
            ],
          ),
          pw.Divider(color: PdfColors.black),
          pw.Text(
            'Amount in Words : INR ${invoice.netTotal.toStringAsFixed(2)} Only',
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
                      pw.Text('BANK: ${company.bankAccountName}',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                      pw.Text('IFSC CODE: ${company.bankIfscCode}',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                    ])),
                pw.Expanded(
                    child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                      pw.Text('A/C NO.: ${company.bankAccountNumber}',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                      pw.Text('BRANCH: ${company.bankBranch}',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                    ])),
              ],
            ),
          pw.Divider(color: PdfColors.black),
          pw.Text(
              'Declaration : Goods once sold will not be taken back or exchanged.',
              style: const pw.TextStyle(fontSize: 9)),
          pw.Text(
              '1) Interest will be charged if payment is not made within due days.',
              style: const pw.TextStyle(fontSize: 9)),
          pw.Text(
              '2) We are not responsible for breakage and shortage in transit.',
              style: const pw.TextStyle(fontSize: 9)),
          pw.SizedBox(height: 12),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('E. & O.E.',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              pw.Column(children: [
                pw.Text('For ${company?.companyName ?? ''}',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                pw.Text('Authorised Signatory',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              ]),
            ],
          ),
        ],
      ),
    );
  }

  static String _upiPaymentUri(
    GetAllCompanyModel company,
    MobileAppSalesInvoiceMaster invoice,
  ) {
    final params = {
      'pa': company.upiId.trim(),
      'pn': company.companyName,
      'am': invoice.netTotal.toStringAsFixed(2),
      'cu': 'INR',
      'tn': 'Invoice ${invoice.invoiceNo}',
    };
    return Uri(
      scheme: 'upi',
      host: 'pay',
      queryParameters: params,
    ).toString();
  }

  /// Prefer the current detail response for printable payment information.
  /// If printing offline, the last successfully cached company data remains
  /// available instead.
  static Future<GetAllCompanyModel?> _companyForInvoice(int companyId) async {
    final repository = GetCompanyListRepo();
    try {
      final refreshed = await repository.refreshCompanyDetails(companyId);
      if (refreshed != null) return refreshed;
    } catch (_) {
      // Fall back to locally cached company details when the API is offline.
    }
    final cached = await repository.getStoredCompanyDetails();
    for (final company in cached) {
      if (company.companyId == companyId) return company;
    }
    return null;
  }
}
