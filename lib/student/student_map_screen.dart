import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

// ------------------------------------------------------------
// DARB DESIGN SYSTEM
// ------------------------------------------------------------

class DarbColors {
  static const navy = Color(0xFF101D35);
  static const navyLight = Color(0xFF1B2D4B);
  static const orange = Color(0xFFFF8A24);
  static const coldBlue = Color(0xFF4DA3D9);
  static const background = Color(0xFFF3F7FC);
  static const surface = Colors.white;
  static const text = Color(0xFF17243A);
  static const secondaryText = Color(0xFF718096);
  static const border = Color(0xFFE5ECF4);
  static const success = Color(0xFF20A477);
  static const danger = Color(0xFFE05252);
}

// ------------------------------------------------------------
// ROUTE MODEL
// ------------------------------------------------------------

class RouteData {
  final List<LatLng> points;
  final double distanceM;
  final double durationS;

  const RouteData({
    required this.points,
    required this.distanceM,
    required this.durationS,
  });

  factory RouteData.fromJson(Map<String, dynamic> json) {
    final geometry = json['geometry'];

    if (geometry is! Map || geometry['coordinates'] is! List) {
      throw const FormatException('Invalid route geometry');
    }

    final coordinates = geometry['coordinates'] as List;

    final points = coordinates.map((coordinate) {
      if (coordinate is! List || coordinate.length < 2) {
        throw const FormatException('Invalid route coordinate');
      }

      return LatLng(
        (coordinate[1] as num).toDouble(),
        (coordinate[0] as num).toDouble(),
      );
    }).toList();

    return RouteData(
      points: points,
      distanceM: (json['distance'] as num).toDouble(),
      durationS: (json['duration'] as num).toDouble(),
    );
  }
}

enum PickMode { start, destination }

enum LocationState { unknown, ready, serviceOff, denied, deniedForever, error }

// ------------------------------------------------------------
// STUDENT MAP SCREEN
// ------------------------------------------------------------

class StudentMapScreen extends StatefulWidget {
  const StudentMapScreen({super.key});

  @override
  State<StudentMapScreen> createState() => _StudentMapScreenState();
}

