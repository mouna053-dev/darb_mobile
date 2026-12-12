import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:darb/app_colors.dart';
import 'package:darb/bus_core.dart';

// -----------------------------------------------------------------------------
// Driver-specific models
// -----------------------------------------------------------------------------

enum TripDirection { outbound, returning }

extension TripDirectionX on TripDirection {
  String get label => this == TripDirection.outbound ? 'Outbound' : 'Return';

  TripDirection get opposite => this == TripDirection.outbound
      ? TripDirection.returning
      : TripDirection.outbound;
}

/// Emitted when the bus reaches a stop (or when the driver skips it).
class StopArrival {
  const StopArrival({
    required this.stop,
    required this.direction,
    required this.time,
  });

  final BusStop stop;
  final TripDirection direction;
  final DateTime time;
}

class TripSummary {
  const TripSummary({
    required this.direction,
    required this.startedAt,
    required this.endedAt,
    required this.distanceMeters,
    required this.path,
    required this.arrivals,
    required this.completed,
  });

  final TripDirection direction;
  final DateTime startedAt;
  final DateTime endedAt;
  final double distanceMeters;
  final List<LatLng> path;
  final List<StopArrival> arrivals;

  /// True when the bus reached the last stop, false when ended manually.
  final bool completed;

  Duration get duration => endedAt.difference(startedAt);
}

enum StopStatus { reached, next, upcoming }

// -----------------------------------------------------------------------------
// Screen
// -----------------------------------------------------------------------------

class DriverMapScreen extends StatefulWidget {
  const DriverMapScreen({
    super.key,
    this.stops = const <BusStop>[],
    this.route,
    this.returnRoute,
    this.onStopReached,
    this.onStopSkipped,
    this.onTripFinished,
    this.onPositionChanged,
  });

  /// Stops of the line in OUTBOUND order (first stop to last stop).
  /// The return trip uses the same stops in reverse order automatically.
  final List<BusStop> stops;

  /// Outbound route (path, distance, duration) provided by the backend.
  final BackendRoute? route;

  /// Return route provided by the backend. When null, [route] is used in
  /// reverse.
  final BackendRoute? returnRoute;

  /// Called when the bus is confirmed at a stop (within the stop radius).
  final ValueChanged<StopArrival>? onStopReached;

  /// Called when the driver manually skips a stop.
  final ValueChanged<StopArrival>? onStopSkipped;

  /// Called when a trip ends (last stop reached or ended manually).
  final ValueChanged<TripSummary>? onTripFinished;

  /// Called on every accepted GPS position, to be sent to the backend.
  final ValueChanged<LatLng>? onPositionChanged;

  @override
  State<DriverMapScreen> createState() => _DriverMapScreenState();
}

