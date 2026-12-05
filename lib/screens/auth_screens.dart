import 'package:darb/student/student_home.dart';
import 'package:flutter/material.dart';

enum UserRole { student, driver }

class AuthScreen extends StatefulWidget {
  final UserRole role;

  const AuthScreen({super.key, required this.role});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();
  final _licenseController = TextEditingController();
  final _vehicleController = TextEditingController();

  bool obscurePassword = true;
  bool isLoading = false;

  static const Color navy = Color(0xFF101D35);
  static const Color orange = Color(0xFFFF8A24);

  bool get isDriver => widget.role == UserRole.driver;

  String get roleName => isDriver ? 'Driver' : 'Student';

  @override
  void dispose() {
    _nameController.dispose();
    _identifierController.dispose();
    _passwordController.dispose();
    _licenseController.dispose();
    _vehicleController.dispose();
    super.dispose();
  }

  String? validateRequired(String? value, String field) {
    if (value == null || value.trim().isEmpty) {
      return '$field is required';
    }
    return null;
  }

  Widget buildField({
    required String label,
    required IconData icon,
    required TextEditingController controller,
    required String? Function(String?) validator,
    TextInputType keyboardType = TextInputType.text,
    bool obscure = false,
    Widget? suffix,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        obscureText: obscure,
        validator: validator,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: Colors.white70),
          prefixIcon: Icon(icon, color: orange),
          suffixIcon: suffix,
          filled: true,
          fillColor: const Color(0xFF1C304F),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Colors.white24),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: orange, width: 1.5),
          ),
        ),
      ),
    );
  }

  void submitForm() {
    if (!_formKey.currentState!.validate()) return;

    if (isDriver) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Driver demo access is not configured yet.'),
        ),
      );
      return;
    }

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const StudentHome()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: navy,
      appBar: AppBar(
        backgroundColor: navy,
        foregroundColor: Colors.white,
        title: Text('$roleName Login'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 20),

                const Icon(Icons.route, color: orange, size: 60),

                const SizedBox(height: 20),

                Text(
                  'Welcome $roleName',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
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

                const SizedBox(height: 35),

                buildField(
                  label: 'Full Name',
                  icon: Icons.person_outline,
                  controller: _nameController,
                  validator: (value) => validateRequired(value, 'Full Name'),
                ),

                buildField(
                  label: 'Email or Phone Number',
                  icon: Icons.contact_phone_outlined,
                  controller: _identifierController,
                  validator: (value) =>
                      validateRequired(value, 'Email or Phone'),
                ),

                if (isDriver) ...[
                  buildField(
                    label: 'License Number',
                    icon: Icons.credit_card,
                    controller: _licenseController,
                    validator: (value) =>
                        validateRequired(value, 'License Number'),
                  ),

                  buildField(
                    label: 'Vehicle Number',
                    icon: Icons.directions_bus,
                    controller: _vehicleController,
                    validator: (value) =>
                        validateRequired(value, 'Vehicle Number'),
                  ),
                ],

                buildField(
                  label: 'Password',
                  icon: Icons.lock_outline,
                  controller: _passwordController,
                  obscure: obscurePassword,
                  validator: (value) => validateRequired(value, 'Password'),
                  suffix: IconButton(
                    onPressed: () {
                      setState(() {
                        obscurePassword = !obscurePassword;
                      });
                    },
                    icon: Icon(
                      obscurePassword ? Icons.visibility_off : Icons.visibility,
                      color: Colors.white70,
                    ),
                  ),
                ),

                const SizedBox(height: 15),

                ElevatedButton(
                  onPressed: submitForm,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: orange,
                    foregroundColor: navy,
                    padding: const EdgeInsets.symmetric(vertical: 17),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Login',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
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
