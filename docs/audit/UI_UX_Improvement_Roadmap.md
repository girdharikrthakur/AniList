# AniTrack UI/UX Ergonomic & Usability Improvement Roadmap
**Document**: Phased Implementation & Engineering Roadmap  
**Application**: AniTrack Client (`frontend/`)  
**Standard**: Material 3, WCAG 2.2 AA, Custom Minimalist Vector Iconography (Zero Emojis, No Star Shapes)

---

## 1. Roadmap Overview & Strategic Objectives

This roadmap translates the findings from [UI_UX_Audit_Report.md](file:///i:/Antigravity%20Projects/AniList/docs/audit/UI_UX_Audit_Report.md) and [UI_UX_Defect_Register.xlsx](file:///i:/Antigravity%20Projects/AniList/docs/audit/reports/UI_UX_Defect_Register.xlsx) into an organized engineering execution schedule.

Each item is categorized by impact, complexity, target sprint, and verification protocol:

```mermaid
flowchart LR
    subgraph Phase 1: Ergonomic Quick Wins
        P1A["UI-DEF-01: Desktop Arrow Keys"]
        P1B["UI-DEF-04: Light Tab Pill Contrast"]
        P1C["UI-DEF-05: Post Editor JetBrains Mono"]
        P1D["UI-DEF-07: Airing Schedule Fade"]
        P1E["UI-DEF-08: Voice Actor a11y Labels"]
        P1F["UI-DEF-10: Cast Modal Kanji Fit"]
    end
    subgraph Phase 2: Responsive & Usability Polish
        P2A["UI-DEF-02: Compact Chip Wrap"]
        P2B["UI-DEF-03: Vibe Sheet Keyboard Insets"]
        P2C["UI-DEF-06: Tier Studio Drag Ghost Margin"]
        P2D["UI-DEF-09: Comparison Header Min-Width"]
        P2E["UI-DEF-13: Search History Swipe Dismiss"]
        P2F["UI-DEF-14: OLED Border Contrast Boost"]
    end
    subgraph Phase 3: Micro-Interactions & Experience
        P3A["UI-DEF-11: Receipt Haptic Feedback"]
        P3B["UI-DEF-12: Theme Cross-Fade Transition"]
        P3C["UI-DEF-15: Webhook JSON Syntax Highlighting"]
    end
    Phase 1 --> Phase 2 --> Phase 3
```

---

## 2. Phase 1: High-Impact Ergonomic & Accessibility Quick Wins (Sprint 1)

Focuses on immediate visual polish, contrast improvements, keyboard accessibility, and screen reader labels.

### Item 1.1: Desktop Horizontal Arrow Traversal on Podium Year Selector (`UI-DEF-01`)
* **Target File**: `frontend/lib/features/discover/widgets/top_three_podium.dart`
* **Issue**: On desktop, users can click year pills, but pressing Left/Right keyboard arrows does not cycle between years when focused.
* **Solution**: Wrap year pill row in a `FocusTraversalGroup` and `Shortcuts` listener mapping `LogicalKeyboardKey.arrowLeft` / `arrowRight` to decrement / increment selected year.
* **Verification**: Run `flutter test` and verify keyboard arrow navigation cycles years seamlessly on desktop window.

### Item 1.2: Light Theme Unselected Tab Pill Contrast Ratio (`UI-DEF-04`)
* **Target File**: `frontend/lib/features/watchlist/screens/watchlist_screen.dart`
* **Issue**: Unselected tab counts in light mode use `0x8064748B` yielding a contrast ratio of 3.8:1 against light surface.
* **Solution**: Adjust unselected count pill foreground to `colorScheme.onSurfaceVariant.withValues(alpha: 0.85)` ensuring &ge; 4.6:1 contrast.
* **Verification**: Verify WCAG 2.2 AA contrast compliance test.

### Item 1.3: Monospace Font in Post Editor Markdown Preview (`UI-DEF-05`)
* **Target File**: `frontend/lib/features/community/screens/post_editor_screen.dart`
* **Issue**: Fenced code blocks in the editor preview fall back to system sans-serif instead of JetBrains Mono.
* **Solution**: Configure `MarkdownStyleSheet.fromTheme(theme).copyWith(code: GoogleFonts.jetBrainsMono(fontSize: 13, backgroundColor: theme.colorScheme.surfaceContainerHighest))` on the preview renderer.
* **Verification**: Create a post with ```dart snippet and confirm crisp monospace rendering.

### Item 1.4: Airing Schedule Day Pill Horizontal Scroll Fade Gradient (`UI-DEF-07`)
* **Target File**: `frontend/lib/features/schedule/screens/airing_schedule_screen.dart`
* **Issue**: On wide desktop viewports, weekday pill list has a sharp cutoff at screen edge without visual scroll affordance.
* **Solution**: Apply `ShaderMask` with horizontal linear gradient (alpha 0.0 at edge to 1.0 at 16dp) on desktop scroll containers.
* **Verification**: Inspect schedule screen at 1280x800 resolution; confirm smooth scroll fade.

### Item 1.5: Character Role Avatars Screen Reader Labels (`UI-DEF-08`)
* **Target File**: `frontend/lib/features/anime_detail/screens/voice_actor_detail_screen.dart`
* **Issue**: Character avatar thumbnails lack descriptive semantic accessibility tags.
* **Solution**: Wrap avatar widgets in `Semantics(label: 'Character: ${role.characterName}, from ${role.animeTitle}', image: true)`.
* **Verification**: Enable screen reader emulator and verify audible announcement.

### Item 1.6: Japanese Kanji Subtitle Text Clipping in Cast Modal (`UI-DEF-10`)
* **Target File**: `frontend/lib/shared/widgets/cast_details_modal.dart`
* **Issue**: Extremely long Japanese character names (e.g., &gt; 16 characters) slightly truncate on compact devices.
* **Solution**: Set `maxLines: 2` with `TextOverflow.ellipsis` and `softWrap: true` on Japanese subtitle text spans.
* **Verification**: Test on 320dp width simulator with long character names.

---

## 3. Phase 2: Responsive Adaptations & Usability Polish (Sprint 2)

Focuses on compact viewport layout stability, keyboard insets, and gesture ergonomics.

### Item 2.1: Compact Viewport Genre Filter Chip Layout (`UI-DEF-02`)
* **Target File**: `frontend/lib/features/discover/screens/discover_screen.dart`
* **Issue**: On viewports `< 360dp`, multi-tag filter chip rows can wrap to multiple lines, pushing catalog content down.
* **Solution**: Ensure filter chip tray uses a horizontal `SingleChildScrollView` with `physics: BouncingScrollPhysics()` rather than multi-line `Wrap`.
* **Verification**: Verify discover screen on 320x640 resolution simulator.

### Item 2.2: Virtual Keyboard Insets in Conversational Vibe Sheet (`UI-DEF-03`)
* **Target File**: `frontend/lib/features/discover/widgets/conversational_vibe_sheet.dart`
* **Issue**: When software keyboard opens on small phone screens, example prompt chips squeeze against the input field.
* **Solution**: Wrap prompt chips in an animated cross-fade that smoothly collapses chips when `MediaQuery.of(context).viewInsets.bottom > 100`.
* **Verification**: Open vibe sheet, tap text field, and verify input remains comfortably centered with zero layout jitter.

### Item 2.3: Tier List Drag Ghost Boundary Margin (`UI-DEF-06`)
* **Target File**: `frontend/lib/features/community/screens/tier_list_studio_screen.dart`
* **Issue**: When dragging anime cards near the left or right edges of tier rows, the elevated card shadow clips at the boundary.
* **Solution**: Add `clipBehavior: Clip.none` on tier shelf row containers and provide 8dp boundary margin on `feedback` widget.
* **Verification**: Drag cards across all rows and confirm smooth shadow rendering.

### Item 2.4: Anime Comparison Screen Header Minimum Width (`UI-DEF-09`)
* **Target File**: `frontend/lib/features/anime_detail/screens/compare_screen.dart`
* **Issue**: On viewports `< 360dp`, dual anime titles squeeze into very narrow columns.
* **Solution**: Enforce `BoxConstraints(minWidth: 150)` per column and wrap comparison table in a horizontal scroll container on mobile.
* **Verification**: Compare two titles on 320dp viewport.

### Item 2.5: Recent Search History Swipe-to-Dismiss (`UI-DEF-13`)
* **Target File**: `frontend/lib/features/search/screens/search_screen.dart`
* **Issue**: Users must tap a small 'x' button to remove past search queries on mobile.
* **Solution**: Wrap recent query items in `Dismissible(key: ValueKey(query), direction: DismissDirection.endToStart)` with haptic feedback.
* **Verification**: Swipe query to delete on mobile touch device.

### Item 2.6: OLED Mode Border Separation Contrast Boost (`UI-DEF-14`)
* **Target File**: `frontend/lib/core/theme/app_theme.dart`
* **Issue**: In OLED mode, card borders using 6% white opacity can be subtle under direct outdoor sunlight.
* **Solution**: Increase OLED outline variant opacity from `0.06` to `0.10` on pure black `0xFF000000` surfaces.
* **Verification**: Inspect OLED theme in high ambient brightness.

---

## 4. Phase 3: Micro-Interactions, Feedback & Rich Tooling (Sprint 3)

Focuses on tactile feedback, smooth transitions, and advanced administrative developer experience.

### Item 3.1: Haptic Feedback on Journey Receipt Actions (`UI-DEF-11`)
* **Target File**: `frontend/lib/shared/widgets/anime_journey_receipt_modal.dart`
* **Issue**: Tapping the "Save Receipt" and "Share" buttons lacks tactile feedback on mobile devices.
* **Solution**: Add `HapticFeedback.lightImpact()` on tap execution before file generation.
* **Verification**: Tap action on Android / iOS test device.

### Item 3.2: Theme Studio Smooth Cross-Fade Transition (`UI-DEF-12`)
* **Target File**: `frontend/lib/features/profile/screens/profile_screen.dart`
* **Issue**: Switching between Dark and Light mode causes an instant redraw without transition interpolation.
* **Solution**: Wrap theme card in `AnimatedTheme(data: theme, duration: const Duration(milliseconds: 250))` for smooth background interpolation.
* **Verification**: Toggle theme preset in profile screen; confirm smooth 250ms blend.

### Item 3.3: Webhook Broadcaster JSON Syntax Highlighting (`UI-DEF-15`)
* **Target File**: `frontend/lib/features/admin/widgets/social_webhook_broadcaster_dialog.dart`
* **Issue**: Payload textarea is plain text, making it harder to spot malformed JSON syntax.
* **Solution**: Add custom `TextEditingController` that styles `{`, `}`, `"keys"`, and numbers with theme syntax colors.
* **Verification**: Type JSON in webhook dialog and verify colored token highlighting.

---

## 5. Governance & Verification Standards

To guarantee compliance with core project rules, all future UI enhancements must adhere to:
1. **Zero Raw Emojis**: Always use custom minimalist SVG icons.
2. **Strict Zero-Star Prohibition**: Use numerical score pills (`8.7`), bookmarks, ribbons, or geometric badges. Never render star shapes.
3. **Mandatory Dynamic In-App Notifications**: Dispatched via `InAppNotification.success()`, `InAppNotification.error()`, `InAppNotification.warning()`, or `InAppNotification.info()` directly on the root overlay.
4. **4dp Layout Multiples**: Every padding, margin, and gap must align to `AppSpacing` tokens.
5. **Pre-Add `.gitignore` Audit**: Ensure temporary files or build artifacts are excluded before staging.
