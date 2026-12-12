import 'package:flutter/material.dart';

import 'app_colors.dart';
import 'app_settings.dart';
import 'screens/role_selection_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    this.onDeleteAccount,
    this.onAccountDeleted,
  });

  /// Asks the backend to delete the account. Return true on success.
  /// When null, only the data stored on this device is removed.
  final Future<bool> Function()? onDeleteAccount;

  /// Called after the account is deleted. By default, goes back to the role
  /// selection screen and clears the navigation stack.
  final VoidCallback? onAccountDeleted;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final AppSettings _settings = AppSettings.instance;
  bool _deleting = false;

  Future<void> _deleteAccount() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        final ThemeData theme = Theme.of(dialogContext);
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            _settings.tr('delete_title'),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          content: Text(
            _settings.tr('delete_body'),
            style: TextStyle(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
              height: 1.5,
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(_settings.tr('cancel')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(
                _settings.tr('delete'),
                style: const TextStyle(
                  color: AppColors.orange,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;
    setState(() => _deleting = true);

    bool success = true;
    try {
      final Future<bool> Function()? callback = widget.onDeleteAccount;
      if (callback != null) success = await callback();
    } catch (_) {
      success = false;
    }

    if (!mounted) return;

    if (!success) {
      setState(() => _deleting = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(_settings.tr('delete_failed')),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }

    await _settings.clear();
    if (!mounted) return;

    final VoidCallback? done = widget.onAccountDeleted;
    if (done != null) {
      done();
    } else {
      goToRoleSelection(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settings,
      builder: (BuildContext context, Widget? child) {
        final ThemeData theme = Theme.of(context);
        final Color card = theme.colorScheme.surface;
        final Color text = theme.colorScheme.onSurface;
        final Color muted = text.withValues(alpha: 0.6);

        return Scaffold(
          appBar: AppBar(
            backgroundColor: AppColors.navy,
            foregroundColor: AppColors.white,
            title: Text(
              _settings.tr('settings'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
            children: <Widget>[
              _SectionTitle(_settings.tr('appearance'), color: text),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: card,
                  borderRadius: BorderRadius.circular(17),
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    segments: <ButtonSegment<ThemeMode>>[
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.system,
                        icon: const Icon(
                          Icons.brightness_auto_rounded,
                          size: 18,
                        ),
                        label: Text(_settings.tr('theme_system')),
                      ),
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.light,
                        icon: const Icon(Icons.light_mode_rounded, size: 18),
                        label: Text(_settings.tr('theme_light')),
                      ),
                      ButtonSegment<ThemeMode>(
                        value: ThemeMode.dark,
                        icon: const Icon(Icons.dark_mode_rounded, size: 18),
                        label: Text(_settings.tr('theme_dark')),
                      ),
                    ],
                    selected: <ThemeMode>{_settings.themeMode},
                    onSelectionChanged: (Set<ThemeMode> value) =>
                        _settings.setThemeMode(value.first),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              _SectionTitle(_settings.tr('language'), color: text),
              const SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(
                  color: card,
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Column(
                  children: <Widget>[
                    for (
                      int i = 0;
                      i < AppLanguage.values.length;
                      i++
                    ) ...<Widget>[
                      if (i > 0)
                        Divider(height: 1, color: text.withValues(alpha: 0.08)),
                      ListTile(
                        onTap: () =>
                            _settings.setLanguage(AppLanguage.values[i]),
                        leading: const Icon(
                          Icons.language_rounded,
                          color: AppColors.lightBlue,
                        ),
                        title: Text(
                          AppLanguage.values[i].nativeName,
                          style: TextStyle(
                            color: text,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        trailing: AppLanguage.values[i] == _settings.language
                            ? const Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.orange,
                              )
                            : null,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _SectionTitle(_settings.tr('about'), color: text),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: <Color>[AppColors.navy, AppColors.navyMid],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.orange,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.directions_bus_rounded,
                            color: AppColors.navy,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _settings.tr('about_tagline'),
                            style: const TextStyle(
                              color: AppColors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _settings.tr('about_body'),
                      style: const TextStyle(
                        color: Color(0xFFD7E7FC),
                        fontSize: 13,
                        height: 1.6,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              _SectionTitle(_settings.tr('account'), color: text),
              const SizedBox(height: 10),
              Material(
                color: card,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: _deleting ? null : _deleteAccount,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 17,
                    ),
                    child: Row(
                      children: <Widget>[
                        const Icon(
                          Icons.delete_outline_rounded,
                          color: AppColors.orange,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            _settings.tr('delete_account'),
                            style: const TextStyle(
                              color: AppColors.orange,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ),
                        if (_deleting)
                          const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: AppColors.orange,
                            ),
                          )
                        else
                          Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 15,
                            color: muted,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {required this.color});

  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(color: color, fontSize: 17, fontWeight: FontWeight.w800),
    );
  }
}
