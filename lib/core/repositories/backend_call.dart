import 'dart:async';
import 'dart:math';

import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'industry_repository.dart';

const kNetworkTimeout = Duration(seconds: 15);

const _messages = {
  'NOT_ALLOWED': 'Your login is not allowed to do this.',
  'NOT_FOUND': 'This was not found.',
  'INVALID_INPUT': 'Some details are missing or wrong.',
  'INVALID_STATUS': 'This shipment has already moved on. Refresh to see it.',
  'QUOTE_EXPIRED': 'This took too long. Please try again.',
  'KEY_REUSED': 'Please try again.',
  'OVER_WEIGHT': 'This load is too heavy for this truck.',
};

final _random = Random();

/// Tries again when the server was too busy to start the work or the network
/// dropped for a moment, so a short rush is a short wait and not an error.
/// Only for calls that may safely reach the server twice.
///
/// Each wait is longer than the last and partly random, so that phones refused
/// together do not all come back together. A call that ran out of time is not
/// repeated: that would only add work to a slow server.
Future<T> withRetries<T>(
  Future<T> Function() call, {
  List<Duration> waits = const [
    Duration(milliseconds: 400),
    Duration(milliseconds: 1200),
  ],
}) async {
  for (final wait in waits) {
    try {
      return await call();
    } catch (e) {
      if (!_isPassing(e)) rethrow;
      await Future<void>.delayed(wait * (0.5 + _random.nextDouble()));
    }
  }
  return call();
}

bool _isPassing(Object e) => switch (e) {
  // No free database connection, or a gateway that is busy for a moment.
  PostgrestException(:final code) => const {
    'PGRST000',
    'PGRST001',
    'PGRST002',
    'PGRST003',
    '53300',
    '502',
    '503',
    '504',
  }.contains(code),
  // Includes a lost connection on every platform.
  ClientException() => true,
  _ => false,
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
      'This booking cannot be made here yet. Please contact FLEET1.',
    );
  }
  final text = details?.toString() ?? '';
  return RepositoryException(
    code,
    text.isNotEmpty ? text : _messages[code] ?? 'Please try again.',
  );
}
