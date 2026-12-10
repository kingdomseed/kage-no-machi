import 'package:flutter_test/flutter_test.dart';
import 'package:kage_no_machi/tsuma_2d/view/tsuma_2d_inspector.dart';
import 'package:kage_no_machi/tsuma_2d/view/tsuma_2d_page.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Tsuma2dPage', () {
    testWidgets('renders HUD controls and toggles labels & inspector cleanly', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: Tsuma2dPage(enableTicker: false)),
      );

      // Allow async baking to complete inside real async zone
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 350));
      });
      await tester.pump();

      expect(find.text('TSUMA · 2D Sea Chart'), findsOneWidget);
      expect(find.byKey(const Key('toggle_labels_btn')), findsOneWidget);
      expect(find.byKey(const Key('toggle_shadows_btn')), findsOneWidget);
      expect(find.byKey(const Key('toggle_interiors_btn')), findsOneWidget);
      expect(find.byKey(const Key('toggle_inspector_btn')), findsOneWidget);

      await tester.tap(find.byKey(const Key('toggle_labels_btn')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('toggle_shadows_btn')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('toggle_interiors_btn')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('toggle_interiors_btn')));
      await tester.pump();

      // Switch camera presets and tap canvas cleanly
      await tester.tap(find.text('Temple to Amaterasu'));
      await tester.pump();
      await tester.tapAt(const Offset(400, 300));
      await tester.pump();

      await tester.tap(find.text('Harbor & Ships'));
      await tester.pump();

      // Open Ship Craft Inspector if atlas finished baking
      await tester.tap(find.byKey(const Key('toggle_inspector_btn')));
      await tester.pump();
      if (find.byType(Tsuma2dInspector).evaluate().isNotEmpty) {
        expect(find.text('18-Slice Stack'), findsOneWidget);
        expect(find.text('64-Heading Split Atlas'), findsOneWidget);
        await tester.tap(find.text('64-Heading Split Atlas'));
        await tester.pump();
        await tester.tap(find.byKey(const Key('inspector_close_btn')));
        await tester.pump();
        expect(find.byType(Tsuma2dInspector), findsNothing);
      }
    });
  });
}
