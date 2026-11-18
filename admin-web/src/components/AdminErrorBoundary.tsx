import React, { Component, ErrorInfo, ReactNode } from 'react';
import { IconAlertTriangle, IconRefresh, IconDashboard } from './MinimalistIcons';

interface Props {
  children: ReactNode;
  fallbackTitle?: string;
  onReset?: () => void;
}

interface State {
  hasError: boolean;
  error: Error | null;
  errorInfo: ErrorInfo | null;
  showDetails: boolean;
}

export class AdminErrorBoundary extends Component<Props, State> {
  public state: State = {
    hasError: false,
    error: null,
    errorInfo: null,
    showDetails: false,
  };

  public static getDerivedStateFromError(error: Error): State {
    return {
      hasError: true,
      error,
      errorInfo: null,
      showDetails: false,
    };
  }

  public componentDidCatch(error: Error, errorInfo: ErrorInfo) {
    this.setState({ errorInfo });
    // Safe console logging for diagnostic audits
    if (typeof console !== 'undefined' && console.error) {
      console.error('[AdminErrorBoundary] Uncaught UI Component Exception:', error, errorInfo);
    }
  }

  private handleReload = () => {
    window.location.reload();
  };

  private handleReset = () => {
    localStorage.removeItem('anitrack_admin_active_tab');
    window.location.hash = 'overview';
    this.setState({ hasError: false, error: null, errorInfo: null, showDetails: false });
    this.props.onReset?.();
  };

  public render() {
    if (this.state.hasError) {
      const title = this.props.fallbackTitle || 'Control Plane Execution Interrupted';
      const errorMessage =
        this.state.error?.message ||
        'An unexpected runtime exception prevented this section from rendering.';

      return (
        <div className="min-h-[420px] w-full flex items-center justify-center p-6 bg-slate-50 dark:bg-[#090d14] text-slate-900 dark:text-slate-100">
          <div className="max-w-xl w-full rounded-2xl border border-rose-500/30 bg-white dark:bg-[#0f141f] p-6 shadow-xl shadow-rose-950/10">
            <div className="flex items-start gap-4">
              <div className="h-12 w-12 rounded-xl bg-rose-500/10 border border-rose-500/30 text-rose-600 dark:text-rose-400 flex items-center justify-center shrink-0">
                <IconAlertTriangle size={24} className="stroke-[1.6]" />
              </div>
              <div className="flex-1 min-w-0">
                <div className="inline-flex items-center gap-1.5 px-2 py-0.5 rounded-md font-mono text-[10px] font-bold uppercase tracking-wider bg-rose-500/15 text-rose-600 dark:text-rose-400 border border-rose-500/30 mb-2">
                  System Exception Guard
                </div>
                <h2 className="text-base font-bold text-slate-900 dark:text-slate-100 tracking-tight">
                  {title}
                </h2>
                <p className="mt-1 text-xs text-slate-600 dark:text-slate-400 leading-relaxed">
                  {errorMessage}
                </p>
              </div>
            </div>

            {/* Diagnostic Details Toggle */}
            <div className="mt-5 pt-4 border-t border-slate-200/80 dark:border-white/[0.08]">
              <div className="flex items-center justify-between">
                <button
                  type="button"
                  onClick={() => this.setState((s) => ({ showDetails: !s.showDetails }))}
                  className="text-[11px] font-medium text-slate-500 hover:text-slate-800 dark:hover:text-slate-200 underline decoration-dotted transition"
                >
                  {this.state.showDetails ? 'Hide Diagnostic Stack' : 'Show Diagnostic Details'}
                </button>
                <span className="text-[10px] font-mono text-slate-400">
                  {this.state.error?.name || 'Error'}
                </span>
              </div>

              {this.state.showDetails && (
                <div className="mt-3 p-3 rounded-xl bg-slate-100 dark:bg-[#090d14] border border-slate-200 dark:border-white/10 font-mono text-[10px] text-rose-600 dark:text-rose-400 overflow-x-auto max-h-48 whitespace-pre-wrap leading-relaxed select-text">
                  {this.state.error?.stack || errorMessage}
                  {this.state.errorInfo?.componentStack && (
                    <div className="mt-2 pt-2 border-t border-slate-300 dark:border-white/10 text-slate-500">
                      {this.state.errorInfo.componentStack}
                    </div>
                  )}
                </div>
              )}
            </div>

            {/* Recovery Actions */}
            <div className="mt-6 flex flex-wrap items-center justify-end gap-2.5">
              <button
                type="button"
                onClick={this.handleReset}
                className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200/80 dark:border-white/[0.08] bg-slate-100 dark:bg-white/[0.03] px-3 py-1.5 text-xs font-medium text-slate-700 dark:text-slate-300 hover:bg-slate-200 dark:hover:bg-white/5 transition"
              >
                <IconDashboard size={13} />
                <span>Return to Overview</span>
              </button>

              <button
                type="button"
                onClick={this.handleReload}
                className="inline-flex items-center gap-1.5 rounded-xl bg-orange-600 hover:bg-orange-500 text-white px-3.5 py-1.5 text-xs font-semibold shadow-xs shadow-orange-600/30 transition"
              >
                <IconRefresh size={13} />
                <span>Reload Control Plane</span>
              </button>
            </div>
          </div>
        </div>
      );
    }

    return this.props.children;
  }
}
