import 'dart:convert';

import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../models/models.dart';

class LocationService {
  /// The phone's position, or null if location is off or not allowed.
  /// Asks for permission only when [ask] is true and it hasn't been refused
  /// for good. A recent last-known fix (under 5 minutes) is used as is,
  /// which is instant and saves battery.
  Future<({double lat, double lng})?> position({bool ask = false}) async {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied && ask) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      return null;
    }
    Position? pos;
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null && DateTime.now().difference(last.timestamp) < const Duration(minutes: 5)) {
        pos = last;
      }
    } catch (_) {}
    try {
      pos ??= await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 20),
        ),
      );
    } catch (_) {
      pos = await Geolocator.getLastKnownPosition();
    }
    if (pos == null) return null;
    return (lat: pos.latitude, lng: pos.longitude);
  }

  /// A short place name (town or city) for a position.
  Future<String> nameFor(double lat, double lng) => _nameFor(lat, lng);

  /// Straight-line distance in kilometres.
  static double distanceKm(double lat1, double lng1, double lat2, double lng2) =>
      Geolocator.distanceBetween(lat1, lng1, lat2, lng2) / 1000;

  Future<String> _nameFor(double lat, double lng) async {
    try {
      final marks = await Geocoding().placemarkFromCoordinates(lat, lng);
      if (marks.isNotEmpty) {
        final m = marks.first;
        for (final s in [m.locality, m.subAdministrativeArea, m.administrativeArea, m.country]) {
          if (s != null && s.trim().isNotEmpty) return s;
        }
      }
    } catch (_) {}
    return 'Current location';
  }

  /// City search for setting a location by hand (Open-Meteo geocoding, no key needed).
  Future<List<Place>> search(String query) async {
    if (query.trim().length < 2) return [];
    final uri = Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
      'name': query.trim(),
      'count': '8',
      'language': 'en',
      'format': 'json',
    });
    final res = await http.get(uri).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return [];
    final results = (jsonDecode(res.body)['results'] as List?) ?? [];
    return results.map((r) {
      final parts = [r['name'], r['admin1'], r['country']].whereType<String>().toList();
      return Place(
        lat: (r['latitude'] as num).toDouble(),
        lng: (r['longitude'] as num).toDouble(),
        name: parts.join(', '),
        manual: true,
      );
    }).toList();
  }
}
