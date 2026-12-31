import 'package:flutter/material.dart';

import '../../../core/config/app_config.dart';
import '../../../core/models/industry_models.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/repositories/request_key.dart';
import '../../../design/design.dart';
import '../../../shared/paging/pages.dart';
import '../../../shared/widgets/async_load.dart';
import '../../../shared/widgets/industry_widgets.dart' show goBack;
import '../../../shared/widgets/list_tools.dart' show matchesSearch;
import '../../auth/login_number.dart';
import '../account/account_parts.dart';

/// People in the company who can use FLEET1, each with their own login.
class MTeamScreen extends StatefulWidget {
  const MTeamScreen({super.key});
  @override
  State<MTeamScreen> createState() => _MTeamScreenState();
}

class _MTeamScreenState extends State<MTeamScreen> with AsyncLoad<MTeamScreen> {
  List<TeamMember> _members = [];
  TeamRole? _role;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  Future<VoidCallback> fetch() async {
    final members = await industryRepository.listMembers();
    return () => _members = members;
  }

  Future<void> _change(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (mounted) showF1Toast(context, errorMessage(e));
    }
    await load();
  }

  Future<void> _invite() async {
    final added = await showF1Sheet<bool>(
      context,
      title: 'Add person',
      builder: (_) => const _InviteSheet(),
    );
    if (added == true) await load();
  }

  Future<void> _number(TeamMember m) async {
    final saved = await showF1Sheet<bool>(
      context,
      title: m.fullName,
      builder: (_) => LoginNumberForm(
        number: m.phone,
        rests: m.phoneRests,
        canRemove: m.email.isNotEmpty,
        onSave: (number) async {
          try {
            await industryRepository.setMemberPhone(
              m.userId,
              number,
              newRequestKey(),
            );
            return null;
          } catch (e) {
            return errorMessage(e);
          }
        },
      ),
    );
    if (saved == true) await load();
  }

  /// What can be done with [m]: another role or number, or removing them.
  Future<void> _options(TeamMember m) async {
    final act = await showF1Sheet<Future<void> Function()>(
      context,
      title: m.fullName,
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          F1Panel(
            padding: EdgeInsets.zero,
            zones: [
              // FLEET1 changes the number of an owner.
              if (AppConfig.hasPhoneLogin && m.role != TeamRole.owner)
                F1Row(
                  title: m.phone == null
                      ? 'Add mobile number'
                      : 'Mobile number',
                  sub: m.phone == null
                      ? 'To sign in with a code by SMS'
                      : '+91 ${spacedNumber(m.phone!)}',
                  onTap: () => Navigator.pop(sheet, () => _number(m)),
                ),
              for (final r in TeamRole.values)
                if (r != m.role)
                  F1Row(
                    title: 'Make ${r.label.toLowerCase()}',
                    sub: r.description,
                    onTap: () => Navigator.pop(
                      sheet,
                      () => _change(
                        () => industryRepository.setMemberRole(
                          m.userId,
                          r,
                          newRequestKey(),
                        ),
                      ),
                    ),
                  ),
            ],
          ),
          F1Button(
            'Remove from team',
            kind: F1ButtonKind.danger,
            onPressed: () => Navigator.pop(sheet, () => _remove(m)),
          ),
        ],
      ),
    );
    if (mounted) await act?.call();
  }

  Future<void> _remove(TeamMember m) async {
    final yes = await confirmSheet(
      context,
      title: 'Remove ${m.fullName}?',
      body: 'They will lose access immediately. Their past bookings stay.',
      stay: 'Keep them',
      go: 'Remove',
    );
    if (yes) {
      await _change(
        () => industryRepository.removeMember(m.userId, newRequestKey()),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: F1Colors.background,
    body: Column(
      children: [
        F1Header.bar(
          title: 'Team',
          onBack: () => goBack(context, '/m/profile'),
        ),
        Expanded(
          child: loading
              ? const LoadingCards()
              : error != null
              ? LoadFailed(error!, onRetry: load)
              : _list(),
        ),
      ],
    ),
    bottomNavigationBar: loading || error != null
        ? null
        : F1ActionBar(action: F1Button('Add person', onPressed: _invite)),
  );

  Widget _list() {
    final found = [
      for (final m in _members)
        if ((_role == null || m.role == _role) &&
            matchesSearch(_search.text, [
              m.fullName,
              m.email,
              m.phone ?? '',
              m.role.label,
            ]))
          m,
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        _top(found.isEmpty),
        const SizedBox(height: 12),
        Pages(
          items: found,
          of: (_search.text, _role),
          builder: (rows) =>
              Column(spacing: 12, children: [for (final m in rows) _card(m)]),
        ),
      ],
    );
  }

  Widget _top(bool nobody) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const F1Notice(
        icon: F1Icons.profile,
        title: 'Give each person their own login',
        body: 'Several people can book at the same time.',
      ),
      const SizedBox(height: 10),
      F1ListHead('People', count: _members.length),
      if (_members.length > kRows) ...[
        AccountSearch(
          placeholder: 'Name, number, email or role',
          controller: _search,
          onSearch: () => setState(() {}),
        ),
        const SizedBox(height: 12),
        F1Chips<TeamRole?>(
          onNavy: false,
          padding: EdgeInsets.zero,
          chips: [
            (value: null, label: 'All', count: _members.length),
            for (final r in TeamRole.values)
              if (_members.where((m) => m.role == r).length case final n
                  when n > 0 || r == _role)
                (value: r, label: r.label, count: n),
          ],
          selected: _role,
          onSelected: (r) => setState(() => _role = r),
        ),
      ],
      if (nobody) ...[
        const SizedBox(height: 12),
        const F1Empty(
          icon: F1Icons.search,
          title: 'Nobody matches',
          body: 'Try another name, number, email or role.',
        ),
      ],
    ],
  );

  Widget _card(TeamMember m) => F1Panel(
    padding: EdgeInsets.zero,
    zones: [
      F1Row(
        leading: F1Avatar(m.fullName, navy: true),
        title: m.fullName,
        sub: [
          if (m.phone != null)
            '+91 ${spacedNumber(m.phone!)}'
                '${m.phoneRests ? ' · not used for 90 days, save it again' : ''}',
          if (m.email.isNotEmpty) m.email,
          '${m.role.label}${m.invited ? ' · Invited' : ''}',
        ].join('\n'),
        onTap: () => _options(m),
      ),
    ],
  );
}

