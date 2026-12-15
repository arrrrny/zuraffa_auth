/// zuraffa_auth — typed authentication for the Zuraffa ecosystem.
///
/// Pluggable [AuthProvider] adapters (password servers, OAuth IDPs, API
/// keys, anonymous) behind an [AuthService] that handles token refresh
/// and persists the session through zuraffa_session — so an authenticated
/// app restarts still signed in.
///
/// ```dart
/// final auth = AuthService(
///   providers: [MyPasswordProvider()],
///   sessions: FileSessionStore(storeDir),
/// );
/// final session = await auth.signIn('kimi',
///     AuthCredentials(identifier: 'ada', secret: 'pw'));
/// ```
library;

export 'src/auth_module.dart';
export 'src/auth_service.dart';
export 'src/domain/entities/auth_identity/auth_identity.dart';
export 'src/domain/entities/auth_session/auth_session.dart';
export 'src/domain/entities/auth_token/auth_token.dart';
export 'src/domain/entities/enums/auth_provider_kind.dart';
export 'src/domain/permission/auth_provider.dart';
export 'src/firebase/firebase_auth_provider.dart';
export 'src/session/session_compat.dart';
