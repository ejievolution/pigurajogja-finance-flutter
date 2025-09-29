import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intl/intl.dart';
import 'package:flutter/foundation.dart';

// URL base untuk API Laravel Anda
const String API_URL = 'https://api.pigurajogja.com/api';

//==============================================================================
// 1. MODELS - Representasi data dari API
//==============================================================================

class User {
  final int id;
  final String name;
  final String email;

  User({required this.id, required this.name, required this.email});

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'],
      name: json['name'],
      email: json['email'],
    );
  }
}

class Transaction {
  final int id;
  final String date;
  final String type;
  final String description;
  final double amount;

  Transaction({
    required this.id,
    required this.date,
    required this.type,
    required this.description,
    required this.amount,
  });

  factory Transaction.fromJson(Map<String, dynamic> json) {
    return Transaction(
      id: json['id'],
      date: json['date'],
      type: json['type'],
      description: json['description'],
      amount: double.parse(json['amount'].toString()),
    );
  }
}

class BusinessMonth {
  final int id;
  final String monthName;
  final int year;
  final DateTime startDate;
  final DateTime endDate;

  BusinessMonth({
    required this.id,
    required this.monthName,
    required this.year,
    required this.startDate,
    required this.endDate,
  });

  factory BusinessMonth.fromJson(Map<String, dynamic> json) {
    return BusinessMonth(
      id: json['id'] ?? 0,
      monthName: json['month_name'] ?? '',
      year: json['year'] ?? 0,
      startDate: DateTime.tryParse(json['start_date'] ?? '') ?? DateTime(2000),
      endDate: DateTime.tryParse(json['end_date'] ?? '') ?? DateTime(2000),
    );
  }

  // PENAMBAHAN: Override operator '==' dan hashCode untuk perbandingan objek yang benar.
  // Ini penting agar perbandingan seperti 'months.contains(_selectedMonth)' bekerja sesuai harapan.
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BusinessMonth && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}


class Report {
  final double income;
  final double expense;
  final double grandTotal;

  Report({required this.income, required this.expense, required this.grandTotal});

  factory Report.fromJson(Map<String, dynamic> json) {
    return Report(
      income: double.parse(json['income'].toString()),
      expense: double.parse(json['expense'].toString()),
      grandTotal: double.parse(json['grand_total'].toString()),
    );
  }
}


//==============================================================================
// 2. SERVICES - Logika untuk berkomunikasi dengan API
//==============================================================================

class ApiService {
  // Fungsi untuk menyimpan token
  Future<void> _saveToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('jwt_token', token);
  }

  // Fungsi untuk mengambil token
  Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('jwt_token');
  }

  // Fungsi untuk menghapus token (logout)
  Future<void> _deleteToken() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('jwt_token');
  }
  
  // Fungsi untuk mendapatkan headers dengan token
  Future<Map<String, String>> _getHeaders() async {
      final token = await getToken();
      return {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Authorization': 'Bearer $token',
      };
  }

  // Fungsi Login
  Future<String> login(String email, String password) async {
    final response = await http.post(
      Uri.parse('$API_URL/login'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'email': email, 'password': password}),
    );
    debugPrint('API login: ${response.body}');
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final token = data['access_token'];
      await _saveToken(token);
      return token;
    } else {
      throw Exception('Failed to login. Status code: ${response.statusCode}');
    }
  }

  // Fungsi Logout
  Future<void> logout() async {
    try {
      final headers = await _getHeaders();
      final response = await http.post(
        Uri.parse('$API_URL/logout'),
        headers: headers,
      );
      debugPrint('API logout: ${response.body}');
    } catch(e) {
      // Abaikan error jika logout gagal (misal token sudah expired), yang penting token lokal dihapus
    } finally {
      await _deleteToken();
    }
  }

  // Fungsi untuk mendapatkan Laporan
  Future<Report> getReport(int monthId) async {
      final headers = await _getHeaders();
      final response = await http.get(
          Uri.parse('$API_URL/report?month_id=$monthId'),
          headers: headers,
      );
      debugPrint('API getReport: ${response.body}');
      if (response.statusCode == 200) {
          return Report.fromJson(jsonDecode(response.body));
      } else {
          throw Exception('Failed to load report');
      }
  }

  // Fungsi untuk mendapatkan daftar Bulan Bisnis
  Future<List<BusinessMonth>> getBusinessMonths() async {
    final headers = await _getHeaders();
    final response = await http.get(Uri.parse('$API_URL/business-months'), headers: headers);
    debugPrint('API getBusinessMonths: ${response.body}');
    if (response.statusCode == 200) {
      List<dynamic> data = jsonDecode(response.body);
      return data.map((json) => BusinessMonth.fromJson(json)).toList();
    } else {
      throw Exception('Failed to load business months');
    }
  }

  // Fungsi untuk mendapatkan History Transaksi
  Future<List<Transaction>> getTransactions(int monthId) async {
      final headers = await _getHeaders();
      final response = await http.get(Uri.parse('$API_URL/transactions?month_id=$monthId'), headers: headers);
      debugPrint('API getTransactions: ${response.body}');
      if (response.statusCode == 200) {
          List<dynamic> data = jsonDecode(response.body)['data']; // Sesuaikan jika ada paginasi
          return data.map((json) => Transaction.fromJson(json)).toList();
      } else {
          throw Exception('Failed to load transactions');
      }
  }
  
  // Fungsi untuk menambah Transaksi
  Future<void> addTransaction(Map<String, dynamic> transactionData) async {
      final headers = await _getHeaders();
      final response = await http.post(
          Uri.parse('$API_URL/transactions'),
          headers: headers,
          body: jsonEncode(transactionData),
      );
      debugPrint('API addTransaction: ${response.body}');
      if (response.statusCode != 201) {
          throw Exception('Failed to add transaction');
      }
  }

  // Fungsi untuk mengedit Transaksi
  Future<void> updateTransaction(int id, Map<String, dynamic> transactionData) async {
      final headers = await _getHeaders();
      final response = await http.put(
          Uri.parse('$API_URL/transactions/$id'),
          headers: headers,
          body: jsonEncode(transactionData),
      );
      debugPrint('API updateTransaction: ${response.body}');
      if (response.statusCode != 200) {
          throw Exception('Failed to update transaction');
      }
  }

  // Fungsi untuk menghapus Transaksi
  Future<void> deleteTransaction(int id) async {
      final headers = await _getHeaders();
      final response = await http.delete(
          Uri.parse('$API_URL/transactions/$id'),
          headers: headers,
      );
      debugPrint('API deleteTransaction: ${response.body}');
      if (response.statusCode != 200) {
          throw Exception('Failed to delete transaction');
      }
  }

  // Fungsi untuk menambah Bulan Bisnis
  Future<void> addBusinessMonth(Map<String, dynamic> data) async {
    final headers = await _getHeaders();
    final response = await http.post(
      Uri.parse('$API_URL/business-months'),
      headers: headers,
      body: jsonEncode(data),
    );
    // PERBAIKAN: Menghapus backslash (\) yang tidak perlu
    debugPrint('API addBusinessMonth: ${response.body}');
    if (response.statusCode != 201) {
      throw Exception('Gagal menambah bulan bisnis: ${response.body}');
    }
  }

  // Fungsi untuk mengedit Bulan Bisnis
  Future<void> updateBusinessMonth(int id, Map<String, dynamic> data) async {
    final headers = await _getHeaders();
    final response = await http.put(
      Uri.parse('$API_URL/business-months/$id'),
      headers: headers,
      body: jsonEncode(data),
    );
    debugPrint('API updateBusinessMonth: ${response.body}');
    if (response.statusCode != 200) {
      throw Exception('Gagal mengedit bulan bisnis: ${response.body}');
    }
  }
}

