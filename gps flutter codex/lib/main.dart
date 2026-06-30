import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:location/location.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart' as permissions;
import 'package:sqflite/sqflite.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const GpsTrackerApp());
}

class GpsTrackerApp extends StatelessWidget {
  const GpsTrackerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'GPS Background Tracker',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1B6B5E),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      home: const TrackerPage(),
    );
  }
}

class TrackerPage extends StatefulWidget {
  const TrackerPage({super.key});

  @override
  State<TrackerPage> createState() => _TrackerPageState();
}

class _TrackerPageState extends State<TrackerPage> {
  final Location _location = Location();
  final LocationRepository _repository = LocationRepository();
  final DateFormat _dateFormat = DateFormat('yyyy-MM-dd HH:mm:ss');

  StreamSubscription<LocationData>? _subscription;
  List<LocationEntry> _entries = const [];
  LocationEntry? _lastEntry;
  bool _tracking = false;
  bool _loading = true;
  String _status = 'Preparando el registro GPS...';

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _repository.close();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final entries = await _repository.latest();
    if (!mounted) {
      return;
    }

    setState(() {
      _entries = entries;
      _lastEntry = entries.firstOrNull;
      _loading = false;
      _status = entries.isEmpty
          ? 'Listo. Inicia el rastreo para guardar ubicaciones.'
          : 'Listo. Ultimo registro cargado desde la base local.';
    });
  }

  Future<void> _startTracking() async {
    setState(() {
      _loading = true;
      _status = 'Solicitando permisos y activando GPS...';
    });

    try {
      final ready = await _prepareLocationService();
      if (!ready) {
        setState(() {
          _loading = false;
        });
        return;
      }

      await _location.changeSettings(
        accuracy: LocationAccuracy.high,
        interval: 10000,
        distanceFilter: 5,
        pausesLocationUpdatesAutomatically: false,
      );

      if (!kIsWeb && Platform.isAndroid) {
        await _location.changeNotificationOptions(
          channelName: 'Registro GPS en segundo plano',
          title: 'Registrando ubicacion',
          subtitle: 'GPS Background Tracker esta activo',
          description: 'Toca para volver a la app',
          onTapBringToFront: true,
          color: const Color(0xFF1B6B5E),
        );
      }

      final backgroundEnabled = await _location.enableBackgroundMode(
        enable: true,
      );

      if (!backgroundEnabled) {
        setState(() {
          _loading = false;
          _status = 'No se pudo activar el modo en segundo plano.';
        });
        return;
      }

      await _subscription?.cancel();
      _subscription = _location.onLocationChanged.listen(
        _recordLocation,
        onError: (Object error) {
          if (!mounted) {
            return;
          }
          setState(() {
            _status = 'Error recibiendo ubicacion: $error';
            _tracking = false;
          });
        },
      );

      final current = await _location.getLocation();
      await _recordLocation(current);

      if (!mounted) {
        return;
      }

      setState(() {
        _tracking = true;
        _loading = false;
        _status = 'Rastreo activo. Puedes minimizar la app.';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _loading = false;
        _tracking = false;
        _status = 'No se pudo iniciar el rastreo: $error';
      });
    }
  }

  Future<bool> _prepareLocationService() async {
    var serviceEnabled = await _location.serviceEnabled();
    if (!serviceEnabled) {
      serviceEnabled = await _location.requestService();
    }

    if (!serviceEnabled) {
      setState(() {
        _status = 'Activa el GPS del dispositivo para continuar.';
      });
      return false;
    }

    var permission = await _location.hasPermission();
    if (permission == PermissionStatus.denied) {
      permission = await _location.requestPermission();
    }

    if (permission != PermissionStatus.granted) {
      setState(() {
        _status =
            'Permiso de ubicacion denegado. Concede ubicacion para registrar.';
      });
      return false;
    }

    if (!kIsWeb && Platform.isAndroid) {
      await permissions.Permission.notification.request();
      final background = await permissions.Permission.locationAlways.request();
      if (!background.isGranted) {
        setState(() {
          _status =
              'Para registrar al minimizar, en Ajustes permite ubicacion "Siempre".';
        });
        await permissions.openAppSettings();
        return false;
      }
    }

    return true;
  }

  Future<void> _recordLocation(LocationData data) async {
    final latitude = data.latitude;
    final longitude = data.longitude;

    if (latitude == null || longitude == null) {
      return;
    }

    final entry = LocationEntry(
      latitude: latitude,
      longitude: longitude,
      accuracy: data.accuracy,
      altitude: data.altitude,
      speed: data.speed,
      heading: data.heading,
      recordedAt: data.time == null
          ? DateTime.now()
          : DateTime.fromMillisecondsSinceEpoch(data.time!.round()),
      isMock: data.isMock ?? false,
    );

    await _repository.insert(entry);
    final entries = await _repository.latest();

    if (!mounted) {
      return;
    }

    setState(() {
      _lastEntry = entry;
      _entries = entries;
      _status = 'Ubicacion guardada: ${_dateFormat.format(entry.recordedAt)}';
    });
  }

  Future<void> _stopTracking() async {
    setState(() {
      _loading = true;
      _status = 'Deteniendo rastreo...';
    });

    await _subscription?.cancel();
    _subscription = null;
    await _location.enableBackgroundMode(enable: false);

    if (!mounted) {
      return;
    }

    setState(() {
      _tracking = false;
      _loading = false;
      _status = 'Rastreo detenido. Las ubicaciones guardadas se conservan.';
    });
  }

  Future<void> _clearHistory() async {
    await _repository.clear();
    if (!mounted) {
      return;
    }

    setState(() {
      _entries = const [];
      _lastEntry = null;
      _status = 'Historial local borrado.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('GPS en segundo plano'),
        actions: [
          IconButton(
            tooltip: 'Borrar registros',
            onPressed: _entries.isEmpty || _loading ? null : _clearHistory,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              _tracking ? 'Rastreo activo' : 'Rastreo detenido',
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(_status, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _loading
                  ? null
                  : _tracking
                  ? _stopTracking
                  : _startTracking,
              icon: Icon(_tracking ? Icons.stop : Icons.my_location),
              label: Text(_tracking ? 'Detener rastreo' : 'Iniciar rastreo'),
            ),
            const SizedBox(height: 20),
            _LastLocationPanel(
              entry: _lastEntry,
              dateFormat: _dateFormat,
              total: _entries.length,
            ),
            const SizedBox(height: 20),
            Text(
              'Registros recientes',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            if (_entries.isEmpty)
              const _EmptyState()
            else
              ..._entries.map(
                (entry) => _LocationTile(entry: entry, dateFormat: _dateFormat),
              ),
          ],
        ),
      ),
    );
  }
}

