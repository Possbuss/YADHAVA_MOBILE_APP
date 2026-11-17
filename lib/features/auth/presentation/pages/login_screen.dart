import 'dart:async';
import 'dart:io';

import 'package:Yadhava/core/util/local_db_helper.dart';
import 'package:Yadhava/features/auth/presentation/widgets/custom_textfield.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/constants/color.dart';
import '../../../home/presentation/pages/home_page.dart';
import '../../../home/presentation/bloc/home/home_bloc.dart';
import '../../../customer/presentation/pages/customer_details/bloc/add_item_bloc.dart';
import 'package:intl/intl.dart';
import '../../../splash/data/getall_company_model.dart';
import '../../../splash/domain/repository.dart';
// import '../../../home/presentation/pages/home_screen.dart';

import '../../domain/login_repo.dart';
import '../bloc/login_bloc/login_bloc.dart';
import '../widgets/login_button.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  String? selectedRoute;
  String? selectedVehicle;
  String deviceId = "Fetching...";
  List<GetAllCompanyModel> _companies = const [];
  int? _selectedCompanyId;
  TextEditingController usernameController = TextEditingController();
  TextEditingController passwordController = TextEditingController();
  final GetLoginRepo loginRepo = GetLoginRepo();
  @override
  void initState() {
    super.initState();
    getDeviceId();
    _loadCompanies();

    //context.read<VehicleBloc>().add(GetVehicleList());
    //context.read<RouteBloc>().add(GetRouteEvent());
    //  GetAllCompanyModel? companyModel= companyListRepo.getCompanyListRepo() as GetAllCompanyModel?;
    // token=companyModel!.companyId;
  }

  Future<void> _loadCompanies() async {
    final db = LocalDbHelper();
    var companies = await db.getAllCompany();
    if (companies.isEmpty) {
      try {
        companies = await GetCompanyListRepo().getCompanyListRepo();
        if (companies.isNotEmpty) {
          await db.insertCompany(companies);
        }
      } catch (_) {
        // The hint remains visible; the next app start or refresh can retry.
      }
    }
    if (!mounted) return;
    setState(() {
      _companies = companies;
      _selectedCompanyId =
          companies.length == 1 ? companies.first.companyId : null;
    });
  }

  String _friendlyLoginError(String error) {
    final message = error.toLowerCase();
    if (message.contains('status code of 401') ||
        message.contains('unauthorized') ||
        message.contains('invalid login')) {
      return 'We could not sign you in. Please check the selected company, username, and password.';
    }
    if (message.contains('status code of 403') ||
        message.contains('forbidden')) {
      return 'Your account does not have access to the selected company. Please contact your administrator.';
    }
    if (message.contains('socket') || message.contains('connection')) {
      return 'Unable to connect to the server. Please check your network connection and try again.';
    }
    return 'Sign-in failed. Please try again or contact your administrator.';
  }

  //Future<int?> getFirstCompanyId() async {
  //  List<GetAllCompanyModel> companies =
  //      await companyListRepo.getStoredCompanyDetails();

  //  if (companies.isNotEmpty) {
  //    return companies.first.companyId;
  //  }
  //  return null;
  //}

  void onLoginPressed() async {
    final loginBloc = context.read<LoginBloc>(); // Cache context usage early
    if (_selectedCompanyId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a company.')),
      );
      return;
    }
    // if (selectedRoute == null || selectedVehicle == null) {
    //   ScaffoldMessenger.of(context).showSnackBar(
    //     const SnackBar(content: Text("Please select both route and vehicle")),
    //   );
    //   return;
    // }
    final loginData = {
      "companyId": _selectedCompanyId,
      "userName": usernameController.text.trim(),
      // "vehicleId": vehiclesId,
      // "routeId": routeId,
      "vehicleId": 0,
      "routeId": 0,
      "deviceId": deviceId,
      "userPassword": passwordController.text,
    };
    loginRepo.storeStringValue("USER_PSD", passwordController.text);
    loginBloc.add(LoginButtonPressed(loginData));

    ///print("Selected Route: $selectedRoute");
    //print("Selected Vehicle: $selectedVehicle");
  }

  Future<void> getDeviceId() async {
    final DeviceInfoPlugin deviceInfo = DeviceInfoPlugin();
    String id = "Unknown";

    if (Platform.isAndroid) {
      AndroidDeviceInfo androidInfo = await deviceInfo.androidInfo;
      id = androidInfo.id; // Android ID
    } else if (Platform.isIOS) {
      IosDeviceInfo iosInfo = await deviceInfo.iosInfo;
      id = iosInfo.identifierForVendor ?? "Unknown"; // iOS Device ID
    }

    setState(() {
      deviceId = id;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
          resizeToAvoidBottomInset: true, // Allow automatic resizing

          backgroundColor: Colour.pBackgroundBlack,
          body: BlocListener<LoginBloc, LoginState>(
            listener: (context, state) {
              if (state is LoginLoading) {
                // Show loading indicator
                showDialog(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) =>
                      const Center(child: CircularProgressIndicator()),
                );
              } else if (state is LoginLoaded) {
                // A user can have an old local catalogue/dashboard from a
                // previous session.  Always refresh both after login so new
                // products and today's transaction totals are immediately
                // available offline as well.
                context
                    .read<AddItemBloc>()
                    .add(const FetchProductMaster(forceRefresh: true));
                context.read<HomeBloc>().add(
                      HomeGetEvent(
                        DateFormat('yyyy-MM-dd').format(DateTime.now()),
                        forceRefresh: true,
                      ),
                    );
                // Keep bank and UPI payment details current for A4 and
                // thermal invoice printing. A failed refresh must not block
                // successful sign-in; the existing cache remains available.
                unawaited(
                  GetCompanyListRepo()
                      .refreshCompanyDetails(state.response.companyId)
                      .catchError((_) => null),
                );
                // A floating snackbar leaves a clear visual gap from the
                // bottom navigation. The home FAB is repositioned by the
                // Scaffold while this snackbar is visible.
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Login successful'),
                    behavior: SnackBarBehavior.floating,
                    margin: EdgeInsets.all(16),
                    duration: Duration(seconds: 3),
                  ),
                );
                Future.delayed(const Duration(milliseconds: 200), () {
                  if (context.mounted) {
                    Navigator.pushAndRemoveUntil(
                        context,
                        MaterialPageRoute(
                            builder: (context) => const HomePage()),
                        (route) => false);
                  }
                });
              } else if (state is LoginError) {
                Navigator.pop(context); // Close loading dialog
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  behavior: SnackBarBehavior.floating,
                  margin: const EdgeInsets.all(16),
                  content: Text(_friendlyLoginError(state.errorMessage)),
                ));
              }
            },
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24.0),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Welcome Back! 👋',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        "Welcome Back, You've been missed!",
                        style: TextStyle(
                          color: Colour.pGray,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 32),
                      DropdownButtonFormField<int>(
                        value: _selectedCompanyId,
                        isExpanded: true,
                        dropdownColor: const Color(0xFF252525),
                        style: const TextStyle(color: Colors.white),
                        icon: const Icon(Icons.keyboard_arrow_down_rounded,
                            color: Colors.white70),
                        decoration: InputDecoration(
                          labelText: 'Company',
                          labelStyle: TextStyle(color: Colors.white),
                          prefixIcon: const Icon(Icons.business_outlined,
                              color: Colour.pGray),
                          filled: true,
                          fillColor: const Color(0xFF222222),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 18),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                                color: Color(0xFF6F3BF5), width: 1.5),
                          ),
                        ),
                        hint: const Text('Select your company',
                            style: TextStyle(color: Colors.white70)),
                        items: _companies
                            .map((company) => DropdownMenuItem(
                                  value: company.companyId,
                                  child: Text(
                                    company.companyCode.isEmpty
                                        ? company.companyName
                                        : '${company.companyName} (${company.companyCode})',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ))
                            .toList(),
                        onChanged: (value) =>
                            setState(() => _selectedCompanyId = value),
                      ),
                      const SizedBox(height: 16),
                      CustomTextFormField(
                        controller: usernameController,
                        label: 'User name',
                        hintText: 'Enter user name',
                        isPassword: false,
                      ),
                      const SizedBox(height: 16),
                      CustomTextFormField(
                        controller: passwordController,
                        label: 'Password',
                        hintText: 'Enter password',
                        isPassword: true,
                      ),
                      // const SizedBox(height: 16),
                      // BlocBuilder<RouteBloc, RouteState>(
                      //   builder: (context, state) {
                      //     if (state is RouteLoading) {
                      //       return const CustomDropdown(
                      //         label: 'Route',
                      //         hint: 'Select Location',
                      //         options: [],
                      //       );
                      //     } else if (state is RouteLoaded) {
                      //       var data = state.route;
                      //       var routeIdList=state.routeIdList;
                      //       // List<String> route=[];
                      //       // for(int i=0;i<data.length;i++){
                      //       //   route.add(data[0].masterName);
                      //       // }
                      //       return CustomDropdown(
                      //         label: 'Route',
                      //         hint: 'Select Location',
                      //         options: data,
                      //         onChanged: (value) async{
                      //           SharedPreferences prefs = await SharedPreferences.getInstance();
                      //          setState(() {
                      //            selectedRoute = value;
                      //            prefs.setString('selected_route', value!);
                      //            int index = data.indexOf(selectedRoute!);
                      //            routeId=routeIdList[index];
                      //            print("Rrrrrrrrrrrrrrrrrrrrrrrr$selectedRoute");
                      //
                      //
                      //          });
                      //         },
                      //       );
                      //     } else if (state is RouteError) {
                      //       return const CustomDropdown(
                      //         label: 'Route',
                      //         hint: 'Select Location',
                      //         options: [],
                      //       );
                      //     } else {
                      //       return const CustomDropdown(
                      //         label: 'Route',
                      //         hint: 'Select Location',
                      //         options: [],
                      //       );
                      //     }
                      //   },
                      // ),
                      //
                      // const SizedBox(height: 16),
                      // BlocBuilder<VehicleBloc, VehicleState>(
                      //   builder: (context, state) {
                      //     if (state is VehicleLoading) {
                      //       return const CustomDropdown(
                      //         label: 'Vehicle',
                      //         hint: 'Loading vehicles...',
                      //         options: [],
                      //       );
                      //     } else if (state is VehicleLoaded) {
                      //       final vehicles = state.vehicles;
                      //       final vehicleId=state.vehicleId;
                      //       print('Vehicles Loaded: $vehicles');
                      //       return CustomDropdown(
                      //         label: 'Vehicle',
                      //         hint: 'Select Vehicle',
                      //         options: vehicles,
                      //         onChanged: (value) async{
                      //            SharedPreferences prefs = await SharedPreferences.getInstance();
                      //            setState(() {
                      //               prefs.setString('selected_vehicle', value!);
                      //            });
                      //
                      //           selectedVehicle = value;
                      //           int index = vehicles.indexOf(selectedVehicle!);
                      //            vehiclesId=vehicleId[index];
                      //         },
                      //       );
                      //     } else if (state is VehicleError) {
                      //       print('Error state: ${state.error}');
                      //       return const CustomDropdown(
                      //         label: 'Vehicle',
                      //         hint: 'Error loading vehicles',
                      //         options: ['No Items'],
                      //       );
                      //     } else {
                      //       return const CustomDropdown(
                      //         label: 'Vehicle',
                      //         hint: 'Select Vehicle',
                      //         options: [],
                      //       );
                      //     }
                      //   },
                      // ),
                      const SizedBox(height: 32),
                      LoginButton(
                        onPressed: onLoginPressed,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          )),
    );
  }
}
