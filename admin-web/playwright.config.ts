import fs from 'node:fs';
import { defineConfig } from '@playwright/test';

const localChromiumPath =
  process.env.PW_EXECUTABLE_PATH ||
  'C:\\Users\\girdh\\AppData\\Local\\ms-playwright\\chromium-1228\\chrome-win64\\chrome.exe';

const hasLocalChromium = fs.existsSync(localChromiumPath);

export default defineConfig({
  testDir: './tests-e2e',
  fullyParallel: false,
  workers: 1,
  retries: 0,
  timeout: 30_000,
  use: {
    baseURL: 'http://127.0.0.1:4173',
    headless: true,
    launchOptions: hasLocalChromium
      ? { executablePath: localChromiumPath }
      : undefined,
  },
  webServer: {
    command: 'npm run preview -- --port 4173 --host 127.0.0.1 --strictPort',
    url: 'http://127.0.0.1:4173',
    reuseExistingServer: !process.env.CI,
    timeout: 20_000,
  },
});