//==============================================================================
// 3. BLOC - Logika Bisnis dan State Management
//==============================================================================

//------------------------------------------------------------------------------
// Auth BLoC
//------------------------------------------------------------------------------
abstract class AuthEvent {}
class AuthLoginRequested extends AuthEvent {
  final String email;
  final String password;
  AuthLoginRequested({required this.email, required this.password});
}
class AuthLogoutRequested extends AuthEvent {}
class AuthCheckStatus extends AuthEvent {}

abstract class AuthState {}
class AuthInitial extends AuthState {}
class AuthLoading extends AuthState {}
class Authenticated extends AuthState {}
class Unauthenticated extends AuthState {}
class AuthFailure extends AuthState {
  final String error;
  AuthFailure({required this.error});
}

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  final ApiService apiService;

  AuthBloc({required this.apiService}) : super(AuthInitial()) {
    on<AuthCheckStatus>((event, emit) async {
      final token = await apiService.getToken();
      if (token != null) {
        // Disini bisa ditambahkan validasi token ke endpoint /me jika perlu
        emit(Authenticated());
      } else {
        emit(Unauthenticated());
      }
    });

    on<AuthLoginRequested>((event, emit) async {
      emit(AuthLoading());
      try {
        await apiService.login(event.email, event.password);
        emit(Authenticated());
      } catch (e) {
        emit(AuthFailure(error: 'Login Gagal. Periksa kembali email dan password.'));
      }
    });

    on<AuthLogoutRequested>((event, emit) async {
      emit(AuthLoading());
      await apiService.logout();
      emit(Unauthenticated());
    });
  }
}

//------------------------------------------------------------------------------
// Report BLoC
//------------------------------------------------------------------------------
abstract class ReportEvent {}
class FetchReport extends ReportEvent {
    final int monthId;
    FetchReport(this.monthId);
}

abstract class ReportState {}
class ReportInitial extends ReportState {}
class ReportLoading extends ReportState {}
class ReportLoaded extends ReportState {
    final Report report;
    ReportLoaded(this.report);
}
class ReportError extends ReportState {
    final String message;
    ReportError(this.message);
}

class ReportBloc extends Bloc<ReportEvent, ReportState> {
    final ApiService apiService;

    ReportBloc({required this.apiService}) : super(ReportInitial()) {
        on<FetchReport>((event, emit) async {
            emit(ReportLoading());
            try {
                final report = await apiService.getReport(event.monthId);
                emit(ReportLoaded(report));
            } catch (e) {
                emit(ReportError(e.toString()));
            }
        });
    }
}

//------------------------------------------------------------------------------
// Business Month BLoC
//------------------------------------------------------------------------------
abstract class BusinessMonthEvent {}
class FetchBusinessMonths extends BusinessMonthEvent {}

