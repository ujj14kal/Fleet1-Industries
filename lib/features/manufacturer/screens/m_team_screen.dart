import 'package:flutter/material.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/models/industry_models.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/repositories/request_key.dart';
import '../../../shared/widgets/async_load.dart';
import '../../../shared/widgets/custom_text_field.dart';
import '../../../shared/widgets/fleet1_app_bar.dart';
import '../../../shared/widgets/industry_widgets.dart';
import '../../../shared/widgets/list_tools.dart';
import '../../../shared/widgets/primary_button.dart';

/// People in the company who can use FLEET1, each with their own login.
class MTeamScreen extends StatefulWidget {
  const MTeamScreen({super.key});
  @override
  State<MTeamScreen> createState() => _MTeamScreenState();
}

class _MTeamScreenState extends State<MTeamScreen> with AsyncLoad<MTeamScreen> {
  List<TeamMember> _members = [];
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
      if (mounted) showMessage(context, errorMessage(e));
    }
    await load();
  }

  Future<void> _invite() async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.background,
      builder: (_) => const _InviteSheet(),
    );
    if (added == true) await load();
  }

  Future<void> _remove(TeamMember m) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Remove ${m.fullName}?'),
        content: const Text(
          'They will lose access immediately. Their past bookings stay.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (yes == true) {
      await _change(
        () => industryRepository.removeMember(m.userId, newRequestKey()),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: Fleet1AppBar(title: 'Team', onBack: () => goBack(context)),
    body: whenLoaded(() {
      final found = [
        for (final m in _members)
          if (matchesSearch(_search.text, [m.fullName, m.email, m.role.label]))
            m,
      ];
      return ListView.builder(
        padding: const EdgeInsets.all(20),
        itemCount: found.length + 1,
        itemBuilder: (_, i) =>
            i > 0 ? _tile(found[i - 1]) : _top(found.isEmpty),
      );
    }),
    bottomNavigationBar: loading || error != null
        ? null
        : SafeArea(
            minimum: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: PrimaryButton(
              label: 'Add Person',
              icon: Icons.person_add_alt_1_rounded,
              onTap: _invite,
            ),
          ),
  );

  Widget _top(bool nobody) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Notice(
          'Give each person their own login. Several people can book at the '
          'same time.',
        ),
        if (_members.length > 5) ...[
          const SizedBox(height: 12),
          SearchBox(
            hint: 'Search name, email or role',
            controller: _search,
            onSearch: (_) => setState(() {}),
          ),
        ],
        if (nobody) ...[
          const SizedBox(height: 24),
          const Center(child: Text('Nobody matches.')),
        ],
      ],
    ),
  );

  Widget _tile(TeamMember m) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: AppCard(
      padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.fullName,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(m.email, overflow: TextOverflow.ellipsis),
                Text(
                  m.invited ? '${m.role.label} · Invited' : m.role.label,
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          PopupMenuButton<TeamRole?>(
            tooltip: 'Options for ${m.fullName}',
            onSelected: (role) => _change(
              () => industryRepository.setMemberRole(
                m.userId,
                role!,
                newRequestKey(),
              ),
            ),
            itemBuilder: (_) => [
              for (final r in TeamRole.values)
                if (r != m.role)
                  PopupMenuItem(
                    value: r,
                    child: Text('Make ${r.label.toLowerCase()}'),
                  ),
              PopupMenuItem(
                onTap: () => _remove(m),
                child: const Text('Remove'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _InviteSheet extends StatefulWidget {
  const _InviteSheet();
  @override
  State<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends State<_InviteSheet> {
  final _name = TextEditingController(), _email = TextEditingController();
  final _key = newRequestKey();
  TeamRole _role = TeamRole.booker;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      return setState(() => _error = 'Enter their name.');
    }
    if (!RegExp(r'^\S+@\S+\.\S+$').hasMatch(_email.text.trim())) {
      return setState(() => _error = 'Enter a valid email address.');
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await industryRepository.inviteMember(
        email: _email.text,
        fullName: _name.text,
        role: _role,
        key: _key,
      );
      if (mounted) Navigator.pop(context, true);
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
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      20,
      24,
      20,
      24 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionLabel('Add person'),
        Fleet1TextField(label: 'Name', hint: 'Full name', controller: _name),
        const SizedBox(height: 14),
        Fleet1TextField(
          label: 'Email',
          hint: 'name@company.com',
          controller: _email,
          keyboardType: TextInputType.emailAddress,
        ),
        const SizedBox(height: 14),
        RadioGroup<TeamRole>(
          groupValue: _role,
          onChanged: (r) => setState(() => _role = r!),
          child: Column(
            children: [
              for (final r in TeamRole.values)
                RadioListTile(
                  value: r,
                  contentPadding: EdgeInsets.zero,
                  title: Text(r.label),
                  subtitle: Text(r.description),
                ),
            ],
          ),
        ),
        if (_error != null) Notice(_error!, kind: NoticeKind.error),
        const SizedBox(height: 14),
        PrimaryButton(label: 'Send Invite', loading: _saving, onTap: _save),
      ],
    ),
  );
}