class _DriverMapScreenState extends State<DriverMapScreen>
    with WidgetsBindingObserver {
  // GPS filtering ------------------------------------------------------------

  /// Fixes outside Bechar are ignored (emulators report a fake location).
  static const bool _ignoreFixesOutsideBechar = true;

  /// Accuracy required for the very first fix (meters).
  static const double _maxFirstAccuracyMeters = 200;

  /// Accuracy required for every following fix (meters).
  static const double _maxAccuracyMeters = 50;

  /// After this many consecutive "impossible jump" rejections, a precise fix
  /// is trusted anyway (the old position was probably the wrong one).
  static const int _maxJumpStreak = 4;

  // GPS recovery -------------------------------------------------------------

  static const Duration _watchdogPeriod = Duration(seconds: 5);
  static const Duration _staleAfter = Duration(seconds: 20);
  static const Duration _restartCooldown = Duration(seconds: 30);

  final MapController _mapController = MapController();

  StreamSubscription<Position>? _positionSubscription;
  StreamSubscription<ServiceStatus>? _serviceSubscription;
  Timer? _resubscribeTimer;
  Timer? _watchdog;
  Timer? _elapsedTimer;

  int _resubscribeAttempts = 0;
  int _jumpStreak = 0;
  DateTime? _watchStartedAt;
  DateTime? _lastAcceptedAt;
  DateTime? _lastRestartAt;

  bool _mapReady = false;
  bool _isLocating = false;
  bool _isFollowing = true;
  bool _tripActive = false;
  bool _panelExpanded = false;
  bool _locationDenied = false;
  bool _gpsDisabled = false;
  bool _gpsWeak = false;
  bool _outsideBechar = false;
  bool _offRoute = false;

  bool _tilesFailing = false;
  int _tileReloadKey = 0;

  // Bus
  LatLng? _busLocation;
  double _accuracyMeters = 0;
  DateTime? _lastFixTime;

  // Line plan
  TripDirection _direction = TripDirection.outbound;
  List<BusStop> _activeStops = const <BusStop>[];
  RouteInfo? _route;
  List<int> _stopRouteIndex = const <int>[];
  int _routeIndex = 0;
  int _nextStopIndex = 0;
  double _remainingMeters = 0;

  // Trip
  DateTime? _tripStartedAt;
  Duration _elapsed = Duration.zero;
  double _traveledMeters = 0;
  final List<LatLng> _trail = <LatLng>[];
  final List<StopArrival> _arrivals = <StopArrival>[];

  bool get _hasPlan => widget.stops.length >= 2;

  // ---------------------------------------------------------------------------
  // Lifecycle
  // ---------------------------------------------------------------------------

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _applyPlan();
      _initLocation();
    });
  }

  @override
  void didUpdateWidget(covariant DriverMapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    final bool stopsChanged = !_sameStops(widget.stops, oldWidget.stops);
    final bool routesChanged =
        !BackendRoute.same(widget.route, oldWidget.route) ||
        !BackendRoute.same(widget.returnRoute, oldWidget.returnRoute);

    if (stopsChanged) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _abortTrip();
        _applyPlan(fit: true);
      });
    } else if (routesChanged) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _applyPlan(keepProgress: true, fit: !_tripActive);
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _onResume();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _positionSubscription?.cancel();
    _serviceSubscription?.cancel();
    _resubscribeTimer?.cancel();
    _watchdog?.cancel();
    _elapsedTimer?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  static bool _sameStops(List<BusStop> a, List<BusStop> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  // ---------------------------------------------------------------------------
  // Location: permission, stream, recovery
  // ---------------------------------------------------------------------------

  Future<bool> _ensureLocationPermission() async {
    final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (mounted) setState(() => _gpsDisabled = true);
      _showMessage(
        'Location services are disabled.',
        actionLabel: 'Settings',
        onAction: Geolocator.openLocationSettings,
      );
      return false;
    }
    if (mounted && _gpsDisabled) setState(() => _gpsDisabled = false);

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      _showMessage('Location permission is required to track the bus.');
      return false;
    }

    if (permission == LocationPermission.deniedForever) {
      _showMessage(
        'Location permission is permanently denied.',
        actionLabel: 'Settings',
        onAction: Geolocator.openAppSettings,
      );
      return false;
    }

    return true;
  }

  /// Runs automatically when the screen opens: asks for permission, then
  /// shows the exact GPS position of the bus.
  Future<void> _initLocation() async {
    if (!mounted || _isLocating) return;
    setState(() => _isLocating = true);

    try {
      final bool allowed = await _ensureLocationPermission();
      if (!mounted) return;
      setState(() => _locationDenied = !allowed);
      if (!allowed) return;

      _beginTracking();

      final Position fresh = await Geolocator.getCurrentPosition(
        locationSettings: buildLocationSettings(),
      ).timeout(const Duration(seconds: 20));
      if (!mounted) return;
      _onPosition(fresh);
    } on TimeoutException {
      if (_busLocation == null) _showMessage('Waiting for GPS signal…');
    } catch (_) {
      if (_busLocation == null) {
        _showMessage('Unable to determine the bus location.');
      }
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  /// Starts the position stream, the service-status listener and the watchdog.
  void _beginTracking() {
    _watchStartedAt ??= DateTime.now();
    _listenServiceStatus();
    _startWatchdog();
    _startPositionStream();
  }

  void _startPositionStream() {
    if (_positionSubscription != null) return;

    // No distance filter: updates keep coming while the bus is stopped at a
    // stop, so the watchdog never mistakes stillness for signal loss.
    _positionSubscription =
        Geolocator.getPositionStream(
          locationSettings: buildLocationSettings(),
        ).listen(
          _onPosition,
          onError: (Object _) => _handleStreamError(),
          cancelOnError: false,
        );
  }

  void _restartPositionStream() {
    _lastRestartAt = DateTime.now();
    _positionSubscription?.cancel();
    _positionSubscription = null;
    _startPositionStream();
  }

  /// Re-subscribes with an increasing delay (2s, 4s, 8s ... up to 30s).
  void _handleStreamError() {
    _positionSubscription?.cancel();
    _positionSubscription = null;
    _resubscribeTimer?.cancel();

    final int seconds = math.min(
      30,
      2 * (1 << math.min(_resubscribeAttempts, 4)),
    );
    _resubscribeAttempts++;

    _resubscribeTimer = Timer(Duration(seconds: seconds), () {
      if (!mounted) return;
      _startPositionStream();
    });
  }

  void _listenServiceStatus() {
    if (_serviceSubscription != null) return;

    _serviceSubscription = Geolocator.getServiceStatusStream().listen((
      ServiceStatus status,
    ) {
      if (!mounted) return;
      final bool enabled = status == ServiceStatus.enabled;
      setState(() => _gpsDisabled = !enabled);
      if (enabled) {
        _resubscribeAttempts = 0;
        _restartPositionStream();
      }
    }, onError: (Object _) {});
  }

  void _startWatchdog() {
    if (_watchdog != null) return;

    _watchdog = Timer.periodic(_watchdogPeriod, (_) {
      if (!mounted || _locationDenied || _gpsDisabled) return;

      final DateTime now = DateTime.now();
      final DateTime? reference = _lastAcceptedAt ?? _watchStartedAt;
      if (reference == null) return;

      if (now.difference(reference) > _staleAfter) {
        if (!_gpsWeak) setState(() => _gpsWeak = true);

        final DateTime? lastRestart = _lastRestartAt;
        if (lastRestart == null ||
            now.difference(lastRestart) > _restartCooldown) {
          _restartPositionStream();
        }
      }
    });
  }

  /// Re-checks service and permission when the app returns from background.
  Future<void> _onResume() async {
    final bool enabled = await Geolocator.isLocationServiceEnabled();
    final LocationPermission permission = await Geolocator.checkPermission();
    if (!mounted) return;

    final bool permitted =
        permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;

    setState(() {
      _gpsDisabled = !enabled;
      _locationDenied = !permitted;
    });

    if (enabled && permitted) {
      _beginTracking();
      _restartPositionStream();
    }
  }

  // ---------------------------------------------------------------------------
  // GPS fix filtering
  // ---------------------------------------------------------------------------

  void _onPosition(Position position) {
    if (!mounted) return;

    final LatLng point = LatLng(position.latitude, position.longitude);

    // 1. Only positions inside Bechar (emulator default is California).
    if (_ignoreFixesOutsideBechar && !BecharMapConfig.bounds.contains(point)) {
      if (!_outsideBechar) setState(() => _outsideBechar = true);
      return;
    }
    if (_outsideBechar) setState(() => _outsideBechar = false);

    // 2. Accuracy filter.
    final bool first = _busLocation == null;
    final double limit = first ? _maxFirstAccuracyMeters : _maxAccuracyMeters;
    if (position.accuracy > limit) return;

    // 3. Impossible jump filter.
    final LatLng? previous = _busLocation;
    final DateTime? previousTime = _lastFixTime;
    if (previous != null && previousTime != null) {
      final double seconds = math.max(
        1.0,
        position.timestamp.difference(previousTime).inMilliseconds / 1000,
      );
      final double meters = geoDistance.as(LengthUnit.Meter, previous, point);
      final bool impossible =
          meters / seconds > BecharMapConfig.maxPlausibleSpeed;

      if (impossible && _jumpStreak < _maxJumpStreak) {
        _jumpStreak++;
        return;
      }
    }

    _jumpStreak = 0;
    _resubscribeAttempts = 0;
    _lastFixTime = position.timestamp;
    _lastAcceptedAt = DateTime.now();
    _applyPosition(point, position.accuracy);
  }

  void _applyPosition(LatLng point, double accuracy) {
    final bool first = _busLocation == null;

    setState(() {
      _busLocation = point;
      _accuracyMeters = accuracy;
      _gpsWeak = false;
      if (first) _isFollowing = true;
      if (_tripActive) {
        _appendToTrail(point);
        _updateProgress(point);
      }
    });

    widget.onPositionChanged?.call(point);

    if (first) {
      _moveCamera(point, BecharMapConfig.followZoom);
    } else if (_isFollowing) {
      _moveCamera(point, null);
    }

    // Side effects run outside setState.
    if (_tripActive) _processStops(point);
  }

  void _appendToTrail(LatLng point) {
    if (_trail.isEmpty) {
      _trail.add(point);
      return;
    }
    final double step = geoDistance.as(LengthUnit.Meter, _trail.last, point);
    if (step >= BecharMapConfig.trailMinStepMeters) {
      _traveledMeters += step;
      _trail.add(point);
    }
  }

  void _moveCamera(LatLng target, double? zoom) {
    if (!_mapReady) return;
    _mapController.move(target, zoom ?? _mapController.camera.zoom);
  }

  void _recenter() {
    final LatLng? bus = _busLocation;
    if (bus == null) {
      _initLocation();
      return;
    }
    setState(() => _isFollowing = true);
    _moveCamera(bus, BecharMapConfig.followZoom);
  }

  // ---------------------------------------------------------------------------
  // Line plan (stops, direction, route from the backend)
  // ---------------------------------------------------------------------------

  /// Builds stops and route for the current direction from the widget data.
  ///
  /// With [keepProgress] and a running trip, the next stop is kept and the
  /// bus progress is recomputed on the new geometry (never reset to zero).
  void _applyPlan({bool fit = false, bool keepProgress = false}) {
    if (!mounted) return;

    final bool outbound = _direction == TripDirection.outbound;

    final List<BusStop> stops = !_hasPlan
        ? const <BusStop>[]
        : (outbound
              ? List<BusStop>.of(widget.stops)
              : widget.stops.reversed.toList(growable: false));

    final BackendRoute? source = outbound
        ? widget.route
        : (widget.returnRoute ?? widget.route?.reversed);
    final RouteInfo? route = source?.toRouteInfo();
    final List<int> stopIndex = route == null
        ? const <int>[]
        : mapStopsToRoute(stops, route);

    final bool keep = keepProgress && _tripActive;

    setState(() {
      _activeStops = stops;
      _route = route;
      _stopRouteIndex = stopIndex;

      if (keep) {
        _nextStopIndex = _nextStopIndex.clamp(0, stops.length);

        // Search again on the new geometry, starting after the last stop
        // that was already reached.
        final int lastReached = _nextStopIndex - 1;
        _routeIndex = (lastReached >= 0 && lastReached < stopIndex.length)
            ? stopIndex[lastReached]
            : 0;

        final LatLng? bus = _busLocation;
        if (bus != null && route != null) {
          _updateProgress(bus);
        } else {
          _remainingMeters = route?.totalMeters ?? 0;
        }
      } else {
        _routeIndex = 0;
        _nextStopIndex = 0;
        _remainingMeters = route?.totalMeters ?? 0;
        _offRoute = false;
      }
    });

    if (fit) _fitPlan();
  }

  void _toggleDirection() {
    if (_tripActive) {
      _showMessage('End the current trip before changing direction.');
      return;
    }
    setState(() => _direction = _direction.opposite);
    _applyPlan(fit: true);
  }

  /// Shows the whole line (route if available, otherwise the stops).
  void _fitPlan() {
    if (!_mapReady) return;

    final List<LatLng> points =
        _route?.points ??
        _activeStops.map((BusStop s) => s.position).toList(growable: false);
    if (points.length < 2) return;

    setState(() => _isFollowing = false);
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(points),
        padding: const EdgeInsets.fromLTRB(48, 110, 48, 330),
      ),
    );
  }

  /// Distance along the route from the bus to the vertex at [toIndex].
  double _distanceAlong(RouteInfo route, LatLng bus, int toIndex) {
    final int current = _routeIndex.clamp(0, route.points.length - 1);
    final int target = toIndex.clamp(0, route.points.length - 1);
    final double ahead = math.max(
      0.0,
      route.cumulative[target] - route.cumulative[current],
    );
    return ahead + geoDistance.as(LengthUnit.Meter, bus, route.points[current]);
  }

  /// Updates progress along the route. Runs inside setState: no side effects.
  void _updateProgress(LatLng bus) {
    final RouteInfo? route = _route;
    if (route == null) return;

    final RouteProgress progress = computeProgress(
      route.points,
      bus,
      fromIndex: _routeIndex,
    );
    _routeIndex = progress.nearestIndex;
    _offRoute = progress.offRouteMeters > BecharMapConfig.offRouteMeters;
    _remainingMeters = _distanceAlong(route, bus, route.points.length - 1);
  }

  // ---------------------------------------------------------------------------
  // Stops: arrival is confirmed only when the bus is really at the stop
  // ---------------------------------------------------------------------------

  void _processStops(LatLng bus) {
    if (!_hasPlan) return;

    final List<BusStop> stops = _activeStops;
    final int index = _nextStopIndex;
    if (index < 0 || index >= stops.length) return;

    final BusStop stop = stops[index];
    final double distance = geoDistance.as(
      LengthUnit.Meter,
      bus,
      stop.position,
    );
    if (distance > BecharMapConfig.stopRadiusMeters) return;

    final StopArrival arrival = StopArrival(
      stop: stop,
      direction: _direction,
      time: DateTime.now(),
    );

    setState(() {
      _nextStopIndex = index + 1;
      _arrivals.add(arrival);
    });

    widget.onStopReached?.call(arrival);

    if (index + 1 >= stops.length) {
      _finishTrip(completed: true);
    } else {
      _showMessage('Arrived at ${stop.name}.');
    }
  }

  /// Manual skip, only for a stop the bus really could not serve.
  Future<void> _skipNextStop() async {
    final int index = _nextStopIndex;
    if (!_tripActive || index < 0 || index >= _activeStops.length - 1) return;

    final BusStop stop = _activeStops[index];

    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            'Skip ${stop.name}?',
            style: const TextStyle(
              color: AppColors.navy,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: const Text(
            'The stop will be reported as skipped, not as reached.',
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
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text(
                'Skip',
                style: TextStyle(
                  color: AppColors.orange,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        );
      },
    );

    // The trip may have changed while the dialog was open.
    if (confirmed != true || !mounted || !_tripActive) return;
    if (_nextStopIndex != index) return;

    final StopArrival skipped = StopArrival(
      stop: stop,
      direction: _direction,
      time: DateTime.now(),
    );

    setState(() => _nextStopIndex = index + 1);
    widget.onStopSkipped?.call(skipped);
  }

  // ---------------------------------------------------------------------------
  // Trip lifecycle
  // ---------------------------------------------------------------------------

  Future<void> _startTrip() async {
    if (_busLocation == null) {
      await _initLocation();
      if (_busLocation == null) {
        _showMessage('Cannot start: bus location not available yet.');
        return;
      }
    }
    if (!mounted) return;

    final LatLng start = _busLocation!;

    setState(() {
      _tripActive = true;
      _tripStartedAt = DateTime.now();
      _elapsed = Duration.zero;
      _traveledMeters = 0;
      _trail
        ..clear()
        ..add(start);
      _arrivals.clear();
      _routeIndex = 0;
      _nextStopIndex = 0;
      _isFollowing = true;
      _updateProgress(start);
    });

    _moveCamera(start, BecharMapConfig.followZoom);

    _elapsedTimer?.cancel();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final DateTime? startedAt = _tripStartedAt;
      if (!mounted || startedAt == null) return;
      setState(() => _elapsed = DateTime.now().difference(startedAt));
    });

    // If the bus starts at the first stop, register it immediately.
    _processStops(start);
  }

  void _finishTrip({required bool completed}) {
    final DateTime? startedAt = _tripStartedAt;
    if (startedAt == null || !_tripActive) return;

    final TripSummary summary = TripSummary(
      direction: _direction,
      startedAt: startedAt,
      endedAt: DateTime.now(),
      distanceMeters: _traveledMeters,
      path: List<LatLng>.unmodifiable(_trail),
      arrivals: List<StopArrival>.unmodifiable(_arrivals),
      completed: completed,
    );

    _elapsedTimer?.cancel();

    final bool switchDirection = completed && _hasPlan;
    final String finishedLabel = _direction.label;

    setState(() {
      _tripActive = false;
      _tripStartedAt = null;
      _trail.clear();
      _arrivals.clear();
      if (switchDirection) _direction = _direction.opposite;
    });

    widget.onTripFinished?.call(summary);

    final String result =
        '${formatDistance(summary.distanceMeters)} '
        'in ${formatDuration(summary.duration)}';
    _showMessage(
      completed
          ? '$finishedLabel trip completed: $result. '
                '${_hasPlan ? '${_direction.label} trip is ready.' : ''}'
          : 'Trip ended: $result.',
    );

    // Reset the plan: full route again, ready for the next trip.
    _applyPlan(fit: true);
  }

  /// Stops a running trip without reporting it (used when the line changes).
  void _abortTrip() {
    _elapsedTimer?.cancel();
    setState(() {
      _tripActive = false;
      _tripStartedAt = null;
      _trail.clear();
      _arrivals.clear();
      _direction = TripDirection.outbound;
    });
  }

  // ---------------------------------------------------------------------------
  // UI helpers
  // ---------------------------------------------------------------------------

  void _showMessage(
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    if (!mounted) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.navy,
          action: actionLabel == null
              ? null
              : SnackBarAction(
                  label: actionLabel,
                  textColor: AppColors.orange,
                  onPressed: () => onAction?.call(),
                ),
        ),
      );
  }

  void _onTileError() {
    if (!mounted || _tilesFailing) return;
    setState(() => _tilesFailing = true);
  }

  void _retryTiles() {
    setState(() {
      _tilesFailing = false;
      _tileReloadKey++;
    });
  }

  void _togglePanel() => setState(() => _panelExpanded = !_panelExpanded);

  StopStatus _statusOf(int index) {
    if (index < _nextStopIndex) return StopStatus.reached;
    if (index == _nextStopIndex) return StopStatus.next;
    return StopStatus.upcoming;
  }

  BusStop? get _nextStop {
    if (_nextStopIndex < 0 || _nextStopIndex >= _activeStops.length) {
      return null;
    }
    return _activeStops[_nextStopIndex];
  }

  /// Remaining part of the route, starting at the bus (light blue line).
  List<LatLng> get _remainingPoints {
    final RouteInfo? route = _route;
    if (route == null) return const <LatLng>[];
    if (!_tripActive) return route.points;
    final int from = _routeIndex.clamp(0, route.points.length - 1);
    final List<LatLng> rest = route.points.sublist(from);
    final LatLng? bus = _busLocation;
    return bus == null ? rest : <LatLng>[bus, ...rest];
  }

  Duration _durationForDistance(double meters) {
    final RouteInfo? route = _route;
    if (route == null || route.totalMeters <= 0) return Duration.zero;
    final double ratio = (meters / route.totalMeters).clamp(0.0, 1.0);
    return Duration(seconds: (route.durationSeconds * ratio).round());
  }

  double? get _distanceToNextStop {
    final RouteInfo? route = _route;
    final LatLng? bus = _busLocation;
    if (!_tripActive ||
        route == null ||
        bus == null ||
        _nextStopIndex >= _stopRouteIndex.length) {
      return null;
    }
    return _distanceAlong(route, bus, _stopRouteIndex[_nextStopIndex]);
  }

  String get _summaryText {
    final RouteInfo? route = _route;

    if (_tripActive) {
      if (route != null) {
        return '${formatDistance(_remainingMeters)} left  •  '
            '${formatDuration(_durationForDistance(_remainingMeters))}';
      }
      return '${formatDistance(_traveledMeters)}  •  '
          '${formatDuration(_elapsed)}';
    }

    if (route != null) {
      return '${formatDistance(route.distanceMeters)}  •  '
          '${formatDuration(Duration(seconds: route.durationSeconds.round()))}';
    }
    return _busLocation == null ? 'Locating bus…' : 'Ready to start';
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: Stack(
        children: <Widget>[
          Positioned.fill(child: _buildMap()),
          Positioned(top: 0, left: 0, right: 0, child: _buildTopOverlay()),
          Positioned(left: 0, right: 0, bottom: 0, child: _buildBottomArea()),
        ],
      ),
    );
  }

  Widget _buildMap() {
    final LatLng? bus = _busLocation;
    final List<LatLng> remaining = _remainingPoints;

    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        backgroundColor: AppColors.surfaceTint,
        initialCenter: BecharMapConfig.center,
        initialZoom: BecharMapConfig.initialZoom,
        minZoom: BecharMapConfig.minZoom,
        maxZoom: BecharMapConfig.maxZoom,
        cameraConstraint: CameraConstraint.containCenter(
          bounds: BecharMapConfig.bounds,
        ),
        interactionOptions: const InteractionOptions(
          flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
        ),
        onMapReady: () {
          _mapReady = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            final LatLng? current = _busLocation;
            if (current != null) {
              _moveCamera(current, BecharMapConfig.followZoom);
            } else {
              _fitPlan();
            }
          });
        },
        onPositionChanged: (MapCamera camera, bool hasGesture) {
          if (hasGesture && _isFollowing) {
            setState(() => _isFollowing = false);
          }
        },
      ),
      children: <Widget>[
        TileLayer(
          key: ValueKey<int>(_tileReloadKey),
          urlTemplate: BecharMapConfig.tileUrl,
          userAgentPackageName: BecharMapConfig.userAgentPackage,
          maxNativeZoom: 19,
          evictErrorTileStrategy:
              EvictErrorTileStrategy.notVisibleRespectMargin,
          errorTileCallback: (TileImage tile, Object error, StackTrace? trace) {
            _onTileError();
          },
        ),
        // Remaining route (light blue): shrinks as the bus moves.
        if (remaining.length >= 2)
          PolylineLayer(
            polylines: <Polyline>[
              Polyline(
                points: remaining,
                strokeWidth: 6,
                color: AppColors.lightBlue,
                borderStrokeWidth: 2,
                borderColor: AppColors.white,
              ),
            ],
          ),
        // Path already driven (orange): grows live behind the bus.
        if (_trail.length >= 2)
          PolylineLayer(
            polylines: <Polyline>[
              Polyline(
                points: List<LatLng>.of(_trail),
                strokeWidth: 6,
                color: AppColors.orange,
                borderStrokeWidth: 2,
                borderColor: AppColors.white,
              ),
            ],
          ),
        // GPS accuracy circle.
        if (bus != null && _accuracyMeters > 0)
          CircleLayer(
            circles: <CircleMarker>[
              CircleMarker(
                point: bus,
                radius: _accuracyMeters.clamp(5, 200).toDouble(),
                useRadiusInMeter: true,
                color: AppColors.lightBlue.withValues(alpha: 0.15),
                borderStrokeWidth: 1,
                borderColor: AppColors.lightBlue.withValues(alpha: 0.5),
              ),
            ],
          ),
        MarkerLayer(
          markers: <Marker>[
            for (int i = 0; i < _activeStops.length; i++)
              Marker(
                point: _activeStops[i].position,
                width: _statusOf(i) == StopStatus.next ? 38 : 30,
                height: _statusOf(i) == StopStatus.next ? 38 : 30,
                child: _StopMarker(number: i + 1, status: _statusOf(i)),
              ),
            if (bus != null)
              Marker(
                point: bus,
                width: 40,
                height: 40,
                child: const _BusMarker(),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildTopOverlay() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                _StatusPill(active: _tripActive),
                const SizedBox(width: 8),
                if (_hasPlan)
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _DirectionPill(
                        direction: _direction,
                        from:
                            (_activeStops.isEmpty
                                    ? widget.stops.first
                                    : _activeStops.first)
                                .name,
                        to:
                            (_activeStops.isEmpty
                                    ? widget.stops.last
                                    : _activeStops.last)
                                .name,
                        enabled: !_tripActive,
                        onTap: _toggleDirection,
                      ),
                    ),
                  ),
              ],
            ),
            if (_gpsDisabled) ...<Widget>[
              const SizedBox(height: 8),
              _InfoBanner(
                icon: Icons.gps_off_rounded,
                text: 'Location services are turned off.',
                actionLabel: 'Settings',
                onAction: Geolocator.openLocationSettings,
              ),
            ],
            if (_gpsWeak && !_gpsDisabled && !_locationDenied) ...<Widget>[
              const SizedBox(height: 8),
              const _InfoBanner(
                icon: Icons.signal_cellular_connected_no_internet_0_bar_rounded,
                text: 'Weak GPS signal. Reconnecting…',
              ),
            ],
            if (_outsideBechar) ...<Widget>[
              const SizedBox(height: 8),
              const _InfoBanner(
                icon: Icons.explore_off_rounded,
                text:
                    'GPS reports a position outside Bechar. '
                    'On an emulator, set its location to Bechar.',
              ),
            ],
            if (_tripActive && _offRoute) ...<Widget>[
              const SizedBox(height: 8),
              const _InfoBanner(
                icon: Icons.alt_route_rounded,
                text: 'You are away from the planned route.',
              ),
            ],
            if (_tilesFailing) ...<Widget>[
              const SizedBox(height: 8),
              _InfoBanner(
                icon: Icons.wifi_off_rounded,
                text: 'Map tiles failed to load. Check your connection.',
                actionLabel: 'Retry',
                onAction: _retryTiles,
              ),
            ],
            if (_locationDenied) ...<Widget>[
              const SizedBox(height: 8),
              _InfoBanner(
                icon: Icons.location_off_rounded,
                text: 'Location access is required to track the bus.',
                actionLabel: 'Allow',
                onAction: _initLocation,
              ),
            ],
          ],
        ),
      ).animate().fadeIn(duration: 300.ms),
    );
  }

  Widget _buildBottomArea() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            _buildMapControls(),
            const SizedBox(height: 12),
            _buildPanel(),
          ],
        ),
      ),
    ).animate().fadeIn(duration: 350.ms).slideY(begin: 0.15, end: 0);
  }

  Widget _buildMapControls() {
    final bool canFit = _route != null || _activeStops.length >= 2;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (canFit) ...<Widget>[
          _MapButton(
            icon: Icons.route_rounded,
            tooltip: 'Show full route',
            onPressed: _fitPlan,
          ),
          const SizedBox(height: 12),
        ],
        _MapButton(
          icon: _isFollowing
              ? Icons.my_location_rounded
              : Icons.location_searching_rounded,
          tooltip: 'Center on bus',
          highlighted: _isFollowing,
          loading: _isLocating && _busLocation == null,
          onPressed: _recenter,
        ),
      ],
    );
  }

  Widget _buildNextStopStrip() {
    final BusStop? stop = _nextStop;
    if (!_hasPlan || stop == null) return const SizedBox.shrink();

    final double? distance = _distanceToNextStop;
    final String detail = distance == null
        ? 'Stop ${_nextStopIndex + 1} of ${_activeStops.length}'
        : '${_nextStopIndex + 1}/${_activeStops.length}  •  '
              '${formatDistance(distance)}  •  '
              '${formatDuration(_durationForDistance(distance))}';

    final bool canSkip =
        _tripActive && _nextStopIndex < _activeStops.length - 1;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: _NextStopStrip(
        label: _tripActive ? 'Next stop' : 'First stop',
        name: stop.name,
        detail: detail,
        number: _nextStopIndex + 1,
        onSkip: canSkip ? _skipNextStop : null,
      ),
    );
  }

  Widget _buildExpandedContent(RouteInfo? route) {
    final double maxHeight = MediaQuery.sizeOf(context).height * 0.32;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: _MetricTile(
                    icon: Icons.straighten_rounded,
                    label: _tripActive ? 'Distance left' : 'Route distance',
                    value: route == null
                        ? '--'
                        : formatDistance(
                            _tripActive
                                ? _remainingMeters
                                : route.distanceMeters,
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _MetricTile(
                    icon: Icons.schedule_rounded,
                    label: _tripActive ? 'Time left' : 'Estimated time',
                    value: route == null
                        ? '--'
                        : formatDuration(
                            _tripActive
                                ? _durationForDistance(_remainingMeters)
                                : Duration(
                                    seconds: route.durationSeconds.round(),
                                  ),
                          ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: _MetricTile(
                    icon: Icons.timeline_rounded,
                    label: 'Traveled',
                    value: _tripActive ? formatDistance(_traveledMeters) : '--',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _MetricTile(
                    icon: Icons.timer_outlined,
                    label: 'Elapsed',
                    value: _tripActive ? formatDuration(_elapsed) : '--',
                  ),
                ),
              ],
            ),
            if (_activeStops.isNotEmpty) ...<Widget>[
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${_direction.label} stops',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy.withValues(alpha: 0.65),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              for (int i = 0; i < _activeStops.length; i++)
                _StopRow(
                  number: i + 1,
                  name: _activeStops[i].name,
                  status: _statusOf(i),
                  isLast: i == _activeStops.length - 1,
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPanel() {
    final RouteInfo? route = _route;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _PanelHeader(
            expanded: _panelExpanded,
            summary: _summaryText,
            onTap: _togglePanel,
            onDrag: (bool expand) {
              if (expand != _panelExpanded) _togglePanel();
            },
          ),
          _buildNextStopStrip(),
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: _panelExpanded
                ? _buildExpandedContent(route)
                : const SizedBox(width: double.infinity),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                onPressed: _tripActive
                    ? () => _finishTrip(completed: false)
                    : _startTrip,
                style: FilledButton.styleFrom(
                  backgroundColor: _tripActive
                      ? AppColors.navy
                      : AppColors.orange,
                  foregroundColor: AppColors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: Icon(
                  _tripActive ? Icons.stop_rounded : Icons.play_arrow_rounded,
                ),
                label: Text(
                  _tripActive
                      ? 'End Trip'
                      : (_hasPlan
                            ? 'Start ${_direction.label} Trip'
                            : 'Start Trip'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Reusable widgets
// -----------------------------------------------------------------------------

class _PanelHeader extends StatelessWidget {
  const _PanelHeader({
    required this.expanded,
    required this.summary,
    required this.onTap,
    required this.onDrag,
  });

  final bool expanded;
  final String summary;
  final VoidCallback onTap;

  /// Called with `true` when dragged up (expand) and `false` when dragged down.
  final ValueChanged<bool> onDrag;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onVerticalDragEnd: (DragEndDetails details) {
        final double velocity = details.primaryVelocity ?? 0;
        if (velocity < -150) onDrag(true);
        if (velocity > 150) onDrag(false);
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.navy.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                const Icon(
                  Icons.route_rounded,
                  size: 20,
                  color: AppColors.lightBlue,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    summary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navy,
                    ),
                  ),
                ),
                AnimatedRotation(
                  turns: expanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 250),
                  child: const Icon(
                    Icons.keyboard_arrow_up_rounded,
                    color: AppColors.navy,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NextStopStrip extends StatelessWidget {
  const _NextStopStrip({
    required this.label,
    required this.name,
    required this.detail,
    required this.number,
    this.onSkip,
  });

  final String label;
  final String name;
  final String detail;
  final int number;
  final VoidCallback? onSkip;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceTint,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.orange,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              style: const TextStyle(
                color: AppColors.white,
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.navy.withValues(alpha: 0.65),
                  ),
                ),
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
                Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.lightBlue,
                  ),
                ),
              ],
            ),
          ),
          if (onSkip != null)
            TextButton(
              onPressed: onSkip,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.orange,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 34),
              ),
              child: const Text(
                'Skip',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
        ],
      ),
    );
  }
}

