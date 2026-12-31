import 'package:flutter/material.dart';

import '../../../../core/constants/color.dart';
import '../../../../core/data/company_session.dart';
import '../../../../core/services/center_action_service.dart';
import '../../../../core/util/local_db_helper.dart';
import '../../../auth/domain/login_repo.dart';
import '../../../customer/data/local/invoice_draft_local_data_source.dart';
import '../../../customer/data/client_model.dart';
import '../../../customer/presentation/pages/new_invoice/selected_item_list.dart';
import '../../../customer/presentation/pages/customer_view/customer_view.dart';
import '../../../customer/presentation/pages/customer_view/customer_create/customer_create.dart';
import '../../../route/presentation/pages/route.dart';
import '../../../route/presentation/pages/today_route_page.dart';
import '../widget/bottom_navi.dart';
import 'home_screen.dart';

class HomePage extends StatefulWidget {
  final int? index;
  const HomePage({super.key, this.index});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final CompanySession _scope = CompanySession.require();
  int _activeIndex = 0;
  // Keep pages which were opened alive, but identify each by its purpose.
  // This prevents Flutter from reusing the old RoutePage state as the new
  // TodayRoutePage state after an app update/hot reload inserts a tab.
  final Set<int> _visitedPages = {0};
  static const _tabKeys = <String>[
    'home',
    'customer',
    'today-route',
    'route-history',
  ];

  final List<Widget> _pages = [
    const HomeScreen(),
    const CustomerView(),
    const TodayRoutePage(),
    const RoutePage(),
  ];
  @override
  void initState() {
    super.initState();
    final requestedIndex = widget.index ?? 0;
    _activeIndex = requestedIndex >= 0 && requestedIndex < _pages.length
        ? requestedIndex
        : 0;
    _visitedPages.add(_activeIndex);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showLegacyRecovery().then((_) {
        if (mounted && _scope.isCurrent) _offerInvoiceDraft();
      });
    });
  }

  Future<void> _showLegacyRecovery() async {
    try {
      final notice = await _scope.run(
        () => LocalDbHelper().hasLegacyRecoveryNotice(),
      );
      if (!mounted || !notice || !_scope.isCurrent) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Local data upgrade'),
          content: const Text(
            'Previous local data has been retained. Identifiable pending orders '
            'were recovered for your login. Any older records whose ownership '
            'cannot be verified are preserved separately and will not sync '
            'under the wrong company. Contact POSBUSS support for recovery. '
            'Do not uninstall the app or clear its storage.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } catch (_) {
      if (!mounted || !_scope.isCurrent) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Local upgrade needs review. Do not clear app data. Contact POSBUSS.',
          ),
        ),
      );
    }
  }

  Future<void> _offerInvoiceDraft() async {
    final draftStore = InvoiceDraftLocalDataSource();
    final draft = await draftStore.load();
    final login = await _scope.run(() => GetLoginRepo().getUserLoginResponse());
    if (!mounted || !_scope.isCurrent || draft == null || login == null) {
      return;
    }

    if (draft.client.companyId != login.companyId || draft.client.id == null) {
      return;
    }

    final shouldResume = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Resume unfinished invoice?'),
        content: Text(
          'Continue the invoice for '
          '${draft.client.name ?? draft.client.contactPersonName ?? 'client'} '
          'with ${draft.items.length} item(s)?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Discard'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.restore),
            label: const Text('Resume'),
          ),
        ],
      ),
    );

    if (!mounted) {
      return;
    }
    if (shouldResume == true) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => SelectedItemList(
            client: draft.client,
            partyId: draft.client.id,
            draftItems: draft.items,
          ),
        ),
      );
    } else if (shouldResume == false) {
      await draftStore.clear();
    }
  }

  void _onNavBarTap(int index) {
    if (index < 0 || index >= _pages.length) return;
    if (_activeIndex == index) return;
    setState(() {
      _activeIndex = index;
      _visitedPages.add(index);
    });
  }

  Future<void> _startNewInvoice() async {
    final login = await _scope.run(() => GetLoginRepo().getUserLoginResponse());
    if (!mounted || !_scope.isCurrent || login == null) return;
    final customers = await LocalDbHelper().getClients(
      login.routeId,
      login.companyId,
    );
    if (!mounted) return;
    final customer = await showModalBottomSheet<ClientModel>(
      context: context,
      backgroundColor: Colors.white,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * .65,
          child: ListView.builder(
            itemCount: customers.length + 1,
            itemBuilder: (_, index) {
              if (index == 0) {
                return const ListTile(
                  title: Text('New Invoice'),
                  subtitle: Text('Select a customer to start a sale'),
                );
              }
              final client = customers[index - 1];
              return ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(
                  client.name ?? client.contactPersonName ?? 'Customer',
                ),
                subtitle: Text(client.mobile ?? ''),
                onTap: client.id == null
                    ? null
                    : () => Navigator.pop(sheetContext, client),
              );
            },
          ),
        ),
      ),
    );
    if (!mounted || customer?.id == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            SelectedItemList(client: customer!, partyId: customer.id),
      ),
    );
  }

  Future<void> _startNewCustomer() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const CustomerCreate()));
  }

  Future<void> _handleCenterAction() async {
    final action = await CenterActionService().load();
    if (!mounted) return;
    if (action == CenterAction.newInvoice) return _startNewInvoice();
    if (action == CenterAction.newCustomer) return _startNewCustomer();
    final selected = await showModalBottomSheet<CenterAction>(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: const Text('New invoice'),
              onTap: () => Navigator.pop(context, CenterAction.newInvoice),
            ),
            ListTile(
              leading: const Icon(Icons.person_add_alt_1_outlined),
              title: const Text('New customer'),
              onTap: () => Navigator.pop(context, CenterAction.newCustomer),
            ),
          ],
        ),
      ),
    );
    if (!mounted || selected == null) return;
    if (selected == CenterAction.newInvoice) return _startNewInvoice();
    return _startNewCustomer();
  }

  @override
  Widget build(BuildContext context) {
    final selectedIndex = _activeIndex >= 0 && _activeIndex < _pages.length
        ? _activeIndex
        : 0;
    return Scaffold(
      // Keep tab state alive. Recreating HomeScreen on every tab tap reruns
      // its initial server refresh and replaces useful cached data with a
      // full-screen loader.
      body: Stack(
        children: [
          for (var index = 0; index < _pages.length; index++)
            if (_visitedPages.contains(index))
              Positioned.fill(
                key: ValueKey('tab-shell-${_tabKeys[index]}'),
                child: Offstage(
                  offstage: selectedIndex != index,
                  child: KeyedSubtree(
                    key: ValueKey('tab-content-${_tabKeys[index]}'),
                    child: _pages[index],
                  ),
                ),
              ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: FloatingActionButton(
        heroTag: 'homeCenterAction',
        tooltip: 'Create new',
        onPressed: _handleCenterAction,
        backgroundColor: Colour.pDeepLightBlue,
        foregroundColor: Colors.white,
        shape: const CircleBorder(
          side: BorderSide(color: Colors.white, width: 3),
        ),
        child: const Icon(Icons.add_rounded, size: 32),
      ),
      bottomNavigationBar: BottomNavBar(
        activeIndex: selectedIndex,
        onTap: _onNavBarTap,
      ),
    );
  }
}
