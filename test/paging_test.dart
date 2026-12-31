import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/shared/paging/paged_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 0, 1, 2 … handed out twenty at a time, as the server does.
Future<PageOf<int>> Function(PageCursor?) numbers(
  int count, {
  List<int>? asked,
  bool Function(int from)? fails,
}) => (after) async {
  final from = after == null ? 0 : int.parse(after.id) + 1;
  asked?.add(from);
  if (fails?.call(from) ?? false) throw StateError('no signal');
  final to = from + 20 < count ? from + 20 : count;
  return PageOf([
    for (var i = from; i < to; i++) i,
  ], to < count ? PageCursor(DateTime(2026), '${to - 1}') : null);
};

void main() {
  test('three at a time, and the next page of the server in time', () async {
    final asked = <int>[];
    final c = PagedController(numbers(45, asked: asked), size: 3);
    await c.refresh();
    expect(c.rows, [0, 1, 2]);
    expect(c.text(), '1–3 of 20+');
    expect(c.text(45), '1–3 of 45');
    expect(c.canGoBack, isFalse);
    for (var i = 0; i < 4; i++) {
      await c.next();
    }
    expect(asked, [0]);
    await c.next();
    expect(c.rows, [15, 16, 17]);
    expect(asked, [0, 20], reason: 'asked before somebody waits for it');
    while (c.canGoOn) {
      await c.next();
    }
    expect(c.rows, [42, 43, 44]);
    expect(c.text(), '43–45 of 45');
    c.back();
    expect(c.rows, [39, 40, 41]);
  });

  test('a refresh stays on the page, a new search starts again', () async {
    final c = PagedController(numbers(45), size: 3);
    await c.refresh();
    for (var i = 0; i < 9; i++) {
      await c.next();
    }
    expect(c.rows, [27, 28, 29]);
    await c.refresh();
    expect(c.rows, [27, 28, 29]);
    await c.refresh(clear: true);
    expect(c.rows, [0, 1, 2]);
  });

  test('no signal: told only when the rows are needed, then again', () async {
    var down = true;
    final c = PagedController(
      numbers(45, fails: (from) => from > 0 && down),
      size: 10,
    );
    await c.refresh();
    await c.next();
    expect(c.rows.first, 10);
    expect(c.error, isNull, reason: 'nobody asked for the next rows yet');
    await c.next();
    expect(c.rows.first, 10);
    expect(c.error, isNotNull);
    down = false;
    await c.retry();
    expect(c.rows.first, 20);
    expect(c.error, isNull);
  });

  test('no signal in the middle of a page: not half a page', () async {
    var down = true;
    final c = PagedController(
      numbers(45, fails: (from) => from > 0 && down),
      size: 3,
    );
    await c.refresh();
    for (var i = 0; i < 6; i++) {
      await c.next();
    }
    expect(c.rows, [15, 16, 17]);
    expect(c.error, isNotNull);
    down = false;
    await c.retry();
    expect(c.rows, [18, 19, 20]);
  });

  testWidgets('a list gets its buttons as soon as it is too long', (t) async {
    Future<void> show(int count, [Object? of]) => t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Pages(
            items: [for (var i = 0; i < count; i++) i],
            of: of,
            builder: (rows) => Text(rows.join(' ')),
          ),
        ),
      ),
    );
    await show(5);
    expect(find.text('See next'), findsNothing);
    await show(7);
    await t.tap(find.text('See next'));
    await t.pump();
    expect(find.text('5 6'), findsOneWidget);
    expect(find.text('6–7 of 7'), findsOneWidget);
    await show(7, 'another search');
    expect(find.text('0 1 2 3 4'), findsOneWidget);
  });
}
