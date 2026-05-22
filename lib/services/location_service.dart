import 'package:geolocator/geolocator.dart';

class LocationDisabledException implements Exception {
  final String message;
  LocationDisabledException(this.message);
  @override
  String toString() => message;
}

class LocationService {
  static const double collegeLat = 9.413320209222928;
  //9.413351962349697
  static const double collegeLng = 76.64134652259777;
  //76.64137870919865;
  static const double allowedRadiusInMeters = 300;

  Future<Position> getCurrentPosition() async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw LocationDisabledException('Location services are disabled.');
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return Future.error('Location permissions are denied');
      }
    }

    if (permission == LocationPermission.deniedForever) {
      return Future.error(
        'Location permissions are permanently denied, we cannot request permissions.',
      );
    }

    return await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.high,
    );
  }

  double calculateDistance(
    double startLat,
    double startLng,
    double endLat,
    double endLng,
  ) {
    return Geolocator.distanceBetween(startLat, startLng, endLat, endLng);
  }

  Future<bool> isWithinRadius() async {
    try {
      final position = await getCurrentPosition();
      final distance = calculateDistance(
        position.latitude,
        position.longitude,
        collegeLat,
        collegeLng,
      );

      // For testing purposes, you might want to return true always or log the distance
      // print('Distance to college: $distance meters');

      return distance <= allowedRadiusInMeters;
    } catch (e) {
      // Re-throw or handle error
      rethrow;
    }
  }
}