class _InviteSheet extends StatefulWidget {
  const _InviteSheet();
  @override
  State<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends State<_InviteSheet> {
  final _name = TextEditingController(), _email = TextEditingController();
  final _phone = TextEditingController();
  final _key = newRequestKey();
  TeamRole _role = TeamRole.booker;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      return setState(() => _error = 'Enter their name.');
    }
    final problem = loginDetailsProblem(
      _phone.text,
      _email.text.trim(),
      emailNeeded: _role == TeamRole.owner || !AppConfig.hasPhoneLogin,
    );
    if (problem != null) return setState(() => _error = problem);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await industryRepository.inviteMember(
        email: _email.text,
        phone: _phone.text,
        fullName: _name.text,
        role: _role,
        key: _key,
      );
      if (!mounted) return;
      // Nobody writes to someone without an email.
      if (_email.text.trim().isEmpty) {
        showF1Toast(
          context,
          'Tell ${_name.text.trim()} to sign in with +91 '
          '${spacedNumber(_phone.text)}.',
        );
      }
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = errorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 16,
    children: [
      F1Field(
        label: 'Name',
        controller: _name,
        textInputAction: TextInputAction.next,
      ),
      if (AppConfig.hasPhoneLogin) ...[
        LoginNumberField(controller: _phone, onChanged: () => setState(() {})),
        Text(
          'They sign in with a code by SMS. Fill in the number, the email, or '
          'both.',
          style: F1Text.sub,
        ),
      ],
      F1Field(
        label: 'Email',
        placeholder: 'name@company.com',
        controller: _email,
        keyboardType: TextInputType.emailAddress,
        onChanged: (_) => setState(() {}),
      ),
      F1Panel(
        padding: EdgeInsets.zero,
        zones: [
          for (final r in TeamRole.values)
            Semantics(
              inMutuallyExclusiveGroup: true,
              checked: r == _role,
              child: F1Row(
                title: r.label,
                sub: r.description,
                trailing: F1Radio(selected: r == _role),
                onTap: () => setState(() => _role = r),
              ),
            ),
        ],
      ),
      if (_error != null) F1Notice(title: _error!, kind: F1NoticeKind.error),
      F1Button(
        _email.text.trim().isEmpty && _phone.text.isNotEmpty
            ? 'Add to team'
            : 'Send invite',
        loading: _saving,
        onPressed: _save,
      ),
    ],
  );
}
