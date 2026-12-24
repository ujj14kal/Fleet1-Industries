import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/profile_model.dart';
import '../../../core/repositories/industry_repository.dart';
import '../../../core/services/auth_service.dart';
import '../../../design/design.dart';
import '../../../shared/paging/paged_list.dart';

/// Pieces that only the profile and the small account screens use.

/// The navy top of the profile, while reading and while editing.
class ProfileHeader extends StatelessWidget {
  const ProfileHeader(this.profile, {super.key});

  /// Null while it loads.
  final ProfileModel? profile;

  @override
  Widget build(BuildContext context) {
    final p = profile;
    const pale = Color(0x33FFFFFF);
    Widget wait(double width, double height) => Container(
      width: width,
      height: height,
      decoration: const BoxDecoration(color: pale, borderRadius: F1Radius.sm),
    );
    return F1Header(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: F1Space.gutter),
        child: Row(
          spacing: 16,
          children: [
            if (p == null)
              wait(56, 56)
            else
              F1Avatar(p.displayName, size: 56, round: false),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (p == null) ...[
                    wait(140, 22),
                    const SizedBox(height: 8),
                    wait(190, 14),
                  ] else ...[
                    Semantics(
                      header: true,
                      child: Text(
                        p.displayName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: F1Text.title.copyWith(color: F1Colors.onNavy),
                      ),
                    ),
                    Text(
                      [
                        if (p.companyName?.isNotEmpty ?? false) p.companyName!,
                        p.teamRole.label,
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: F1Text.sub.copyWith(color: F1Colors.onNavy),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A quiet button and the one that goes ahead, side by side. With very large
/// letters they stand on top of each other, so that no word is cut.
class ButtonPair extends StatelessWidget {
  const ButtonPair({
    super.key,
    required this.first,
    required this.second,
    this.wide = 1,
  });
  final Widget first;
  final Widget second;

  /// How many times wider the second one is.
  final int wide;

  @override
  Widget build(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(16) > 21
      ? Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [second, first],
        )
      : Row(
          spacing: 16,
          children: [
            Expanded(child: first),
            Expanded(flex: wide, child: second),
          ],
        );
}

/// Asks before going ahead. Covers the tab bar too. The button is red unless
/// [undoable].
Future<bool> confirmSheet(
  BuildContext context, {
  required String title,
  String? body,
  required String stay,
  required String go,
  bool undoable = false,
}) async =>
    await showF1Sheet<bool>(
      Navigator.of(context, rootNavigator: true).context,
      title: title,
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (body != null) ...[
            Text(body, style: F1Text.body.copyWith(color: F1Colors.ink2)),
            const SizedBox(height: 20),
          ],
          ButtonPair(
            first: F1Button(
              stay,
              kind: undoable ? F1ButtonKind.ghost : F1ButtonKind.navy,
              onPressed: () => Navigator.pop(sheet, false),
            ),
            second: F1Button(
              go,
              kind: undoable ? F1ButtonKind.main : F1ButtonKind.dangerSolid,
              onPressed: () => Navigator.pop(sheet, true),
            ),
          ),
        ],
      ),
    ) ??
    false;

/// Signs this phone out, then opens [next].
Future<void> signOutTo(BuildContext context, [String next = '/login']) async {
  final router = GoRouter.of(context);
  await AuthService.signOut();
  router.go(next);
}

/// [F1LoadFailed] with the reason: a refusal by the server, or no internet.
class LoadFailed extends StatelessWidget {
  const LoadFailed(this.error, {super.key, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => error is RepositoryException
      ? F1LoadFailed(
          title: 'Could not open this',
          body: errorMessage(error),
          onRetry: onRetry,
        )
      : F1LoadFailed(onRetry: onRetry);
}

/// Grey cards in the place of a list that is loading.
class LoadingCards extends StatelessWidget {
  const LoadingCards({super.key, this.heights = const [88, 88, 88, 88]});
  final List<double> heights;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading',
    child: ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(F1Space.gutter),
      children: [
        for (final h in heights)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: F1Skeleton(height: h, radius: F1Radius.card),
          ),
      ],
    ),
  );
}

/// [F1Search] that searches once the person pauses, with a clear button.
class AccountSearch extends StatefulWidget {
  const AccountSearch({
    super.key,
    required this.placeholder,
    required this.controller,
    required this.onSearch,
  });
  final String placeholder;

  /// Kept by the screen, so the text survives when the box scrolls away.
  final TextEditingController controller;
  final VoidCallback onSearch;

  @override
  State<AccountSearch> createState() => _AccountSearchState();
}

class _AccountSearchState extends State<AccountSearch> {
  Timer? _typing;
  String _last = '';

  @override
  void initState() {
    super.initState();
    _last = widget.controller.text.trim();
  }

  @override
  void dispose() {
    _typing?.cancel();
    super.dispose();
  }

  void _search() {
    _typing?.cancel();
    final text = widget.controller.text.trim();
    if (text == _last) return;
    _last = text;
    widget.onSearch();
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: F1Search(
          placeholder: widget.placeholder,
          controller: widget.controller,
          onChanged: (_) {
            _typing?.cancel();
            _typing = Timer(const Duration(milliseconds: 350), _search);
          },
        ),
      ),
      ValueListenableBuilder(
        valueListenable: widget.controller,
        builder: (_, text, _) => text.text.isEmpty
            ? const SizedBox.shrink()
            : Tooltip(
                message: 'Clear search',
                excludeFromSemantics: true,
                child: F1IconButton(
                  F1Icons.close,
                  label: 'Clear search',
                  color: F1Colors.ink2,
                  onTap: () {
                    widget.controller.clear();
                    _search();
                  },
                ),
              ),
      ),
    ],
  );
}

/// Shows a [PagedController] in the kit. Like [PagedListView], it asks for the
/// next page five rows before the end, and builds only the rows on screen.
class PagedCards<T> extends StatelessWidget {
  const PagedCards({
    super.key,
    required this.controller,
    required this.header,
    required this.empty,
    required this.onRefresh,
    required this.itemBuilder,
  });
  final PagedController<T> controller;

  /// Totals, search and filters. Stays while the rows are loading.
  final Widget header;
  final Widget empty;
  final RefreshCallback onRefresh;
  final Widget Function(T item) itemBuilder;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final c = controller;
      return RefreshIndicator(
        color: F1Colors.navy,
        onRefresh: onRefresh,
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          itemCount: c.items.length + 2,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, i) {
            if (i == 0) return header;
            final row = i - 1;
            if (row >= c.items.length - 5) _more();
            return row < c.items.length ? itemBuilder(c.items[row]) : _end();
          },
        ),
      );
    },
  );

  void _more() {
    // After an error, wait for the person to press Try again.
    final c = controller;
    if (!c.hasMore || c.loading || c.error != null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => c.loadMore());
  }

  Widget _end() {
    final c = controller;
    if (c.error != null) {
      return LoadFailed(
        c.error!,
        onRetry: c.hasMore ? c.loadMore : () => onRefresh(),
      );
    }
    if (c.items.isEmpty && c.loaded) return empty;
    if (c.items.isNotEmpty && !c.hasMore) return const SizedBox.shrink();
    return Column(
      spacing: 12,
      children: [
        for (var i = 0; i < (c.items.isEmpty ? 3 : 1); i++)
          const F1Skeleton(height: 76, radius: F1Radius.card),
      ],
    );
  }
}