class _StopRow extends StatelessWidget {
  const _StopRow({
    required this.number,
    required this.name,
    required this.status,
    required this.isLast,
  });

  final int number;
  final String name;
  final StopStatus status;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final bool reached = status == StopStatus.reached;
    final bool next = status == StopStatus.next;

    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 8),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 26,
            height: 26,
            child: _StopMarker(number: number, status: status, compact: true),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: next ? FontWeight.w800 : FontWeight.w600,
                color: reached
                    ? AppColors.navy.withValues(alpha: 0.45)
                    : AppColors.navy,
              ),
            ),
          ),
          if (reached)
            const Icon(
              Icons.check_rounded,
              size: 18,
              color: AppColors.lightBlue,
            ),
          if (next)
            const Text(
              'NEXT',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: AppColors.orange,
              ),
            ),
        ],
      ),
    );
  }
}

class _StopMarker extends StatelessWidget {
  const _StopMarker({
    required this.number,
    required this.status,
    this.compact = false,
  });

  final int number;
  final StopStatus status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final bool reached = status == StopStatus.reached;
    final bool next = status == StopStatus.next;

    final Color fill = reached
        ? AppColors.lightBlue
        : (next ? AppColors.orange : AppColors.white);
    final Color border = (reached || next) ? AppColors.white : AppColors.navy;
    final Color foreground = (reached || next)
        ? AppColors.white
        : AppColors.navy;

    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        shape: BoxShape.circle,
        border: Border.all(color: border, width: compact ? 2 : 2.5),
        boxShadow: compact
            ? null
            : const <BoxShadow>[
                BoxShadow(color: Color(0x44000000), blurRadius: 6),
              ],
      ),
      child: reached
          ? Icon(
              Icons.check_rounded,
              size: compact ? 14 : 16,
              color: foreground,
            )
          : Text(
              '$number',
              style: TextStyle(
                color: foreground,
                fontWeight: FontWeight.w800,
                fontSize: compact ? 11 : 13,
              ),
            ),
    );
  }
}