abstract class BusinessMonthState {}
class BusinessMonthInitial extends BusinessMonthState {}
class BusinessMonthLoading extends BusinessMonthState {}
class BusinessMonthLoaded extends BusinessMonthState {
    final List<BusinessMonth> months;
    BusinessMonthLoaded(this.months);
}
class BusinessMonthError extends BusinessMonthState {
    final String message;
    BusinessMonthError(this.message);
}

class BusinessMonthBloc extends Bloc<BusinessMonthEvent, BusinessMonthState> {
    final ApiService apiService;

    BusinessMonthBloc({required this.apiService}) : super(BusinessMonthInitial()) {
        on<FetchBusinessMonths>((event, emit) async {
            emit(BusinessMonthLoading());
            try {
                final months = await apiService.getBusinessMonths();
                emit(BusinessMonthLoaded(months));
            } catch (e) {
                emit(BusinessMonthError(e.toString()));
            }
        });
    }
}

//------------------------------------------------------------------------------
// Transaction BLoC
//------------------------------------------------------------------------------
abstract class TransactionEvent {}
class FetchTransactions extends TransactionEvent {
    final int monthId;
    FetchTransactions(this.monthId);
}
class AddTransaction extends TransactionEvent {
    final Map<String, dynamic> data;
    AddTransaction(this.data);
}
class UpdateTransaction extends TransactionEvent {
    final int id;
    final Map<String, dynamic> data;
    UpdateTransaction(this.id, this.data);
}
class DeleteTransaction extends TransactionEvent {
    final int id;
    DeleteTransaction(this.id);
}


abstract class TransactionState {}
class TransactionInitial extends TransactionState {}
class TransactionLoading extends TransactionState {}
class TransactionLoaded extends TransactionState {
    final List<Transaction> transactions;
    TransactionLoaded(this.transactions);
}
class TransactionError extends TransactionState {
    final String message;
    TransactionError(this.message);
}
class TransactionSuccess extends TransactionState {
    final String message;
    TransactionSuccess(this.message);
}


class TransactionBloc extends Bloc<TransactionEvent, TransactionState> {
    final ApiService apiService;
    
    TransactionBloc({required this.apiService}) : super(TransactionInitial()) {
        on<FetchTransactions>((event, emit) async {
            emit(TransactionLoading());
            try {
                final transactions = await apiService.getTransactions(event.monthId);
                emit(TransactionLoaded(transactions));
            } catch(e) {
                emit(TransactionError(e.toString()));
            }
        });

        on<AddTransaction>((event, emit) async {
            try {
                await apiService.addTransaction(event.data);
                emit(TransactionSuccess("Transaksi berhasil ditambahkan!"));
            } catch (e) {
                emit(TransactionError(e.toString()));
            }
        });

        on<UpdateTransaction>((event, emit) async {
            try {
                await apiService.updateTransaction(event.id, event.data);
                emit(TransactionSuccess("Transaksi berhasil diperbarui!"));
            } catch (e) {
                emit(TransactionError(e.toString()));
            }
        });

        on<DeleteTransaction>((event, emit) async {
            try {
                await apiService.deleteTransaction(event.id);
                emit(TransactionSuccess("Transaksi berhasil dihapus!"));
            } catch (e) {
                emit(TransactionError(e.toString()));
            }
        });
    }
}

//==============================================================================
// 4. MAIN APP & ROUTING
//==============================================================================

void main() {
  runApp(const PiguraJogjaApp());
}

class PiguraJogjaApp extends StatelessWidget {
  const PiguraJogjaApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Menyediakan semua BLoC dan Service di level tertinggi aplikasi
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider(create: (context) => ApiService()),
      ],
      child: MultiBlocProvider(
        providers: [
          BlocProvider(
            create: (context) => AuthBloc(apiService: context.read<ApiService>())..add(AuthCheckStatus()),
          ),
          BlocProvider(
            create: (context) => ReportBloc(apiService: context.read<ApiService>()),
          ),
          BlocProvider(
            create: (context) => BusinessMonthBloc(apiService: context.read<ApiService>()),
          ),
           BlocProvider(
            create: (context) => TransactionBloc(apiService: context.read<ApiService>()),
          ),
        ],
        child: MaterialApp(
          title: 'PIGURA JOGJA Finance',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            primarySwatch: Colors.blue,
            visualDensity: VisualDensity.adaptivePlatformDensity,
            appBarTheme: const AppBarTheme(
              backgroundColor: Colors.blue,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
          ),
          home: const AuthWrapper(),
        ),
      ),
    );
  }
}

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    // Widget ini berfungsi sebagai gerbang utama,
    // mengecek status otentikasi dan mengarahkan ke halaman yang sesuai.
    return BlocConsumer<AuthBloc, AuthState>(
      listener: (context, state) {
        if (state is AuthFailure) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(state.error)));
        }
      },
      builder: (context, state) {
        if (state is Authenticated) {
          return const MainScreen();
        }
        if (state is Unauthenticated || state is AuthFailure) {
          return const LoginScreen();
        }
        return const Scaffold(
          body: Center(child: CircularProgressIndicator()),
        );
      },
    );
  }
}

