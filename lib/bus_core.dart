import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_map/flutter_map.dart' show LatLngBounds;
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

// -----------------------------------------------------------------------------
// Map configuration
// -----------------------------------------------------------------------------

class BecharMapConfig {
  const BecharMapConfig._();

  static const LatLng center = LatLng(31.6238, -2.2162);

  /// Approximate bounding box of Bechar Province. Adjust if needed.
  static final LatLngBounds bounds = LatLngBounds(
    const LatLng(29.80, -3.20),
    const LatLng(32.30, -0.90),
  );

  static const double initialZoom = 12;
  static const double minZoom = 9;
  static const double maxZoom = 18;
  static const double followZoom = 16;

  static const String tileUrl =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  /// Replace with your real application id (android/app/build.gradle).
  static const String userAgentPackage = 'com.darb.app';

  /// A stop is "reached" when the bus is this close to it.
  static const double stopRadiusMeters = 50;

  /// Distance from the planned route beyond which the bus is "off route".
  static const double offRouteMeters = 80;

  /// GPS fixes less accurate than this are ignored (after the first fix).
  static const double maxAccuracyMeters = 100;

  /// Speeds above this (m/s, about 200 km/h) are treated as GPS glitches.
  static const double maxPlausibleSpeed = 55;

  /// Minimum distance between two recorded trail points.
  static const double trailMinStepMeters = 8;
}

// -----------------------------------------------------------------------------
// Models
// -----------------------------------------------------------------------------

/// A fixed stop on the bus line. Provided by the backend.
class BusStop {
  const BusStop({required this.id, required this.name, required this.position});

  final String id;
  final String name;
  final LatLng position;

  @override
  bool operator ==(Object other) =>
      other is BusStop &&
      other.id == id &&
      other.name == name &&
      other.position == position;

  @override
  int get hashCode => Object.hash(id, name, position);
}

class RouteInfo {
  const RouteInfo({
    required this.points,
    required this.cumulative,
    required this.distanceMeters,
    required this.durationSeconds,
  });

  final List<LatLng> points;

  /// Distance in meters from the first point to each point of [points].
  final List<double> cumulative;

  final double distanceMeters;
  final double durationSeconds;

  double get totalMeters => cumulative.isEmpty ? 0 : cumulative.last;
}

class RouteException implements Exception {
  const RouteException(this.message);

  final String message;

  @override
  String toString() => message;
}

// -----------------------------------------------------------------------------
// Routing service (OSRM, multiple waypoints)
// -----------------------------------------------------------------------------

const Distance geoDistance = Distance();

class RouteService {
  RouteService({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: 'https://router.project-osrm.org',
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 20),
            ),
          );

  final Dio _dio;

  Future<RouteInfo> fetchRoute({
    required List<LatLng> waypoints,
    CancelToken? cancelToken,
  }) async {
    if (waypoints.length < 2) {
      throw const RouteException('At least two stops are required.');
    }

    final String coordinates = waypoints
        .map((LatLng p) => '${p.longitude},${p.latitude}')
        .join(';');

    try {
      final Response<Map<String, dynamic>> response = await _dio
          .get<Map<String, dynamic>>(
            '/route/v1/driving/$coordinates',
            queryParameters: <String, dynamic>{
              'overview': 'full',
              'geometries': 'geojson',
            },
            cancelToken: cancelToken,
          );

      final Map<String, dynamic>? body = response.data;
      if (body == null || body['code'] != 'Ok') {
        throw const RouteException('No route could be calculated.');
      }

      final List<dynamic> routes =
          body['routes'] as List<dynamic>? ?? <dynamic>[];
      if (routes.isEmpty) {
        throw const RouteException('No route could be calculated.');
      }

      final Map<String, dynamic> route = routes.first as Map<String, dynamic>;
      final List<dynamic> raw =
          (route['geometry'] as Map<String, dynamic>)['coordinates']
              as List<dynamic>;

      final List<LatLng> points = raw
          .map((dynamic c) {
            final List<dynamic> pair = c as List<dynamic>;
            return LatLng(
              (pair[1] as num).toDouble(),
              (pair[0] as num).toDouble(),
            );
          })
          .toList(growable: false);

      if (points.length < 2) {
        throw const RouteException('No route could be calculated.');
      }

      final List<double> cumulative = List<double>.filled(points.length, 0);
      for (int i = 1; i < points.length; i++) {
        cumulative[i] =
            cumulative[i - 1] +
            geoDistance.as(LengthUnit.Meter, points[i - 1], points[i]);
      }

      return RouteInfo(
        points: points,
        cumulative: cumulative,
        distanceMeters: (route['distance'] as num).toDouble(),
        durationSeconds: (route['duration'] as num).toDouble(),
      );
    } on DioException catch (e) {
      if (CancelToken.isCancel(e)) rethrow;
      throw const RouteException(
        'Unable to reach the routing service. Check your connection.',
      );
    }
  }
}

