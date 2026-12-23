import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'industry_repository.dart';

const kNetworkTimeout = Duration(seconds: 15);

const _messages = {
  'NOT_ALLOWED': 'Your login is not allowed to do this.',
  'NOT_FOUND': 'This was not found.',
  'INVALID_INPUT': 'Some details are missing or wrong.',
  'INVALID_STATUS': 'This shipment has already moved on. Refresh to see it.',
  'QUOTE_EXPIRED': 'This price has expired.',
  'KEY_REUSED': 'Please try again.',
  'OVER_WEIGHT': 'This load is too heavy for this truck.',
};

/// Runs one server call with a time limit. A refusal becomes a
/// [RepositoryException]; anything else (offline, timeout, server fault) is
/// passed on, because then nobody knows whether the server did the work.
Future<T> backendCall<T>(
  Future<T> Function() call, {
  Duration timeout = kNetworkTimeout,
}) async {
  try {
    return await call().timeout(timeout);
  } on PostgrestException catch (e) {
    if (e.code == 'P0001') throw _refusal(e.message, e.details);
    if (e.code == 'PGRST301' || e.code == 'PGRST303') {
      throw const RepositoryException(
        'SIGNED_OUT',
        'Your login has expired. Please sign in again.',
      );
    }
    rethrow;
  } on FunctionException catch (e) {
    final body = e.details;
    if (body is Map && body['code'] == 'P0001') {
      throw _refusal('${body['message']}', body['details']);
    }
    rethrow;
  }
}

RepositoryException _refusal(String code, Object? details) {
  if (code == 'NO_RATE') {
    return const RepositoryException(
      'NO_RATE',
      'FLEET1 has not set a price for this booking yet. Please contact FLEET1.',
    );
  }
  final text = details?.toString() ?? '';
  return RepositoryException(
    code,
    text.isNotEmpty ? text : _messages[code] ?? 'Please try again.',
  );
}
