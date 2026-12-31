import 'package:fleet1_app/design/design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('an amount stays on one line on a phone', (t) async {
    t.view
      ..physicalSize = const Size(360, 800)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    const value = '₹20,00,000';
    for (final items in [
      const [('Goods', 'Electric'), ('Units', '56'), ('Weight', '29,292 kg')],
      const [
        ('Goods', 'Electric'),
        ('Units', '56'),
        ('Weight', '29,292 kg'),
        ('Goods value', value),
      ],
      const [
        ('Goods', 'Electric'),
        ('Units', '56'),
        ('Weight', '29,292 kg'),
        ('Goods value', value),
        ('E-way bill', '123456789012'),
      ],
    ]) {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(18),
              child: F1Specs(items),
            ),
          ),
        ),
      );
      final line = t.getSize(find.text('56')).height;
      for (final (_, text) in items) {
        expect(t.getSize(find.text(text)).height, line, reason: text);
      }
    }
  });
}
