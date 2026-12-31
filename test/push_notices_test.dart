import 'dart:async';

import 'package:fleet1_app/core/push/phone_messages.dart';
import 'package:fleet1_app/core/push/push_notices.dart';
import 'package:flutter_test/flutter_test.dart';

class FakePhone implements PhoneMessages {
  String? address = 'phone-1';
  PhoneNews? first;
  int dropped = 0;
  final renewed = StreamController<String>.broadcast(sync: true);
  final came = StreamController<PhoneNews>.broadcast(sync: true);
  final tapped = StreamController<PhoneNews>.broadcast(sync: true);

  @override
  Future<void> ready() async {}
  bool allows = true, saysYes = false;
  int asked = 0;
  @override
  Future<bool> allowed() async => allows;
  @override
  Future<void> ask() async {
    asked++;
    allows = saysYes;
  }

  @override
  Future<String?> token() async => address;
  @override
  Stream<String> get newTokens => renewed.stream;
  @override
  Future<void> dropToken() async => dropped++;
  @override
  Stream<PhoneNews> get arrived => came.stream;
  @override
  Stream<PhoneNews> get opened => tapped.stream;
  @override
  Future<PhoneNews?> openedWith() async {
    final was = first;
    first = null;
    return was;
  }
}

void main() {
  const news = (title: 'New trip', body: 'A to B', route: '/shipment/1');
  late FakePhone phone;
  late List<String> log;
  late bool offline;
  late PushNotices push;

  setUp(() {
    phone = FakePhone();
    log = [];
    offline = false;
    Future<void> tell(String what) async =>
        offline ? throw TimeoutException(null) : log.add(what);
    push = PushNotices(
      phone,
      save: (t) => tell('save $t'),
      forget: (t) => tell('forget $t'),
      open: (n) => log.add('open ${n.route}'),
      arrived: (n) => log.add('arrived ${n.title}'),
    );
  });

  test('signing in saves the phone once, signing out forgets it', () async {
    await push.start();
    await push.start();
    phone.renewed.add('phone-2');
    await pumpEventQueue();
    await push.stop();
    expect(log, ['save phone-1', 'save phone-2', 'forget phone-2']);
    phone.came.add(news);
    phone.tapped.add(news);
    phone.renewed.add('phone-3');
    await pumpEventQueue();
    expect(log, hasLength(3), reason: 'nobody is signed in');
    await push.start();
    phone.came.add(news);
    expect(log.skip(3), ['save phone-1', 'arrived New trip']);
  });

  test('a tap opens its page, also when it started the app', () async {
    phone.first = news;
    await push.start();
    expect(log.first, 'open /shipment/1');
    phone.tapped.add(news);
    expect(log.last, 'open /shipment/1');
  });

  test('offline: saved the next time; signing out drops the address', () async {
    offline = true;
    await push.start();
    expect(log, isEmpty);
    offline = false;
    await push.start();
    expect(log, ['save phone-1']);
    offline = true;
    await push.stop();
    expect(phone.dropped, 1);
  });

  test('the person said no, or there are no notifications', () async {
    phone.allows = false;
    await push.start();
    await push.start(); // back in the app
    expect(phone.asked, 1);
    expect(push.off.value, isTrue);
    expect(log, isEmpty);
    phone.allows = true; // turned on in the settings
    await push.start();
    expect(push.off.value, isFalse);
    expect(log, ['save phone-1']);
    phone.allows = false; // and off again later
    await push.start();
    expect(push.off.value, isTrue);
    await push.stop();
    expect(push.off.value, isFalse);
    final none = PushNotices(
      null,
      save: (_) => fail('no'),
      forget: (_) => fail('no'),
      open: (_) {},
      arrived: (_) {},
    );
    await none.start();
    await none.stop();
  });
}
