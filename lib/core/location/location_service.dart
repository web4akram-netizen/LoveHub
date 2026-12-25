import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Best-effort device location sync into `public.users.lat/lng`.
///
/// Permission denial, disabled location services, missing platform plugins or
/// transient failures are swallowed so the app keeps working without distance.
class LocationService {
  LocationService._();

  static Future<void>? _inFlight;
  static bool _permissionPrompted = false;

  static Future<void> syncCurrentLocation({SupabaseClient? client}) {
    final current = _inFlight;
    if (current != null) return current;
    final future = _sync(client ?? Supabase.instance.client);
    _inFlight = future;
    future.whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    });
    return future;
  }

  static Future<void> _sync(SupabaseClient client) async {
    try {
      final user = client.auth.currentUser;
      if (user == null) return;

      if (!await Geolocator.isLocationServiceEnabled()) return;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        if (_permissionPrompted) return;
        _permissionPrompted = true;
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }

      Position? position;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 12),
          ),
        );
      } catch (_) {
        position = await Geolocator.getLastKnownPosition();
      }
      if (position == null) return;

      await client.from('users').update({
        'lat': position.latitude,
        'lng': position.longitude,
      }).eq('id', user.id);
    } catch (_) {
      // Never let location problems break navigation or Discover.
    }
  }
}
