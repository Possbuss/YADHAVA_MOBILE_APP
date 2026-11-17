import 'package:flutter/material.dart';

import '../../../core/constants/color.dart';
import '../../../core/services/center_action_service.dart';

class CenterActionSettingsPage extends StatefulWidget {
  const CenterActionSettingsPage({super.key});

  @override
  State<CenterActionSettingsPage> createState() =>
      _CenterActionSettingsPageState();
}

class _CenterActionSettingsPageState extends State<CenterActionSettingsPage> {
  final _service = CenterActionService();
  CenterAction _selected = CenterAction.newInvoice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final action = await _service.load();
    if (mounted) setState(() => _selected = action);
  }

  Future<void> _select(CenterAction action) async {
    setState(() => _selected = action);
    await _service.save(action);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colour.pBackgroundBlack,
        appBar: AppBar(title: const Text('Center + button')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Choose the default action for the center + button.',
              style: TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 16),
            _option(CenterAction.newInvoice, Icons.receipt_long_outlined,
                'New invoice', 'Select a customer and start a sale.'),
            _option(CenterAction.newCustomer, Icons.person_add_alt_1_outlined,
                'New customer', 'Open customer creation.'),
            _option(CenterAction.askEveryTime, Icons.touch_app_outlined,
                'Ask every time', 'Choose after tapping +.'),
          ],
        ),
      );

  Widget _option(
    CenterAction action,
    IconData icon,
    String title,
    String subtitle,
  ) =>
      Card(
        color: Colour.pContainerBlack,
        child: ListTile(
          leading: Icon(icon, color: Colour.pDeepLightBlue),
          title: Text(title, style: const TextStyle(color: Colors.white)),
          subtitle:
              Text(subtitle, style: const TextStyle(color: Colors.white70)),
          trailing: Icon(
            _selected == action
                ? Icons.radio_button_checked
                : Icons.radio_button_off,
            color: Colour.pDeepLightBlue,
          ),
          onTap: () => _select(action),
        ),
      );
}