// -----------------------------------------------------------------------------
// Geometry helpers
// -----------------------------------------------------------------------------

class RouteProgress {
  const RouteProgress({
    required this.nearestIndex,
    required this.offRouteMeters,
  });

  final int nearestIndex;
  final double offRouteMeters;
}

RouteProgress _scan(List<LatLng> points, LatLng bus, int from, int to) {
  int best = from;
  double bestDistance = double.infinity;
  for (int i = from; i < to; i++) {
    final double d = geoDistance.as(LengthUnit.Meter, bus, points[i]);
    if (d < bestDistance) {
      bestDistance = d;
      best = i;
    }
  }
  return RouteProgress(nearestIndex: best, offRouteMeters: bestDistance);
}

/// Finds the route vertex closest to [bus], never before [fromIndex].
/// Searches a window first, then the whole route if nothing is close.
RouteProgress computeProgress(
  List<LatLng> points,
  LatLng bus, {
  int fromIndex = 0,
}) {
  final int start = fromIndex.clamp(0, points.length - 1);
  final int windowEnd = math.min(points.length, start + 400);
  final RouteProgress windowed = _scan(points, bus, start, windowEnd);

  if (windowed.offRouteMeters <= BecharMapConfig.offRouteMeters ||
      windowEnd == points.length) {
    return windowed;
  }
  return _scan(points, bus, start, points.length);
}

/// For every stop, finds the index of its closest route vertex (in order).
List<int> mapStopsToRoute(List<BusStop> stops, RouteInfo route) {
  final List<int> result = <int>[];
  int from = 0;

  for (int i = 0; i < stops.length; i++) {
    if (i == stops.length - 1) {
      result.add(route.points.length - 1);
      break;
    }
    int best = from;
    double bestDistance = double.infinity;
    for (int j = from; j < route.points.length; j++) {
      final double d = geoDistance.as(
        LengthUnit.Meter,
        stops[i].position,
        route.points[j],
      );
      if (d < bestDistance) {
        bestDistance = d;
        best = j;
      }
    }
    result.add(best);
    from = best;
  }
  return result;
}

// -----------------------------------------------------------------------------
// Location + formatting helpers
// -----------------------------------------------------------------------------

LocationSettings buildLocationSettings({int distanceFilter = 0}) {
  if (defaultTargetPlatform == TargetPlatform.android) {
    return AndroidSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: distanceFilter,
      forceLocationManager: true,
    );
  }
  return LocationSettings(
    accuracy: LocationAccuracy.high,
    distanceFilter: distanceFilter,
  );
}

String formatDistance(double meters) {
  if (meters < 1000) return '${meters.round()} m';
  return '${(meters / 1000).toStringAsFixed(1)} km';
}

String formatDuration(Duration duration) {
  final int hours = duration.inHours;
  final int minutes = duration.inMinutes.remainder(60);
  final int seconds = duration.inSeconds.remainder(60);
  if (hours > 0) return '${hours}h ${minutes}m';
  if (minutes > 0) return '${minutes}m ${seconds}s';
  return '${seconds}s';
}

/// Route geometry, distance and duration, all provided by the backend.
class BackendRoute {
  const BackendRoute({
    required this.points,
    required this.distanceMeters,
    required this.durationSeconds,
  });

  final List<LatLng> points;
  final double distanceMeters;
  final double durationSeconds;

  /// The same road driven in the opposite direction.
  BackendRoute get reversed => BackendRoute(
    points: points.reversed.toList(growable: false),
    distanceMeters: distanceMeters,
    durationSeconds: durationSeconds,
  );

  /// Converts to the internal representation. Null if the line is too short.
  RouteInfo? toRouteInfo() {
    if (points.length < 2) return null;

    final List<double> cumulative = List<double>.filled(points.length, 0);
    for (int i = 1; i < points.length; i++) {
      cumulative[i] =
          cumulative[i - 1] +
          geoDistance.as(LengthUnit.Meter, points[i - 1], points[i]);
    }

    return RouteInfo(
      points: points,
      cumulative: cumulative,
      distanceMeters: distanceMeters,
      durationSeconds: durationSeconds,
    );
  }

  /// Compares distance, duration AND every coordinate.
  static bool same(BackendRoute? a, BackendRoute? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return false;
    if (a.distanceMeters != b.distanceMeters ||
        a.durationSeconds != b.durationSeconds ||
        a.points.length != b.points.length) {
      return false;
    }
    for (int i = 0; i < a.points.length; i++) {
      if (a.points[i] != b.points[i]) return false;
    }
    return true;
  }

  /// A selectable bus line (shown in the line picker).
}

/// A selectable bus line (shown in the line picker).
class LineOption {
  const LineOption({required this.key, required this.label, this.subtitle});

  final String key;
  final String label;
  final String? subtitle;
}
