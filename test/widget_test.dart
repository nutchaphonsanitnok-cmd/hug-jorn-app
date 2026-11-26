import 'package:flutter_test/flutter_test.dart';
import 'package:stray_animal_app/main.dart';

void main() {
  testWidgets('App smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const StrayApp());
    expect(find.byType(StrayApp), findsOneWidget);
  });
}
