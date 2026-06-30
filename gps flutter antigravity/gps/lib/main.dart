import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'location_service.dart';
import 'location_storage.dart';

void main() {
  // Initialize communication port for background service
  FlutterForegroundTask.initCommunicationPort();
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'GPS Background Tracker',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0F172A), // Slate 900
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF0EA5E9), // Sky 500 (Neon Blue)
          secondary: Color(0xFF10B981), // Emerald 500 (Active green)
          surface: Color(0xFF1E293B), // Slate 800 (Card background)
          onPrimary: Colors.white,
          error: Color(0xFFF43F5E), // Rose 500 (Stop/Error red)
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFF1E293B),
          elevation: 4,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        useMaterial3: true,
      ),
      home: const GPSHome(),
    );
  }
}

class GPSHome extends StatefulWidget {
  const GPSHome({super.key});

  @override
  State<GPSHome> createState() => _GPSHomeState();
}

class _GPSHomeState extends State<GPSHome> with SingleTickerProviderStateMixin {
  bool _isServiceRunning = false;
  Map<String, dynamic>? _lastLocation;
  List<Map<String, dynamic>> _locationHistory = [];
  bool _isLoadingHistory = true;

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    // Initialize background service configurations
    LocationService.initService();

    // Register data callback to receive updates from the background task
    FlutterForegroundTask.addTaskDataCallback(_onReceiveLocationData);

    // Check if the service is already running
    _checkServiceStatus();

    // Load saved location logs
    _loadLocationHistory();

