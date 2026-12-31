import 'package:flutter_bloc/flutter_bloc.dart';

import 'company_session.dart';

/// Pins asynchronous event work to the scope that owned this bloc. Old events
/// cannot open the new company's DB, attach its token or repopulate its UI.
abstract class CompanyBloc<Event, State> extends Bloc<Event, State> {
  CompanyBloc(super.initialState);
  final CompanySession? _scope = CompanySession.captured;

  @override
  void on<E extends Event>(
    EventHandler<E, State> handler, {
    EventTransformer<E>? transformer,
  }) {
    super.on<E>((event, emit) async {
      final scope = _scope;
      if (scope == null || !scope.isCurrent) return;
      try {
        await scope.run(() async {
          await handler(event, emit);
        });
      } catch (_) {
        if (scope.isCurrent) rethrow;
      }
    }, transformer: transformer);
  }
}
