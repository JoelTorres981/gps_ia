# GPS Background Ionic

Proyecto Ionic + Angular + Capacitor para registrar ubicaciones GPS en primer plano y segundo plano en Android.

## Comandos utiles

```bash
npm install
npm run build
npx cap sync android
cd android
./gradlew assembleDebug
```

En Windows PowerShell:

```powershell
npm install
npm run build
npx cap sync android
cd android
.\gradlew.bat assembleDebug
```

El APK debug queda en:

```text
android/app/build/outputs/apk/debug/app-debug.apk
```

## Permisos necesarios

Para que el registro continue con la app minimizada, Android debe conceder:

- Ubicacion precisa.
- Ubicacion permitida todo el tiempo.
- Notificaciones permitidas en Android 13 o superior.

La app usa `@capacitor-community/background-geolocation` con una notificacion persistente de servicio en primer plano. Esa notificacion es necesaria para que Android no detenga el GPS al pasar la app a segundo plano.

## Donde se guarda el historial

Cada ubicacion recibida se guarda localmente con `@capacitor/preferences` bajo la clave:

```text
gps-tracking-history
```

La pantalla muestra los ultimos 250 puntos guardados.
