import 'package:latlong2/latlong.dart';

import 'package:darb/bus_core.dart';

/// Builds a [LatLng] from two numbers and fixes swapped order.
///
/// Bechar is around lat 31.6 / lng -2.2. If the pair only makes sense inside
/// Bechar when swapped, it is swapped. Returns null when the pair is not in
/// Bechar in either order.
LatLng? latLngInBechar(double first, double second) {
  LatLng? candidate(double lat, double lng) {
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
    final LatLng point = LatLng(lat, lng);
    return BecharMapConfig.bounds.contains(point) ? point : null;
  }

  return candidate(first, second) ?? candidate(second, first);
}

double? _toDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

/// Parses a GeoJSON position, which is ALWAYS [longitude, latitude].
LatLng? parseGeoJsonPosition(Object? raw) {
  if (raw is! List || raw.length < 2) return null;
  final double? lng = _toDouble(raw[0]);
  final double? lat = _toDouble(raw[1]);
  if (lat == null || lng == null) return null;
  return latLngInBechar(lat, lng);
}

/// Parses one stop. Returns null when it has no valid coordinates, so a stop
/// without coordinates never appears at (0, 0) and never breaks the order.
BusStop? parseBusStop(Map<String, dynamic> json) {
  final double? lat = _toDouble(json['lat'] ?? json['latitude']);
  final double? lng = _toDouble(json['lng'] ?? json['longitude']);
  final Object? id = json['id'] ?? json['station_id'];
  final Object? name = json['name'];

  if (lat == null || lng == null || id == null || name == null) return null;

  final LatLng? position = latLngInBechar(lat, lng);
  if (position == null) return null;

  return BusStop(id: '$id', name: '$name', position: position);
}

/// Parses a list of stops, keeping the backend order and dropping stops
/// without valid coordinates.
List<BusStop> parseBusStops(Object? raw) {
  if (raw is! List) return const <BusStop>[];
  return raw
      .whereType<Map<String, dynamic>>()
      .map(parseBusStop)
      .whereType<BusStop>()
      .toList(growable: false);
}

/// Parses a route from GeoJSON [lng, lat] pairs.
/// Returns null when fewer than two valid points remain.
BackendRoute? parseBackendRoute({
  required Object? coordinates,
  required Object? distanceMeters,
  required Object? durationSeconds,
}) {
  if (coordinates is! List) return null;

  final List<LatLng> points = coordinates
      .map(parseGeoJsonPosition)
      .whereType<LatLng>()
      .toList(growable: false);
  if (points.length < 2) return null;

  return BackendRoute(
    points: points,
    distanceMeters: _toDouble(distanceMeters) ?? 0,
    durationSeconds: _toDouble(durationSeconds) ?? 0,
  );
}
