import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/util/session.dart';
import '../../../core/data/auth_storage.dart';
import '../../../core/data/company_session.dart';
import '../../auth/data/login_model.dart';
import '../../auth/domain/login_repo.dart';
import '../../auth/presentation/pages/login_screen.dart';
import '../../home/presentation/pages/home_page.dart';
import 'bloc/splash_bloc.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  final Session session = Session();
  final GetLoginRepo userRepo = GetLoginRepo();

  // String token='';
  @override
  void initState() {
    context.read<SplashBloc>().add(GetCompanyListEvent());

    Future.delayed(const Duration(seconds: 3), () => checkLoginStatus());

    super.initState();
  }

  Future<void> checkLoginStatus() async {
    try {
      LoginModel? responseModel = await userRepo.getUserLoginResponse();
      if (!mounted) return;
      if (responseModel != null) {
        String token = await session.tokenExpired();
        if (!mounted) return;
        if (token.isEmpty) {
          await AuthStorage().clearSessionData();
          CompanySession.refreshUi();
          return;
        }
        navigateToScreen(const HomePage());
      } else {
        navigateToScreen(const LoginScreen());
      }
    } catch (e) {
      if (CompanySession.active != null) {
        // This may be an expired token with no connection. Do not delete the
        // partition or show data under an unvalidated new session.
        await AuthStorage().clearSessionData();
        CompanySession.refreshUi();
      } else if (mounted) {
        navigateToScreen(const LoginScreen());
      }
    }
  }

  void navigateToScreen(Widget screen) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => screen),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        height: double.infinity,
        width: double.infinity,
        decoration: const BoxDecoration(color: Colors.white),
        child: BlocBuilder<SplashBloc, SplashState>(
          builder: (context, state) {
            if (state is SplashLoading) {
              return Center(child: Image.asset("assets/images/appLogo.jpeg"));
            } else if (state is SplashLoaded) {
              return Center(child: Image.asset("assets/images/appLogo.jpeg"));
            } else if (state is SplashError) {
              return const Icon(Icons.error);
            } else {
              return Container();
            }
          },
        ),
      ),
    );
  }
}
