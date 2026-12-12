import 'package:darb/driver/driver_home.dart';
import 'package:darb/student/student_home.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:darb/app_colors.dart';

enum UserRole { student, driver }

class AuthData {
  const AuthData({
    required this.role,
    required this.fullName,
    required this.contact,
    this.vehicleRegistration,
    this.driverCode,
    this.password,
  });

  final UserRole role;
  final String fullName;
  final String contact;
  final String? vehicleRegistration;
  final String? driverCode;
  final String? password;
}

typedef AuthSubmit = Future<String?> Function(AuthData data);

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.role, this.onSubmit});

  final UserRole role;
  final AuthSubmit? onSubmit;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  // Test mode works only in Debug builds.
  static const bool _testLoginMode = kDebugMode;

  static final RegExp _emailPattern = RegExp(
    r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$',
  );

  static final RegExp _phonePattern = RegExp(r'^\+?[0-9 ]{8,15}$');

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _contactController = TextEditingController();
  final TextEditingController _vehicleController = TextEditingController();
  final TextEditingController _codeController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _obscureSecret = true;
  bool _isLoading = false;
  String? _errorMessage;

  bool get _isDriver => widget.role == UserRole.driver;

  String get _roleName => _isDriver ? 'Driver' : 'Student';

  @override
  void dispose() {
    _nameController.dispose();
    _contactController.dispose();
    _vehicleController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // VALIDATION

  String? _required(String? value, String field) {
    if (value == null || value.trim().isEmpty) {
      return '$field is required';
    }
    return null;
  }

  String? _validateName(String? value) {
    final String? missing = _required(value, 'Full name');
    if (missing != null) return missing;
    if (value!.trim().length < 3) return 'Enter your full name';
    return null;
  }

  String? _validateEmail(String? value) {
    final String? missing = _required(value, 'Email');
    if (missing != null) return missing;
    if (!_emailPattern.hasMatch(value!.trim())) {
      return 'Enter a valid email';
    }
    return null;
  }

  String? _validateEmailOrPhone(String? value) {
    final String? missing = _required(value, 'Email or phone');
    if (missing != null) return missing;

    final String text = value!.trim();

    if (_emailPattern.hasMatch(text) || _phonePattern.hasMatch(text)) {
      return null;
    }

    return 'Enter a valid email or phone number';
  }

  String? _validateVehicle(String? value) {
    final String? missing = _required(value, 'Vehicle registration');
    if (missing != null) return missing;
    if (value!.trim().length < 4) {
      return 'Enter the full registration number';
    }
    return null;
  }

  String? _validateCode(String? value) {
    final String? missing = _required(value, 'Driver code');
    if (missing != null) return missing;
    if (value!.trim().length < 4) {
      return 'The driver code is too short';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    final String? missing = _required(value, 'Password');
    if (missing != null) return missing;
    if (value!.length < 6) return 'At least 6 characters';
    return null;
  }

  // LOGIN

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();

    if (_isLoading) return;

    final FormState? form = _formKey.currentState;
    if (form == null) return;

    // Skip validation only in Debug mode.
    if (!_testLoginMode && !form.validate()) return;

    final String enteredName = _nameController.text.trim();
    final String enteredContact = _contactController.text.trim();
    final String enteredVehicle = _vehicleController.text.trim();
    final String enteredCode = _codeController.text.trim();

    final AuthData data = AuthData(
      role: widget.role,

      fullName: enteredName.isEmpty
          ? (_isDriver ? 'Test Driver' : 'Test Student')
          : enteredName,

      contact: enteredContact.isEmpty ? 'test@darb.local' : enteredContact,

      vehicleRegistration: _isDriver
          ? (enteredVehicle.isEmpty ? 'TEST-001' : enteredVehicle.toUpperCase())
          : null,

      driverCode: _isDriver
          ? (enteredCode.isEmpty ? 'TEST-CODE' : enteredCode)
          : null,

      password: _isDriver
          ? null
          : (_passwordController.text.isEmpty
                ? 'test1234'
                : _passwordController.text),
    );

    final AuthSubmit? handler = widget.onSubmit;

    // Do not send requests to the backend in Debug test mode.
    if (!_testLoginMode && handler != null) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });

      String? error;

      try {
        error = await handler(data);
      } catch (_) {
        error = 'Something went wrong. Please try again.';
      }

      if (!mounted) return;

      setState(() => _isLoading = false);

      if (error != null) {
        setState(() => _errorMessage = error);
        return;
      }
    }

    _openHome(data);
  }

  // NAVIGATION

  void _openHome(AuthData data) {
    final Widget home = _isDriver
        ? DriverHome(
            driverName: data.fullName,
            vehicleNumber: data.vehicleRegistration ?? '',
          )
        : StudentHome(studentName: data.fullName, contact: data.contact);

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => home),
      (Route<dynamic> route) => false,
    );
  }

  // INPUT FIELD

  Widget _field({
    required String label,
    required IconData icon,
    required TextEditingController controller,
    required String? Function(String?) validator,
    TextInputType keyboardType = TextInputType.text,
    TextInputAction action = TextInputAction.next,
    TextCapitalization capitalization = TextCapitalization.none,
    List<TextInputFormatter>? formatters,
    bool obscure = false,
    Widget? suffix,
    Iterable<String>? autofillHints,
    ValueChanged<String>? onSubmitted,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        textInputAction: action,
        textCapitalization: capitalization,
        inputFormatters: formatters,
        obscureText: obscure,
        enableSuggestions: !obscure,
        autocorrect: false,
        autofillHints: autofillHints,
        validator: validator,
        onFieldSubmitted: onSubmitted,
        style: const TextStyle(color: AppColors.white),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: Colors.white70),
          errorStyle: const TextStyle(color: AppColors.orange),
          prefixIcon: Icon(icon, color: AppColors.orange),
          suffixIcon: suffix,
          filled: true,
          fillColor: AppColors.navyMid,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Colors.white24),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.orange, width: 1.5),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.orange),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AppColors.orange, width: 1.5),
          ),
        ),
      ),
    );
  }

  // PASSWORD VISIBILITY

  Widget _visibilityButton() {
    return IconButton(
      tooltip: _obscureSecret ? 'Show' : 'Hide',
      onPressed: () {
        setState(() {
          _obscureSecret = !_obscureSecret;
        });
      },
      icon: Icon(
        _obscureSecret ? Icons.visibility_off : Icons.visibility,
        color: Colors.white70,
      ),
    );
  }

  // UI

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.navy,
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: AppColors.white,
        title: Text('$_roleName Login'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const SizedBox(height: 10),

                Center(
                  child: Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      color: AppColors.orange,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Icon(
                      _isDriver
                          ? Icons.directions_bus_rounded
                          : Icons.school_rounded,
                      color: AppColors.navy,
                      size: 38,
                    ),
                  ),
                ),

                const SizedBox(height: 20),

                Text(
                  'Welcome $_roleName',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),

                const SizedBox(height: 10),

                const Text(
                  'Enter your information to continue',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),

                if (_testLoginMode) ...<Widget>[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.orange.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.orange),
                    ),
                    child: const Text(
                      'TEST MODE: Any login details are accepted.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.white, fontSize: 12),
                    ),
                  ),
                ],

                const SizedBox(height: 32),

                _field(
                  label: 'Full Name',
                  icon: Icons.person_outline,
                  controller: _nameController,
                  capitalization: TextCapitalization.words,
                  autofillHints: const <String>[AutofillHints.name],
                  validator: _validateName,
                ),

                if (_isDriver) ...<Widget>[
                  _field(
                    label: 'Email',
                    icon: Icons.email_outlined,
                    controller: _contactController,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const <String>[AutofillHints.email],
                    validator: _validateEmail,
                  ),

                  _field(
                    label: 'Vehicle Registration',
                    icon: Icons.directions_bus_rounded,
                    controller: _vehicleController,
                    capitalization: TextCapitalization.characters,
                    formatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.allow(
                        RegExp(r'[A-Za-z0-9 \-]'),
                      ),
                      TextInputFormatter.withFunction((
                        TextEditingValue oldValue,
                        TextEditingValue newValue,
                      ) {
                        return newValue.copyWith(
                          text: newValue.text.toUpperCase(),
                        );
                      }),
                    ],
                    validator: _validateVehicle,
                  ),

                  _field(
                    label: 'Driver Code',
                    icon: Icons.vpn_key_outlined,
                    controller: _codeController,
                    obscure: _obscureSecret,
                    action: TextInputAction.done,
                    suffix: _visibilityButton(),
                    validator: _validateCode,
                    onSubmitted: (_) => _submit(),
                  ),
                ] else ...<Widget>[
                  _field(
                    label: 'Email or Phone Number',
                    icon: Icons.contact_phone_outlined,
                    controller: _contactController,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const <String>[
                      AutofillHints.email,
                      AutofillHints.telephoneNumber,
                    ],
                    validator: _validateEmailOrPhone,
                  ),

                  _field(
                    label: 'Password',
                    icon: Icons.lock_outline,
                    controller: _passwordController,
                    obscure: _obscureSecret,
                    action: TextInputAction.done,
                    suffix: _visibilityButton(),
                    validator: _validatePassword,
                    onSubmitted: (_) => _submit(),
                  ),
                ],

                if (_errorMessage != null) ...<Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: AppColors.orange.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.orange),
                    ),
                    child: Row(
                      children: <Widget>[
                        const Icon(
                          Icons.error_outline_rounded,
                          color: AppColors.orange,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: const TextStyle(
                              color: AppColors.white,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 6),

                ElevatedButton(
                  onPressed: _isLoading ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.orange,
                    foregroundColor: AppColors.navy,
                    disabledBackgroundColor: AppColors.orange.withValues(
                      alpha: 0.5,
                    ),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 17),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: AppColors.navy,
                          ),
                        )
                      : const Text(
                          'Login',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
