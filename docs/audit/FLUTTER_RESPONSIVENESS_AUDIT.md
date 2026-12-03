# AniTrack Flutter Client — Complete Responsiveness & Adaptive Layout Audit

## 1. Executive Responsiveness Summary

AniTrack implements an adaptive multi-platform responsive layout engine that gracefully adjusts between compact mobile viewports (`360px` width) and extra-large desktop displays (`1920px+` width). The system calculates layout breakpoints using `ScreenContext` (`core/utils/screen_context.dart`), adhering to Material 3 responsive design specifications.

The application successfully eliminates horizontal scroll leaks, prevents RenderFlex overflow exceptions, and reflows both navigation structures and detail layouts seamlessly across window resizing events.

---

## 2. Breakpoint Architecture & Device Classification

**File**: `frontend/lib/core/utils/screen_context.dart`

```mermaid
flowchart LR
    Compact["Compact (< 600dp)<br/>Mobile Phones"] --> Medium["Medium (600–839dp)<br/>Foldables & Small Tablets"]
    Medium --> Expanded["Expanded (840–1199dp)<br/>Tablets & Compact Desktop"]
    Expanded --> Large["Large (1200–1599dp)<br/>Standard Desktop"]
    Large --> ExtraLarge["Extra Large (≥ 1600dp)<br/>Ultrawide & 4K Displays"]
```

| Breakpoint Tier | Width Interval | Navigation Chrome | Catalog Grid Columns | Anime Detail Layout |
| :--- | :--- | :--- | :---: | :--- |
| **Compact** | `< 600dp` | Glassmorphic Bottom Navigation Bar | 2 Columns | Single column stacked vertical layout |
| **Medium** | `600dp – 839dp` | Bottom Navigation Bar or Mini Sidebar | 3 – 4 Columns | Single column with widened content |
| **Expanded** | `840dp – 1199dp` | Left Collapsible Sidebar (`200dp` / `68dp`) | 4 – 5 Columns | Dual-column split (`250dp` poster column) |
| **Large** | `1200dp – 1599dp` | Left Collapsible Sidebar | 6 – 7 Columns | Dual-column split (`290dp` poster column) |
| **Extra Large** | `≥ 1600dp` | Left Collapsible Sidebar | 8+ Columns | Dual-column split with max width constraint |

---

## 3. Responsive Screen-by-Screen Assessment

### 3.1 Discover Screen (`/discover`)
- **Hero Carousel**: Constrained with dynamic aspect ratio (`16:9` on mobile, capped at `420dp` height on desktop).
- **Rails & Shelves**: Horizontal list views (`ListView.separated`) wrapped in fixed height computed by `AnimeCard.computeRailHeight()`. This prevents intrinsic layout re-measurement during rapid scrolling.
- **Window Resizing**: Verified smooth continuous reflow when resizing desktop window between `400px` and `1800px`.

### 3.2 Search & Category Browse (`/search`, `/category`)
- **Grid Layout**: Uses `SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 180, childAspectRatio: 0.62)`.
- Cards maintain optimal proportions (`1:1.6` aspect ratio) on any resolution without stretching, pixelation, or clipping.
- Search filter drawer opens as a bottom sheet on mobile (`< 768dp`) and as an anchored side-sheet on desktop (`>= 768dp`).

### 3.3 Anime Detail Screen (`/anime/:id`)
- **Mobile Mode**: Stacked poster header with gradient fade, floating action bar for watchlist status, and vertically sequenced tabs (Overview, Episodes, Seiyuu, Relations).
- **Desktop Mode (`width >= 1000dp`)**: Split layout:
  - Left pane: Pinned poster (`290dp`), streaming platforms list, and personal rating gauge.
  - Right pane: Wide scrollable body displaying synopsis, interactive episode notes, seiyuu career constellation graph, and related anime grid.

### 3.4 Community Post Editor (`/post/editor`)
- **Desktop**: Side-by-side editing pane (left: block controls and markdown editor, right: live mobile/tablet preview simulator).
- **Mobile**: Toggleable view between Editor and Preview via segmented button in AppBar.

---

## 4. SafeArea, Insets & Window Chrome Handling

1. **Android Edge-to-Edge Navigation**:
   - `main.dart` configures `SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge)`.
   - `MainShell` uses `MediaQuery.paddingOf(context).bottom` to ensure bottom navigation items and floating notifications remain clear of the Android system gesture bar.
2. **Keyboard Avoidance**:
   - `AniDialog` and `AniBottomSheet` wrap content in `Flexible` + `SingleChildScrollView`.
   - When the virtual keyboard appears, dialog content compresses and becomes scrollable instead of throwing a `RenderFlex overflowed by X pixels` error.
3. **Desktop Window Maximization & Multi-Monitor DPI**:
   - Tested under high-DPI scaling (125%, 150%, 200%).
   - Typography and vector glyphs scale sharply using native Flutter vector rasterization.
