import 'package:fleet1_app/core/repositories/industry_repository.dart';
import 'package:fleet1_app/shared/widgets/fresh_when_seen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Probe extends StatefulWidget {
  final void Function(String) log;
  const _Probe(this.log);
  @override
  State<_Probe> createState() => _ProbeState();
}

class _ProbeState extends State<_Probe> with FreshWhenSeen {
  @override
  void refresh() => widget.log('refresh');
  @override
  void onSeenChanged() => widget.log(seen ? 'seen' : 'hidden');
  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  testWidgets('a hidden tab, a covered page and a background app ask nothing', (
    t,
  ) async {
    final log = <String>[];
    final navigator = GlobalKey<NavigatorState>();
    Widget app(bool tabOpen) => MaterialApp(
      navigatorKey: navigator,
      home: TickerMode(enabled: tabOpen, child: _Probe(log.add)),
    );
    List<String> take() {
      final copy = [...log];
      log.clear();
      return copy;
    }

    await t.pumpWidget(app(true));
    expect(take(), ['seen']);
    industryDataChanged.value++;
    expect(take(), ['refresh']);

    await t.pumpWidget(app(false));
    for (var i = 0; i < 5; i++) {
      industryDataChanged.value++;
    }
    expect(take(), ['hidden']);
    await t.pumpWidget(app(true));
    expect(take(), ['seen', 'refresh'], reason: 'once for five changes');

    navigator.currentState!.push<void>(
      MaterialPageRoute(builder: (_) => const Scaffold()),
    );
    await t.pumpAndSettle();
    industryDataChanged.value++;
    expect(take(), ['hidden']);
    navigator.currentState!.pop();
    await t.pumpAndSettle();
    expect(take(), ['seen', 'refresh']);

    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
      await t.pump();
    }
    expect(take(), ['hidden', 'seen', 'refresh']);
  });
}
