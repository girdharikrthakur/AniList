# AniTrack Flutter Client — Complete Widget, Interaction & Dialog Audit

## 1. Executive Summary

AniTrack features an extensive, custom-crafted Design System (`shared/design_system/`) built on Material 3 principles with custom high-definition minimalist vector icons (`material_symbols_icons`), custom glass containers (`GlassContainer`), and custom modals.

The audit verified interactive responsiveness, keyboard handling, touch targets, state management under gestures, and lifecycle cleanup. A UX interaction flaw in `MainShell`'s double-press back handler was identified along with multiple minor form input edge cases.

---

## 2. Interactive Component Inventory

### 2.1 Buttons & Touch Targets

| Component | File Path | Interaction States Handled | Min Touch Target | Haptics | Audit Evaluation |
| :--- | :--- | :---: | :---: | :---: | :---: |
| `AniButton` | `shared/design_system/ani_button.dart` | Normal, Hover, Pressed, Disabled, Loading | `44x44dp` | Yes | PASS. Clean loading spinner substitution without layout shifts. |
| `AniIconButton` | `shared/design_system/ani_button.dart` | Normal, Hover, Pressed, Disabled | `40x40dp` | Yes | PASS. Integrated tooltips for accessibility. |
| `ScoreBadge` | `shared/design_system/score_badge.dart` | Tap to rate / view rating breakdown | Dynamic | Yes | PASS. Strict numerical score pill; zero prohibited star icons. |
| `AniChip` | `shared/design_system/ani_chip.dart` | Unselected, Selected, Hover, Disabled | `32dp` height | Optional | PASS. Smooth animated color transitions. |

---

### 2.2 Dialogs, Sheets & Overlays

| Component | File Path | Ingress / Dismissal Mechanism | Overflow & Scroll Handling | Focus Traversal |
| :--- | :--- | :--- | :--- | :--- |
| `AniDialog` | `shared/design_system/ani_dialog.dart` | `AniDialog.show()`, backdrop blur, barrier dismiss | `Flexible` + `SingleChildScrollView` (Resilient to onscreen keyboard) | Tab order preserved |
| `AniBottomSheet` | `shared/design_system/ani_bottom_sheet.dart` | `AniBottomSheet.show()`, bottom slide, drag handle | `DraggableScrollableSheet` with `PrimaryScrollController` | Auto-dismisses on barrier tap |
| `LaunchAdDialog` | `shared/widgets/launch_ad_dialog.dart` | Triggered via `WidgetsBinding.addPostFrameCallback` | Constrained box with close countdown | Focus trapped to close action |
| `EpisodeRatingModal`| `shared/widgets/episode_rating_modal.dart`| Modal sheet from Episode item | Scrollable rating tiles with comment box | Keyboard adjusts viewport |
| `ActivityCenterSheet`| `shared/widgets/activity_center_sheet.dart`| Slide-over drawer from sidebar/navbar | ListView of active/completed tasks | Keyboard dismisses on tap |

---

### 2.3 Navigation Shell & Shell Interaction (`main_shell.dart`)

The application adapts its navigation chrome depending on screen width:
- **Mobile (`width < 768px`)**: Bottom navigation bar with glassmorphic backdrop blur and haptic feedback.
- **Tablet / Desktop (`width >= 768px`)**: Collapsible left sidebar (`200px` expanded, `68px` collapsed).

#### Critical UX Defect `UI-01`: Premature Backgrounding on Android Double-Press Back Gesture
- **Severity**: P2 (Medium)
- **File**: `frontend/lib/core/widgets/main_shell.dart` (Lines 74–87)
- **Observed Implementation**:
  ```dart
  void _handlePopInvoked(bool didPop, Object? result) {
    if (didPop) return;
    if (widget.navigationShell.currentIndex != 0) {
      _onTap(0);
      return;
    }
    final now = DateTime.now();
    if (_lastBackPressAt == null ||
        now.difference(_lastBackPressAt!) > const Duration(seconds: 2)) {
      _lastBackPressAt = now;
      InAppNotification.info(
        context,
        'AniTrack is running in the background',
        duration: const Duration(seconds: 2),
      );
      AppBackgroundManager.moveToBackground(); // <-- DEFECT: Exits immediately on first tap!
      return;
    }
    AppBackgroundManager.moveToBackground();
  }
  ```
- **Root Cause & Impact**:
  `AppBackgroundManager.moveToBackground()` is invoked inside the first `if` branch (when `_lastBackPressAt` is null or older than 2 seconds). Consequently, the user is sent to the background immediately on their first back button tap, defeating the purpose of the 2-second double-tap confirmation prompt.
- **Recommended Remediation**:
  Remove `AppBackgroundManager.moveToBackground()` from line 83 so the first tap only displays the toast and records `_lastBackPressAt = now`. Only the second press within 2 seconds should invoke `moveToBackground()`.

---

### 2.4 Form Input & Validation Mechanisms

1. **Authentication Forms (`login_screen.dart`, `register_screen.dart`)**:
   - Client-side validation: Checks valid email format, minimum 8 characters for password, matching password confirmation.
   - Form submission disabled while `isLoading` is true, preventing duplicate HTTP dispatches.
   - Auto-fill hints properly configured (`AutofillHints.email`, `AutofillHints.password`).
2. **Community Post Editor (`post_editor_screen.dart`)**:
   - Block re-ordering, addition, and deletion.
   - Title input validation prevents empty post creation.
   - Markdown preview toggle allowing instant WYSIWYG rendering.
3. **Episode Rating & Note Input (`episode_rating_modal.dart`)**:
   - Validates numerical score range (1.0 to 10.0 in 0.5 increments).
   - Text note capped at 500 characters with live character counter.

---

### 2.5 Gesture Audits & Pull-to-Refresh

- **Pull-To-Refresh**: Verified on `DiscoverScreen`, `FeedScreen`, `SocialFeedScreen`, and `WatchlistScreen`.
  - Properly connected to `ref.refresh()` / `checkAndSync(force: true)`.
  - Does not lock or freeze the UI if the network times out; cleanly resets spinner via `Future.wait`.
- **Carousel Swiping**:
  - Auto-advancing timer cancels automatically when manual horizontal drag starts, resuming only after touch release.
- **Infinite Scrolling**:
  - Implements throttle guards to avoid firing multiple concurrent page queries when scrolling rapidly near the bottom of list boundaries.