//==============================================================================
// 5. VIEWS / SCREENS
//------------------------------------------------------------------------------
// Login Screen
//------------------------------------------------------------------------------
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  _LoginScreenState createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1565C0), Color(0xFF42A5F5)],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Card(
              elevation: 8,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: 28.0, vertical: 40.0),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'PIGURA JOGJA',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1565C0),
                        ),
                      ),
                      const Text(
                        'Finance App',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          color: Colors.blueGrey,
                        ),
                      ),
                      const SizedBox(height: 32),
                      const Text(
                        'Selamat Datang',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Silakan masuk untuk melanjutkan',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          color: Colors.grey,
                        ),
                      ),
                      const SizedBox(height: 32),
                      TextFormField(
                        controller: _emailController,
                        decoration: InputDecoration(
                          labelText: 'Email',
                          hintText: 'Masukkan email Anda',
                          prefixIcon: const Icon(Icons.email_outlined,
                              color: Color(0xFF1565C0)),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12)),
                          filled: true,
                          fillColor: Colors.grey[100],
                        ),
                        validator: (v) =>
                            v!.isEmpty ? 'Email wajib diisi' : null,
                        keyboardType: TextInputType.emailAddress,
                      ),
                      const SizedBox(height: 18),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: true,
                        decoration: InputDecoration(
                          labelText: 'Password',
                          hintText: 'Masukkan password Anda',
                          prefixIcon: const Icon(Icons.lock_outline,
                              color: Color(0xFF1565C0)),
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12)),
                          filled: true,
                          fillColor: Colors.grey[100],
                        ),
                        validator: (v) =>
                            v!.isEmpty ? 'Password wajib diisi' : null,
                      ),
                      const SizedBox(height: 28),
                      BlocBuilder<AuthBloc, AuthState>(
                        builder: (context, state) {
                          return ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1565C0),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                              padding:
                                  const EdgeInsets.symmetric(vertical: 16),
                              elevation: 5,
                            ),
                            onPressed: state is AuthLoading
                                ? null
                                : () {
                                    if (_formKey.currentState!.validate()) {
                                      context.read<AuthBloc>().add(
                                          AuthLoginRequested(
                                        email: _emailController.text,
                                        password: _passwordController.text,
                                      ));
                                    }
                                  },
                            child: state is AuthLoading
                                ? const SizedBox(
                                    height: 20,
                                    width: 20,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 3, color: Colors.white),
                                  )
                                : const Text(
                                    'LOGIN',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                      letterSpacing: 1.2,
                                    ),
                                  ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

//------------------------------------------------------------------------------
// Main Screen (With Bottom Navigation)
//------------------------------------------------------------------------------
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  _MainScreenState createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _selectedIndex = 0;

  static final List<Widget> _widgetOptions = <Widget>[
    const ReportScreen(),
    const AddTransactionScreen(),
    const HistoryScreen(),
    const SettingsScreen(),
  ];

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _widgetOptions.elementAt(_selectedIndex),
      bottomNavigationBar: BottomNavigationBar(
        items: const <BottomNavigationBarItem>[
          BottomNavigationBarItem(
            icon: Icon(Icons.bar_chart),
            label: 'Laporan',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.add_circle),
            label: 'Tambah Data',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.history),
            label: 'Histori',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings),
            label: 'Pengaturan',
          ),
        ],
        currentIndex: _selectedIndex,
        selectedItemColor: Colors.blue[800],
        unselectedItemColor: Colors.grey,
        onTap: _onItemTapped,
        type: BottomNavigationBarType.fixed,
      ),
    );
  }
}

