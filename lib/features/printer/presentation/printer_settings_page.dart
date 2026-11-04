import 'package:flutter/material.dart';

import '../../../core/services/thermal_printer_service.dart';

class PrinterSettingsPage extends StatefulWidget {
  const PrinterSettingsPage({super.key});

  @override
  State<PrinterSettingsPage> createState() => _PrinterSettingsPageState();
}

class _PrinterSettingsPageState extends State<PrinterSettingsPage> {
  final _service = ThermalPrinterService();
  PrinterDevice? _selected;
  List<PrinterDevice> _devices = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final selected = await _service.savedPrinter();
      final devices = await _service.pairedPrinters();
      if (mounted)
        setState(() {
          _selected = selected;
          _devices = devices;
        });
    } catch (error) {
      _show(error);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _connect(PrinterDevice device) async {
    setState(() => _loading = true);
    try {
      if (!await _service.connect(device))
        throw StateError('Could not connect to ${device.name}.');
      if (mounted) setState(() => _selected = device);
      _show('Connected to ${device.name}');
    } catch (error) {
      _show(error);
    }
    if (mounted) setState(() => _loading = false);
  }

  void _show(Object value) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(value.toString().replaceFirst('Bad state: ', ''))));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Thermal Printer')),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                  child: ListTile(
                leading: const Icon(Icons.print),
                title: Text(_selected == null
                    ? 'No printer connected'
                    : 'Connected to ${_selected!.name}'),
                subtitle: const Text('3-inch / 80 mm ESC/POS thermal printer'),
                trailing: _selected == null
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.link_off),
                        onPressed: () async {
                          await _service.disconnect();
                          await _service.clearPrinter();
                          if (mounted) setState(() => _selected = null);
                        }),
              )),
              const SizedBox(height: 12),
              FilledButton.icon(
                  onPressed: _loading ? null : _load,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh paired printers')),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                  onPressed: _selected == null || _loading
                      ? null
                      : () async {
                          try {
                            await _service.printTestTicket();
                            _show('Test ticket sent.');
                          } catch (error) {
                            _show(error);
                          }
                        },
                  icon: const Icon(Icons.receipt_long),
                  label: const Text('Print test ticket')),
              const SizedBox(height: 20),
              const Text('Paired Bluetooth devices',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
              const SizedBox(height: 6),
              const Text(
                  'Pair the printer in Android Bluetooth settings first, then refresh this list.'),
              if (_loading)
                const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()))
              else if (_devices.isEmpty)
                const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(
                        child: Text('No paired Bluetooth devices found.')))
              else
                ..._devices.map((device) => Card(
                        child: ListTile(
                      leading: const Icon(Icons.bluetooth),
                      title: Text(device.name),
                      subtitle: Text(device.address),
                      trailing: _selected?.address == device.address
                          ? const Chip(label: Text('Connected'))
                          : TextButton(
                              onPressed: () => _connect(device),
                              child: const Text('Connect')),
                    ))),
            ],
          ),
        ),
      );
}
