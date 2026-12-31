import 'package:Yadhava/core/data/company_bloc.dart';
import 'package:Yadhava/features/home/data/stockStsModel.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../domain/productStockRepo.dart';

part 'stock_list_event.dart';
part 'stock_list_state.dart';

class StockListBloc extends CompanyBloc<StockListEvent, StockListState> {
  final ProductStockRepo productStockrepo;
  List<ProductStock> _allstocks = [];
  StockListBloc(this.productStockrepo) : super(StockListInitial()) {
    on<StockListGetEvent>(_onGetStockListEvent);
  }
  Future<void> _onGetStockListEvent(
    StockListEvent event,
    Emitter<StockListState> emit,
  ) async {
    emit(StockListLoading());
    try {
      final response = await productStockrepo.getStockListRepo();
      if (response!.statusCode == 200 || response.statusCode == 201) {
        final data = response.data as List<dynamic>;
        final stocks = data.map((e) => ProductStock.fromJson(e)).toList();
        _allstocks = stocks;
        emit(StockListLoaded(stockList: _allstocks));
      } else {
        emit(StockListError(
            message:
                'Failed to fetch Stock data. Status code: ${response.statusCode}'));
      }
    } catch (ex) {
      emit(StockListError(message: 'An error occurred: ${ex.toString()}'));
    }
  }
}
