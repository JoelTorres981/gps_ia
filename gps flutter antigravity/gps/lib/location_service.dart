import 'dart:async';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'location_storage.dart';

// The callback function that will be executed in the background isolate.
@pragma('vm:entry-point')
void startCallback() {
  FlutterForegroundTask.setTaskHandler(LocationTaskHandler());
}

class LocationService {
  // Initialize the foreground task configuration.
  static Future<void> initService() async {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'gps_tracker_channel',
        channelName: 'Rastreador GPS de Fondo',
        channelDescription: 'Servicio en segundo plano para rastrear ubicación por GPS.',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
      ),
      iosNotificationOptions: IOSNotificationOptions(
        showNotification: true,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(5000),
        autoRunOnBoot: true,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
  }

  // Start the background tracking service.
  static Future<bool> startTracking() async {
    // Check if the service is already running
    if (await FlutterForegroundTask.isRunningService) {
      return true;
    }

    final result = await FlutterForegroundTask.startService(
      serviceId: 101,
      notificationTitle: 'Rastreador GPS Activo',
      notificationText: 'Iniciando servicio de localización...',
      callback: startCallback,
    );
    return result is ServiceRequestSuccess;
  }

  // Stop the background tracking service.
  static Future<bool> stopTracking() async {
    if (!await FlutterForegroundTask.isRunningService) {
      return true;
    }
    final result = await FlutterForegroundTask.stopService();
    return result is ServiceRequestSuccess;
  }

  // Check if service is currently running.
  static Future<bool> isTracking() async {
    return await FlutterForegroundTask.isRunningService;
  }
}

// The task handler running in the background isolate.
class LocationTaskHandler extends TaskHandler {
  StreamSubscription<Position>? _positionSubscription;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    // High accuracy location settings with 5 meters distance filter.
    const LocationSettings locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 5,
    );

    // Listen to continuous GPS updates in the background isolate.
    _positionSubscription = Geolocator.getPositionStream(
      locationSettings: locationSettings,
    ).listen(
      (Position position) async {
        final timestampStr = position.timestamp.toIso8601String();

        // 1. Save to local storage file (accessible across restarts)
        await LocationStorage.saveSingleLocation(
          latitude: position.latitude,
          longitude: position.longitude,
          accuracy: position.accuracy,
          speed: position.speed,
          altitude: position.altitude,
          timestamp: timestampStr,
        );

        // 2. Update the persistent notification text dynamically
        FlutterForegroundTask.updateService(
          notificationTitle: 'GPS Activo - Registrando',
          notificationText: 'Lat: ${position.latitude.toStringAsFixed(5)}, Lon: ${position.longitude.toStringAsFixed(5)}',
        );

        // 3. Send the coordinate data to the main application UI isolate if it's alive
        FlutterForegroundTask.sendDataToMain({
          'latitude': position.latitude,
          'longitude': position.longitude,
          'accuracy': position.accuracy,
          'speed': position.speed,
          'altitude': position.altitude,
          'timestamp': timestampStr,
        });
      },
      onError: (error) {
        FlutterForegroundTask.updateService(
          notificationTitle: 'Error de GPS',
          notificationText: 'No se pudo obtener la ubicación: $error',
        );
      },
    );
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    // Clean up subscription to avoid memory leaks
    await _positionSubscription?.cancel();
    _positionSubscription = null;
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    // Repetitive events not needed because we listen to the location stream.
  }
}
