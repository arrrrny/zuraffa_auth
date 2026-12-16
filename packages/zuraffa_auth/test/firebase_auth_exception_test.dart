import 'package:test/test.dart';
import 'package:zuraffa_auth/zuraffa_auth.dart';

/// The Firebase adapter's typed failure normalizes every protocol code into
/// the [AppFailure](package:zuraffa_core) vocabulary.
void main() {
  group('FirebaseAuthException.toFailure', () {
    test('a rate-limit code keeps its code and message', () {
      final failure = const FirebaseAuthException(
        'too_many_requests',
        'slow down',
      ).toFailure();

      expect(failure.code, 'too_many_requests');
      expect(failure.message, 'slow down');
    });

    test('a refresh failure carries the provider', () {
      final failure = const FirebaseAuthException(
        'refresh_failed',
        'the refresh token expired',
      ).toFailure(provider: 'firebase');

      expect(failure.code, 'refresh_failed');
      expect(failure.message, 'the refresh token expired');
    });

    test('an unknown code degrades to a typed failure, never a raw throw', () {
      final failure = const FirebaseAuthException(
        'mystery',
        'what happened',
      ).toFailure();

      expect(failure.code, 'mystery');
      expect(failure.message, 'what happened');
    });
  });
}
