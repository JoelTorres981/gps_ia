import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';

class LocationStorage {
  static const String _fileName = 'locations_history.json';

  // Helper to get the local file path
  static Future<File> get _localFile async {
    final directory = await getApplicationDocumentsDirectory();
    return File('${directory.path}/$_fileName');
  }

  // Load the list of saved locations
  static Future<List<Map<String, dynamic>>> loadLocations() async {
    try {
      final file = await _localFile;
      if (!await file.exists()) {
        return [];
      }
      final contents = await file.readAsString();
      final List<dynamic> jsonList = jsonDecode(contents);
      return jsonList.map((item) => Map<String, dynamic>.from(item)).toList();
    } catch (e) {
      // In case of any error (e.g. corrupted file), return empty list
      return [];
    }
  }

  // Save the entire list of locations
  static Future<void> saveLocations(List<Map<String, dynamic>> locations) async {
    try {
      final file = await _localFile;
      final contents = jsonEncode(locations);
      await file.writeAsString(contents, flush: true);
    } catch (e) {
      // Handle error or log it if needed
    }
  }

  // Append a single location to the history
  static Future<void> saveSingleLocation({
    required double latitude,
    required double longitude,
    required double accuracy,
    required double speed,
    required double altitude,
    required String timestamp,
  }) async {
    try {
      final file = await _localFile;
      List<Map<String, dynamic>> locations = [];
      if (await file.exists()) {
        final contents = await file.readAsString();
        final List<dynamic> jsonList = jsonDecode(contents);
        locations = jsonList.map((item) => Map<String, dynamic>.from(item)).toList();
      }

      final newLocation = {
        'latitude': latitude,
        'longitude': longitude,
        'accuracy': accuracy,
        'speed': speed,
        'altitude': altitude,
        'timestamp': timestamp,
      };

      locations.add(newLocation);
      
      // Limit to last 1000 items to avoid infinite growth
      if (locations.length > 1000) {
        locations = locations.sublist(locations.length - 1000);
      }

      await file.writeAsString(jsonEncode(locations), flush: true);
    } catch (e) {
      // Handle error
    }
  }

  // Clear all saved locations
  static Future<void> clearLocations() async {
    try {
      final file = await _localFile;
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      // Handle error
    }
  }
}
