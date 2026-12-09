import 'package:flutter_test/flutter_test.dart';
import 'package:kage_no_machi/app/app.dart';
import 'package:kage_no_machi/shukuba/view/shukuba_page.dart';
import 'package:kage_no_machi/tsuma_2d/view/tsuma_2d_page.dart';

void main() {
  group('App', () {
    testWidgets('renders Tsuma2dPage by default', (tester) async {
      await tester.pumpWidget(const App());
      expect(find.byType(Tsuma2dPage), findsOneWidget);
    });

    testWidgets('renders ShukubaPage when useTsuma2d is false', (tester) async {
      await tester.pumpWidget(const App(useTsuma2d: false));
      expect(find.byType(ShukubaPage), findsOneWidget);
    });
  });
}