class _StudentMapScreenState extends State<StudentMapScreen>
    with WidgetsBindingObserver {
  // Map starts around Béchar.
  static const LatLng becharCenter = LatLng(31.623, -2.231);

  final MapController _mapController = MapController();

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );

  static const Distance _distance = Distance();

  // Selected points
  LatLng? _start;
  LatLng? _destination;

  PickMode _pickMode = PickMode.start;

  // Routes
  List<RouteData> _routes = [];
  int _selectedRouteIndex = 0;

  // UI state
  bool _loadingRoute = false;
  bool _locating = false;
  bool _followUser = false;

  String _message = 'Select your starting point on the map.';

  // GPS
  Position? _userPosition;
  LocationState _locationState = LocationState.unknown;

  StreamSubscription<Position>? _positionSubscription;
  StreamSubscription<ServiceStatus>? _serviceSubscription;

  // Request management
  CancelToken? _routeCancelToken;
  int _requestId = 0;

  LatLng? get _userLocation {
    if (_userPosition == null) return null;

    return LatLng(_userPosition!.latitude, _userPosition!.longitude);
  }

  RouteData? get _selectedRoute {
    if (_routes.isEmpty) return null;

    if (_selectedRouteIndex >= _routes.length) return null;

    return _routes[_selectedRouteIndex];
  }

  bool get _canCalculate =>
      _start != null && _destination != null && !_loadingRoute;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);
    _listenToLocationService();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    _positionSubscription?.cancel();
    _serviceSubscription?.cancel();

    _routeCancelToken?.cancel();
    _dio.close();

    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_locationState == LocationState.serviceOff ||
          _locationState == LocationState.denied ||
          _locationState == LocationState.deniedForever) {
        _recheckLocation();
      }
    }
  }

  // ----------------------------------------------------------
  // GPS AND LOCATION
  // ----------------------------------------------------------

  void _listenToLocationService() {
    if (kIsWeb) return;

    _serviceSubscription = Geolocator.getServiceStatusStream().listen(
      (status) {
        if (!mounted) return;

        if (status == ServiceStatus.disabled) {
          setState(() {
            _locationState = LocationState.serviceOff;
            _userPosition = null;
            _followUser = false;
            _message = 'Location services are turned off.';
          });
        } else {
          _recheckLocation();
        }
      },
      onError: (error) {
        debugPrint('Location service stream error: $error');
      },
    );
  }

  Future<void> _recheckLocation() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();

      final permission = await Geolocator.checkPermission();

      if (!mounted) return;

      final granted =
          permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse;

      if (serviceEnabled && granted) {
        await locateMe();
      }
    } catch (e) {
      debugPrint('Location recheck error: $e');
    }
  }

  Future<bool> _checkLocationPermission() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();

    if (!serviceEnabled) {
      if (mounted) {
        setState(() {
          _locationState = LocationState.serviceOff;
          _message = 'Please enable location services.';
        });
      }
      return false;
    }

    var permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      if (mounted) {
        setState(() {
          _locationState = LocationState.denied;
          _message = 'Location permission was not granted.';
        });
      }
      return false;
    }

    if (permission == LocationPermission.deniedForever) {
      if (mounted) {
        setState(() {
          _locationState = LocationState.deniedForever;
          _message = 'Enable location permission in app settings.';
        });
      }
      return false;
    }

    if (permission == LocationPermission.unableToDetermine) {
      if (mounted) {
        setState(() {
          _locationState = LocationState.error;
          _message = 'Unable to determine location permission.';
        });
      }
      return false;
    }

    return true;
  }

  Future<bool> locateMe({bool moveCamera = true}) async {
    if (_locating) return false;

    setState(() {
      _locating = true;
      _message = 'Finding your location...';
    });

    try {
      final permissionGranted = await _checkLocationPermission();

      if (!permissionGranted) return false;

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );

      if (!mounted) return false;

      setState(() {
        _userPosition = position;
        _locationState = LocationState.ready;
        _followUser = moveCamera;
        _message = 'Your location is ready.';
      });

      if (moveCamera) {
        _mapController.move(LatLng(position.latitude, position.longitude), 15);
      }

      _startLocationTracking();

      return true;
    } on TimeoutException {
      if (mounted) {
        setState(() {
          _locationState = LocationState.error;
          _message = 'Location request timed out. Try again.';
        });
      }

      return false;
    } catch (e) {
      debugPrint('GPS error: $e');

      if (mounted) {
        setState(() {
          _locationState = LocationState.error;
          _message = 'Unable to get your location. Try again.';
        });
      }

      return false;
    } finally {
      if (mounted) {
        setState(() => _locating = false);
      }
    }
  }

  void _startLocationTracking() {
    _positionSubscription?.cancel();

    _positionSubscription =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 5,
          ),
        ).listen(
          (position) {
            if (!mounted) return;

            setState(() {
              _userPosition = position;
              _locationState = LocationState.ready;
            });

            if (_followUser) {
              _mapController.move(
                LatLng(position.latitude, position.longitude),
                _mapController.camera.zoom,
              );
            }
          },
          onError: (error) {
            if (!mounted) return;

            debugPrint('GPS tracking error: $error');

            setState(() {
              _locationState = error is LocationServiceDisabledException
                  ? LocationState.serviceOff
                  : LocationState.error;

              _userPosition = null;
              _followUser = false;
            });
          },
        );
  }

  Future<void> _useMyLocationAsStart() async {
    final location = _userLocation ?? (await locateMe() ? _userLocation : null);

    if (location == null || !mounted) return;

    _cancelPendingRoute();

    setState(() {
      _start = location;
      _routes = [];
      _selectedRouteIndex = 0;
      _loadingRoute = false;

      if (_destination == null) {
        _pickMode = PickMode.destination;
      }

      _message = _destination == null
          ? 'Now select your destination.'
          : 'Your starting point has been updated.';
    });
  }

  // ----------------------------------------------------------
  // MAP POINT SELECTION
  // ----------------------------------------------------------

  void _onMapTap(TapPosition tapPosition, LatLng point) {
    _cancelPendingRoute();

    setState(() {
      _loadingRoute = false;
      _followUser = false;

      _routes = [];
      _selectedRouteIndex = 0;

      if (_pickMode == PickMode.start) {
        _start = point;

        if (_destination == null) {
          _pickMode = PickMode.destination;
        }
      } else {
        _destination = point;

        if (_start == null) {
          _pickMode = PickMode.start;
        }
      }

      if (_start == null) {
        _message = 'Select your starting point.';
      } else if (_destination == null) {
        _message = 'Select your destination.';
      } else {
        _message = 'Your points are ready. Calculate your route.';
      }
    });
  }

  // ignore: unused_element
  void _swapPoints() {
    if (_start == null && _destination == null) return;

    _cancelPendingRoute();

    setState(() {
      final previousStart = _start;

      _start = _destination;
      _destination = previousStart;

      _routes = [];
      _selectedRouteIndex = 0;
      _loadingRoute = false;

      _message = 'Starting point and destination swapped.';
    });
  }

  void _clearPoints() {
    _cancelPendingRoute();

    setState(() {
      _start = null;
      _destination = null;

      _routes = [];
      _selectedRouteIndex = 0;

      _loadingRoute = false;
      _pickMode = PickMode.start;

      _message = 'Select your starting point on the map.';
    });
  }

  // ----------------------------------------------------------
  // ROUTE CALCULATION
  // ----------------------------------------------------------

  void _cancelPendingRoute() {
    _requestId++;
    _routeCancelToken?.cancel();
    _routeCancelToken = null;
  }

  Future<void> calculateRoute() async {
    final from = _start;
    final to = _destination;

    if (_loadingRoute) return;

    if (from == null || to == null) {
      setState(() {
        _message = 'Please select both points first.';
      });
      return;
    }

    if (_distance.as(LengthUnit.Meter, from, to) < 10) {
      setState(() {
        _message = 'The selected points are too close together.';
      });
      return;
    }

    _cancelPendingRoute();

    final requestId = _requestId;
    final cancelToken = CancelToken();

    _routeCancelToken = cancelToken;

    setState(() {
      _loadingRoute = true;
      _followUser = false;
      _routes = [];
      _selectedRouteIndex = 0;
      _message = 'Calculating your route...';
    });

    try {
      final response = await _dio.get(
        'https://router.project-osrm.org/route/v1/driving/'
        '${from.longitude},${from.latitude};'
        '${to.longitude},${to.latitude}',
        queryParameters: {
          'overview': 'full',
          'geometries': 'geojson',
          'steps': 'true',
          'alternatives': 2,
        },
        cancelToken: cancelToken,
      );

      if (!mounted || requestId != _requestId) return;

      final data = response.data;

      if (data is! Map || data['code'] != 'Ok') {
        setState(() {
          _loadingRoute = false;
          _message = _routeErrorMessage(
            data is Map ? data['code']?.toString() : null,
          );
        });
        return;
      }

      final rawRoutes = data['routes'];

      if (rawRoutes is! List || rawRoutes.isEmpty) {
        setState(() {
          _loadingRoute = false;
          _message = 'No route was found between these points.';
        });
        return;
      }

      final parsedRoutes = <RouteData>[];

      for (final item in rawRoutes) {
        if (item is! Map) continue;

        final route = RouteData.fromJson(Map<String, dynamic>.from(item));

        if (route.points.length >= 2) {
          parsedRoutes.add(route);
        }
      }

      if (parsedRoutes.isEmpty) {
        setState(() {
          _loadingRoute = false;
          _message = 'No valid route was returned.';
        });
        return;
      }

      setState(() {
        _routes = parsedRoutes;
        _selectedRouteIndex = 0;
        _loadingRoute = false;

        _message = parsedRoutes.length == 1
            ? 'Your route is ready.'
            : '${parsedRoutes.length} route options are available.';
      });

      _fitMapToRoutes();
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) return;

      if (!mounted || requestId != _requestId) return;

      setState(() {
        _loadingRoute = false;
        _message = _dioErrorMessage(e);
      });
    } catch (e) {
      if (!mounted || requestId != _requestId) return;

      debugPrint('Route calculation error: $e');

      setState(() {
        _loadingRoute = false;
        _message = 'Something went wrong. Please try again.';
      });
    }
  }

  String _routeErrorMessage(String? code) {
    switch (code) {
      case 'NoRoute':
        return 'No road route connects these points.';
      case 'NoSegment':
        return 'One point is too far from a routable road.';
      case 'InvalidUrl':
        return 'The route request is invalid.';
      default:
        return 'No route was found. Try different points.';
    }
  }

  String _dioErrorMessage(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'Connection timed out. Please try again.';

      case DioExceptionType.connectionError:
        return 'No internet connection.';

      case DioExceptionType.badResponse:
        final status = error.response?.statusCode;

        if (status == 429) {
          return 'Too many requests. Please wait and try again.';
        }

        if (status != null && status >= 500) {
          return 'The routing service is temporarily unavailable.';
        }

        return 'Unable to calculate the route (${status ?? 'unknown'}).';

      default:
        return 'Unable to calculate the route. Check your connection.';
    }
  }

  void _fitMapToRoutes() {
    final allPoints = <LatLng>[for (final route in _routes) ...route.points];

    if (allPoints.length < 2) return;

    final bounds = LatLngBounds.fromPoints(allPoints);

    final screenHeight = MediaQuery.of(context).size.height;

    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: bounds,
        padding: EdgeInsets.fromLTRB(45, 90, 45, screenHeight * 0.42),
      ),
    );
  }

  void _selectRoute(int index) {
    if (index < 0 || index >= _routes.length) return;

    setState(() {
      _selectedRouteIndex = index;
    });
  }

  // ----------------------------------------------------------
  // FORMATTING
  // ----------------------------------------------------------

  String _formatDistance(double meters) {
    if (meters < 1000) {
      return '${meters.round()} m';
    }

    return '${(meters / 1000).toStringAsFixed(1)} km';
  }

  String _formatDuration(double seconds) {
    final minutes = (seconds / 60).round();

    if (minutes < 60) {
      return '$minutes min';
    }

    final hours = minutes ~/ 60;
    final remainingMinutes = minutes % 60;

    if (remainingMinutes == 0) {
      return '$hours hr';
    }

    return '$hours hr $remainingMinutes min';
  }

  String _formatPoint(LatLng? point) {
    if (point == null) return 'Not selected';

    return '${point.latitude.toStringAsFixed(5)}, '
        '${point.longitude.toStringAsFixed(5)}';
  }

  // ----------------------------------------------------------
  // MAP MARKERS
  // ----------------------------------------------------------

  Marker _pointMarker({
    required LatLng point,
    required Color color,
    required IconData icon,
  }) {
    return Marker(
      point: point,
      width: 48,
      height: 54,
      alignment: Alignment.topCenter,
      child: Icon(
        icon,
        color: color,
        size: 43,
        shadows: const [
          Shadow(color: Color(0x55000000), blurRadius: 8, offset: Offset(0, 3)),
        ],
      ),
    );
  }

  Marker _studentMarker(LatLng point) {
    return Marker(
      point: point,
      width: 58,
      height: 58,
      alignment: Alignment.center,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: DarbColors.navy,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [
            BoxShadow(
              color: Color(0x44000000),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: const Icon(
          Icons.school_rounded,
          color: DarbColors.orange,
          size: 25,
        ),
      ),
    );
  }

  // ----------------------------------------------------------
  // LOCATION STATUS
  // ----------------------------------------------------------

  Widget _locationStatusCard() {
    String label;
    IconData icon;
    Color color;

    String? actionLabel;
    VoidCallback? action;

    switch (_locationState) {
      case LocationState.ready:
        final accuracy = _userPosition?.accuracy;

        label = accuracy == null
            ? 'Location detected'
            : 'Location accuracy: ±${accuracy.round()} m';

        icon = Icons.gps_fixed_rounded;
        color = DarbColors.success;
        break;

      case LocationState.serviceOff:
        label = 'Location services are off';
        icon = Icons.gps_off_rounded;
        color = DarbColors.orange;

        actionLabel = kIsWeb ? 'Retry' : 'Settings';

        action = kIsWeb
            ? () => locateMe()
            : () => Geolocator.openLocationSettings();
        break;

      case LocationState.denied:
        label = 'Location permission denied';
        icon = Icons.location_disabled_rounded;
        color = DarbColors.danger;

        actionLabel = 'Retry';
        action = () => locateMe();
        break;

      case LocationState.deniedForever:
        label = 'Location permission is blocked';
        icon = Icons.lock_outline_rounded;
        color = DarbColors.danger;

        if (!kIsWeb) {
          actionLabel = 'Settings';
          action = () => Geolocator.openAppSettings();
        }
        break;

      case LocationState.error:
        label = 'Unable to detect location';
        icon = Icons.error_outline_rounded;
        color = DarbColors.danger;

        actionLabel = 'Retry';
        action = () => locateMe();
        break;

      case LocationState.unknown:
        return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: DarbColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x16000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 19),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: DarbColors.text,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (actionLabel != null)
            TextButton(
              onPressed: action,
              style: TextButton.styleFrom(
                foregroundColor: DarbColors.navy,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(actionLabel),
            ),
        ],
      ),
    );
  }

  // ----------------------------------------------------------
  // INFORMATION PANEL
  // ----------------------------------------------------------

  Widget _buildPointRow({
    required String title,
    required String value,
    required Color color,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: DarbColors.background,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 11,
                    color: DarbColors.secondaryText,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    fontSize: 11,
                    color: DarbColors.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRouteSummary() {
    final route = _selectedRoute;

    if (route == null) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF5EB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: DarbColors.orange.withOpacity(0.25)),
      ),
      child: Row(
        children: [
          Expanded(
            child: _summaryItem(
              Icons.route_rounded,
              'Distance',
              _formatDistance(route.distanceM),
            ),
          ),
          Container(
            width: 1,
            height: 38,
            color: DarbColors.orange.withOpacity(0.25),
          ),
          Expanded(
            child: _summaryItem(
              Icons.schedule_rounded,
              'Estimated time',
              _formatDuration(route.durationS),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryItem(IconData icon, String title, String value) {
    return Column(
      children: [
        Icon(icon, color: DarbColors.navy, size: 19),
        const SizedBox(height: 5),
        Text(
          title,
          style: const TextStyle(fontSize: 10, color: DarbColors.secondaryText),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: DarbColors.navy,
          ),
        ),
      ],
    );
  }

  Widget _buildInformationPanel() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(23),
        border: Border.all(color: DarbColors.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x20000000),
            blurRadius: 20,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: DarbColors.navy,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.route_rounded,
                    color: DarbColors.orange,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Plan your journey',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: DarbColors.text,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Choose your starting point and destination',
                        style: TextStyle(
                          fontSize: 10,
                          color: DarbColors.secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _clearPoints,
                  tooltip: 'Clear points',
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: DarbColors.secondaryText,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 13),

            // Selection mode
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: DarbColors.background,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _modeButton(
                      label: 'Starting point',
                      icon: Icons.trip_origin_rounded,
                      selected: _pickMode == PickMode.start,
                      onTap: () {
                        setState(() {
                          _pickMode = PickMode.start;
                          _message =
                              'Tap the map to select your starting point.';
                        });
                      },
                    ),
                  ),
                  Expanded(
                    child: _modeButton(
                      label: 'Destination',
                      icon: Icons.location_on_rounded,
                      selected: _pickMode == PickMode.destination,
                      onTap: () {
                        setState(() {
                          _pickMode = PickMode.destination;
                          _message = 'Tap the map to select your destination.';
                        });
                      },
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 10),

            // Selected points
            _buildPointRow(
              title: 'FROM',
              value: _formatPoint(_start),
              color: DarbColors.coldBlue,
              icon: Icons.trip_origin_rounded,
            ),

            const SizedBox(height: 7),

            _buildPointRow(
              title: 'TO',
              value: _formatPoint(_destination),
              color: DarbColors.orange,
              icon: Icons.location_on_rounded,
            ),

            const SizedBox(height: 9),

            // Use current location
            OutlinedButton.icon(
              onPressed: (_locating || _loadingRoute)
                  ? null
                  : _useMyLocationAsStart,
              icon: const Icon(Icons.my_location_rounded, size: 17),
              label: const Text('Use my current location'),
              style: OutlinedButton.styleFrom(
                foregroundColor: DarbColors.navy,
                side: const BorderSide(color: DarbColors.coldBlue),
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),

            // Route alternatives
            if (_routes.length > 1) ...[
              const SizedBox(height: 11),
              const Text(
                'Available routes',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: DarbColors.text,
                ),
              ),
              const SizedBox(height: 7),
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  for (int i = 0; i < _routes.length; i++)
                    ChoiceChip(
                      label: Text('Route ${i + 1}'),
                      selected: _selectedRouteIndex == i,
                      onSelected: (_) => _selectRoute(i),
                      selectedColor: const Color(0xFFFFE7D1),
                      labelStyle: TextStyle(
                        color: _selectedRouteIndex == i
                            ? DarbColors.navy
                            : DarbColors.secondaryText,
                        fontWeight: FontWeight.w600,
                        fontSize: 11,
                      ),
                      side: BorderSide(
                        color: _selectedRouteIndex == i
                            ? DarbColors.orange
                            : DarbColors.border,
                      ),
                    ),
                ],
              ),
            ],

            if (_selectedRoute != null) ...[
              const SizedBox(height: 10),
              _buildRouteSummary(),
            ],

            const SizedBox(height: 11),

            // Calculate route
            SizedBox(
              height: 49,
              child: ElevatedButton(
                onPressed: _canCalculate ? calculateRoute : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: DarbColors.navy,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFFDCE4ED),
                  disabledForegroundColor: DarbColors.secondaryText,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                child: _loadingRoute
                    ? const SizedBox(
                        width: 21,
                        height: 21,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.alt_route_rounded, size: 19),
                          SizedBox(width: 8),
                          Text(
                            'Calculate route',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
              ),
            ),

            const SizedBox(height: 9),

            Text(
              _message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11,
                color: DarbColors.secondaryText,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeButton({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? DarbColors.navy : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 5),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 15,
                color: selected ? DarbColors.orange : DarbColors.secondaryText,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : DarbColors.text,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ----------------------------------------------------------
  // MAIN BUILD
  // ----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final currentLocation = _userLocation;

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Scaffold(
        backgroundColor: DarbColors.background,
        body: Stack(
          children: [
            // MAP
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: becharCenter,
                initialZoom: 12,
                minZoom: 5,
                maxZoom: 18,
                onTap: _onMapTap,
                onPositionChanged: (camera, hasGesture) {
                  if (hasGesture && _followUser && mounted) {
                    setState(() {
                      _followUser = false;
                    });
                  }
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.darb',
                ),

                // GPS accuracy
                if (currentLocation != null && _userPosition != null)
                  CircleLayer(
                    circles: [
                      CircleMarker(
                        point: currentLocation,
                        radius: _userPosition!.accuracy,
                        useRadiusInMeter: true,
                        color: DarbColors.coldBlue.withOpacity(0.16),
                        borderColor: DarbColors.coldBlue,
                        borderStrokeWidth: 1,
                      ),
                    ],
                  ),

                // Route lines
                PolylineLayer(
                  polylines: [
                    for (int i = 0; i < _routes.length; i++)
                      if (i != _selectedRouteIndex)
                        Polyline(
                          points: _routes[i].points,
                          strokeWidth: 4,
                          color: DarbColors.coldBlue.withOpacity(0.65),
                        ),

                    if (_selectedRoute != null)
                      Polyline(
                        points: _selectedRoute!.points,
                        strokeWidth: 6,
                        color: DarbColors.orange,
                      ),
                  ],
                ),

                // Markers
                MarkerLayer(
                  markers: [
                    if (currentLocation != null)
                      _studentMarker(currentLocation),

                    if (_start != null)
                      _pointMarker(
                        point: _start!,
                        color: DarbColors.coldBlue,
                        icon: Icons.trip_origin_rounded,
                      ),

                    if (_destination != null)
                      _pointMarker(
                        point: _destination!,
                        color: DarbColors.orange,
                        icon: Icons.location_on_rounded,
                      ),
                  ],
                ),

                const RichAttributionWidget(
                  attributions: [
                    TextSourceAttribution('OpenStreetMap contributors'),
                  ],
                ),
              ],
            ),

            // TOP HEADER
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: DarbColors.navy,
                          borderRadius: BorderRadius.circular(15),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x22000000),
                              blurRadius: 12,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.school_rounded,
                              color: DarbColors.orange,
                              size: 20,
                            ),
                            SizedBox(width: 9),
                            Text(
                              'DARB',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      FloatingActionButton.small(
                        heroTag: 'darb_location_button',
                        backgroundColor: Colors.white,
                        foregroundColor: DarbColors.navy,
                        elevation: 4,
                        onPressed: _locating ? null : () => locateMe(),
                        child: _locating
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                _followUser
                                    ? Icons.my_location_rounded
                                    : Icons.location_searching_rounded,
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // LOCATION STATUS
            Positioned(
              top: 76,
              left: 14,
              right: 14,
              child: _locationStatusCard(),
            ),

            // BOTTOM PANEL
            Positioned(
              left: 10,
              right: 10,
              bottom: 8,
              child: SafeArea(
                top: false,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.59,
                  ),
                  child: SingleChildScrollView(child: _buildInformationPanel()),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
