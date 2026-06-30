import 'package:flutter_test/flutter_test.dart';
import 'package:gps_background_tracker/main.dart';

void main() {
  test('creates the tracker app widget', () {
    expect(const GpsTrackerApp(), isA<GpsTrackerApp>());
  });
}
