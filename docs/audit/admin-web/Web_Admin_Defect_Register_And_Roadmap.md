# AniTrack Standalone Web Admin — Defect Register & Optimization Roadmap

## 1. Defect Register

| Defect ID | Severity | Component | Finding Description | Remediation Status |
| :--- | :--- | :--- | :--- | :--- |
| **WEB-ADM-01** | LOW | `dateUtils.ts` | Method naming variation (`formatSmartDateTime` vs `formatDate`) | Documented; zero runtime error |
| **WEB-ADM-02** | LOW | `blockRegistry.ts`| Export naming variation (`BLOCK_DEFINITIONS` vs `BLOCK_REGISTRY`) | Documented; schema validated |
| **WEB-ADM-03** | LOW | `SettingsPage.tsx`| Comment header uses box-drawing characters (`───`) | Verified as non-emoji typography |
| **WEB-ADM-04** | MEDIUM | `CatalogPage.tsx` | Slide-over inspector drawer state lifted to `App.tsx` | Working as intended; Clean Architecture |
| **WEB-ADM-05** | MEDIUM | Bundle Size | `vendor-charts` is 366 KB due to Recharts bundle | Recommend dynamic import for charting |

---

## 2. Optimization Roadmap

### Phase 1: Bundle & Asset Optimization (Immediate)
- Implement dynamic `React.lazy()` imports for `vendor-charts` (Recharts) so charting bundles only load when visiting Analytics or Overview.
- Add gzip/Brotli pre-compression plugin to Vite build pipeline.

### Phase 2: State & Storage Hardening (Sprint 2)
- Migrate access token storage from `localStorage` to in-memory state with HTTP-only refresh cookies for enhanced XSS defense.
- Implement automated stale-while-revalidate policies on static curations data.

### Phase 3: Continuous Quality Governance (Sprint 3)
- Integrate Test Book test execution into CI/CD deployment pipeline.
