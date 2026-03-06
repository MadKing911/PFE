import 'package:flutter_test/flutter_test.dart';
import 'package:anomaly_filter/main.dart';

void main() {
  testWidgets('App renders home screen', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());

    expect(find.text('Anomaly Filter'), findsOneWidget);
    expect(find.text('Upload and analyze measurement files'), findsOneWidget);
    expect(find.text('Reference Files'), findsOneWidget);
    expect(find.text('Analyze Files'), findsOneWidget);
  });
}
