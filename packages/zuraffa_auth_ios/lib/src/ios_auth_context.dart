/// iOS app identity metadata merged into every channel request.
class IosAuthContext {
  final String bundleId;
  final String teamId;

  const IosAuthContext({required this.bundleId, required this.teamId});
}
