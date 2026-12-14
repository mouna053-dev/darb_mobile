import 'package:darb/api/api_client.dart';
import 'package:darb/api/auth_service.dart';
import 'package:darb/api/lines_service.dart';
import 'package:darb/app_colors.dart';
import 'package:darb/app_settings.dart';
import 'package:darb/bus_core.dart';
import 'package:darb/screens/role_selection_screen.dart';
import 'package:darb/student/student_home.dart';
import 'package:flutter/material.dart';

class StudentRoot extends StatefulWidget {
  const StudentRoot({super.key, required this.user});

  final AuthUser user;

  @override
  State<StudentRoot> createState() => _StudentRootState();
}

class _StudentRootState extends State<StudentRoot> {
  late AuthUser _user;

  bool _loadingLines = true;
  bool _loadingPath = false;
  String? _error;

  List<LineSummary> _lines = const <LineSummary>[];
  String? _selectedKey;
  LineData? _data;

  int _requestId = 0;
  AppLanguage? _loadedLanguage;

  @override
  void initState() {
    super.initState();
    _user = widget.user;
    AppSettings.instance.addListener(_onSettingsChanged);
    ApiClient.instance.onSessionExpired = _onSessionExpired;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadAll();
    });
  }

  @override
  void dispose() {
    AppSettings.instance.removeListener(_onSettingsChanged);
    if (ApiClient.instance.onSessionExpired == _onSessionExpired) {
      ApiClient.instance.onSessionExpired = null;
    }
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Events
  // ---------------------------------------------------------------------------

  /// The backend answers in the app language, so reload when it changes.
  void _onSettingsChanged() {
    if (!mounted) return;
    if (AppSettings.instance.language != _loadedLanguage) _loadAll();
  }

  void _onSessionExpired() {
    if (!mounted) return;
    goToRoleSelection(context);
  }

  Future<void> _logout() async {
    await AuthService.instance.logout();
    if (!mounted) return;
    goToRoleSelection(context);
  }

  /// The backend has no "delete account" endpoint yet. Failing is honest;
  /// reporting success would leave the real account alive.
  Future<bool> _deleteAccount() async => false;

  // ---------------------------------------------------------------------------
  // Loading
  // ---------------------------------------------------------------------------

  static String? _defaultLine(List<LineSummary> lines, String? keep) {
    if (lines.isEmpty) return null;
    if (keep != null && lines.any((LineSummary l) => l.key == keep)) {
      return keep;
    }
    for (final LineSummary line in lines) {
      if (line.usableStops >= 2) return line.key;
    }
    return lines.first.key;
  }

  Future<void> _loadAll() async {
    final int id = ++_requestId;
    _loadedLanguage = AppSettings.instance.language;

    setState(() {
      _loadingLines = true;
      _error = null;
    });

    try {
      final List<LineSummary> lines = await LinesService.instance.getLines();
      if (!mounted || id != _requestId) return;

      final String? key = _defaultLine(lines, _selectedKey);
      setState(() {
        _lines = lines;
        _selectedKey = key;
        _loadingLines = false;
        if (key == null) _data = null;
      });

      if (key != null) await _loadPath(key, id);
      if (_user.fullName.isEmpty) _refreshUser();
    } on ApiException catch (e) {
      if (!mounted || id != _requestId || e.unauthorized) return;
      setState(() {
        _loadingLines = false;
        _error = e.message;
      });
    }
  }

  Future<void> _loadPath(String key, int id) async {
    if (!mounted) return;
    setState(() => _loadingPath = true);

    try {
      final LineData data = await LinesService.instance.getLinePath(key);
      if (!mounted || id != _requestId) return;
      setState(() => _data = data);
    } on ApiException catch (e) {
      if (!mounted || id != _requestId) return;
      setState(() => _data = null);
      _snack(e.message);
    } finally {
      if (mounted && id == _requestId) setState(() => _loadingPath = false);
    }
  }

  Future<void> _selectLine(String key) async {
    if (key == _selectedKey) return;
    final int id = ++_requestId;
    setState(() => _selectedKey = key);
    await _loadPath(key, id);
  }

  Future<void> _refreshUser() async {
    try {
      final AuthUser fresh = await AuthService.instance.me();
      if (mounted) setState(() => _user = fresh);
    } on ApiException {
      // The greeting simply stays generic.
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.navy,
        ),
      );
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    if (_loadingLines && _lines.isEmpty) {
      return const Scaffold(
        backgroundColor: AppColors.navy,
        body: Center(child: CircularProgressIndicator(color: AppColors.orange)),
      );
    }

    if (_error != null && _lines.isEmpty) {
      return _ErrorView(message: _error!, onRetry: _loadAll, onLogout: _logout);
    }

    final List<LineOption> options = _lines
        .map(
          (LineSummary l) => LineOption(
            key: l.key,
            label: l.label,
            subtitle: '${l.usableStops} stops',
          ),
        )
        .toList(growable: false);

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        StudentHome(
          studentName: _user.fullName,
          contact: _user.email,
          stops: _data?.stops ?? const <BusStop>[],
          route: _data?.route,
          lines: options,
          selectedLineKey: _selectedKey,
          onSelectLine: _selectLine,
          onLogout: _logout,
          onDeleteAccount: _deleteAccount,
        ),
        if (_loadingLines || _loadingPath)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(
              minHeight: 3,
              color: AppColors.orange,
              backgroundColor: Colors.transparent,
            ),
          ),
      ],
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({
    required this.message,
    required this.onRetry,
    required this.onLogout,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.navy,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(
                  Icons.cloud_off_rounded,
                  color: AppColors.orange,
                  size: 56,
                ),
                const SizedBox(height: 18),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppColors.white,
                    fontSize: 15,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 22),
                ElevatedButton(
                  onPressed: onRetry,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.orange,
                    foregroundColor: AppColors.navy,
                    elevation: 0,
                  ),
                  child: const Text(
                    'Retry',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                TextButton(
                  onPressed: onLogout,
                  child: const Text(
                    'Logout',
                    style: TextStyle(color: Colors.white70),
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
