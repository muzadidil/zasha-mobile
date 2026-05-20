import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:zasha_mobile/app.dart';

void main() {
  testWidgets('App boots and shows splash brand text', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: ZashaApp()));
    await tester.pump();

    expect(find.text('Zasha'), findsOneWidget);

    // Drain pending timers (splash auto-nav) so test exits cleanly.
    await tester.pump(const Duration(seconds: 3));
  });
}
