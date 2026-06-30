# GPS Background Tracker

Aplicacion Flutter para registrar ubicaciones GPS incluso cuando la app esta minimizada.

La app solicita permisos de ubicacion, activa el modo de ubicacion en segundo plano, mantiene una notificacion persistente en Android y guarda los puntos GPS en una base local SQLite.

## Funciones

- Registro continuo de ubicacion con precision alta.
- Funcionamiento en segundo plano al minimizar la app.
- Notificacion persistente de servicio GPS en Android.
- Historial local de ubicaciones con fecha, coordenadas y precision.
- Almacenamiento local usando SQLite.
- Configuracion de permisos para Android e iOS.

## Requisitos

- Flutter 3.44.1 o superior.
- Android SDK configurado.
- Un dispositivo fisico o emulador con servicios de ubicacion activos.

Para probar segundo plano correctamente se recomienda un dispositivo Android real.

## Dependencias principales

- `location`: lectura de GPS y modo background.
- `permission_handler`: permisos de notificaciones y ubicacion siempre.
- `sqflite`: almacenamiento local.
- `path_provider`: ruta de documentos de la app.
- `intl`: formato de fechas.

## Ejecutar en desarrollo

```bash
flutter pub get
flutter run
```

## Generar APK release

```bash
flutter build apk --release
```

APK generada:

```text
build/app/outputs/flutter-apk/app-release.apk
```

## Permisos Android

La app declara:

- `ACCESS_FINE_LOCATION`
- `ACCESS_COARSE_LOCATION`
- `ACCESS_BACKGROUND_LOCATION`
- `FOREGROUND_SERVICE`
- `FOREGROUND_SERVICE_LOCATION`
- `POST_NOTIFICATIONS`

Para que el registro continue al minimizar, Android debe tener el permiso de ubicacion configurado como **Permitir siempre**. En Android 11 o superior, esta opcion normalmente se concede desde los ajustes de la app, no desde el dialogo inicial.

## Permisos iOS

La app configura:

- `NSLocationWhenInUseUsageDescription`
- `NSLocationAlwaysAndWhenInUseUsageDescription`
- `NSLocationAlwaysUsageDescription`
- `UIBackgroundModes` con `location`

En iOS, el sistema muestra el indicador azul cuando una app usa ubicacion en segundo plano.

## Uso

1. Abre la app.
2. Toca **Iniciar rastreo**.
3. Concede permisos de ubicacion y notificaciones.
4. Si Android lo solicita, abre ajustes y cambia ubicacion a **Permitir siempre**.
5. Minimiza la app.
6. Las ubicaciones nuevas se guardaran en el historial local.

## Limitaciones importantes

- Si el usuario fuerza el cierre de la app desde el sistema, Android puede detener el servicio.
- Algunos fabricantes aplican restricciones agresivas de bateria; puede ser necesario excluir la app de optimizacion de bateria.
- La APK release actual usa la firma debug configurada por defecto en el proyecto. Para publicar en Play Store se debe configurar un keystore de produccion.

## Verificacion

Comandos usados para validar el proyecto:

```bash
flutter analyze
flutter test
flutter build apk --debug
flutter build apk --release
```
