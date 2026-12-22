import 'package:flutter_test/flutter_test.dart';

import 'package:fleet1_app/core/services/query_utils.dart';

void main() {
  Future<List<int>> Function(int, int) source(List<int> all, List<int> starts) =>
      (from, to) async {
        starts.add(from);
        return all.skip(from).take(to - from + 1).toList();
      };

  test('fetchAllRows returns every row past the 1,000 row limit', () async {
    final all = List.generate(2345, (i) => i);
    final starts = <int>[];
    expect(await fetchAllRows(source(all, starts)), all);
    expect(starts, [0, 500, 1000, 1500, 2000]);
  });

  test('fetchAllRows stops on an exact multiple and on an empty table',
      () async {
    final starts = <int>[];
    final all = List.generate(1000, (i) => i);
    expect((await fetchAllRows(source(all, starts))).length, 1000);
    expect(starts, [0, 500, 1000]);
    expect(await fetchAllRows(source([], <int>[])), isEmpty);
  });

  test('containsPattern keeps wildcards literal', () {
    expect(containsPattern('a_b%'), r'%a\_b\%%');
  });

  test('phonePattern ignores formatting and country code', () {
    expect(phonePattern('+91 98765-43210'), '%9%8%7%6%5%4%3%2%1%0%');
    expect(phonePattern('name only'), isNull);
  });

  test('anyColumnContains cannot be broken by punctuation', () {
    expect(
      anyColumnContains(['pickup_city', 'receiver_city'], 'a,b)'),
      'pickup_city.ilike."%a_b_%",receiver_city.ilike."%a_b_%"',
    );
  });
}
