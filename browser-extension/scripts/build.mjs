import fs from 'node:fs';
import path from 'node:path';
import esbuild from 'esbuild';

const distDir = path.resolve('dist');
fs.rmSync(distDir, { recursive: true, force: true });
fs.mkdirSync(path.join(distDir, 'background'), { recursive: true });
fs.mkdirSync(path.join(distDir, 'content'), { recursive: true });
fs.mkdirSync(path.join(distDir, 'popup'), { recursive: true });
fs.mkdirSync(path.join(distDir, 'icons'), { recursive: true });

await esbuild.build({
  entryPoints: {
    'background/service_worker': 'src/background/service_worker.ts',
    'popup/popup': 'src/popup/popup.ts',
  },
  bundle: true,
  outdir: distDir,
  format: 'esm',
  target: ['chrome120'],
  sourcemap: false,
  minify: false,
});

// Chrome MV3 content_scripts execute as classic scripts (not ES modules).
await esbuild.build({
  entryPoints: {
    'content/content_script': 'src/content/content_script.ts',
  },
  bundle: true,
  outdir: distDir,
  format: 'iife',
  target: ['chrome120'],
  sourcemap: false,
  minify: false,
});

const isDevBuild = process.argv.includes('--dev') || process.env.ANITRACK_EXT_DEV === '1';
const rawManifest = JSON.parse(fs.readFileSync('src/manifest.json', 'utf-8'));
if (!isDevBuild && Array.isArray(rawManifest.host_permissions)) {
  rawManifest.host_permissions = rawManifest.host_permissions.filter(
    (origin) =>
      typeof origin === 'string' &&
      !origin.includes('://localhost/') &&
      !origin.includes('://127.0.0.1/')
  );
}
fs.writeFileSync(
  path.join(distDir, 'manifest.json'),
  JSON.stringify(rawManifest, null, 2) + '\n',
  'utf-8'
);
fs.copyFileSync('src/popup/popup.html', path.join(distDir, 'popup', 'popup.html'));
fs.copyFileSync('src/popup/popup.css', path.join(distDir, 'popup', 'popup.css'));

for (const size of [16, 48, 128]) {
  fs.copyFileSync(`icons/icon-${size}.png`, path.join(distDir, 'icons', `icon-${size}.png`));
}

console.log('Built AniTrack MV3 extension to dist/');
