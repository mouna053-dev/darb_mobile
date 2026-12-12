import 'dart:async';
import 'package:darb/app_colors.dart';
import 'package:flutter/material.dart';

/// Backend action. Return null on success, or an error message to display.
typedef TripAction = Future<String?> Function();

class ActiveTripScreen extends StatefulWidget {
  const ActiveTripScreen({
    super.key,
    required this.tripId,
    required this.departure,
    required this.destination,
    this.onStart,
    this.onPause,
    this.onResume,
    this.onFinish,
  });

  final String tripId;
  final String departure;
  final String destination;

  /// Backend calls. When null, the screen works locally only.
  final TripAction? onStart;
  final TripAction? onPause;
  final TripAction? onResume;
  final TripAction? onFinish;

  @override
  State<ActiveTripScreen> createState() => _ActiveTripScreenState();
}

class _ActiveTripScreenState extends State<ActiveTripScreen> {
  bool _isStarted = false;
  bool _isPaused = false;
  bool _isFinished = false;
  bool _busy = false;

  Timer? _timer;
  Duration _elapsed = Duration.zero;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Timer
  // ---------------------------------------------------------------------------

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _elapsed += const Duration(seconds: 1));
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  String _format(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    final String hours = d.inHours > 0 ? '${two(d.inHours)}:' : '';
    return '$hours${two(d.inMinutes.remainder(60))}:'
        '${two(d.inSeconds.remainder(60))}';
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  void _message(String text) {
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

  /// Runs the backend call (if any). Returns true when the action succeeded.
  Future<bool> _run(TripAction? action) async {
    if (action == null) return true;

    setState(() => _busy = true);
    String? error;
    try {
      error = await action();
    } catch (_) {
      error = 'Something went wrong. Please try again.';
    }
    if (!mounted) return false;
    setState(() => _busy = false);

    if (error != null) {
      _message(error);
      return false;
    }
    return true;
  }

  Future<void> _start() async {
    if (_busy) return;
    if (!await _run(widget.onStart)) return;
    setState(() {
      _isStarted = true;
      _isPaused = false;
      _elapsed = Duration.zero;
    });
    _startTimer();
  }

  Future<void> _togglePause() async {
    if (_busy) return;
    final bool pausing = !_isPaused;
    if (!await _run(pausing ? widget.onPause : widget.onResume)) return;
    setState(() => _isPaused = pausing);
    if (pausing) {
      _stopTimer();
    } else {
      _startTimer();
    }
  }

  Future<bool> _confirmFinish() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'End Trip?',
          style: TextStyle(color: AppColors.navy, fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'Are you sure you want to finish this trip?',
          style: TextStyle(color: AppColors.textSecondary, height: 1.4),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text(
              'Cancel',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.orange,
              foregroundColor: AppColors.white,
              elevation: 0,
            ),
            child: const Text('Finish Trip'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _finish() async {
    if (_busy) return;
    if (!await _confirmFinish() || !mounted) return;
    if (!await _run(widget.onFinish)) return;

    _stopTimer();
    setState(() {
      _isFinished = true;
      _isStarted = false;
      _isPaused = false;
    });
  }

  /// Leaving while a trip is running needs a confirmation.
  Future<void> _onBackAttempt() async {
    final bool? leave = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        backgroundColor: AppColors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Trip in progress',
          style: TextStyle(color: AppColors.navy, fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'The trip is still running. You can come back to it from My Trips.',
          style: TextStyle(color: AppColors.textSecondary, height: 1.4),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text(
              'Stay',
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text(
              'Leave',
              style: TextStyle(
                color: AppColors.orange,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );

    if (leave == true && mounted) Navigator.of(context).pop();
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  String get _stateText {
    if (_isFinished) return 'Completed';
    if (!_isStarted) return 'Not Started';
    if (_isPaused) return 'Paused';
    return 'In Progress';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isStarted,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) _onBackAttempt();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.navy,
          foregroundColor: AppColors.white,
          elevation: 0,
          title: const Text(
            'Active Trip',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: <Widget>[
            _buildHeader(),
            const SizedBox(height: 22),
            _buildRouteCard(),
            const SizedBox(height: 22),
            _buildControls(),
            const SizedBox(height: 16),
            if (widget.onStart == null)
              const Text(
                'Trip control changes are currently local to this screen. '
                'They will need backend integration to update the official '
                'trip status.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.blueGrey,
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: <Color>[
            AppColors.navy,
            AppColors.navyMid,
            AppColors.lightBlue,
          ],
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'CURRENT TRIP',
            style: TextStyle(
              color: Colors.white70,
              letterSpacing: 1.2,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '#${widget.tripId}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 26,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 17),
          Row(
            children: <Widget>[
              Icon(
                Icons.circle,
                color: _isPaused ? AppColors.lightBlue : AppColors.orange,
                size: 10,
              ),
              const SizedBox(width: 8),
              Text(
                _stateText,
                style: const TextStyle(
                  color: AppColors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (_isStarted || _isFinished) ...<Widget>[
                const Icon(
                  Icons.timer_outlined,
                  color: Colors.white70,
                  size: 18,
                ),
                const SizedBox(width: 6),
                Text(
                  _format(_elapsed),
                  style: const TextStyle(
                    color: AppColors.white,
                    fontWeight: FontWeight.w700,
                    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRouteCard() {
    return Container(
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: <Widget>[
          _point(
            Icons.trip_origin_rounded,
            'Departure',
            widget.departure,
            AppColors.lightBlue,
          ),
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                height: 34,
                width: 2,
                color: const Color(0xFFDCE5F2),
              ),
            ),
          ),
          _point(
            Icons.location_on_rounded,
            'Destination',
            widget.destination,
            AppColors.orange,
          ),
        ],
      ),
    );
  }

  Widget _point(IconData icon, String title, String value, Color color) {
    return Row(
      children: <Widget>[
        Icon(icon, color: color),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: const TextStyle(color: Colors.blueGrey, fontSize: 12),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                style: const TextStyle(
                  color: AppColors.navy,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildControls() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(19),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Text(
            'Trip Controls',
            style: TextStyle(
              color: AppColors.navy,
              fontWeight: FontWeight.bold,
              fontSize: 17,
            ),
          ),
          const SizedBox(height: 18),
          if (_isFinished)
            Center(
              child: Text(
                'This trip has been completed in ${_format(_elapsed)}.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.navyMid,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else if (!_isStarted)
            _ActionButton(
              label: 'Start Trip',
              icon: Icons.play_arrow_rounded,
              color: AppColors.orange,
              busy: _busy,
              onPressed: _start,
            )
          else ...<Widget>[
            _ActionButton(
              label: _isPaused ? 'Resume Trip' : 'Pause Trip',
              icon: _isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              color: AppColors.lightBlue,
              busy: _busy,
              onPressed: _togglePause,
            ),
            const SizedBox(height: 12),
            _ActionButton(
              label: 'End Trip',
              icon: Icons.stop_rounded,
              color: AppColors.navy,
              busy: _busy,
              onPressed: _finish,
            ),
          ],
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton.icon(
        onPressed: busy ? null : onPressed,
        icon: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AppColors.white,
                ),
              )
            : Icon(icon),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: AppColors.white,
          disabledBackgroundColor: color.withValues(alpha: 0.6),
          disabledForegroundColor: AppColors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
        ),
      ),
    );
  }
}
