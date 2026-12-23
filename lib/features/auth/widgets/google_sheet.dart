import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../design/design.dart';

/// Google's "G" on a white disc.
class GoogleMark extends StatelessWidget {
  const GoogleMark({super.key, this.size = 28});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: F1Colors.surface,
      boxShadow: size > 28
          ? const [BoxShadow(color: Color(0x2E000000), blurRadius: 6)]
          : null,
    ),
    child: SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">'
      '<path fill="#EA4335" d="M24 9.5c3.5 0 6.7 1.2 9.2 3.6l6.9-6.9C35.9 2.4 30.5 0 24 0 14.6 0 6.5 5.4 2.6 13.2l8 6.2C12.4 13.7 17.7 9.5 24 9.5z"/>'
      '<path fill="#4285F4" d="M47 24.5c0-1.6-.2-3.1-.4-4.5H24v9h12.9c-.6 3-2.3 5.5-4.8 7.2l7.7 6c4.5-4.2 7.2-10.4 7.2-17.7z"/>'
      '<path fill="#FBBC05" d="M10.5 28.6c-.5-1.4-.8-3-.8-4.6s.3-3.2.8-4.6l-8-6.2C.9 16.5 0 20.1 0 24s.9 7.5 2.6 10.8z"/>'
      '<path fill="#34A853" d="M24 48c6.5 0 11.9-2.1 15.9-5.8l-7.7-6c-2.2 1.5-4.9 2.3-8.2 2.3-6.3 0-11.6-4.2-13.5-9.9l-8 6.2C6.5 42.6 14.6 48 24 48z"/>'
      '</svg>',
      width: size * .62,
      height: size * .62,
      excludeFromSemantics: true,
    ),
  );
}

/// The place where Google's list of accounts will be.
Future<void> showGoogleSheet(BuildContext page) => showModalBottomSheet<void>(
  context: page,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: F1Colors.surface,
  barrierColor: F1Colors.scrim,
  shape: const RoundedRectangleBorder(borderRadius: F1Radius.sheet),
  builder: (sheet) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const GoogleMark(size: 40),
          const SizedBox(height: 12),
          Text(
            'Choose an account',
            textAlign: TextAlign.center,
            style: F1Text.heading.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text('to continue to Fleet1', style: F1Text.sub),
          const SizedBox(height: 14),
          Material(
            color: F1Colors.navyTint,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(18)),
            ),
            clipBehavior: Clip.antiAlias,
            child: F1Row(
              title: 'Your Google account',
              sub: 'name@gmail.com',
              leading: const F1Avatar('G', size: 38, navy: true),
              trailing: const SizedBox(),
              // STATIC: needs Google sign-in turned on in the backend
              // (Supabase Auth) and a function for it in AuthService. Then
              // Google shows the person's real accounts here.
              onTap: () {
                Navigator.pop(sheet);
                showF1Toast(
                  page,
                  'Coming soon: Google sign-in. Use your email for now.',
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          F1Link('Cancel', onTap: () => Navigator.pop(sheet)),
        ],
      ),
    ),
  ),
);
