import { Component, OnInit } from '@angular/core';
import { registerPlugin } from '@capacitor/core';
import {
  BackgroundGeolocationPlugin,
  CallbackError,
  Location,
} from '@capacitor-community/background-geolocation';
import { LocalNotifications } from '@capacitor/local-notifications';
import { Preferences } from '@capacitor/preferences';

const BackgroundGeolocation =
  registerPlugin<BackgroundGeolocationPlugin>('BackgroundGeolocation');

const TRACKING_KEY = 'gps-tracking-history';

interface TrackPoint {
  latitude: number;
  longitude: number;
  accuracy: number;
  altitude: number | null;
  speed: number | null;
  bearing: number | null;
  simulated: boolean;
  recordedAt: string;
  gpsTime: string | null;
}

@Component({
  selector: 'app-home',
  templateUrl: 'home.page.html',
  styleUrls: ['home.page.scss'],
  standalone: false,
})
export class HomePage implements OnInit {
  isTracking = false;
  status = 'GPS detenido';
  lastError = '';
  watcherId: string | null = null;
  locations: TrackPoint[] = [];

  async ngOnInit(): Promise<void> {
    await this.loadLocations();
  }

  async startTracking(): Promise<void> {
    this.lastError = '';
    await this.requestNotificationPermission();

    try {
      this.watcherId = await BackgroundGeolocation.addWatcher(
        {
          backgroundTitle: 'Rastreo GPS activo',
          backgroundMessage: 'Registrando ubicacion aunque la app este minimizada.',
          requestPermissions: true,
          stale: false,
          distanceFilter: 10,
        },
        (location?: Location, error?: CallbackError) => {
          void this.handleLocationUpdate(location, error);
        },
      );

      this.isTracking = true;
      this.status = 'Registrando ubicaciones en primer y segundo plano';
    } catch (error) {
      this.lastError = this.describeError(error);
      this.status = 'No se pudo iniciar el GPS';
    }
  }

  async stopTracking(): Promise<void> {
    if (!this.watcherId) {
      return;
    }

    await BackgroundGeolocation.removeWatcher({ id: this.watcherId });
    this.watcherId = null;
    this.isTracking = false;
    this.status = 'GPS detenido';
  }

  async clearHistory(): Promise<void> {
    this.locations = [];
    await Preferences.remove({ key: TRACKING_KEY });
  }

  async openSettings(): Promise<void> {
    await BackgroundGeolocation.openSettings();
  }

  private async handleLocationUpdate(
    location?: Location,
    error?: CallbackError,
  ): Promise<void> {
    if (error) {
      this.lastError = error.code === 'NOT_AUTHORIZED'
        ? 'Permiso de ubicacion denegado. Activa "Permitir todo el tiempo" en ajustes.'
        : error.message;
      return;
    }

    if (!location) {
      return;
    }

    const point: TrackPoint = {
      latitude: location.latitude,
      longitude: location.longitude,
      accuracy: location.accuracy,
      altitude: location.altitude,
      speed: location.speed,
      bearing: location.bearing,
      simulated: location.simulated,
      recordedAt: new Date().toISOString(),
      gpsTime: location.time ? new Date(location.time).toISOString() : null,
    };

    this.locations = [point, ...this.locations].slice(0, 250);
    this.status = `Ultima ubicacion: ${this.formatDate(point.recordedAt)}`;
    await Preferences.set({
      key: TRACKING_KEY,
      value: JSON.stringify(this.locations),
    });
  }

  private async loadLocations(): Promise<void> {
    const saved = await Preferences.get({ key: TRACKING_KEY });
    this.locations = saved.value ? JSON.parse(saved.value) as TrackPoint[] : [];
  }

  private async requestNotificationPermission(): Promise<void> {
    const permissions = await LocalNotifications.checkPermissions();

    if (permissions.display !== 'granted') {
      await LocalNotifications.requestPermissions();
    }
  }

  formatDate(value: string | null): string {
    if (!value) {
      return 'Sin hora GPS';
    }

    return new Intl.DateTimeFormat('es-EC', {
      year: '2-digit',
      month: '2-digit',
      day: '2-digit',
      hour: '2-digit',
      minute: '2-digit',
      second: '2-digit',
    }).format(new Date(value));
  }

  formatNumber(value: number | null, digits = 6): string {
    return value === null ? '-' : value.toFixed(digits);
  }

  private describeError(error: unknown): string {
    if (error instanceof Error) {
      return error.message;
    }

    return 'Error desconocido al iniciar el rastreo.';
  }

}
