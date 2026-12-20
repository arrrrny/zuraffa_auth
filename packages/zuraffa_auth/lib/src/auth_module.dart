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

  /// The platform registry this module owns, released by [stop].
  ///
  /// It is injected by the creator that registered the port (an app, or a
  /// conformance test). A registry is never closed implicitly: the
  /// process-wide `authPlatform` is shared by every consumer in the isolate
  /// and [ZfaPlatformPortRegistry.dispose] is terminal, so a module that did
  /// not receive one leaves it untouched.
  final ZfaPlatformPortRegistry<AuthPlatformPort>? platform;

  AuthService? _service;

  AuthModule({
    this.providers = const [],
    this.sessions,
    this.sessionKey = 'auth',
    this.onBestEffortFailure,
    this.platform,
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
    // Releases only the registry this module was given (ZFA019). The
    // process-wide `authPlatform` is shared by every consumer in the isolate
    // and `dispose()` is terminal (it closes the slot for good: `port`,
    // `register` and `resetForTesting` all throw afterwards), so it is never
    // closed here. A caller that wants teardown to release a port injects the
    // registry it owns as [platform].
    await platform?.dispose();
  }
}
