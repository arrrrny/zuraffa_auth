/// Android app identity metadata merged into every channel request.
class AndroidAuthContext {
  final String packageName;
  final String signatureHash;

  const AndroidAuthContext({
    required this.packageName,
    required this.signatureHash,
  });
}

// STUB: implemented in the green step.
