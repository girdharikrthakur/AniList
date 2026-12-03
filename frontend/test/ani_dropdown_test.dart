import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/shared/design_system/ani_dropdown.dart';

void main() {
  group('AniDropdown & AniDropdownFormField', () {
    testWidgets('opens anchored overlay menu without opening a modal Dialog',
        (tester) async {
      String selected = 'alpha';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return Center(
                  child: AniDropdown<String>(
                    value: selected,
                    width: 220,
                    items: const [
                      AniDropdownItem(
                        value: 'alpha',
                        label: 'Alpha Option',
                        sublabel: 'First choice',
                        icon: Symbols.layers,
                      ),
                      AniDropdownItem(
                        value: 'beta',
                        label: 'Beta Option',
                        sublabel: 'Second choice',
                        icon: Symbols.palette,
                      ),
                    ],
                    onChanged: (v) => setState(() => selected = v),
                  ),
                );
              },
            ),
          ),
        ),
      );

      expect(find.byType(Dialog), findsNothing);
      await tester.tap(find.text('Alpha Option'));
      await tester.pumpAndSettle();

      // Inline OverlayPortal renders menu without spawning a Material Dialog.
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Beta Option'), findsOneWidget);
      expect(find.text('Second choice'), findsOneWidget);

      await tester.tap(find.text('Beta Option'));
      await tester.pumpAndSettle();

      expect(selected, equals('beta'));
      expect(find.text('Alpha Option'), findsNothing);
    });

    testWidgets('supports search filtering and Escape dismissal',
        (tester) async {
      String selected = 'en';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: AniDropdown<String>(
                value: selected,
                searchable: true,
                menuMinWidth: 240,
                items: const [
                  AniDropdownItem(value: 'en', label: 'English', sublabel: 'US / UK'),
                  AniDropdownItem(value: 'ja', label: 'Japanese', sublabel: 'Nihongo'),
                  AniDropdownItem(value: 'fr', label: 'French', sublabel: 'Francais'),
                ],
                onChanged: (v) => selected = v,
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'nihon');
      await tester.pumpAndSettle();

      expect(find.text('Japanese'), findsOneWidget);
      expect(find.text('French'), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(find.text('Japanese'), findsNothing);
    });

    testWidgets('AniDropdownFormField validates null selection and saves value',
        (tester) async {
      final formKey = GlobalKey<FormState>();
      String? picked;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: formKey,
                child: AniDropdownFormField<String>(
                  value: picked,
                  label: 'Format',
                  hint: 'Pick format',
                  items: const [
                    AniDropdownItem(value: 'TV', label: 'TV'),
                    AniDropdownItem(value: 'MOVIE', label: 'Movie'),
                  ],
                  validator: (val) => val == null ? 'Required field' : null,
                  onChanged: (v) => picked = v,
                ),
              ),
            ),
          ),
        ),
      );

      expect(formKey.currentState!.validate(), isFalse);
      await tester.pumpAndSettle();
      expect(find.text('Required field'), findsOneWidget);

      await tester.tap(find.text('Pick format'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Movie'));
      await tester.pumpAndSettle();

      expect(picked, equals('MOVIE'));
      expect(formKey.currentState!.validate(), isTrue);
    });
  });
}
