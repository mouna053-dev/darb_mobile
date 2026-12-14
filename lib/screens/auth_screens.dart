import 'package:darb/api/api_client.dart';
import 'package:darb/api/auth_service.dart';
import 'package:darb/app_colors.dart';
import 'package:darb/driver/driver_home.dart';
import 'package:darb/student/student_root.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum UserRole { student, driver }

/// Data collected by the driver sign-in form.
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

/// Driver backend sign-in. Return null on success, or an error message.
typedef AuthSubmit = Future<String?> Function(AuthData data);

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.role, this.onSubmit});

  final UserRole role;

  /// Driver only. When null, the driver is let in directly (no backend yet).
  final AuthSubmit? onSubmit;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  static final RegExp _emailPattern = RegExp(
    r'^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$',
  );
  static final RegExp _phonePattern = RegExp(r'^\+?[0-9 ]{8,15}$');

  static const Set<String> _knownFields = <String>{
    'full_name',
    'email',
    'phone_number',
    'password',
  };

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _vehicleController = TextEditingController();
  final TextEditingController _codeController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  final Map<String, String> _serverErrors = <String, String>{};

  bool _registering = false;
  bool _obscureSecret = true;
  bool _isLoading = false;
  String? _errorMessage;

  bool get _isDriver => widget.role == UserRole.driver;
  String get _roleName => _isDriver ? 'Driver' : 'Student';

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _vehicleController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Validation
  // ---------------------------------------------------------------------------

  String? _required(String? value, String field) {
    if (value == null || value.trim().isEmpty) return '$field is required';
    return null;
  }

  String? _validateName(String? value) {
    final String? missing = _required(value, 'Full name');
    if (missing != null) return missing;
    final int length = value!.trim().length;
    if (length < 5 || length > 100) {
      return 'Full name must be 5 to 100 characters';
    }
    return null;
  }

  String? _validateEmail(String? value) {
    final String? missing = _required(value, 'Email');
    if (missing != null) return missing;
    if (!_emailPattern.hasMatch(value!.trim())) return 'Enter a valid email';
    return null;
  }

  String? _validatePhone(String? value) {
    final String? missing = _required(value, 'Phone number');
    if (missing != null) return missing;
    if (!_phonePattern.hasMatch(value!.trim())) {
      return 'Enter a valid phone number';
    }
    return null;
  }

  String? _validateVehicle(String? value) {
    final String? missing = _required(value, 'Vehicle registration');
    if (missing != null) return missing;
    if (value!.trim().length < 4) return 'Enter the full registration number';
    return null;
  }

  String? _validateCode(String? value) {
    final String? missing = _required(value, 'Driver code');
    if (missing != null) return missing;
    if (value!.trim().length < 4) return 'The driver code is too short';
    return null;
  }

  /// Login accepts any non-empty password (the server decides). Registration
  /// enforces the backend rule: 8+ characters with a letter and a digit.
  String? _validatePassword(String? value) {
    final String? missing = _required(value, 'Password');
    if (missing != null) return missing;
    if (!_registering) return null;
    final String text = value!;
    if (text.length < 8) return 'At least 8 characters';
    if (!RegExp(r'[A-Za-z]').hasMatch(text) ||
        !RegExp(r'[0-9]').hasMatch(text)) {
      return 'Use at least one letter and one number';
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // Submit
  // ---------------------------------------------------------------------------

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_isLoading) return;

    final FormState? form = _formKey.currentState;
    if (form == null || !form.validate()) return;

    if (_isDriver) {
      await _submitDriver();
    } else {
      await _submitStudent();
    }
  }

  Future<void> _submitStudent() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _serverErrors.clear();
    });

    try {
      final AuthUser user = _registering
          ? await AuthService.instance.register(
              fullName: _nameController.text.trim(),
              email: _emailController.text.trim(),
              phone: _phoneController.text.trim(),
              password: _passwordController.text,
            )
          : await AuthService.instance.login(
              email: _emailController.text.trim(),
              password: _passwordController.text,
            );

      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => StudentRoot(user: user)),
        (Route<dynamic> route) => false,
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      final bool shownUnderFields = e.fieldErrors.keys.any(
        _knownFields.contains,
      );

      setState(() {
        _isLoading = false;
        _serverErrors.addAll(e.fieldErrors);
        _errorMessage = shownUnderFields ? null : e.message;
      });
      if (shownUnderFields) _formKey.currentState?.validate();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Something went wrong. Please try again.';
      });
    }
  }

  Future<void> _submitDriver() async {
    final AuthData data = AuthData(
      role: UserRole.driver,
      fullName: _nameController.text.trim(),
      contact: _emailController.text.trim(),
      vehicleRegistration: _vehicleController.text.trim().toUpperCase(),
      driverCode: _codeController.text.trim(),
    );

    final AuthSubmit? handler = widget.onSubmit;

    if (handler != null) {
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

    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => DriverHome(
          driverName: data.fullName,
          vehicleNumber: data.vehicleRegistration ?? '',
          email: data.contact,
        ),
      ),
      (Route<dynamic> route) => false,
    );
  }

  void _toggleMode() {
    setState(() {
      _registering = !_registering;
      _errorMessage = null;
      _serverErrors.clear();
    });
    _formKey.currentState?.reset();
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  Widget _field({
    required String label,
    required IconData icon,
    required TextEditingController controller,
    required String? Function(String?) validator,
    String? serverKey,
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
        autovalidateMode: AutovalidateMode.onUserInteraction,
        validator: (String? value) =>
            validator(value) ??
            (serverKey == null ? null : _serverErrors[serverKey]),
        onChanged: (_) {
          if (serverKey != null) _serverErrors.remove(serverKey);
        },
        onFieldSubmitted: onSubmitted,
        style: const TextStyle(color: AppColors.white),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: Colors.white70),
          errorStyle: const TextStyle(color: AppColors.orange),
          errorMaxLines: 3,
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

  Widget _visibilityButton() {
    return IconButton(
      tooltip: _obscureSecret ? 'Show' : 'Hide',
      onPressed: () => setState(() => _obscureSecret = !_obscureSecret),
      icon: Icon(
        _obscureSecret ? Icons.visibility_off : Icons.visibility,
        color: Colors.white70,
      ),
    );
  }

  List<Widget> _driverFields() {
    return <Widget>[
      _field(
        label: 'Full Name',
        icon: Icons.person_outline,
        controller: _nameController,
        capitalization: TextCapitalization.words,
        autofillHints: const <String>[AutofillHints.name],
        validator: _validateName,
      ),
      _field(
        label: 'Email',
        icon: Icons.email_outlined,
        controller: _emailController,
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
          FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9 \-]')),
          TextInputFormatter.withFunction(
            (TextEditingValue oldValue, TextEditingValue newValue) =>
                newValue.copyWith(text: newValue.text.toUpperCase()),
          ),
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
    ];
  }

  List<Widget> _studentFields() {
    return <Widget>[
      if (_registering)
        _field(
          label: 'Full Name',
          icon: Icons.person_outline,
          controller: _nameController,
          serverKey: 'full_name',
          capitalization: TextCapitalization.words,
          autofillHints: const <String>[AutofillHints.name],
          validator: _validateName,
        ),
      _field(
        label: 'Email',
        icon: Icons.email_outlined,
        controller: _emailController,
        serverKey: 'email',
        keyboardType: TextInputType.emailAddress,
        autofillHints: const <String>[AutofillHints.email],
        validator: _validateEmail,
      ),
      if (_registering)
        _field(
          label: 'Phone Number',
          icon: Icons.phone_outlined,
          controller: _phoneController,
          serverKey: 'phone_number',
          keyboardType: TextInputType.phone,
          autofillHints: const <String>[AutofillHints.telephoneNumber],
          validator: _validatePhone,
        ),
      _field(
        label: 'Password',
        icon: Icons.lock_outline,
        controller: _passwordController,
        serverKey: 'password',
        obscure: _obscureSecret,
        action: TextInputAction.done,
        suffix: _visibilityButton(),
        autofillHints: _registering
            ? const <String>[AutofillHints.newPassword]
            : const <String>[AutofillHints.password],
        validator: _validatePassword,
        onSubmitted: (_) => _submit(),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final bool createMode = !_isDriver && _registering;

    return Scaffold(
      backgroundColor: AppColors.navy,
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: AppColors.white,
        title: Text(createMode ? '$_roleName Sign up' : '$_roleName Login'),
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
                  createMode ? 'Create your account' : 'Welcome $_roleName',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  createMode
                      ? 'Fill in your information to get started'
                      : 'Enter your information to continue',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
                const SizedBox(height: 32),
                ..._isDriver ? _driverFields() : _studentFields(),
                if (_errorMessage != null)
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
                      : Text(
                          createMode ? 'Create account' : 'Login',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
                if (!_isDriver)
                  TextButton(
                    onPressed: _isLoading ? null : _toggleMode,
                    child: Text(
                      createMode
                          ? 'Already have an account? Login'
                          : 'New here? Create an account',
                      style: const TextStyle(color: Colors.white70),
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
