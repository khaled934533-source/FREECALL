import 'package:flutter_test/flutter_test.dart';
import 'package:freecall/main.dart';

void main() {
  testWidgets('FREECALL home screen renders', (tester) async {
    await tester.pumpWidget(const FreeCallApp());
    expect(find.text('FREECALL'), findsOneWidget);
    expect(find.text('مكالمات صوتية مباشرة'), findsOneWidget);
    expect(find.text('إنشاء مكالمة'), findsOneWidget);
  });
}
