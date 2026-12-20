import 'package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart';
import 'package:zuraffa_core/zuraffa_core.dart';

import 'auth_service.dart';
import 'domain/entities/auth_session/auth_session.dart';
import 'session/session_compat.dart';

/// The zuraffa_auth composition unit (ZfaModule): registers the package's
/// entity descriptors, wires the constructor-injected capability ports and
/// owns the [AuthService] lifecycle.
///
/// It is a descriptor, not a service locator: dependencies arrive through
/// the constructor, never through a global container.
class AuthModule extends ZfaModule {
  /// The registered auth providers (constructor-injected ports).
  final List<AuthProvider> providers;

  /// The session store persisting the auth session.
  final SessionStorePort? sessions;

  /// Storage key holding the persisted auth session.
  final String sessionKey;

  /// Observes a best-effort failure inside the started service (provider
  /// revocation, or clearing a corrupt payload) that must not block sign-out.
  final void Function(Object error, StackTrace stackTrace)? onBestEffortFailure;

  AuthService? _service;

  AuthModule({
    this.providers = const [],
    this.sessions,
    this.sessionKey = 'auth',
    this.onBestEffortFailure,
  });

  /// The service this module started, or `null` before [start].
  AuthService? get service => _service;

  @override
  String get id => 'zuraffa_auth';

  @override
  Set<String> get dependsOn => const <String>{'zuraffa_session'};

  @override
  void registerDescriptors(ZfaTypeRegistry registry) {
    registry.register(AuthSession.descriptor);
  }

  @override
  void configure(ZfaBootstrapBuilder builder) {}

  @override
  Future<Result<void, AppFailure>> start(ZfaContext context) async {
    // Idempotent: a second start keeps the already-started service (matching
    // stop's idempotence) instead of replacing it.
    _service ??= AuthService(
      providers: providers,
      sessions: sessions,
      sessionKey: sessionKey,
      onBestEffortFailure: onBestEffortFailure,
    );
    return const Ok<void, AppFailure>(null);
  }

  @override
  Future<void> stop() async {
    _service = null;
    // Releases the platform contract this module drove (ZFA019): the
    // registered port is disposed and the registry is closed. stop() is the
    // module's terminal teardown; a restart needs a fresh registry (tests use
    // the platform package's `resetForTesting` to keep the slot open).
    await authPlatform.dispose();
  }
}
