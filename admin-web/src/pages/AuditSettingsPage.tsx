import React from 'react';
import { SettingsPage } from './SettingsPage';

export interface AuditSettingsPageProps {
  onToast: (msg: string, tone?: 'ok' | 'err') => void;
  onNavigate?: (tab: string) => void;
}

/**
 * @deprecated Decoupled into `SettingsPage` (for remote config/ops) and `AuditPage` (for audit trails & telemetry).
 */
export const AuditSettingsPage: React.FC<AuditSettingsPageProps> = (props) => {
  return <SettingsPage {...props} />;
};

export default AuditSettingsPage;
