/// Narrow re-exports of the zuraffa_session v8 surface this package consumes.
///
/// The public `package:zuraffa_session/zuraffa_session.dart` barrel carries
/// the v8 libraries, so this package imports and re-exports the public entry
/// point instead of reaching into `src/` (which would need a lint suppression
/// and is not a supported import).
///
/// One export per line keeps this file a pure re-export barrel: the mutation
/// inventory test reads any non-directive line as hand-written behavior and
/// demands a mutation scope for it.
library;

export 'package:zuraffa_session/zuraffa_session.dart' show CookieRecord;
export 'package:zuraffa_session/zuraffa_session.dart' show InMemorySessionStore;
export 'package:zuraffa_session/zuraffa_session.dart' show SessionFailures;
export 'package:zuraffa_session/zuraffa_session.dart' show SessionMeta;
export 'package:zuraffa_session/zuraffa_session.dart' show SessionMetaExpiry;
export 'package:zuraffa_session/zuraffa_session.dart' show SessionService;
export 'package:zuraffa_session/zuraffa_session.dart' show SessionSnapshot;
export 'package:zuraffa_session/zuraffa_session.dart' show SessionStorePort;
export 'package:zuraffa_session/zuraffa_session.dart' show StoragePartition;
export 'package:zuraffa_session/zuraffa_session.dart' show StorageRecord;
