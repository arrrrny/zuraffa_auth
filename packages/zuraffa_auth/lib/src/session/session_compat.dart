// ignore_for_file: implementation_imports

/// Narrow re-exports of the zuraffa_session v8 surface this package consumes.
///
/// The zuraffa_session 8.0.0-dev.2 barrel also exports a v7 datasource and
/// generated entities that do not compile against the current zuraffa /
/// zorphy releases (their constraints admit newer versions than the code was
/// generated with). Importing the barrel would pull those broken libraries
/// into every consumer, so this package imports the specific v8 libraries it
/// needs instead and re-exports them as its public session surface.
library;

export 'package:zuraffa_session/src/v8/in_memory_session_store.dart';
export 'package:zuraffa_session/src/v8/session_failure.dart';
export 'package:zuraffa_session/src/v8/session_material.dart';
export 'package:zuraffa_session/src/v8/session_metadata.dart';
export 'package:zuraffa_session/src/v8/session_service.dart';
export 'package:zuraffa_session/src/v8/session_snapshot.dart';
export 'package:zuraffa_session/src/v8/session_store_port.dart';
