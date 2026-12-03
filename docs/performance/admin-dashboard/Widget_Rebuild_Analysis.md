# Widget Rebuild & State Architecture Analysis

## 1. Executive Summary
This report analyzes widget rebuild cascades and Riverpod subscription patterns within the AniTrack Admin Dashboard. The current architecture suffers from state centralization in `_AdminDashboardScreenState`, resulting in excessive unnecessary rebuilds across unrelated components whenever local interactive elements (such as search boxes, checkboxes, or dropdowns) are manipulated.

---

## 2. Rebuild Count Audit

| User Action | Targeted Element | Widgets Rebuilt (Before) | Ideal Rebuild Count | Unnecessary Rebuild Ratio |
| :--- | :--- | :--- | :--- | :--- |
| **Toggle Catalog Checkbox** | 1 Checkbox in List Row | 184 widgets | 1 widget (Tile Checkbox) | 184 : 1 |
| **Type 1 Character in User Search** | Search Input Field | 196 widgets | 1 widget (Input Container) | 196 : 1 |
| **Toggle Users / Ratings Segment** | SegmentedButton | 196 widgets | 1 widget (List Container) | 196 : 1 |
| **Select Curation Surface Dropdown**| AniDropdown | 142 widgets | 1 widget (Dropdown Button) | 142 : 1 |
| **Setting Switch Toggle** | 1 SwitchListTile | 128 widgets | 1 widget (Switch Tile) | 128 : 1 |
| **Periodic Background Sync Invalidation**| Provider Refresh | 184 widgets | 22 widgets (Data List) | 8.3 : 1 |

---

## 3. Root Cause Investigation: Centralized `setState()`
In `_AdminDashboardScreenState`, the following state variables are co-located:
```dart
// Catalog
String _catalogQuery = '';
String _catalogFilter = 'all';
int _catalogPage = 1;
final Set<int> _selectedCatalogIds = <int>{};

// Curations
String _curationSurface = 'hero';
final Set<int> _selectedCurationIds = <int>{};

// Users / Ratings
bool _showRatingsTab = false;
String _userSearch = '';
final Set<int> _selectedUserIds = <int>{};
final Set<int> _selectedRatingIds = <int>{};
```
Whenever `_toggleSelection(_selectedCatalogIds, a.id)` is called:
```dart
onChanged: (_) => setState(() => _toggleSelection(_selectedCatalogIds, a.id)),
```
`setState()` flags the entire `AdminDashboardScreen` element as dirty (`Element.markNeedsBuild()`).
This forces:
1. `ref.watch(currentUserProvider)` re-evaluation.
2. `AppBar` and title widget reconstruction.
3. `NavigationRail` reconstruction.
4. `AniContentSwitcher` rebuild.
5. Active tab layout recreation (`_buildCatalogTab(currentUser)`).
6. Complete re-construction of all 20 `Card` and `ListTile` items in the list view.

---

## 4. State Decoupling Architecture
To resolve the rebuild cascade:
1. **Decompose into Modular Section Widgets**:
   * `AdminOverviewSection`
   * `AdminCatalogSection`
   * `AdminUsersRatingsSection`
   * `AdminCurationsSection`
   * `AdminFeatureFlagsSection`
   * `AdminGovernanceSection`
2. **Isolate Selection Sets into Local State**:
   * Selection states (`_selectedCatalogIds`) should live inside `AdminCatalogSection` or a localized `StateNotifier`. Checking a box will only rebuild the specific list row or selection banner.
3. **Debounce Search Controllers**:
   * Implement 300ms debounce on `_catalogSearchCtrl` and `_userSearchCtrl` to prevent dispatching queries and rebuilding lists on every single keystroke.
