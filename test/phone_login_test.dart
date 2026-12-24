import 'dart:async';

import 'package:fleet1_app/core/auth/number_proof.dart';
import 'package:fleet1_app/core/auth/phone_login.dart';
import 'package:fleet1_app/core/theme/app_theme.dart';
import 'package:fleet1_app/design/design.dart';
import 'package:fleet1_app/features/auth/login_number.dart';
import 'package:fleet1_app/features/auth/phone_code_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeProof implements NumberProof {
  final sent = <String>[];
  void Function(String code)? onRead;
  bool forgotten = false;

  @override
  Future<void> send(String phone, void Function(String code) onRead) async {
    sent.add(phone);
    this.onRead = onRead;
  }

  @override
  Future<String> check(String code) async =>
      code == '123456' ? 'proof' : throw LoginProblem.wrongCode;

  @override
  Future<void> forget() async => forgotten = true;
}

void main() {
  late FakeProof proof;
  late List<Map<String, String>> asked;
  late bool known;
  late bool online;
  late PhoneLogin login;

  setUp(() {
    proof = FakeProof();
    asked = [];
    known = online = true;
    login = PhoneLogin((body) async {
      asked.add(body);
      if (!online) throw TimeoutException(null);
      return body['action'] == 'start' ? {'send': known} : {'token_hash': 'h'};
    }, proof);
  });

  test('a known number gets an SMS, and the code opens the login', () async {
    await login.send('9876543210');
    expect(proof.sent, ['+919876543210']);
    await expectLater(login.open('000000'), throwsA(LoginProblem.wrongCode));
    expect(await login.open('123456'), 'h');
    expect(asked.last, {'action': 'finish', 'proof': 'proof'});
    await login.done();
    expect(proof.forgotten, isTrue);
  });

  test('an unknown number costs no SMS and looks like a wrong code', () async {
    known = false;
    await login.send('9876543210');
    expect(proof.sent, isEmpty);
    await expectLater(login.open('123456'), throwsA(LoginProblem.wrongCode));
    expect(asked, hasLength(1));
  });

  test('a lost connection at the last step can be tried again', () async {
    await login.send('9876543210');
    online = false;
    await expectLater(login.open('123456'), throwsA(isA<TimeoutException>()));
    online = true;
    expect(await login.open('123456'), 'h');
  });

  test('a pasted number keeps its ten digits', () {
    String typed(String text) => IndianNumber()
        .formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: text))
        .text;
    expect(typed('+91 98765 43210'), '9876543210');
    expect(typed('098765-43210'), '9876543210');
    expect(typed('9198765432'), '9198765432', reason: 'starts with 91 itself');
    expect(typed('98765432109'), '9876543210');
  });

  testWidgets('the phone reads the SMS and goes on by itself', (tester) async {
    await login.send('9876543210');
    final codes = <String>[];
    String? answer = 'That code is not correct.';
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: PhoneCodeScreen(
          number: '9876543210',
          read: login.read,
          onResend: () async => null,
          onCode: (code) async {
            codes.add(code);
            return answer;
          },
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(codes, isEmpty);
    expect(find.textContaining('+91 98765 43210'), findsOneWidget);
    proof.onRead!('654321');
    await tester.pump(const Duration(seconds: 1));
    expect(codes, ['654321']);
    expect(find.text('That code is not correct.'), findsOneWidget);
    answer = null;
    await tester.enterText(
      find.descendant(
        of: find.byType(CodeEntry),
        matching: find.byType(TextField),
      ),
      '123456',
    );
    await tester.pump(const Duration(seconds: 1));
    expect(codes, ['654321', '123456']);
    await tester.pumpWidget(const SizedBox());
  });
}
