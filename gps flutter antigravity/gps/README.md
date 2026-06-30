# GPS Background Tracker - Flutter

Este es un proyecto en Flutter desarrollado para rastrear y registrar ubicaciones de GPS continuamente en segundo plano (incluso si la aplicación está minimizada, suspendida o cerrada).

## Características principales

*   **Rastreo en segundo plano**: Utiliza un servicio en primer plano (Foreground Service) en Android que evita que el sistema operativo elimine el proceso al estar minimizado.
*   **Consumo eficiente**: Utiliza filtros de distancia de geolocalización (5 metros por defecto) para registrar coordenadas solo ante desplazamientos reales y evitar descargas rápidas de batería.
*   **Persistencia local**: Guarda el historial en un archivo local `locations_history.json` dentro de la carpeta de documentos de la aplicación, lo que permite conservar y listar el historial de ubicaciones entre reinicios del dispositivo.
*   **UI Neon-Dark Moderna**: Incluye un indicador de estado con pulsación lumínica animada, estadísticas en tiempo real (precisión, velocidad en km/h, altitud) y un historial de las ubicaciones registradas con marcas de tiempo formateadas.
*   **Gestión de Permisos Robusta**: Flujo integrado de solicitud de permisos requeridos para la localización, notificaciones y localización siempre activa ("Permitir todo el tiempo").

---

## Arquitectura del Proyecto

El proyecto está estructurado con los siguientes componentes principales:

*   **`lib/main.dart`**: Inicializa la interfaz y el canal de comunicación del isolate en segundo plano. Contiene la vista principal (Dashboard) que interactúa con el usuario, solicita permisos y muestra los datos en tiempo real mediante callbacks.
*   **`lib/location_service.dart`**: Contiene la configuración del servicio Foreground (`flutter_foreground_task`) y el manejador del isolate en segundo plano (`LocationTaskHandler`) que se suscribe a los cambios del GPS.
*   **`lib/location_storage.dart`**: Proporciona interfaces estáticas para guardar, cargar y vaciar el archivo JSON local.

---

## Permisos Requeridos (Android)

Para asegurar el correcto funcionamiento en segundo plano, la aplicación declara y utiliza los siguientes permisos en `AndroidManifest.xml`:

1.  `ACCESS_FINE_LOCATION` y `ACCESS_COARSE_LOCATION`: Para obtener las coordenadas GPS del dispositivo con precisión.
2.  `ACCESS_BACKGROUND_LOCATION`: Requerido para capturar coordenadas cuando la app está minimizada.
3.  `FOREGROUND_SERVICE` y `FOREGROUND_SERVICE_LOCATION`: Permite ejecutar el servicio Foreground con el tipo `location` bajo políticas de Android 14+.
4.  `POST_NOTIFICATIONS`: Requerido en Android 13+ para mostrar la notificación persistente del servicio.

> [!IMPORTANT]
> Al iniciar la app y presionar **INICIAR RASTREO**, aparecerá un diálogo explicando que se requiere el permiso de ubicación **"Permitir todo el tiempo"**. Debes seleccionarlo en la ventana de ajustes del sistema que se abrirá automáticamente para habilitar el funcionamiento continuo en segundo plano.

---

## Instrucciones para Compilar y Ejecutar

### Prerrequisitos
Asegúrate de tener instalado Flutter y las herramientas de Android (SDK/NDK).

### Ejecutar en modo desarrollo
Para ejecutar el proyecto en tu dispositivo o emulador conectado:
```bash
flutter run
```

### Generar la APK (Android)
Para compilar la aplicación y generar la APK de instalación:
```bash
flutter build apk
```
La APK resultante se guardará en:
`build/app/outputs/flutter-apk/app-release.apk`
