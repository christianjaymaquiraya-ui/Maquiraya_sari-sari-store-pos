import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:sari_sari_store/main.dart';

void main() {
  testWidgets('App boots and renders navigation rail', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: SariSariApp()));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('POS'), findsOneWidget);
    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Inventory'), findsOneWidget);
    expect(find.text('Expenses'), findsOneWidget);
  });
}

