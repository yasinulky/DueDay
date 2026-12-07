import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:due_day/main.dart';

void main() {
  testWidgets('DueDayApp renders without crashing', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: DueDayApp(),
      ),
    );

    // Uygulama başarıyla render ediliyor mu kontrol et
    expect(find.text('Abonelikler'), findsOneWidget);
  });
}
