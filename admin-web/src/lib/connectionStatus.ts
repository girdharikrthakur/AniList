type Listener = (isOffline: boolean, message?: string) => void;

class ConnectionStatusManager {
  private isOffline = false;
  private message = '';
  private listeners: Set<Listener> = new Set();

  public getStatus() {
    return { isOffline: this.isOffline, message: this.message };
  }

  public setOffline(offline: boolean, message = '') {
    if (this.isOffline === offline && this.message === message) return;
    this.isOffline = offline;
    this.message = message;
    this.listeners.forEach((fn) => fn(offline, message));
  }

  public subscribe(fn: Listener) {
    this.listeners.add(fn);
    return () => {
      this.listeners.delete(fn);
    };
  }

  public async checkHealth(): Promise<boolean> {
    const apiBase = (import.meta.env.VITE_API_BASE_URL || '/api/v1').replace(/\/+$/, '');
    const candidates = Array.from(
      new Set([
        `${apiBase}/health`,
        ...(apiBase.endsWith('/api/v1')
          ? [`${apiBase.slice(0, -'/api/v1'.length) || ''}/health`]
          : ['/api/v1/health', '/health']),
      ])
    );

    for (const url of candidates) {
      const controller = new AbortController();
      const timeoutId = setTimeout(() => controller.abort(), 8000);
      try {
        const res = await fetch(url, {
          method: 'GET',
          cache: 'no-store',
          credentials: 'include',
          signal: controller.signal,
        });
        if (res.ok) {
          this.setOffline(false);
          return true;
        }
      } catch {
        // Try next candidate or timed out
      } finally {
        clearTimeout(timeoutId);
      }
    }
    return false;
  }
}

export const connectionStatus = new ConnectionStatusManager();