//------------------------------------------------------------------------------
// Report Screen
//------------------------------------------------------------------------------
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  BusinessMonth? _selectedMonth;

  @override
  void initState() {
    super.initState();
    context.read<BusinessMonthBloc>().add(FetchBusinessMonths());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FB),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.only(top: 48, left: 24, right: 24, bottom: 32),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF1565C0), Color(0xFF42A5F5)],
                  ),
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(36),
                    bottomRight: Radius.circular(36),
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x22000000),
                      offset: Offset(0, 8),
                      blurRadius: 24,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Laporan Bulanan',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 0.5,
                        shadows: [
                          Shadow(
                            color: Colors.black26,
                            offset: Offset(0, 2),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    BlocBuilder<BusinessMonthBloc, BusinessMonthState>(
                      builder: (context, state) {
                        if (state is BusinessMonthLoaded) {
                          // PERUBAHAN: Urutkan bulan berdasarkan ID untuk memastikan yang terbaru (ID tertinggi) ada di akhir.
                          final months = state.months..sort((a, b) => a.id.compareTo(b.id));
                          // Logika untuk memilih bulan terbaru secara otomatis
                          if (months.isNotEmpty && _selectedMonth == null) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (mounted) {
                                setState(() {
                                  _selectedMonth = months.last;
                                });
                                context.read<ReportBloc>().add(FetchReport(_selectedMonth!.id));
                              }
                            });
                          }
                          return DropdownButtonFormField<BusinessMonth>(
                            value: _selectedMonth,
                            items: months.map((m) => DropdownMenuItem(
                              value: m,
                              child: Text(
                                '${m.monthName.toUpperCase()} (${DateFormat('dd-MM-yyyy').format(m.startDate)} s/d ${DateFormat('dd-MM-yyyy').format(m.endDate)})',
                                style: const TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0.2),
                              ),
                            )).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() {
                                  _selectedMonth = val;
                                });
                                context.read<ReportBloc>().add(FetchReport(val.id));
                              }
                            },
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: Colors.white,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide.none,
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: const BorderSide(color: Colors.blueAccent, width: 2),
                              ),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            ),
                            dropdownColor: Colors.white,
                            icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.black54),
                          );
                        } else if (state is BusinessMonthLoading) {
                          return const Center(child: CircularProgressIndicator(color: Colors.white));
                        } else {
                          return const Text("Memuat data bulan bisnis...", style: TextStyle(color: Colors.white));
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20.0),
                child: BlocBuilder<ReportBloc, ReportState>(
                  builder: (context, state) {
                    if (state is ReportLoaded) {
                      return _buildReportCard(state.report);
                    }
                    if (state is ReportError) {
                      return Center(child: Text('Gagal memuat laporan: ${state.message}'));
                    }
                    if (state is ReportLoading) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    return const Center(child: Text("Pilih bulan bisnis untuk melihat laporan."));
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildReportCard(Report report) {
    final currencyFormatter = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    return Card(
      elevation: 10,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      color: Colors.white,
      margin: const EdgeInsets.only(top: 8, bottom: 24),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32.0, horizontal: 24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildReportRow(
              'Pemasukan',
              currencyFormatter.format(report.income),
              Icons.arrow_downward,
              Colors.green[700]!,
              bgColor: Colors.green[50],
              borderColor: Colors.green[300],
            ),
            const SizedBox(height: 18),
            _buildReportRow(
              'Pengeluaran',
              currencyFormatter.format(report.expense),
              Icons.arrow_upward,
              Colors.red[700]!,
              bgColor: Colors.red[50],
              borderColor: Colors.red[300],
            ),
            const SizedBox(height: 18),
            Container(
              decoration: BoxDecoration(
                color: Colors.blue[50],
                borderRadius: BorderRadius.circular(14),
              ),
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 14),
              child: _buildReportRow(
                'Saldo Akhir',
                currencyFormatter.format(report.grandTotal),
                Icons.account_balance_wallet,
                Colors.blue[800]!,
                isBold: true,
                isBig: true,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReportRow(String title, String amount, IconData icon, Color color, {bool isBold = false, bool isBig = false, Color? bgColor, Color? borderColor}) {
    return Container(
      decoration: borderColor != null
          ? BoxDecoration(
              color: bgColor ?? Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor, width: 1.5),
            )
          : (bgColor != null
              ? BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(12),
                )
              : null),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      child: Row(
        children: [
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
            ),
            padding: const EdgeInsets.all(10),
            child: Icon(icon, color: color, size: isBig ? 32 : 24),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: isBig ? 18 : 16,
                fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
                color: isBold ? color : Colors.blueGrey[800],
              ),
            ),
          ),
          Text(
            amount,
            style: TextStyle(
              fontSize: isBig ? 20 : 16,
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}


//------------------------------------------------------------------------------
// Add Transaction Screen
//------------------------------------------------------------------------------
class AddTransactionScreen extends StatefulWidget {
  const AddTransactionScreen({super.key});

  @override
  _AddTransactionScreenState createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _descriptionController = TextEditingController();
  final _amountController = TextEditingController();
  DateTime _selectedDate = DateTime.now();
  String _transactionType = 'pemasukan';

  void _resetForm() {
    _formKey.currentState?.reset();
    _descriptionController.clear();
    _amountController.clear();
    setState(() {
      _selectedDate = DateTime.now();
      _transactionType = 'pemasukan';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tambah Data')),
      backgroundColor: const Color(0xFFF6F8FB),
      body: BlocListener<TransactionBloc, TransactionState>(
        listener: (context, state) {
          if (state is TransactionSuccess) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(state.message), backgroundColor: Colors.green));
            _resetForm(); // Reset form setelah sukses
          } else if (state is TransactionError) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(SnackBar(content: Text(state.message), backgroundColor: Colors.red));
          }
        },
        child: Center(
          child: SingleChildScrollView(
            child: Card(
              elevation: 8,
              margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _descriptionController,
                        decoration: InputDecoration(
                          labelText: 'Keterangan',
                          prefixIcon: const Icon(Icons.description),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          filled: true,
                          fillColor: Colors.blue[50],
                        ),
                        validator: (value) => value!.isEmpty ? 'Keterangan tidak boleh kosong' : null,
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: InkWell(
                              onTap: () async {
                                final DateTime? picked = await showDatePicker(
                                    context: context,
                                    initialDate: _selectedDate,
                                    firstDate: DateTime(2020),
                                    lastDate: DateTime(2030));
                                if (picked != null && picked != _selectedDate) {
                                  setState(() {
                                    _selectedDate = picked;
                                  });
                                }
                              },
                              child: InputDecorator(
                                decoration: InputDecoration(
                                  labelText: 'Tanggal',
                                  prefixIcon: const Icon(Icons.date_range),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                  filled: true,
                                  fillColor: Colors.blue[50],
                                ),
                                child: Text(DateFormat('dd-MM-yyyy').format(_selectedDate)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 3,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Tipe Transaksi', style: TextStyle(fontWeight: FontWeight.w600)),
                                Row(
                                  children: [
                                    Radio<String>(
                                      value: 'pemasukan',
                                      groupValue: _transactionType,
                                      onChanged: (val) {
                                        setState(() => _transactionType = val!);
                                      },
                                    ),
                                    const Text('Masuk'),
                                    const Spacer(),
                                    Radio<String>(
                                      value: 'pengeluaran',
                                      groupValue: _transactionType,
                                      onChanged: (val) {
                                        setState(() => _transactionType = val!);
                                      },
                                    ),
                                    const Text('Keluar'),
                                    const Spacer(),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _amountController,
                        decoration: InputDecoration(
                          labelText: 'Nominal',
                          prefixIcon: const Icon(Icons.attach_money),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          filled: true,
                          fillColor: Colors.blue[50],
                        ),
                        keyboardType: TextInputType.number,
                        validator: (value) => value!.isEmpty ? 'Nominal tidak boleh kosong' : null,
                      ),
                      const SizedBox(height: 28),
                      BlocBuilder<TransactionBloc, TransactionState>(
                        builder: (context, state) {
                          return ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF1565C0),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              padding: const EdgeInsets.symmetric(vertical: 16),
                            ),
                            onPressed: state is TransactionLoading
                                ? null
                                : () {
                                    if (_formKey.currentState!.validate()) {
                                      final data = {
                                        'date': DateFormat('yyyy-MM-dd').format(_selectedDate),
                                        'description': _descriptionController.text,
                                        'type': _transactionType,
                                        'amount': _amountController.text,
                                      };
                                      context.read<TransactionBloc>().add(AddTransaction(data));
                                    }
                                  },
                            child: state is TransactionLoading
                                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : const Text('SIMPAN', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

//------------------------------------------------------------------------------
// History Screen
//------------------------------------------------------------------------------
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  _HistoryScreenState createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  BusinessMonth? _selectedMonth;

  @override
  void initState() {
    super.initState();
    context.read<BusinessMonthBloc>().add(FetchBusinessMonths());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Riwayat Transaksi')),
      backgroundColor: const Color(0xFFF6F8FB),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
            child: Card(
              elevation: 4,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Filter Data', style: TextStyle(fontWeight: FontWeight.w500, color: Colors.black54)),
                    const SizedBox(height: 8),
                    BlocBuilder<BusinessMonthBloc, BusinessMonthState>(
                      builder: (context, state) {
                        if (state is BusinessMonthLoaded) {
                          // PERUBAHAN: Urutkan bulan berdasarkan ID untuk memastikan yang terbaru (ID tertinggi) ada di akhir.
                          final months = state.months..sort((a, b) => a.id.compareTo(b.id));
                          if (months.isNotEmpty && _selectedMonth == null) {
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted) {
                                  setState(() {
                                    _selectedMonth = months.last;
                                  });
                                  context.read<TransactionBloc>().add(FetchTransactions(_selectedMonth!.id));
                                }
                            });
                          }
                          return DropdownButtonFormField<BusinessMonth>(
                            value: _selectedMonth,
                            items: months.map((m) => DropdownMenuItem(
                              value: m,
                              child: Text(
                                '${m.monthName.toUpperCase()} (${DateFormat('dd-MM-yyyy').format(m.startDate)} s/d ${DateFormat('dd-MM-yyyy').format(m.endDate)})',
                                style: const TextStyle(fontWeight: FontWeight.w600, letterSpacing: 0.2),
                              ),
                            )).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() {
                                  _selectedMonth = val;
                                });
                                context.read<TransactionBloc>().add(FetchTransactions(val.id));
                              }
                            },
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: Colors.white,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide.none,
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: const BorderSide(color: Colors.blueAccent, width: 2),
                              ),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            ),
                            dropdownColor: Colors.white,
                            icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.black54),
                          );
                        } else if (state is BusinessMonthLoading) {
                          return const Center(child: CircularProgressIndicator());
                        } else {
                          return const Text("Memuat data bulan bisnis...");
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: BlocListener<TransactionBloc, TransactionState>(
              listener: (context, state) {
                if (state is TransactionSuccess) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(state.message), backgroundColor: Colors.green),
                  );
                  if (_selectedMonth != null) {
                    context.read<TransactionBloc>().add(FetchTransactions(_selectedMonth!.id));
                  }
                }
                if (state is TransactionError) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(state.message), backgroundColor: Colors.red),
                  );
                }
              },
              child: BlocBuilder<TransactionBloc, TransactionState>(
                builder: (context, state) {
                  if (state is TransactionLoaded) {
                    final transactions = state.transactions;
                    if (transactions.isEmpty) {
                      return const Center(child: Text("Belum ada transaksi pada bulan ini."));
                    }
                    return ListView.builder(
                      itemCount: transactions.length,
                      itemBuilder: (context, i) => _buildTransactionTile(transactions[i]),
                    );
                  }
                  if (state is TransactionLoading) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (state is TransactionError) {
                    // PERBAIKAN: Interpolasi string yang salah.
                    return Center(child: Text('Gagal memuat transaksi: ${state.message}'));
                  }
                  return const Center(child: Text("Pilih filter data untuk melihat riwayat."));
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionTile(Transaction transaction) {
    final currencyFormatter = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    final isIncome = transaction.type == 'pemasukan';
    final color = isIncome ? Colors.green[700] : Colors.red[700];
    final icon = isIncome ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded;

    return Card(
      elevation: 5,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        leading: CircleAvatar(
          backgroundColor: color!.withOpacity(0.13),
          radius: 26,
          child: Icon(icon, color: color, size: 28),
        ),
        title: Text(transaction.description, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        subtitle: Text(DateFormat('dd MMMM yyyy').format(DateTime.parse(transaction.date)), style: const TextStyle(fontSize: 13)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              currencyFormatter.format(transaction.amount),
              style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(width: 8),
            IconButton(
              icon: const Icon(Icons.edit, color: Colors.blue, size: 20),
              // PERBAIKAN: Menghapus constraints yang tidak perlu untuk area sentuh yang lebih baik.
              onPressed: () {
                _showEditTransactionDialog(transaction);
              },
            ),
            IconButton(
              icon: const Icon(Icons.delete, color: Colors.red, size: 20),
              onPressed: () {
                _showDeleteConfirmation(context, transaction.id);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteConfirmation(BuildContext context, int transactionId) {
    showDialog(
      context: context,
      builder: (BuildContext ctx) {
        return AlertDialog(
          title: const Text('Konfirmasi Hapus'),
          content: const Text('Apakah Anda yakin ingin menghapus transaksi ini?'),
          actions: <Widget>[
            TextButton(
              child: const Text('Batal'),
              onPressed: () {
                Navigator.of(ctx).pop();
              },
            ),
            TextButton(
              child: const Text('Hapus', style: TextStyle(color: Colors.red)),
              onPressed: () {
                context.read<TransactionBloc>().add(DeleteTransaction(transactionId));
                Navigator.of(ctx).pop();
              },
            ),
          ],
        );
      },
    );
  }

  void _showEditTransactionDialog(Transaction transaction) {
    final formKey = GlobalKey<FormState>();
    final descController = TextEditingController(text: transaction.description);
    final amountController = TextEditingController(text: transaction.amount.toStringAsFixed(0));
    DateTime editDate = DateTime.parse(transaction.date);
    String editType = transaction.type;

    showDialog(
      context: context,
      builder: (BuildContext ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          contentPadding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
          title: const Text('Edit Transaksi', style: TextStyle(fontWeight: FontWeight.bold)),
          content: StatefulBuilder(
            builder: (context, setStateDialog) {
              return Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.calendar_today, color: Color(0xFF1565C0)),
                        title: const Text('Tanggal', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.blueGrey)),
                        subtitle: Text(DateFormat('dd-MM-yyyy').format(editDate), style: const TextStyle(fontSize: 16)),
                        trailing: IconButton(
                          icon: const Icon(Icons.edit_calendar, color: Color(0xFF1565C0)),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: editDate,
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2030),
                            );
                            if (picked != null) setStateDialog(() => editDate = picked);
                          },
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: descController,
                        decoration: InputDecoration(
                          labelText: 'Keterangan',
                          fillColor: Colors.blue[50],
                          filled: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        validator: (v) => v!.isEmpty ? 'Keterangan tidak boleh kosong' : null,
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: RadioListTile<String>(
                              title: const Text('Masuk'),
                              value: 'pemasukan',
                              groupValue: editType,
                              onChanged: (val) => setStateDialog(() => editType = val!),
                            ),
                          ),
                          Expanded(
                            child: RadioListTile<String>(
                              title: const Text('Keluar'),
                              value: 'pengeluaran',
                              groupValue: editType,
                              onChanged: (val) => setStateDialog(() => editType = val!),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: amountController,
                        decoration: InputDecoration(
                          labelText: 'Nominal',
                          fillColor: Colors.blue[50],
                          filled: true,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        keyboardType: TextInputType.number,
                        validator: (v) => v!.isEmpty ? 'Nominal tidak boleh kosong' : null,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          actions: [
            TextButton(
              child: const Text('Batal', style: TextStyle(color: Colors.blueGrey)),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1565C0),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
              child: const Text('Simpan', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  final data = {
                    'date': DateFormat('yyyy-MM-dd').format(editDate),
                    'description': descController.text,
                    'type': editType,
                    'amount': amountController.text,
                  };
                  context.read<TransactionBloc>().add(UpdateTransaction(transaction.id, data));
                  Navigator.of(ctx).pop();
                }
              },
            ),
          ],
        );
      },
    );
  }
}

//------------------------------------------------------------------------------
// Settings Screen
//------------------------------------------------------------------------------
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {

  @override
  void initState() {
    super.initState();
    // Memuat data bulan saat halaman pertama kali dibuka
    context.read<BusinessMonthBloc>().add(FetchBusinessMonths());
  }

  void _showAddOrEditDialog({BusinessMonth? month}) {
    final formKey = GlobalKey<FormState>();
    final monthNameController = TextEditingController(text: month?.monthName ?? '');
    DateTime? startDate = month?.startDate;
    DateTime? endDate = month?.endDate;

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          contentPadding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
          title: Text(month == null ? 'Tambah Bulan Bisnis' : 'Edit Bulan Bisnis', style: const TextStyle(fontWeight: FontWeight.bold)),
          content: StatefulBuilder(
            builder: (context, setStateDialog) {
              return Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: monthNameController,
                        decoration: InputDecoration(
                          labelText: 'Nama Bulan',
                          prefixIcon: const Icon(Icons.calendar_month),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          filled: true,
                          fillColor: Colors.blue[50],
                        ),
                        validator: (v) => v!.isEmpty ? 'Nama bulan wajib diisi' : null,
                      ),
                      const SizedBox(height: 16),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.date_range, color: Color(0xFF1565C0)),
                        title: const Text('Tanggal Mulai', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.blueGrey)),
                        subtitle: Text(startDate != null ? DateFormat('dd-MM-yyyy').format(startDate!) : '-', style: const TextStyle(fontSize: 16)),
                        trailing: IconButton(
                          icon: const Icon(Icons.edit_calendar, color: Color(0xFF1565C0)),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: startDate ?? DateTime.now(),
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2099),
                            );
                            if (picked != null) setStateDialog(() => startDate = picked);
                          },
                        ),
                      ),
                      const SizedBox(height: 10),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.event, color: Color(0xFF1565C0)),
                        title: const Text('Tanggal Selesai', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.blueGrey)),
                        subtitle: Text(endDate != null ? DateFormat('dd-MM-yyyy').format(endDate!) : '-', style: const TextStyle(fontSize: 16)),
                        trailing: IconButton(
                          icon: const Icon(Icons.edit_calendar, color: Color(0xFF1565C0)),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: endDate ?? DateTime.now(),
                              firstDate: DateTime(2020),
                              lastDate: DateTime(2099),
                            );
                            if (picked != null) setStateDialog(() => endDate = picked);
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          actions: [
            TextButton(
              child: const Text('Batal', style: TextStyle(color: Colors.blueGrey)),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1565C0),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
              child: Text(month == null ? 'Tambah' : 'Simpan', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              onPressed: () async {
                if (formKey.currentState!.validate() && startDate != null && endDate != null) {
                  final api = context.read<ApiService>();
                  final data = {
                    'month_name': monthNameController.text,
                    'start_date': DateFormat('yyyy-MM-dd').format(startDate!),
                    'end_date': DateFormat('yyyy-MM-dd').format(endDate!),
                  };
                  try {
                    if (month == null) {
                      await api.addBusinessMonth(data);
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Bulan bisnis berhasil ditambahkan!'), backgroundColor: Colors.green));
                    } else {
                      await api.updateBusinessMonth(month.id, data);
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Bulan bisnis berhasil diperbarui!'), backgroundColor: Colors.green));
                    }
                    Navigator.of(ctx).pop();
                    // Refresh data bulan bisnis
                    context.read<BusinessMonthBloc>().add(FetchBusinessMonths());
                  } catch (e) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Gagal: $e'), backgroundColor: Colors.red));
                  }
                } else if (startDate == null || endDate == null) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tanggal mulai dan selesai wajib diisi'), backgroundColor: Colors.red));
                }
              },
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      backgroundColor: const Color(0xFFF6F8FB),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 18),
        children: [
          Card(
            elevation: 4,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: const ListTile(
              leading: Icon(Icons.info_outline, color: Color(0xFF1565C0), size: 32),
              title: Text('Tentang Aplikasi', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('Aplikasi Keuangan PIGURA JOGJA v1.0.0'),
            ),
          ),
          const SizedBox(height: 18),
          Card(
            elevation: 4,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: ListTile(
              leading: const Icon(Icons.calendar_month, color: Color(0xFF1565C0), size: 32),
              title: const Text('Kelola Bulan Bisnis', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('Tambah periode bulan bisnis baru'),
              onTap: () => _showAddOrEditDialog(),
              trailing: IconButton(
                icon: const Icon(Icons.add, color: Colors.blue),
                onPressed: () => _showAddOrEditDialog(),
                tooltip: 'Tambah',
              ),
            ),
          ),
          const SizedBox(height: 10),
          BlocBuilder<BusinessMonthBloc, BusinessMonthState>(
            builder: (context, state) {
              if (state is BusinessMonthLoading) {
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (state is BusinessMonthLoaded) {
                final months = state.months..sort((a,b) => b.id.compareTo(a.id));
                return Column(
                  children: months.map((month) {
                    return Card(
                      elevation: 2,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      margin: const EdgeInsets.symmetric(vertical: 6),
                      child: ListTile(
                        leading: const Icon(Icons.calendar_today, color: Colors.blueGrey, size: 28),
                        title: Text('${month.monthName} (${DateFormat('dd-MM-yyyy').format(month.startDate)} s/d ${DateFormat('dd-MM-yyyy').format(month.endDate)})', style: const TextStyle(fontWeight: FontWeight.w500)),
                        trailing: IconButton(
                          icon: const Icon(Icons.edit, color: Colors.blue),
                          onPressed: () => _showAddOrEditDialog(month: month),
                        ),
                      ),
                    );
                  }).toList(),
                );
              }
              if (state is BusinessMonthError) {
                return Center(child: Text("Gagal memuat: ${state.message}"));
              }
              return const SizedBox.shrink();
            },
          ),
          const Divider(height: 32),
          Card(
            color: Colors.red[50],
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: ListTile(
              leading: const Icon(Icons.logout, color: Colors.red, size: 28),
              title: const Text('Logout', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
              onTap: () {
                context.read<AuthBloc>().add(AuthLogoutRequested());
              },
            ),
          ),
        ],
      ),
    );
  }
}
// PERBAIKAN UTAMA: Menghapus satu kurung kurawal '}' penutup tambahan yang menyebabkan error kompilasi.

