(function () {
  try {
    var rawCfg = localStorage.getItem('anitrack_admin_workspace_theme');
    var mode = null;
    if (rawCfg) {
      var parsed = JSON.parse(rawCfg);
      mode = parsed && parsed.mode;
    } else {
      var saved = localStorage.getItem('anitrack_admin_theme');
      mode = saved ? (saved === 'light' ? 'light' : 'dark') : 'dark';
    }
    var isDark =
      mode === 'dark' ||
      mode === 'oled' ||
      (mode === 'system' &&
        window.matchMedia &&
        window.matchMedia('(prefers-color-scheme: dark)').matches);
    var root = document.documentElement;
    var meta = document.querySelector('meta[name="color-scheme"]');
    if (isDark) {
      root.classList.add('dark');
      if (mode === 'oled') root.classList.add('oled-dark');
      if (meta) meta.setAttribute('content', 'dark');
    } else {
      root.classList.remove('dark');
      root.classList.remove('oled-dark');
      if (meta) meta.setAttribute('content', 'light');
    }
  } catch (e) {}
})();
