/// The declared Keychain accessibility policy attached to every write.
class IosKeychainPolicy {
  final String value;

  const IosKeychainPolicy._(this.value);
  const IosKeychainPolicy.whenUnlocked() : this._('whenUnlocked');
  const IosKeychainPolicy.afterFirstUnlock() : this._('afterFirstUnlock');
  const IosKeychainPolicy.always() : this._('always');
  const IosKeychainPolicy.custom(this.value);

  /// The accessibility policies the keychain accepts by name.
  static const Set<String> knownValues = {
    'whenUnlocked',
    'afterFirstUnlock',
    'always',
  };

  /// Whether [value] is one of [knownValues].
  bool get isKnown => knownValues.contains(value);
}