    // Set up pulsing animation for active tracking
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.3, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    // Clean up isolate listeners and animations
    FlutterForegroundTask.removeTaskDataCallback(_onReceiveLocationData);
    _pulseController.dispose();
    super.dispose();
  }

  // Handle data received from the background location isolate
  void _onReceiveLocationData(Object data) {
    if (data is Map<String, dynamic>) {
      setState(() {
        _lastLocation = data;
        // Prepend new location to history list locally for real-time visual update
        _locationHistory.insert(0, data);
        if (_locationHistory.length > 1000) {
          _locationHistory.removeLast();
        }
      });
    }
  }

  // Check foreground service running status
  Future<void> _checkServiceStatus() async {
    final running = await LocationService.isTracking();
    setState(() {
      _isServiceRunning = running;
    });
  }

  // Load locations from the documents directory JSON file
  Future<void> _loadLocationHistory() async {
    setState(() {
      _isLoadingHistory = true;
    });
    final history = await LocationStorage.loadLocations();
    setState(() {
      // Sort: newest first
      _locationHistory = history.reversed.toList();
      if (_locationHistory.isNotEmpty) {
        _lastLocation = _locationHistory.first;
      }
      _isLoadingHistory = false;
    });
  }

  // Request permissions flow (Location always + Notifications)
  Future<bool> _requestPermissions() async {
    // 1. Request Notification Permission (Required for Foreground Service Android 13+)
    final notificationStatus = await FlutterForegroundTask.requestNotificationPermission();
    if (notificationStatus == NotificationPermission.denied) {
      _showErrorSnackBar('Permiso de notificación denegado. Se requiere para el servicio.');
      return false;
    }

    // 2. Request Location permissions (Foreground)
    final locationPermission = await Geolocator.requestPermission();
    if (locationPermission == LocationPermission.denied ||
        locationPermission == LocationPermission.deniedForever) {
      _showErrorSnackBar('El permiso de localización es requerido para el rastreo.');
      return false;
    }

    // 3. Request Background Location permission (Required for tracking when minimized/closed)
    // First check status
    LocationPermission backgroundPermission = await Geolocator.checkPermission();
    if (backgroundPermission != LocationPermission.always) {
      // Prompt user explanation dialogue before launching system settings
      final proceed = await _showBackgroundPermissionDialog();
      if (!proceed) return false;

      // Ask for Always permission (takes user to system settings)
      backgroundPermission = await Geolocator.requestPermission();
      if (backgroundPermission != LocationPermission.always) {
        _showErrorSnackBar(
          'Se requiere seleccionar "Permitir todo el tiempo" en la configuración de ubicación.',
        );
        return false;
      }
    }

    return true;
  }

  // Explain why background location is needed
  Future<bool> _showBackgroundPermissionDialog() async {
    return await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (BuildContext context) {
            return AlertDialog(
              backgroundColor: const Color(0xFF1E293B),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: const Row(
                children: [
                  Icon(Icons.security, color: Color(0xFF0EA5E9)),
                  SizedBox(width: 10),
                  Text('Localización en Segundo Plano'),
                ],
              ),
              content: const Text(
                'Para rastrear tu ubicación incluso cuando la aplicación está minimizada o cerrada, '
                'debes otorgar el permiso de ubicación "Permitir todo el tiempo" en los ajustes del sistema.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('CANCELAR', style: TextStyle(color: Colors.grey)),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0EA5E9),
                  ),
                  child: const Text('ENTENDIDO / CONFIGURAR', style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          },
        ) ??
        false;
  }

  // Start background tracking
  Future<void> _startTracking() async {
    final permissionsGranted = await _requestPermissions();
    if (!permissionsGranted) return;

    final success = await LocationService.startTracking();
    if (success) {
      setState(() {
        _isServiceRunning = true;
      });
      _showSuccessSnackBar('Rastreo GPS en segundo plano iniciado.');
    } else {
      _showErrorSnackBar('No se pudo iniciar el servicio de rastreo.');
    }
  }

  // Stop background tracking
  Future<void> _stopTracking() async {
    final success = await LocationService.stopTracking();
    if (success) {
      setState(() {
        _isServiceRunning = false;
      });
      _showSuccessSnackBar('Rastreo GPS detenido.');
    } else {
      _showErrorSnackBar('No se pudo detener el servicio.');
    }
  }

  // Clear history logs
  Future<void> _clearHistory() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E293B),
        title: const Text('Limpiar Historial'),
        content: const Text('¿Estás seguro de que deseas eliminar todas las ubicaciones registradas?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('CANCELAR', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF43F5E)),
            child: const Text('ELIMINAR', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await LocationStorage.clearLocations();
      setState(() {
        _locationHistory.clear();
        _lastLocation = null;
      });
      _showSuccessSnackBar('Historial de ubicaciones eliminado.');
    }
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFFF43F5E),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showSuccessSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // Format speed from m/s to km/h and return text
  String _formatSpeed(dynamic speed) {
    if (speed == null) return '0.0 km/h';
    double speedVal = 0.0;
    if (speed is double) {
      speedVal = speed;
    } else if (speed is int) {
      speedVal = speed.toDouble();
    }
    // Speed from geolocator is in m/s, convert to km/h
    final speedKmH = speedVal * 3.6;
    return '${speedKmH.toStringAsFixed(1)} km/h';
  }

  // Helper to format ISO timestamp
  String _formatTime(String? timestampStr) {
    if (timestampStr == null) return '--:--:--';
    try {
      final dateTime = DateTime.parse(timestampStr).toLocal();
      final hour = dateTime.hour.toString().padLeft(2, '0');
      final minute = dateTime.minute.toString().padLeft(2, '0');
      final second = dateTime.second.toString().padLeft(2, '0');
      return '$hour:$minute:$second';
    } catch (e) {
      return '--:--:--';
    }
  }

  String _formatDate(String? timestampStr) {
    if (timestampStr == null) return '--/--/----';
    try {
      final dateTime = DateTime.parse(timestampStr).toLocal();
      final day = dateTime.day.toString().padLeft(2, '0');
      final month = dateTime.month.toString().padLeft(2, '0');
      final year = dateTime.year;
      return '$day/$month/$year';
    } catch (e) {
      return '--/--/----';
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final secondaryColor = Theme.of(context).colorScheme.secondary;
    final errorColor = Theme.of(context).colorScheme.error;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0F172A),
        elevation: 0,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SATELLITE POSITIONING SYSTEM',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 2.0,
                color: Color(0xFF38BDF8), // Light Sky Blue
              ),
            ),
            Text(
              'Rastreador GPS en Segundo Plano',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
        actions: [
          if (_locationHistory.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep, color: Color(0xFF94A3B8)),
              tooltip: 'Limpiar Historial',
              onPressed: _clearHistory,
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Status and Active Tracking Panel
            Card(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: LinearGradient(
                    colors: _isServiceRunning
                        ? [const Color(0xFF1E293B), const Color(0xFF064E3B)]
                        : [const Color(0xFF1E293B), const Color(0xFF31101E)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  children: [
                    // Pulse Tracker Indicator
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            AnimatedBuilder(
                              animation: _pulseAnimation,
                              builder: (context, child) {
                                return Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: _isServiceRunning ? secondaryColor : errorColor,
                                    boxShadow: [
                                      BoxShadow(
                                        color: (_isServiceRunning ? secondaryColor : errorColor)
                                            .withOpacity(0.6 * _pulseAnimation.value),
                                        blurRadius: 10 * _pulseAnimation.value,
                                        spreadRadius: 4 * _pulseAnimation.value,
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                            const SizedBox(width: 10),
                            Text(
                              _isServiceRunning ? 'SISTEMA ACTIVO' : 'SISTEMA DETENIDO',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.0,
                                color: _isServiceRunning ? secondaryColor : errorColor,
                              ),
                            ),
                          ],
                        ),
                        Icon(
                          _isServiceRunning ? Icons.satellite_alt : Icons.satellite_alt_outlined,
                          color: _isServiceRunning ? secondaryColor : const Color(0xFF64748B),
                        ),
                      ],
                    ),
                    const Divider(height: 30, color: Color(0xFF334155)),
                    
                    // Coordinates Display
                    if (_lastLocation != null) ...[
                      Column(
                        children: [
                          Text(
                            'ÚLTIMA UBICACIÓN DETECTADA',
                            style: TextStyle(
                              fontSize: 10,
                              letterSpacing: 1.5,
                              color: Colors.grey[400],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '${_lastLocation!['latitude']?.toStringAsFixed(6)}°',
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'monospace',
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 15),
                              Text(
                                '${_lastLocation!['longitude']?.toStringAsFixed(6)}°',
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'monospace',
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      // Stats Row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildMiniStat(
                            title: 'Precisión',
                            value: '${(_lastLocation!['accuracy'] as double?)?.toStringAsFixed(1) ?? '0.0'} m',
                            icon: Icons.gps_fixed,
                          ),
                          _buildMiniStat(
                            title: 'Velocidad',
                            value: _formatSpeed(_lastLocation!['speed']),
                            icon: Icons.speed,
                          ),
                          _buildMiniStat(
                            title: 'Altitud',
                            value: '${(_lastLocation!['altitude'] as double?)?.toStringAsFixed(1) ?? '0.0'} m',
                            icon: Icons.height,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Actualizado: ${_formatDate(_lastLocation!['timestamp'])} ${_formatTime(_lastLocation!['timestamp'])}',
                        style: const TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                    ] else ...[
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20.0),
                        child: Text(
                          'Esperando datos de ubicación...\nInicia el rastreo para capturar coordenadas.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Controls
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isServiceRunning ? null : _startTracking,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: secondaryColor,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.grey[800],
                      disabledForegroundColor: Colors.grey[600],
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('INICIAR RASTREO', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isServiceRunning ? _stopTracking : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: errorColor,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.grey[800],
                      disabledForegroundColor: Colors.grey[600],
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.stop),
                    label: const Text('DETENER', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // History Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'HISTORIAL DE LOGS (${_locationHistory.length})',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.5,
                    color: Color(0xFF94A3B8),
                  ),
                ),
                if (_isLoadingHistory)
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 10),

            // History List
            Expanded(
              child: _isLoadingHistory
                  ? const Center(child: CircularProgressIndicator())
                  : _locationHistory.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.history_toggle_off, size: 48, color: Colors.grey[700]),
                              const SizedBox(height: 10),
                              const Text(
                                'No hay ubicaciones registradas aún.',
                                style: TextStyle(color: Colors.grey),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          physics: const BouncingScrollPhysics(),
                          itemCount: _locationHistory.length,
                          itemBuilder: (context, index) {
                            final loc = _locationHistory[index];
                            final isNewest = index == 0 && _isServiceRunning;

                            return Card(
                              margin: const EdgeInsets.only(bottom: 8.0),
                              color: const Color(0xFF1E293B).withOpacity(0.8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: BorderSide(
                                  color: isNewest
                                      ? secondaryColor.withOpacity(0.5)
                                      : Colors.transparent,
                                  width: 1,
                                ),
                              ),
                              child: ListTile(
                                dense: true,
                                leading: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: (isNewest ? secondaryColor : primaryColor).withOpacity(0.1),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.location_on,
                                    color: isNewest ? secondaryColor : primaryColor,
                                    size: 20,
                                  ),
                                ),
                                title: Row(
                                  children: [
                                    Text(
                                      '${loc['latitude']?.toStringAsFixed(5)}, ${loc['longitude']?.toStringAsFixed(5)}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontFamily: 'monospace',
                                        fontSize: 13,
                                      ),
                                    ),
                                    const Spacer(),
                                    Text(
                                      _formatTime(loc['timestamp']),
                                      style: const TextStyle(
                                        color: Colors.grey,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 4.0),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Prec: ${(loc['accuracy'] as double?)?.toStringAsFixed(1) ?? '0.0'} m',
                                        style: const TextStyle(fontSize: 11, color: Colors.grey),
                                      ),
                                      Text(
                                        'Vel: ${_formatSpeed(loc['speed'])}',
                                        style: const TextStyle(fontSize: 11, color: Colors.grey),
                                      ),
                                      Text(
                                        'Alt: ${(loc['altitude'] as double?)?.toStringAsFixed(1) ?? '0.0'} m',
                                        style: const TextStyle(fontSize: 11, color: Colors.grey),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMiniStat({
    required String title,
    required String value,
    required IconData icon,
  }) {
    return Column(
      children: [
        Icon(icon, size: 16, color: const Color(0xFF0EA5E9)),
        const SizedBox(height: 4),
        Text(
          title,
          style: const TextStyle(fontSize: 10, color: Colors.grey),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }
}
