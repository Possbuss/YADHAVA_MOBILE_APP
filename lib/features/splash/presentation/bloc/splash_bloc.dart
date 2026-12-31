import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/getall_company_model.dart';
import '../../domain/repository.dart';

part 'splash_event.dart';
part 'splash_state.dart';

class SplashBloc extends Bloc<SplashEvent, SplashState> {
  final GetCompanyListRepo companyListRepo;

  SplashBloc(this.companyListRepo) : super(SplashInitial()) {
    on<GetCompanyListEvent>(_onGetCompanyListEvent);
  }

  Future<void> _onGetCompanyListEvent(
    GetCompanyListEvent event,
    Emitter<SplashState> emit,
  ) async {
    emit(SplashLoading());
    try {
      final companies = await companyListRepo.refreshDirectory();
      emit(SplashLoaded(companies));
    } catch (ex) {
      emit(SplashError('An error occurred: ${ex.toString()}'));
    }
  }
}
