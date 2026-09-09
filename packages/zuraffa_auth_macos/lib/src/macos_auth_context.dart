/// macOS app identity metadata merged into every channel request.
class MacosAuthContext {
  final String bundleId;
  final String teamId;

  const MacosAuthContext({required this.bundleId, required this.teamId});
}
