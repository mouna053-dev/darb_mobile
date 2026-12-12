import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:darb/app_colors.dart';
import 'package:darb/bus_core.dart';

class StudentMapScreen extends StatefulWidget {
  const StudentMapScreen({
    super.key,
    this.stops = const <BusStop>[],
    this.route,
    this.returnRoute,
    this.busPosition,
    this.returning = false,
    this.selectedStopId,
    this.onStopSelected,
    this.isActive = true,
  });

  /// Stops of the line in OUTBOUND order. Provided by the backend.
  final List<BusStop> stops;

  /// Outbound route (path, distance, duration). Provided by the backend.
  final BackendRoute? route;

  /// Return route. When null, [route] is used in reverse.
  final BackendRoute? returnRoute;

  /// Live position of the bus (null when no bus is on a trip).
  final LatLng? busPosition;

  /// True when the bus is currently on its return trip.
  final bool returning;

  /// Stop chosen by the student (e.g. from the search screen).
  final String? selectedStopId;

  final ValueChanged<BusStop>? onStopSelected;

  /// True while this tab is visible. Location is requested on first show.
  final bool isActive;

  @override
  State<StudentMapScreen> createState() => _StudentMapScreenState();
}

class _StudentMapScreenState extends State<StudentMapScreen>
    with WidgetsBindingObserver {
  // GPS filtering ------------------------------------------------------------
  static const double _maxFirstAccuracyMeters = 200;
  static const double _maxAccuracyMeters = 50;
  static const int _maxJumpStreak = 4;

  // GPS recovery -------------------------------------------------------------
  static const Duration _watchdogPeriod = Duration(seconds: 5);
  static const Duration _staleAfter = Duration(seconds: 25);
  static const Duration _restartCooldown = Duration(seconds: 30);

  /// The bus counts as "past" a stop when it is this far beyond it.
  static const double _passedMeters = 50;

  final MapController _mapController = MapController();

  StreamSubscription<Position>? _positionSubscription;
  StreamSubscription<ServiceStatus>? _serviceSubscription;
  Timer? _resubscribeTimer;
  Timer? _watchdog;

  int _resubscribeAttempts = 0;
  int _jumpStreak = 0;
  DateTime? _watchStartedAt;
  DateTime? _lastAcceptedAt;
  DateTime? _lastRestartAt;

  bool _mapReady = false;
  bool _isLocating = false;
  bool _locationStarted = false;
  bool _locationDenied = false;
  bool _gpsDisabled = false;
  bool _gpsWeak = false;
  bool _outsideBechar = false;
  bool _tilesFailing = false;
  bool _didInitialFit = false;
  bool _userMovedMap = false;
  int _tileReloadKey = 0;

  // Student
  LatLng? _me;
  double _meAccuracy = 0;
  DateTime? _lastFixTime;

  // Line
  List<BusStop> _activeStops = const <BusStop>[];
  RouteInfo? _route;
  List<int> _stopRouteIndex = const <int>[];
  int _busIndex = 0;
  bool _busOffRoute = false;
  String? _selectedId;

  // ---------------------------------------------------------------------------
  // Lifecycle
  // ---------------------------------------------------------------------------

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _selectedId = widget.selectedStopId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _applyPlan();
      if (widget.isActive) _ensureTracking();
    });
  }

  @override
  void didUpdateWidget(covariant StudentMapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    final bool structureChanged =
        !_sameStops(widget.stops, oldWidget.stops) ||
        widget.returning != oldWidget.returning;
    final bool routesChanged =
        !BackendRoute.same(widget.route, oldWidget.route) ||
        !BackendRoute.same(widget.returnRoute, oldWidget.returnRoute);

    if (structureChanged || routesChanged) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _applyPlan(refit: structureChanged);
      });
    }

    if (widget.busPosition != oldWidget.busPosition) _recomputeBus();

    final String? newId = widget.selectedStopId;
    if (newId != null && newId != oldWidget.selectedStopId) {
      _selectedId = newId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focusSelected();
      });
    }

    if (widget.isActive && !oldWidget.isActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _ensureTracking();
        _tryInitialFit();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _locationStarted) _onResume();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _positionSubscription?.cancel();
    _serviceSubscription?.cancel();
    _resubscribeTimer?.cancel();
    _watchdog?.cancel();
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
  // Student location: permission, stream, recovery
  // ---------------------------------------------------------------------------

  void _ensureTracking() {
    if (_locationStarted) return;
    _locationStarted = true;
    _initLocation();
  }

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
      _showMessage('Location permission is required to show your position.');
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
      if (_me == null) _showMessage('Waiting for GPS signal…');
    } catch (_) {
      if (_me == null) _showMessage('Unable to determine your location.');
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  void _beginTracking() {
    _watchStartedAt ??= DateTime.now();
    _listenServiceStatus();
    _startWatchdog();
    _startPositionStream();
  }

  void _startPositionStream() {
    if (_positionSubscription != null) return;

    // distanceFilter 0: updates keep coming even when the student stands
    // still, so the watchdog never mistakes stillness for signal loss.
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
    if (!BecharMapConfig.bounds.contains(point)) {
      if (!_outsideBechar) setState(() => _outsideBechar = true);
      return;
    }
    if (_outsideBechar) setState(() => _outsideBechar = false);

    // 2. Accuracy filter.
    final bool first = _me == null;
    final double limit = first ? _maxFirstAccuracyMeters : _maxAccuracyMeters;
    if (position.accuracy > limit) return;

    // 3. Impossible jump filter.
    final LatLng? previous = _me;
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

    setState(() {
      _me = point;
      _meAccuracy = position.accuracy;
      _gpsWeak = false;
    });

    // The first fix shows the student's exact position.
    if (first && widget.isActive && !_userMovedMap) {
      _moveCamera(point, BecharMapConfig.followZoom);
    }
  }

  void _goToMe() {
    final LatLng? me = _me;
    if (me == null) {
      _locationStarted = true;
      _initLocation();
      return;
    }
    _moveCamera(me, BecharMapConfig.followZoom);
  }

  void _moveCamera(LatLng target, double zoom) {
    if (!_mapReady) return;
    _mapController.move(target, zoom);
  }

  // ---------------------------------------------------------------------------
  // Line (stops + route from the backend)
  // ---------------------------------------------------------------------------

  void _applyPlan({bool refit = true}) {
    if (!mounted) return;

    final bool back = widget.returning;

    final List<BusStop> stops = back
        ? widget.stops.reversed.toList(growable: false)
        : List<BusStop>.of(widget.stops);

    final BackendRoute? source = back
        ? (widget.returnRoute ?? widget.route?.reversed)
        : widget.route;
    final RouteInfo? route = source?.toRouteInfo();

    setState(() {
      _activeStops = stops;
      _route = route;
      _stopRouteIndex = route == null
          ? const <int>[]
          : mapStopsToRoute(stops, route);
      if (refit) _didInitialFit = false;
      if (_selectedId != null &&
          !stops.any((BusStop s) => s.id == _selectedId)) {
        _selectedId = null;
      }
      _recomputeBus();
    });

    _tryInitialFit();
  }

  /// Shows the whole line once, only while the student has no position yet
  /// and has not moved the map.
  void _tryInitialFit() {
    final RouteInfo? route = _route;
    if (_didInitialFit ||
        !_mapReady ||
        !widget.isActive ||
        route == null ||
        _me != null ||
        _userMovedMap) {
      return;
    }
    _didInitialFit = true;
    _fitRoute(route);
  }

  void _fitRoute(RouteInfo route) {
    if (!_mapReady || route.points.length < 2) return;
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(route.points),
        padding: const EdgeInsets.fromLTRB(48, 100, 48, 320),
      ),
    );
  }

  /// Updates the bus progress along the route. Never calls setState.
  void _recomputeBus() {
    final RouteInfo? route = _route;
    final LatLng? bus = widget.busPosition;
    if (route == null || bus == null) {
      _busIndex = 0;
      _busOffRoute = false;
      return;
    }
    final RouteProgress progress = computeProgress(route.points, bus);
    _busIndex = progress.nearestIndex;
    _busOffRoute = progress.offRouteMeters > BecharMapConfig.offRouteMeters;
  }

  void _selectStop(BusStop stop) {
    setState(() => _selectedId = stop.id);
    widget.onStopSelected?.call(stop);
    _moveCamera(stop.position, 15.5);
  }

  void _focusSelected() {
    final int? index = _selectedIndex;
    if (index == null) return;
    _moveCamera(_activeStops[index].position, 15.5);
  }

  // ---------------------------------------------------------------------------
  // Derived values
  // ---------------------------------------------------------------------------

  int? get _selectedIndex {
    final String? id = _selectedId;
    if (id == null) return null;
    final int index = _activeStops.indexWhere((BusStop s) => s.id == id);
    return index < 0 ? null : index;
  }

  /// Meters along the route between the bus and the selected stop.
  /// Negative when the bus is already beyond the stop.
  double? get _aheadToStop {
    final RouteInfo? route = _route;
    final int? index = _selectedIndex;
    if (route == null ||
        widget.busPosition == null ||
        index == null ||
        index >= _stopRouteIndex.length) {
      return null;
    }
    final int target = _stopRouteIndex[index];
    return route.cumulative[target] - route.cumulative[_busIndex];
  }

  bool get _busPassed {
    final double? ahead = _aheadToStop;
    return ahead != null && ahead < -_passedMeters;
  }

  double? get _busMetersToStop {
    final RouteInfo? route = _route;
    final LatLng? bus = widget.busPosition;
    final double? ahead = _aheadToStop;
    if (route == null || bus == null || ahead == null || _busPassed) {
      return null;
    }
    return math.max(0.0, ahead) +
        geoDistance.as(LengthUnit.Meter, bus, route.points[_busIndex]);
  }

  Duration? get _busEta {
    final RouteInfo? route = _route;
    final double? meters = _busMetersToStop;
    if (route == null || meters == null || route.totalMeters <= 0) return null;
    final double ratio = (meters / route.totalMeters).clamp(0.0, 1.0);
    return Duration(seconds: (route.durationSeconds * ratio).round());
  }

  double? get _metersFromMe {
    final LatLng? me = _me;
    final int? index = _selectedIndex;
    if (me == null || index == null) return null;
    return geoDistance.as(LengthUnit.Meter, me, _activeStops[index].position);
  }

  String get _statusMessage {
    if (_activeStops.length < 2) return 'No bus line is available yet.';
    if (widget.busPosition == null) return 'No bus is on a trip right now.';
    if (_selectedIndex == null) {
      return 'Select your stop to see the bus arrival time.';
    }
    if (_route == null) return 'Waiting for the route from the server.';
    if (_busPassed) return 'The bus has already passed this stop.';
    if (_busOffRoute) return 'The bus is away from its usual route.';
    return 'The bus is on its way to your stop.';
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
    ScaffoldMessenger.of(context)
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

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.background,
      child: Stack(
        children: <Widget>[
          Positioned.fill(child: _buildMap()),
          Positioned(top: 0, left: 0, right: 0, child: _buildTopOverlay()),
          Positioned(left: 0, right: 0, bottom: 0, child: _buildBottomArea()),
        ],
      ),
    );
  }

  Widget _buildMap() {
    final RouteInfo? route = _route;
    final LatLng? me = _me;
    final LatLng? bus = widget.busPosition;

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
            final LatLng? current = _me;
            if (current != null && widget.isActive && !_userMovedMap) {
              _moveCamera(current, BecharMapConfig.followZoom);
            } else {
              _tryInitialFit();
            }
          });
        },
        onPositionChanged: (MapCamera camera, bool hasGesture) {
          if (hasGesture) _userMovedMap = true;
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
        if (route != null)
          PolylineLayer(
            polylines: <Polyline>[
              Polyline(
                points: route.points,
                strokeWidth: 6,
                color: AppColors.lightBlue,
                borderStrokeWidth: 2,
                borderColor: AppColors.white,
              ),
            ],
          ),
        if (me != null && _meAccuracy > 0)
          CircleLayer(
            circles: <CircleMarker>[
              CircleMarker(
                point: me,
                radius: _meAccuracy.clamp(5, 200).toDouble(),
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
                width: 36,
                height: 36,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _selectStop(_activeStops[i]),
                  child: _StopMarker(
                    number: i + 1,
                    selected: _activeStops[i].id == _selectedId,
                  ),
                ),
              ),
            if (me != null)
              Marker(
                point: me,
                width: 44,
                height: 44,
                child: const _StudentMarker(),
              ),
            if (bus != null)
              Marker(
                point: bus,
                width: 44,
                height: 44,
                child: const _BusMarker(),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildTopOverlay() {
    final bool busLive = widget.busPosition != null;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                _StatusPill(
                  live: busLive,
                  text: busLive ? 'Bus live' : 'No bus on trip',
                ),
                const SizedBox(width: 8),
                if (_activeStops.length >= 2)
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _LinePill(
                        text:
                            '${_activeStops.first.name} → '
                            '${_activeStops.last.name}',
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
                text: 'Allow location to see where you are on the map.',
                actionLabel: 'Allow',
                onAction: _initLocation,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBottomArea() {
    final RouteInfo? route = _route;
    final LatLng? bus = widget.busPosition;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(right: 16, bottom: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (bus != null) ...<Widget>[
                _MapButton(
                  icon: Icons.directions_bus_rounded,
                  tooltip: 'Show the bus',
                  onPressed: () => _moveCamera(bus, BecharMapConfig.followZoom),
                ),
                const SizedBox(height: 12),
              ],
              if (route != null) ...<Widget>[
                _MapButton(
                  icon: Icons.route_rounded,
                  tooltip: 'Show full line',
                  onPressed: () => _fitRoute(route),
                ),
                const SizedBox(height: 12),
              ],
              _MapButton(
                icon: Icons.my_location_rounded,
                tooltip: 'My location',
                loading: _isLocating && _me == null,
                onPressed: _goToMe,
              ),
            ],
          ),
        ),
        _buildPanel(),
      ],
    );
  }

  Widget _buildPanel() {
    final double? busMeters = _busMetersToStop;
    final Duration? eta = _busEta;
    final double? fromMe = _metersFromMe;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 18,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Center(
            child: Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.navy.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Track your bus',
            style: TextStyle(
              color: AppColors.navy,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _statusMessage,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
          if (_activeStops.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _activeStops.length,
                separatorBuilder: (BuildContext context, int index) =>
                    const SizedBox(width: 8),
                itemBuilder: (BuildContext context, int i) {
                  final BusStop stop = _activeStops[i];
                  return _StopChip(
                    label: '${i + 1}. ${stop.name}',
                    selected: stop.id == _selectedId,
                    onTap: () => _selectStop(stop),
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: _InfoTile(
                  icon: Icons.straighten_rounded,
                  label: 'Bus distance',
                  value: busMeters == null ? '--' : formatDistance(busMeters),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _InfoTile(
                  icon: Icons.schedule_rounded,
                  label: 'Bus arrival',
                  value: eta == null ? '--' : formatDuration(eta),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _InfoTile(
                  icon: Icons.directions_walk_rounded,
                  label: 'From you',
                  value: fromMe == null ? '--' : formatDistance(fromMe),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Center(
            child: Text(
              '© OpenStreetMap contributors',
              style: TextStyle(color: Color(0xFF9AA5B5), fontSize: 9),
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

class _StopMarker extends StatelessWidget {
  const _StopMarker({required this.number, required this.selected});

  final int number;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected ? AppColors.orange : AppColors.white,
        shape: BoxShape.circle,
        border: Border.all(
          color: selected ? AppColors.white : AppColors.navy,
          width: 2.5,
        ),
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Color(0x44000000), blurRadius: 6),
        ],
      ),
      child: Text(
        '$number',
        style: TextStyle(
          color: selected ? AppColors.white : AppColors.navy,
          fontWeight: FontWeight.w800,
          fontSize: 13,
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
        size: 22,
      ),
    );
  }
}

/// The student's own position (graduation cap icon).
class _StudentMarker extends StatelessWidget {
  const _StudentMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.navy,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.white, width: 3),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: AppColors.lightBlue.withValues(alpha: 0.6),
            blurRadius: 10,
          ),
        ],
      ),
      child: const Icon(Icons.school_rounded, color: AppColors.white, size: 22),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.live, required this.text});

  final bool live;
  final String text;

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
              color: live ? AppColors.orange : AppColors.lightBlue,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            text,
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

class _LinePill extends StatelessWidget {
  const _LinePill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.white,
      elevation: 3,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(
              Icons.alt_route_rounded,
              size: 16,
              color: AppColors.orange,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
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
    );
  }
}

class _StopChip extends StatelessWidget {
  const _StopChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.orange : AppColors.surfaceTint,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? AppColors.white : AppColors.navy,
              ),
            ),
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
    this.loading = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.white,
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
                  : Icon(icon, color: AppColors.navy),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceTint,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, size: 15, color: AppColors.lightBlue),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    color: AppColors.navy.withValues(alpha: 0.65),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
        ],
      ),
    );
  }
}
