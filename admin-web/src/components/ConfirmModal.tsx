import React, { createContext, useCallback, useContext, useEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';
import { IconAlertTriangle, IconShield, IconTrash, IconX } from './MinimalistIcons';
import { AppButton } from './ui/AppButton';

export type ConfirmVariant = 'danger' | 'warning' | 'default';

export interface ConfirmOptions {
  title: string;
  message: string;
  confirmLabel?: string;
  cancelLabel?: string;
  variant?: ConfirmVariant;
}

type ConfirmHandler = (options: ConfirmOptions) => Promise<boolean>;

const ConfirmContext = createContext<ConfirmHandler | null>(null);

interface PendingConfirm extends ConfirmOptions {
  resolve: (value: boolean) => void;
}

export const ConfirmModal: React.FC<{
  open: boolean;
  title: string;
  message: string;
  confirmLabel?: string;
  cancelLabel?: string;
  variant?: ConfirmVariant;
  onConfirm: () => void;
  onCancel: () => void;
}> = ({
  open,
  title,
  message,
  confirmLabel = 'Confirm',
  cancelLabel = 'Cancel',
  variant = 'danger',
  onConfirm,
  onCancel,
}) => {
  const cancelBtnRef = useRef<HTMLButtonElement | null>(null);

  useEffect(() => {
    if (!open) return;
    cancelBtnRef.current?.focus();
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        e.preventDefault();
        onCancel();
      }
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [open, onCancel]);

  if (!open) return null;

  const badgeStyle =
    variant === 'danger'
      ? 'bg-rose-500/15 text-rose-500 border-rose-500/25'
      : variant === 'warning'
        ? 'bg-amber-500/15 text-amber-500 border-amber-500/25'
        : 'bg-sky-500/15 text-sky-500 border-sky-500/25';

  const confirmBtnStyle =
    variant === 'danger'
      ? 'bg-rose-600 hover:bg-rose-500 text-white shadow-rose-500/20'
      : variant === 'warning'
        ? 'bg-amber-600 hover:bg-amber-500 text-white shadow-amber-500/20'
        : 'bg-indigo-600 hover:bg-indigo-500 text-white shadow-indigo-500/20';

  const IconComp =
    variant === 'danger' ? IconTrash : variant === 'warning' ? IconAlertTriangle : IconShield;

  return createPortal(
    <div
      className="fixed inset-0 z-[100] flex items-center justify-center bg-slate-950/65 backdrop-blur-sm p-4"
      onMouseDown={(e) => {
        if (e.target === e.currentTarget) onCancel();
      }}
      role="alertdialog"
      aria-modal="true"
      aria-labelledby="admin-confirm-title"
      aria-describedby="admin-confirm-message"
    >
      <div className="glass-surface-overlay w-full max-w-md rounded-2xl border border-slate-200 dark:border-white/10 p-5">
        <div className="flex items-start justify-between gap-3">
          <div className="flex items-start gap-3">
            <div
              className={`mt-0.5 flex h-9 w-9 shrink-0 items-center justify-center rounded-xl border ${badgeStyle}`}
            >
              <IconComp className="h-4 w-4" />
            </div>
            <div className="space-y-1">
              <h3
                id="admin-confirm-title"
                className="text-sm font-semibold text-slate-900 dark:text-white"
              >
                {title}
              </h3>
              <p
                id="admin-confirm-message"
                className="text-xs leading-relaxed text-slate-600 dark:text-slate-300 whitespace-pre-line"
              >
                {message}
              </p>
            </div>
          </div>
          <button
            type="button"
            onClick={onCancel}
            className="rounded-lg p-1 text-slate-400 hover:bg-slate-100 dark:hover:bg-white/10 hover:text-slate-700 dark:hover:text-white transition cursor-pointer"
            aria-label="Close confirmation dialog"
          >
            <IconX className="h-4 w-4" />
          </button>
        </div>

        <div className="mt-5 flex items-center justify-end gap-2">
          <AppButton
            ref={cancelBtnRef}
            size="sm"
            variant="secondary"
            onClick={onCancel}
          >
            {cancelLabel}
          </AppButton>
          <AppButton
            size="sm"
            variant={variant === 'danger' ? 'destructive' : 'primary'}
            onClick={onConfirm}
            className={
              variant === 'danger'
                ? 'bg-rose-600 hover:bg-rose-500 text-white border-rose-500/40'
                : variant === 'warning'
                  ? 'bg-amber-600 hover:bg-amber-500 text-white border-amber-500/40'
                  : ''
            }
          >
            {confirmLabel}
          </AppButton>
        </div>
      </div>
    </div>,
    document.body
  );
};

export const ConfirmProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [pending, setPending] = useState<PendingConfirm | null>(null);

  const confirm = useCallback<ConfirmHandler>((options) => {
    return new Promise<boolean>((resolve) => {
      setPending((prev) => {
        if (prev) {
          prev.resolve(false);
        }
        return { ...options, resolve };
      });
    });
  }, []);

  const handleClose = useCallback((accepted: boolean) => {
    setPending((prev) => {
      if (prev) {
        prev.resolve(accepted);
      }
      return null;
    });
  }, []);

  return (
    <ConfirmContext.Provider value={confirm}>
      {children}
      <ConfirmModal
        open={Boolean(pending)}
        title={pending?.title ?? ''}
        message={pending?.message ?? ''}
        confirmLabel={pending?.confirmLabel}
        cancelLabel={pending?.cancelLabel}
        variant={pending?.variant}
        onConfirm={() => handleClose(true)}
        onCancel={() => handleClose(false)}
      />
    </ConfirmContext.Provider>
  );
};

export function useConfirm(): ConfirmHandler {
  const ctx = useContext(ConfirmContext);
  if (!ctx) {
    throw new Error('useConfirm must be used within a ConfirmProvider');
  }
  return ctx;
}
