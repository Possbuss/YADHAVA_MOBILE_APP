import '../data/company_session.dart';
import 'dart:io';

import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'invoice_balance_service.dart';
import '../../features/customer/model/cash_receipt_model.dart';
import '../../features/customer/model/mobile_app_sales_Invoice_all.dart';
import '../../features/splash/data/getall_company_model.dart';
import '../../features/splash/domain/repository.dart';

class ThermalPrinterService {
  static const _nameKey = 'THERMAL_PRINTER_NAME';
  static const _addressKey = 'THERMAL_PRINTER_ADDRESS';

  Future<PrinterDevice?> savedPrinter() async {
    final prefs = await SharedPreferences.getInstance();
    final address = prefs.getString(_addressKey);
    if (address == null || address.isEmpty) return null;
    return PrinterDevice(
      name: prefs.getString(_nameKey) ?? 'Thermal printer',
      address: address,
    );
  }

  Future<void> savePrinter(PrinterDevice printer) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_nameKey, printer.name);
    await prefs.setString(_addressKey, printer.address);
  }

  Future<void> clearPrinter() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_nameKey);
    await prefs.remove(_addressKey);
  }

  Future<void> ensurePermissions() async {
    if (!Platform.isAndroid) return;
    final statuses = await [
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
    ].request();
    if (statuses.values.any((status) => !status.isGranted)) {
      throw StateError('Bluetooth permission is required to use the printer.');
    }
  }

  Future<List<PrinterDevice>> pairedPrinters() async {
    await ensurePermissions();
    if (!await PrintBluetoothThermal.bluetoothEnabled) {
      throw StateError('Turn on Bluetooth and try again.');
    }
    final devices = await PrintBluetoothThermal.pairedBluetooths;
    return devices
        .map((device) => PrinterDevice(
              name: device.name.trim().isEmpty
                  ? 'Bluetooth printer'
                  : device.name,
              address: device.macAdress,
            ))
        .toList();
  }

  Future<bool> connect(PrinterDevice printer, {bool save = true}) async {
    await ensurePermissions();
    if (!await PrintBluetoothThermal.bluetoothEnabled) {
      throw StateError('Turn on Bluetooth and try again.');
    }
    final connected = await PrintBluetoothThermal.connect(
      macPrinterAddress: printer.address,
    );
    if (connected && save) await savePrinter(printer);
    return connected;
  }

  Future<void> disconnect() async => PrintBluetoothThermal.disconnect;

  Future<void> printSalesInvoice(MobileAppSalesInvoiceMaster invoice) async {
    final scope = CompanySession.require();
    scope.checkCompany(invoice.companyId);
    final bytes = await scope.run(() => _invoiceTicket(invoice));
    scope.check();
    await scope.run(() => _print(bytes));
  }

  Future<void> printCashReceipt(CashReceiptModel receipt) async {
    final scope = CompanySession.require();
    scope.checkCompany(receipt.companyId);
    final bytes = await scope.run(() => _cashReceiptTicket(receipt));
    scope.check();
    await scope.run(() => _print(bytes));
  }

  Future<List<int>> _cashReceiptTicket(CashReceiptModel receipt) async {
    final profile = await CapabilityProfile.load();
    final generator = Generator(PaperSize.mm80, profile);
    final bytes = <int>[];
    final company = await _companyFor(receipt.companyId);
    final normalizedType = receipt.voucherType.trim().toUpperCase();
    final normalizedPayMode = receipt.payMode.trim().toUpperCase();
    final isPayment = normalizedType.contains('PAYMENT');
    final paymentModeLabel = normalizedPayMode == 'BANK' ? 'BANK' : 'CASH';
    final title = '$paymentModeLabel ${isPayment ? 'PAYMENT' : 'RECEIPT'}';

    if (company != null) {
      bytes.addAll(generator.text(company.companyName,
          styles: const PosStyles(
            align: PosAlign.center,
            bold: true,
            height: PosTextSize.size1,
            width: PosTextSize.size2,
          )));
      final address = [
        company.address,
        company.street,
        company.city,
        company.stateProvince,
        company.pincode,
      ].where((part) => part.trim().isNotEmpty).join(', ');
      if (address.isNotEmpty) {
        bytes.addAll(generator.text(address,
            styles: const PosStyles(align: PosAlign.center)));
      }
      if (company.mobile.trim().isNotEmpty) {
        bytes.addAll(generator.text('Phone: ${company.mobile}',
            styles: const PosStyles(align: PosAlign.center)));
      }
    }
    bytes.addAll(generator.text('=' * 32));
    bytes.addAll(generator.text(title,
        styles: const PosStyles(
            align: PosAlign.center,
            bold: true,
            height: PosTextSize.size1,
            width: PosTextSize.size2)));
    bytes.addAll(generator.text('-' * 32));
    bytes.addAll(generator.text('Voucher No : ${receipt.voucherNo}'));
    bytes.addAll(generator.text('Date       : ${receipt.voucherDate}'));
    bytes.addAll(generator.text('Customer   : ${receipt.customerName}'));
    bytes.addAll(generator.text('Mode       : ${receipt.payMode}'));
    if (receipt.voucherType.trim().isNotEmpty) {
      bytes.addAll(generator.text('Type       : ${receipt.voucherType}'));
    }
    bytes.addAll(generator.text('-' * 32));
    bytes.addAll(generator.text(
        'AMOUNT  Rs ${_formatAmount(receipt.paidAmount)}',
        styles: const PosStyles(
            align: PosAlign.right,
            bold: true,
            height: PosTextSize.size1,
            width: PosTextSize.size1)));
    bytes.addAll(generator.feed(1));
    bytes.addAll(generator.text('-' * 32));
    bytes.addAll(generator.text('This is a computer generated voucher',
        styles: const PosStyles(align: PosAlign.center)));
    bytes.addAll(generator.text('Thank you for your business!',
        styles: const PosStyles(align: PosAlign.center, bold: true)));
    // HOiN/mobile printers do not have an automatic cutter. Sending ESC/POS
    // cut/feed commands causes a long blank tail before the user can tear.
    bytes.addAll(generator.feed(1));
    return bytes;
  }

  String _formatAmount(double value) {
    final formatted = value.toStringAsFixed(2);
    return formatted.replaceFirst(RegExp(r'\.0+$'), '').replaceFirst(
          RegExp(r'(\.\d*?)0+$'),
          r'$1',
        );
  }

  Future<void> printTestTicket() async {
    final profile = await CapabilityProfile.load();
    final generator = Generator(PaperSize.mm80, profile);
    final bytes = <int>[];
    bytes.addAll(generator.text('YADHAVA',
        styles: const PosStyles(
            align: PosAlign.center,
            bold: true,
            height: PosTextSize.size2,
            width: PosTextSize.size2)));
    bytes.addAll(generator.text('3-inch thermal printer connected',
        styles: const PosStyles(align: PosAlign.center)));
    bytes.addAll(generator.feed(1));
    await _print(bytes);
  }

  Future<void> _print(List<int> bytes) async {
    final printer = await savedPrinter();
    if (printer == null) {
      throw StateError('Select a thermal printer in Printer Settings first.');
    }
    var connected = await PrintBluetoothThermal.connectionStatus;
    if (!connected) connected = await connect(printer, save: false);
    if (!connected) throw StateError('Unable to connect to ${printer.name}.');
    CompanySession.captured?.check();
    if (!await PrintBluetoothThermal.writeBytes(bytes)) {
      throw StateError('The printer did not accept the print job.');
    }
  }

  Future<List<int>> _invoiceTicket(MobileAppSalesInvoiceMaster invoice) async {
    final profile = await CapabilityProfile.load();
    final generator = Generator(PaperSize.mm80, profile);
    final bytes = <int>[];
    final company = await _companyFor(invoice.companyId);
    if (company != null && company.companyName.trim().isNotEmpty) {
      bytes.addAll(generator.text(
        company.companyName,
        styles: const PosStyles(
          align: PosAlign.center,
          bold: true,
          height: PosTextSize.size1,
          width: PosTextSize.size2,
        ),
      ));
    }
    bytes.addAll(generator.text('SALES INVOICE',
        styles: const PosStyles(
            align: PosAlign.center,
            bold: true,
            height: PosTextSize.size1,
            width: PosTextSize.size2)));
    bytes.addAll(generator.text(invoice.branchName,
        styles: const PosStyles(align: PosAlign.center, bold: true)));
    // 32 characters fits both 58 mm mobile printers and 80 mm printers.
    // Longer divider lines wrap and appear as a second broken line.
    bytes.addAll(generator.text('-' * 32));
    bytes.addAll(generator.text('Invoice: ${invoice.invoiceNo}'));
    bytes.addAll(generator.text('Date: ${invoice.invoiceDate}'));
    bytes.addAll(generator.text('Customer: ${invoice.clientName}'));
    bytes.addAll(generator.text('Salesman: ${invoice.salesManName}'));
    bytes.addAll(generator.text('-' * 32));
    for (var index = 0; index < invoice.details.length; index++) {
      final item = invoice.details[index];
      final amount = item.totalRate.toStringAsFixed(2);
      bytes.addAll(generator.text('${index + 1}. ${item.productName}\n'
          '   ${item.quantity.toStringAsFixed(2)} x ${item.unitRate.toStringAsFixed(2)} = $amount'));
      // A short visual break makes consecutive item lines easier to read.
      bytes.addAll(generator.feed(1));
    }
    bytes.addAll(generator.text('-' * 32));
    bytes.addAll(generator.text(
        'TOTAL: Rs ${invoice.netTotal.toStringAsFixed(2)}',
        styles: const PosStyles(
            align: PosAlign.right,
            bold: true,
            height: PosTextSize.size1,
            width: PosTextSize.size1)));
    bytes.addAll(generator.text('Payment: ${invoice.payType}',
        styles: const PosStyles(align: PosAlign.right)));
    final balance = await InvoiceBalanceService.forInvoice(invoice);
    bytes.addAll(generator.text(
      '${balance.label}: Rs ${_formatAmount(balance.amount)}',
      styles: const PosStyles(align: PosAlign.right),
    ));
    if (company != null) {
      bytes.addAll(generator.text('-' * 32));
      if (company.bankAccountName.isNotEmpty) {
        bytes.addAll(generator.text('A/C Name: ${company.bankAccountName}'));
        bytes.addAll(generator.text('A/C No: ${company.bankAccountNumber}'));
        bytes.addAll(generator.text('IFSC: ${company.bankIfscCode}'));
        bytes.addAll(generator.text('Bank: ${company.bankBranch}'));
      }
      if (company.upiId.trim().isNotEmpty) {
        bytes.addAll(generator.text('Scan & Pay: ${company.upiId}',
            styles: const PosStyles(align: PosAlign.center, bold: true)));
        bytes.addAll(generator.qrcode(
          _upiPaymentUri(company, invoice),
          size: QRSize.size5,
        ));
      }
    }
    bytes.addAll(generator.feed(1));
    bytes.addAll(generator.text('Thank you for your business!',
        styles: const PosStyles(align: PosAlign.center)));
    bytes.addAll(generator.feed(1));
    return bytes;
  }

  Future<GetAllCompanyModel?> _companyFor(int companyId) async {
    final repository = GetCompanyListRepo();
    try {
      final refreshed = await repository.refreshCompanyDetails(companyId);
      if (refreshed != null) return refreshed;
    } catch (_) {
      // Offline printing uses the most recently cached company record.
    }
    final companies = await repository.getStoredCompanyDetails();
    for (final company in companies) {
      if (company.companyId == companyId) return company;
    }
    return null;
  }

  String _upiPaymentUri(
    GetAllCompanyModel company,
    MobileAppSalesInvoiceMaster invoice,
  ) =>
      Uri(
        scheme: 'upi',
        host: 'pay',
        queryParameters: {
          'pa': company.upiId.trim(),
          'pn': company.companyName,
          'am': invoice.netTotal.toStringAsFixed(2),
          'cu': 'INR',
          'tn': 'Invoice ${invoice.invoiceNo}',
        },
      ).toString();
}

class PrinterDevice {
  final String name;
  final String address;

  const PrinterDevice({required this.name, required this.address});
}
