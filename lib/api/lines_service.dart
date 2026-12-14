import 'package:darb/api/api_client.dart';
import 'package:darb/api/api_config.dart';
import 'package:darb/backend_parsers.dart';
import 'package:darb/bus_core.dart';
import 'package:latlong2/latlong.dart';

class LineSummary {
  const LineSummary({
    required this.key,
    required this.region,
    required this.routeNumber,
    required this.stopsCount,
    required this.missingCount,
  });

  /// Contains Arabic letters and "|". Always taken from /api/lines.
  final String key;
  final String region;
  final String routeNumber;
  final int stopsCount;
  final int missingCount;

  int get usableStops => stopsCount - missingCount;

  String get label {
    final List<String> parts = <String>[
      region,
      routeNumber,
    ].where((String s) => s.trim().isNotEmpty).toList();
    return parts.isEmpty ? key : parts.join(' • ');
  }
}

class LineData {
  const LineData({
    required this.stops,
    required this.route,
    required this.isRoadPath,
    required this.missingStops,
  });

  final List<BusStop> stops;

  /// Null when the backend path has fewer than two valid points.
  final BackendRoute? route;

  /// True for real road paths, false for straight lines between stops.
  final bool isRoadPath;

  /// Stops the backend reported without coordinates.
  final int missingStops;
}

class LinesService {
  LinesService._();

  static final LinesService instance = LinesService._();

  final ApiClient _api = ApiClient.instance;

  /// ASSUMPTION: the backend does not send distance or duration, so the
  /// duration is an estimate from the distance at this average bus speed.
  static const double _averageSpeedMetersPerSecond = 5.5;

  static int _asInt(Object? value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    if (value is List) return value.length;
    return 0;
  }

  static String _asText(Object? value) => value == null ? '' : '$value'.trim();

  Future<List<LineSummary>> getLines() async {
    final Map<String, dynamic> body = await _api.get('/api/lines');
    final Object? data = body['data'];
    if (data is! List) return const <LineSummary>[];

    final List<LineSummary> lines = <LineSummary>[];
    for (final Object? item in data) {
      if (item is! Map) continue;
      final String key = _asText(item['line_key']);
      if (key.isEmpty) continue;
      lines.add(
        LineSummary(
          key: key,
          region: _asText(item['region']),
          routeNumber: _asText(item['route_number']),
          stopsCount: _asInt(item['stops_count']),
          missingCount: _asInt(item['stops_without_coordinates']),
        ),
      );
    }
    return lines;
  }

  Future<LineData> getLinePath(String lineKey, {bool road = true}) async {
    final Map<String, dynamic> body = await _api.get(
      '/api/lines/path',
      // Dio encodes Arabic letters and "|" itself.
      query: <String, dynamic>{'line_key': lineKey, if (road) 'road': '1'},
      receiveTimeout: road ? ApiConfig.roadPathTimeout : null,
    );

    return LineData(
      stops: _parseStops(body['stops']),
      route: _parseRoute(body['path']),
      isRoadPath: _asText(body['path_type']) == 'road',
      missingStops: _asInt(body['stops_without_coordinates']),
    );
  }

  /// Stops sorted by "order". A stop without valid coordinates in Bechar is
  /// dropped, so it never appears at (0, 0).
  List<BusStop> _parseStops(Object? raw) {
    if (raw is! List) return const <BusStop>[];

    final List<MapEntry<int, BusStop>> entries = <MapEntry<int, BusStop>>[];
    for (final Object? item in raw) {
      if (item is! Map) continue;

      final Object? lat = item['lat'];
      final Object? lng = item['lng'];
      if (lat is! num || lng is! num) continue;

      final LatLng? position = latLngInBechar(lat.toDouble(), lng.toDouble());
      if (position == null) continue;

      final String id = _asText(item['station_id']);
      final String name = _asText(item['name']);
      if (id.isEmpty || name.isEmpty) continue;

      entries.add(
        MapEntry<int, BusStop>(
          _asInt(item['order']),
          BusStop(id: id, name: name, position: position),
        ),
      );
    }

    entries.sort(
      (MapEntry<int, BusStop> a, MapEntry<int, BusStop> b) =>
          a.key.compareTo(b.key),
    );
    return entries.map((MapEntry<int, BusStop> e) => e.value).toList();
  }

  /// The path comes as [[lat, lng], ...].
  BackendRoute? _parseRoute(Object? raw) {
    if (raw is! List) return null;

    final List<LatLng> points = <LatLng>[];
    for (final Object? pair in raw) {
      if (pair is! List || pair.length < 2) continue;
      final Object? lat = pair[0];
      final Object? lng = pair[1];
      if (lat is! num || lng is! num) continue;
      final LatLng? point = latLngInBechar(lat.toDouble(), lng.toDouble());
      if (point != null) points.add(point);
    }
    if (points.length < 2) return null;

    double meters = 0;
    for (int i = 1; i < points.length; i++) {
      meters += geoDistance.as(LengthUnit.Meter, points[i - 1], points[i]);
    }

    return BackendRoute(
      points: points,
      distanceMeters: meters,
      durationSeconds: meters / _averageSpeedMetersPerSecond,
    );
  }
}
