import 'package:shared_preferences/shared_preferences.dart';

enum CenterAction { newInvoice, newCustomer, askEveryTime }

class CenterActionService {
  static const _preferenceKey = 'center_add_button_action';

  Future<CenterAction> load() async {
    final preferences = await SharedPreferences.getInstance();
    return CenterAction.values.firstWhere(
      (action) => action.name == preferences.getString(_preferenceKey),
      orElse: () => CenterAction.newInvoice,
    );
  }

  Future<void> save(CenterAction action) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_preferenceKey, action.name);
  }
}