class _BusMarker extends StatelessWidget {
  const _BusMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.orange,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.white, width: 3),
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Color(0x55000000), blurRadius: 8),
        ],
      ),
      child: const Icon(
        Icons.directions_bus_rounded,
        color: AppColors.white,
        size: 20,
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? AppColors.orange : AppColors.lightBlue,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            active ? 'On trip' : 'Idle',
            style: const TextStyle(
              color: AppColors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _DirectionPill extends StatelessWidget {
  const _DirectionPill({
    required this.direction,
    required this.from,
    required this.to,
    required this.enabled,
    required this.onTap,
  });

  final TripDirection direction;
  final String from;
  final String to;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.white,
      elevation: 3,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.swap_horiz_rounded,
                size: 18,
                color: enabled
                    ? AppColors.orange
                    : AppColors.navy.withValues(alpha: 0.35),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  '${direction.label}: $from → $to',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({
    required this.icon,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.orange, width: 1.2),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 20, color: AppColors.orange),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.navy,
              ),
            ),
          ),
          if (actionLabel != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.orange,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 32),
              ),
              child: Text(actionLabel!),
            ),
        ],
      ),
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.highlighted = false,
    this.loading = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool highlighted;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: highlighted ? AppColors.orange : AppColors.white,
      elevation: 4,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: loading ? null : onPressed,
        child: Tooltip(
          message: tooltip,
          child: SizedBox(
            width: 52,
            height: 52,
            child: Center(
              child: loading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColors.orange,
                      ),
                    )
                  : Icon(
                      icon,
                      color: highlighted ? AppColors.white : AppColors.navy,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceTint,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, size: 22, color: AppColors.lightBlue),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.navy.withValues(alpha: 0.65),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
