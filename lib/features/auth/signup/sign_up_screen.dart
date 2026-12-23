import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../design/design.dart';
import '../../../shared/constants/cities.dart';
import '../../../shared/constants/truck_catalogue.dart';
import '../../../shared/widgets/industry_widgets.dart' show goBack;
import '../../../shared/widgets/support_email.dart';
import '../widgets/auth_fields.dart';
import '../widgets/auth_page.dart';
import 'sign_up_draft.dart';
import 'sign_up_pieces.dart';

enum _Step {
  role(''),
  you('About you'),
  phone('Phone'),
  code('Verify phone'),
  password('Password'),
  address('Pickup address'),
  loads('Load type'),
  routes('Routes'),
  trucks('Trucks'),
  end('');

  const _Step(this.title);
  final String title;
}

const _truckIds = [
  'tata_ace_7ft',
  'bolero_8ft',
  'open_10ft',
  'open_14ft',
  'open_17ft',
  'open_20ft',
  'container_14ft',
  'container_20ft',
  'container_32ft',
  'trailer_20ft',
  'trailer_32ft',
];

/// Creating an account, for both roles. Only the pages: what is typed stays
/// on the phone in [SignUpDraft], and no account is made.
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});
  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _draft = SignUpDraft.current;
  late final _name = TextEditingController(text: _draft.name);
  late final _company = TextEditingController(text: _draft.company);
  late final _phone = TextEditingController(text: _draft.phone);
  late final _email = TextEditingController(text: _draft.email);
  late final _street = TextEditingController(text: _draft.street);
  late final _city = TextEditingController(text: _draft.city);
  late final _state = TextEditingController(text: _draft.state);
  late final _pin = TextEditingController(text: _draft.pin);
  late final _base = TextEditingController(text: _draft.baseCity);
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _again = TextEditingController();

  _Step _step = _Step.role;
  String? _error;
  int _tries = 0;

  @override
  void dispose() {
    for (final c in [
      _name, _company, _phone, _email, _street, _city, _state, _pin, _base, //
      _code, _password, _again,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _carries => _draft.role == SignUpRole.transporter;

  /// The steps on the road. The code belongs to the phone step.
  List<_Step> get _path => [
    _Step.you,
    _Step.phone,
    _Step.password,
    if (_carries) ...[
      _Step.loads,
      _Step.routes,
      _Step.trucks,
    ] else
      _Step.address,
  ];

  int get _at => _path.indexOf(_step == _Step.code ? _Step.phone : _step);

  void _fail(String error) => setState(() {
    _error = error;
    _tries++;
  });

  /// Notes a change in the draft and takes the old error away.
  void _note(VoidCallback change) => setState(() {
    change();
    _error = null;
  });

  void _show(_Step step) => setState(() {
    _step = step;
    _error = null;
  });

  void _signIn() => context.go('/login');

  void _back() => switch (_step) {
    _Step.role => goBack(context, '/login'),
    _Step.you => _show(_Step.role),
    _Step.code => _show(_Step.phone),
    _Step.end => _signIn(),
    _ => _show(_path[_at - 1]),
  };

  void _next() {
    final problem = _problem();
    if (problem != null) return _fail(problem);
    switch (_step) {
      case _Step.role:
        _show(_Step.you);
      case _Step.phone:
        // STATIC: needs text messages (an SMS provider) in the backend and a
        // "send phone code" function in AuthService.
        showF1Toast(context, 'Coming soon: no code was sent.');
        _code.clear();
        _show(_Step.code);
      case _Step.code:
        // STATIC: needs a "check phone code" function in AuthService.
        showF1Toast(context, 'Coming soon: the code was not checked.');
        _show(_Step.password);
      default:
        if (_step == _path.last) return _finish();
        _show(_path[_at + 1]);
    }
  }

  String? _problem() {
    final d = _draft;
    bool empty(String s) => s.trim().isEmpty;
    return switch (_step) {
      _Step.role when d.role == null => 'Pick one to continue.',
      _Step.you when empty(d.name) || empty(d.company) =>
        'Please fill both boxes.',
      _Step.phone when d.phone.length != 10 =>
        'Phone number must be 10 digits.',
      _Step.phone when !isEmail(d.email) => 'Please enter a valid email.',
      _Step.code when _code.text.length != 6 =>
        'Type all 6 digits of the code.',
      _Step.password => passwordProblem(_password.text, _again.text),
      _Step.address
          when empty(d.street) ||
              empty(d.city) ||
              empty(d.state) ||
              d.pin.length != 6 =>
        'Fill the address with a 6-digit PIN, or tap Skip for now.',
      _Step.loads when d.loads == null => 'Pick one to continue.',
      _Step.routes when d.baseCity == null => 'Choose your base city.',
      _Step.routes when d.deliveryCities.isEmpty =>
        'Pick at least one delivery city.',
      _Step.trucks when d.trucks.isEmpty => 'Pick at least one truck.',
      _ => null,
    };
  }

  void _finish() {
    // STATIC: needs a "create company and first user" function in the backend,
    // for both roles, and one in AuthService that calls it.
    showF1Toast(context, 'Coming soon: no account was created.');
    _password.clear();
    _again.clear();
    _code.clear();
    _show(_Step.end);
  }

  @override
  Widget build(BuildContext context) => switch (_step) {
    _Step.role => _role(),
    _Step.end => _end(),
    _ => _form(),
  };

  Widget _role() {
    Widget card(SignUpRole role, String title, String body) => RoleCard(
      picture: 'assets/images/auth/${role.name}.webp',
      title: title,
      body: body,
      selected: _draft.role == role,
      onTap: () => _note(() => _draft.role = role),
    );
    return AuthPage(
      title: 'Create account',
      onBack: _back,
      step: _step,
      ask: 'What do you do?',
      lead: 'This decides which screens you get.',
      tries: _tries,
      children: [
        Column(
          spacing: 10,
          children: [
            card(
              SignUpRole.manufacturer,
              'Manufacturer',
              'I send goods. Book trucks and track them.',
            ),
            card(
              SignUpRole.transporter,
              'Transporter',
              'I carry goods. Take loads and send drivers.',
            ),
          ],
        ),
        if (_error != null) AuthError(_error!),
        F1Button.go('Continue', onPressed: _next),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Have an account?',
              style: F1Text.body.copyWith(color: F1Colors.ink2),
            ),
            F1Link('Sign in', onTap: _signIn),
          ],
        ),
      ],
    );
  }

  Widget _form() {
    final skip = _step != _Step.address
        ? null
        : F1Button('Skip for now', kind: F1ButtonKind.soft, onPressed: _finish);
    // Two buttons with very large letters would leave no room for the form,
    // so then this one goes under the fields.
    final skipBelow = MediaQuery.textScalerOf(context).scale(10) > 13;
    final (ask, lead, fields) = _content();
    final go = F1Button.go(
      _step == _Step.phone
          ? 'Send OTP'
          : _step == _Step.code
          ? 'Verify'
          : _step == _path.last
          ? 'Create account'
          : 'Continue',
      onPressed: _next,
    );
    return AuthPage(
      title: 'Create account',
      subtitle: 'Step ${_at + 1} of ${_path.length} · ${_step.title}',
      header: SignUpRoad(steps: _path.length, index: _at),
      onBack: _back,
      step: _step,
      ask: ask,
      lead: lead,
      error: _error,
      tries: _tries,
      dock: F1ActionBar(
        action: skip != null && !skipBelow
            ? Row(
                spacing: 10,
                children: [
                  Flexible(flex: 2, child: skip),
                  Expanded(flex: 3, child: go),
                ],
              )
            : go,
      ),
      children: [...fields, if (skip != null && skipBelow) skip],
    );
  }

  (String ask, String lead, List<Widget> fields) _content() => switch (_step) {
    _Step.you => (
      'About you',
      'So the other side knows who they deal with.',
      [
        _fields([
          _text('Your name', 'e.g. Arjun Rao', _name, (t) => _draft.name = t),
          _text(
            'Company name',
            'e.g. Rao Electronics',
            _company,
            (t) => _draft.company = t,
          ),
        ]),
      ],
    ),
    _Step.phone => (
      'How can we reach you?',
      'Checking your phone with a code is coming soon.',
      [
        _fields([
          PhoneField(
            controller: _phone,
            onChanged: (t) => _note(() => _draft.phone = t),
          ),
          _text(
            'Email',
            'you@company.com',
            _email,
            (t) => _draft.email = t,
            keyboard: TextInputType.emailAddress,
          ),
        ]),
      ],
    ),
    _Step.code => (
      'Enter the code',
      'Coming soon: nothing was sent to +91 ${spacedPhone(_draft.phone)}. '
          'Type any 6 digits.',
      [
        CodeEntry(
          controller: _code,
          onChanged: () => _note(() {}),
          // STATIC: needs the same "send phone code" function as [_next].
          onResend: () =>
              showF1Toast(context, 'Coming soon: no code was sent.'),
          changeLabel: 'Change number',
          onChange: _back,
        ),
      ],
    ),
    _Step.password => (
      'Create a password',
      'Coming soon. Nothing you type here is saved.',
      [
        NewPasswordFields(
          password: _password,
          again: _again,
          onChanged: () => _note(() {}),
          onSubmitted: _next,
        ),
      ],
    ),
    _Step.address => (
      'Where do trucks pick up?',
      'Optional. You can add it later in Profile.',
      [
        _fields([
          _text(
            'Street or area',
            'e.g. Peenya Industrial Area',
            _street,
            (t) => _draft.street = t,
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Expanded(
                child: _text('City', 'City', _city, (t) => _draft.city = t),
              ),
              Expanded(
                child: _text('State', 'State', _state, (t) => _draft.state = t),
              ),
            ],
          ),
          _text('PIN code', '6 digits', _pin, (t) => _draft.pin = t, digits: 6),
        ]),
      ],
    ),
    _Step.loads => (
      'What loads do you carry?',
      'We send you only these.',
      [
        Column(
          spacing: 10,
          children: [
            for (final (loads, icon, title, body) in [
              (
                LoadsCarried.part,
                'M4 9h8v10H4zM12 13h8v6h-8z',
                'Part load',
                'Share truck space between shipments',
              ),
              (
                LoadsCarried.full,
                'M4 6h16v13H4zM4 11h16M12 6v13',
                'Full load',
                'A whole truck for one shipment',
              ),
              (
                LoadsCarried.both,
                'M13 3 5 14h6l-1 7 8-11h-6z',
                'Both',
                'Take part and full loads',
              ),
            ])
              LoadCard(
                icon: icon,
                title: title,
                body: body,
                selected: _draft.loads == loads,
                onTap: () => _note(() => _draft.loads = loads),
              ),
          ],
        ),
      ],
    ),
    _Step.routes => (
      'Where do you run?',
      'Your base city, then where you deliver.',
      _routes(),
    ),
    _ => (
      'Which trucks do you have?',
      'Pick all of them. Add number plates if you have them handy.',
      [
        Column(
          spacing: 10,
          children: [
            for (final id in _truckIds)
              TruckPick(
                key: ValueKey(id),
                truck: kTruckCatalogue.firstWhere((t) => t['id'] == id),
                plate: _draft.trucks[id],
                onTap: () => _note(
                  () => _draft.trucks.containsKey(id)
                      ? _draft.trucks.remove(id)
                      : _draft.trucks[id] = '',
                ),
                onPlate: (plate) => _draft.trucks[id] = plate,
              ),
          ],
        ),
      ],
    ),
  };

  List<Widget> _routes() {
    final chosen = _draft.deliveryCities;
    final all = chosen.length == kCities.length;
    return [
      F1Field(
        label: 'Base city',
        placeholder: 'Choose your city',
        controller: _base,
        readOnly: true,
        trailing: const Padding(
          padding: EdgeInsets.only(right: 12),
          child: RotatedBox(
            quarterTurns: 1,
            child: F1Icon(F1Icons.chevron, size: 18, color: F1Colors.ink),
          ),
        ),
        onTap: () async {
          final city = await pickCity(context, _draft.baseCity);
          if (city == null || !mounted) return;
          _base.text = city;
          _note(() => _draft.baseCity = city);
        },
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            children: [
              Expanded(child: Text('Delivery cities', style: F1Text.label)),
              Text('${chosen.length} picked', style: F1Text.sub),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Container(
                foregroundDecoration: all
                    ? null
                    : const ShapeDecoration(
                        shape: StadiumBorder(
                          side: BorderSide(color: F1Colors.amber),
                        ),
                      ),
                child: F1ChoicePill(
                  label: 'All India',
                  selected: all,
                  onTap: () => _note(
                    () => all ? chosen.clear() : chosen.addAll(kCities.keys),
                  ),
                ),
              ),
              for (final city in kCities.keys)
                F1ChoicePill(
                  label: city,
                  selected: chosen.contains(city),
                  onTap: () => _note(
                    () => chosen.contains(city)
                        ? chosen.remove(city)
                        : chosen.add(city),
                  ),
                ),
            ],
          ),
        ],
      ),
    ];
  }

  Widget _fields(List<Widget> fields) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 16,
    children: fields,
  );

  Widget _text(
    String label,
    String placeholder,
    TextEditingController controller,
    ValueChanged<String> save, {
    TextInputType? keyboard,
    int? digits,
  }) => F1Field(
    label: label,
    placeholder: placeholder,
    controller: controller,
    keyboardType: digits != null ? TextInputType.number : keyboard,
    textInputAction: TextInputAction.next,
    inputFormatters: digits == null
        ? null
        : [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(digits),
          ],
    onChanged: (t) => _note(() => save(t)),
  );

  Widget _end() {
    final first = _draft.name.trim().split(RegExp(r'\s+')).first;
    return AuthEnd(
      onBack: _back,
      picture: Container(
        width: 230,
        height: 233,
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: F1Colors.amber, width: 3)),
        ),
        child: Image.asset(
          'assets/images/auth/${_draft.role!.name}.webp',
          excludeFromSemantics: true,
        ),
      ),
      title: 'Almost there, $first',
      body:
          'Creating an account here is coming soon. Nothing was saved or sent. '
          '${_carries ? 'To join as a transporter' : 'For now, ask your '
                    'company\'s owner to add you. If your company is new'}, '
          'email $kJoinEmail.',
      actions: [
        F1Button.go('Back to sign in', onPressed: _signIn),
        F1Button(
          'Email Fleet1',
          kind: F1ButtonKind.soft,
          onPressed: () => writeEmail(context, kJoinEmail),
        ),
      ],
    );
  }
}
