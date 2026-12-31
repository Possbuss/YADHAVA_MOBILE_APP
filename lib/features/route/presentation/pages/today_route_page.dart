import 'package:Yadhava/core/data/company_session.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/constants/color.dart';
import '../../../../core/util/local_db_helper.dart';
import '../../../auth/domain/login_repo.dart';
import '../../../customer/data/route_map_client_model.dart';
import '../../../customer/domain/client_repo.dart';

class TodayRoutePage extends StatefulWidget {
  const TodayRoutePage({super.key});

  @override
  State<TodayRoutePage> createState() => _TodayRoutePageState();
}

class _TodayRoutePageState extends State<TodayRoutePage> {
  final CompanySession _companyScope = CompanySession.require();
  List<RouteMapClientModel> _clients = [];
  bool _loading = true;
  String _routeName = '';

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    if (!_companyScope.isCurrent) return;
    if (mounted) setState(() => _loading = true);
    try {
      final login = await _companyScope.run(() => GetLoginRepo().getUserLoginResponse());
      if (!_companyScope.isCurrent) return;
      if (login == null) throw StateError('No signed-in user');
      _routeName = login.routeName;
      List<RouteMapClientModel> clients = [];
      try {
        final response = await _companyScope.run(() => GetClientListRepo().getTodayRouteStatus(
          login.companyId,
          login.routeId,
          DateTime.now(),
        ));
        final data = response?.data;
        if (response?.statusCode == 200 && data is List) {
          clients = data
              .map((row) => RouteMapClientModel.fromJson(
                  Map<String, dynamic>.from(row as Map)))
              .toList();
        }
      } catch (_) {
        // Route customers remain available from the local customer cache.
      }
      if (clients.isEmpty) {
        final cached =
            await _companyScope.run(() => LocalDbHelper().getClients(login.routeId, login.companyId));
        clients = cached
            .where((client) => client.id != null)
            .map((client) => RouteMapClientModel(
                  clientId: client.id!,
                  clientName: client.name ?? '',
                  routeId: client.routeId ?? login.routeId,
                  routeName: client.routeName ?? login.routeName,
                  invoiceDate: '',
                  sortOrder: client.clientSortOrder ?? 0,
                  profilePicUrl: client.profilePicUrl ?? '',
                  latitude: client.latitude ?? 0,
                  longitude: client.longitude ?? 0,
                ))
            .toList();
      }
      clients.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      if (mounted) setState(() => _clients = clients);
    } catch (_) {
      // Old company response discarded; current screen will retry.
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colour.pBackgroundBlack,
        appBar: AppBar(
          title: const Text('Today Route'),
          actions: [
            IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh))
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _refresh,
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  itemCount: _clients.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                DateFormat('EEEE, d MMM yyyy')
                                    .format(DateTime.now()),
                                style: const TextStyle(color: Colors.white70)),
                            if (_routeName.isNotEmpty)
                              Text(_routeName,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold)),
                            Text(
                                '${_clients.length} customers on today\'s route',
                                style: const TextStyle(color: Colors.white70)),
                          ],
                        ),
                      );
                    }
                    final client = _clients[index - 1];
                    final normalizedStatus = client.status.toLowerCase();
                    final visited = normalizedStatus == 'completed' ||
                        client.invoiceDate.isNotEmpty;
                    final isNext = normalizedStatus == 'next';
                    final statusLabel = visited
                        ? 'Completed'
                        : isNext
                            ? 'Next'
                            : 'Pending';
                    // Solid dark colours keep status text legible in the
                    // dark theme while distinguishing each route state.
                    final statusColor = visited
                        ? Colors.green.shade700
                        : isNext
                            ? Colors.orange.shade800
                            : Colors.blueGrey.shade700;
                    return Card(
                      color: Colour.pContainerBlack,
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: statusColor,
                          child: Text(index.toString(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              )),
                        ),
                        title: Text(client.clientName,
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          visited
                              ? (client.activityTime.isNotEmpty
                                  ? 'Activity: ${client.activityType} · ${client.activityTime}'
                                  : 'Billed: ${client.invoiceDate}')
                              : 'No activity today',
                          style: TextStyle(color: statusColor),
                        ),
                        trailing: Chip(
                          label: Text(statusLabel),
                          labelStyle: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                          backgroundColor: statusColor,
                          side: BorderSide(color: statusColor),
                        ),
                      ),
                    );
                  },
                ),
              ),
      );
}
