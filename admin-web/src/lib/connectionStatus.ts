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
    try {
      const res = await fetch('/api/v1/health', { method: 'GET', cache: 'no-store' });
      if (res.ok) {
        this.setOffline(false);
        return true;
      }
    } catch {
      // Still offline
    }
    return false;
  }
}

export const connectionStatus = new ConnectionStatusManager();
