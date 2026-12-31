import 'package:Yadhava/core/data/company_bloc.dart';
import 'package:Yadhava/features/home/data/home_data.dart';
import 'package:Yadhava/features/home/domain/homerepo.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';

import '../../../../../core/util/local_db_helper.dart';

part 'home_event.dart';
part 'home_state.dart';

class HomeBloc extends CompanyBloc<HomeEvent, HomeState> {
  final HomeRepository homeRepository;

  late MobileAppSalesDashBoardHome _mobileAppSalesDashBoardHome;

  HomeBloc(this.homeRepository) : super(HomeStateInitial()) {
    on<HomeGetEvent>(_onGetHomeData);
  }

  Future<void> _onGetHomeData(
    HomeGetEvent event,
    Emitter<HomeState> emit,
  ) async {
    emit(HomeStateLoading());
    try {
      final db = LocalDbHelper();
      bool isLocalEmpty = await db.isEmptySalesTransactions();

      if (!isLocalEmpty && event.forceRefresh == false) {
        _mobileAppSalesDashBoardHome = await _loadCachedHomeData(db);
        emit(HomeStateLoaded(homeData: _mobileAppSalesDashBoardHome));
        return;
      } else {
        final response = await homeRepository.fetchMobileAppSalesDashBoardHome(
          date: event.date,
        );

        if (response!.statusCode == 200 || response.statusCode == 201) {
          _mobileAppSalesDashBoardHome =
              MobileAppSalesDashBoardHome.fromJson(response.data);

          await db.clearCashCreditDetails();
          await db.clearCashSummary();
          await db.clearProductStocks();
          await db.clearCreditSummary();
          await db.clearSalesSummary();
          await db.clearTransactions();

          await db.insertCashCreditDetails(_mobileAppSalesDashBoardHome
                  .salesInvoiceCollectionCreditCashCustomerImports ??
              []);
          await db.insertCashSummary(
              _mobileAppSalesDashBoardHome.mobileAppSalesCash ?? []);
          await db.insertCreditSummary(
              _mobileAppSalesDashBoardHome.mobileAppSalesCredit ?? []);
          await db.insertSalesSummary(
              _mobileAppSalesDashBoardHome.mobileAppSales ?? []);
          await db.insertProductStocks(
              _mobileAppSalesDashBoardHome.mobileAppStockBalanceVans ?? []);
          await db.insertTransactions(
              _mobileAppSalesDashBoardHome.mobileAppSalesDashBoard ?? []);

          emit(HomeStateLoaded(homeData: _mobileAppSalesDashBoardHome));
          return;
        } else {
          emit(HomeStateError(message: 'Invalid response from server'));
        }
      }
    } catch (ex) {
      final db = LocalDbHelper();
      if (!await db.isEmptySalesTransactions()) {
        _mobileAppSalesDashBoardHome = await _loadCachedHomeData(db);
        emit(HomeStateLoaded(homeData: _mobileAppSalesDashBoardHome));
      } else {
        emit(HomeStateError(message: ex.toString()));
      }
    }
  }

  Future<MobileAppSalesDashBoardHome> _loadCachedHomeData(
      LocalDbHelper db) async {
    return MobileAppSalesDashBoardHome(
      mobileAppStockBalanceVans: await db.getProductStocks(),
      mobileAppSales: await db.getSalesSummary(),
      mobileAppSalesCash: await db.getCashSummary(),
      mobileAppSalesCredit: await db.getCreditSummary(),
      mobileAppSalesDashBoard: await db.getTransactions(),
      salesInvoiceCollectionCreditCashCustomerImports:
          await db.getCashCreditDetails(),
    );
  }
}
