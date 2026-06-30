import type { CapacitorConfig } from '@capacitor/cli';

const config: CapacitorConfig = {
  appId: 'io.ionic.starter',
  appName: 'gps-background',
  webDir: 'www',
  android: {
    useLegacyBridge: true,
  },
};

export default config;