class _LastLocationPanel extends StatelessWidget {
  const _LastLocationPanel({
    required this.entry,
    required this.dateFormat,
    required this.total,
  });

  final LocationEntry? entry;
  final DateFormat dateFormat;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Ultima ubicacion',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            if (entry == null)
              const Text('Aun no hay ubicaciones guardadas.')
            else ...[
              _MetricRow(
                icon: Icons.place_outlined,
                label: 'Coordenadas',
                value:
                    '${entry!.latitude.toStringAsFixed(6)}, ${entry!.longitude.toStringAsFixed(6)}',
              ),
              _MetricRow(
                icon: Icons.schedule,
                label: 'Fecha',
                value: dateFormat.format(entry!.recordedAt),
              ),
              _MetricRow(
                icon: Icons.gps_fixed,
                label: 'Precision',
                value: _meters(entry!.accuracy),
              ),
              _MetricRow(
                icon: Icons.storage,
                label: 'Total guardado',
                value: '$total registros',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.labelLarge),
                Text(value, style: theme.textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LocationTile extends StatelessWidget {
  const _LocationTile({required this.entry, required this.dateFormat});

  final LocationEntry entry;
  final DateFormat dateFormat;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: ListTile(
        leading: const Icon(Icons.location_on_outlined),
        title: Text(
          '${entry.latitude.toStringAsFixed(6)}, ${entry.longitude.toStringAsFixed(6)}',
        ),
        subtitle: Text(
          '${dateFormat.format(entry.recordedAt)}  -  precision ${_meters(entry.accuracy)}',
        ),
        trailing: entry.isMock ? const Icon(Icons.warning_amber) : null,
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: const Padding(
        padding: EdgeInsets.all(16),
        child: Text('Los puntos GPS apareceran aqui al iniciar el rastreo.'),
      ),
    );
  }
}

String _meters(double? value) {
  if (value == null) {
    return 'sin dato';
  }
  return '${value.toStringAsFixed(1)} m';
}

class LocationEntry {
  const LocationEntry({
    this.id,
    required this.latitude,
    required this.longitude,
    required this.recordedAt,
    this.accuracy,
    this.altitude,
    this.speed,
    this.heading,
    this.isMock = false,
  });

  final int? id;
  final double latitude;
  final double longitude;
  final double? accuracy;
  final double? altitude;
  final double? speed;
  final double? heading;
  final DateTime recordedAt;
  final bool isMock;

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'latitude': latitude,
      'longitude': longitude,
      'accuracy': accuracy,
      'altitude': altitude,
      'speed': speed,
      'heading': heading,
      'recorded_at': recordedAt.toIso8601String(),
      'is_mock': isMock ? 1 : 0,
    };
  }

  factory LocationEntry.fromMap(Map<String, Object?> map) {
    return LocationEntry(
      id: map['id'] as int?,
      latitude: map['latitude'] as double,
      longitude: map['longitude'] as double,
      accuracy: map['accuracy'] as double?,
      altitude: map['altitude'] as double?,
      speed: map['speed'] as double?,
      heading: map['heading'] as double?,
      recordedAt: DateTime.parse(map['recorded_at'] as String),
      isMock: (map['is_mock'] as int? ?? 0) == 1,
    );
  }
}

class LocationRepository {
  Database? _database;

  Future<Database> get _db async {
    final current = _database;
    if (current != null) {
      return current;
    }

    final directory = await getApplicationDocumentsDirectory();
    final database = await openDatabase(
      p.join(directory.path, 'gps_locations.db'),
      version: 1,
      onCreate: (db, version) {
        return db.execute('''
          CREATE TABLE locations(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            latitude REAL NOT NULL,
            longitude REAL NOT NULL,
            accuracy REAL,
            altitude REAL,
            speed REAL,
            heading REAL,
            recorded_at TEXT NOT NULL,
            is_mock INTEGER NOT NULL DEFAULT 0
          )
        ''');
      },
    );

    _database = database;
    return database;
  }

  Future<void> insert(LocationEntry entry) async {
    final db = await _db;
    await db.insert('locations', entry.toMap());
  }

  Future<List<LocationEntry>> latest({int limit = 50}) async {
    final db = await _db;
    final rows = await db.query(
      'locations',
      orderBy: 'recorded_at DESC',
      limit: limit,
    );
    return rows.map(LocationEntry.fromMap).toList();
  }

  Future<void> clear() async {
    final db = await _db;
    await db.delete('locations');
  }

  Future<void> close() async {
    final current = _database;
    if (current == null) {
      return;
    }

    await current.close();
    _database = null;
  }
}
