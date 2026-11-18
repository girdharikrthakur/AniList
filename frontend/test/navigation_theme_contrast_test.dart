import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anitrack/core/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Navigation Theme High-Contrast Verification', () {
    test('Dark theme navigation bar & rail have explicit high-contrast colors', () {
      final theme = AppTheme.darkTheme();
      final navBar = theme.navigationBarTheme;
      final navRail = theme.navigationRailTheme;

      expect(navBar.indicatorColor, isNotNull);
      expect(navBar.iconTheme, isNotNull);
      expect(navBar.labelTextStyle, isNotNull);

      final selectedIcon = navBar.iconTheme!.resolve({WidgetState.selected});
      final unselectedIcon = navBar.iconTheme!.resolve({});

      expect(selectedIcon?.color, equals(theme.colorScheme.primary));
      expect(unselectedIcon?.color, equals(const Color(0xFF94A3B8)));

      final selectedLabel = navBar.labelTextStyle!.resolve({WidgetState.selected});
      final unselectedLabel = navBar.labelTextStyle!.resolve({});

      expect(selectedLabel?.color, equals(const Color(0xFFF8FAFC)));
      expect(unselectedLabel?.color, equals(const Color(0xFF94A3B8)));

      // NavigationRail verification
      expect(navRail.selectedIconTheme?.color, equals(theme.colorScheme.primary));
      expect(navRail.unselectedIconTheme?.color, equals(const Color(0xFF94A3B8)));
      expect(navRail.selectedLabelTextStyle?.color, equals(const Color(0xFFF8FAFC)));
      expect(navRail.unselectedLabelTextStyle?.color, equals(const Color(0xFF94A3B8)));
    });

    test('Light theme navigation bar & rail have explicit high-contrast colors', () {
      final theme = AppTheme.lightTheme();
      final navBar = theme.navigationBarTheme;
      final navRail = theme.navigationRailTheme;

      expect(navBar.indicatorColor, isNotNull);
      expect(navBar.iconTheme, isNotNull);
      expect(navBar.labelTextStyle, isNotNull);

      final selectedIcon = navBar.iconTheme!.resolve({WidgetState.selected});
      final unselectedIcon = navBar.iconTheme!.resolve({});

      expect(selectedIcon?.color, equals(theme.colorScheme.primary));
      expect(unselectedIcon?.color, equals(const Color(0xFF64748B)));

      final selectedLabel = navBar.labelTextStyle!.resolve({WidgetState.selected});
      final unselectedLabel = navBar.labelTextStyle!.resolve({});

      expect(selectedLabel?.color, equals(theme.colorScheme.primary));
      expect(unselectedLabel?.color, equals(const Color(0xFF64748B)));

      // NavigationRail verification
      expect(navRail.selectedIconTheme?.color, equals(theme.colorScheme.primary));
      expect(navRail.unselectedIconTheme?.color, equals(const Color(0xFF64748B)));
      expect(navRail.selectedLabelTextStyle?.color, equals(theme.colorScheme.primary));
      expect(navRail.unselectedLabelTextStyle?.color, equals(const Color(0xFF64748B)));
    });
  });
}
