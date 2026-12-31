import 'package:Yadhava/core/data/company_bloc.dart';
import 'package:Yadhava/core/util/local_db_helper.dart';
import 'package:Yadhava/features/auth/domain/login_repo.dart';
import 'package:Yadhava/features/route/presentation/bloc/route_detailed_bloc/route_detail_event.dart';
import 'package:Yadhava/features/route/presentation/bloc/route_detailed_bloc/route_detail_state.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../repository/route_history_repo.dart';

class RouteDetailsBloc extends CompanyBloc<RouteDetailsEvent, RouteDetailsState> {
  RouteRepo repository;

  RouteDetailsBloc(this.repository) : super(RouteDetailsInitial()) {
    on<FetchRouteDetails>(_onFetchRouteDetails);
  }

  Future<void> _onFetchRouteDetails(
      FetchRouteDetails event, Emitter<RouteDetailsState> emit) async {
    try {
      emit(RouteDetailsLoading());

      final db = LocalDbHelper();
      final login = await GetLoginRepo().getUserLoginResponse();
      final companyId = login?.companyId ?? 0;
      if (companyId <= 0) {
        emit(const RouteDetailsError('Login company details are unavailable.'));
        return;
      }

      final isEmpty = await db.isEmptyRouteHistoryDetails(
        event.salesManId,
        event.routeId,
        companyId,
        event.date,
      );

      if(!isEmpty){
        final routesDet = await db.getRouteHistoryDetails(
          event.date,
          event.routeId,
          event.salesManId,
          companyId,
        );
        if (routesDet.isEmpty) {
          emit(const RouteDetailsError("No route details found for the selected date."));
        } else {
          emit(RouteDetailsLoaded(routesDet));
        }
      }
      else{
        final routes = await repository.getRouteDetailedRepo(date: event.date,salesManId: event.salesManId);
        if (routes.isEmpty) {
          emit(const RouteDetailsError("No route details found for the selected date."));
        } else {
          await db.insertRouteHistoryDetails(routes);
          emit(RouteDetailsLoaded(routes));
        }
      }
    } catch (e) {
      emit(RouteDetailsError("Failed to fetch route details: $e"));
    }
  }

}
