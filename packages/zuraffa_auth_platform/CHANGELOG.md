## 1.0.1

- `zuraffa` constraint raised to `^7.0.0` and `zuraffa_auth` to `^1.1.1`. This
  release is what unblocks resolution for the federated adapters, which require
  zuraffa 7.x alongside this package.

## 1.0.0

- First release of `zuraffa_auth_platform`, the shared channel-envelope core
  for the `zuraffa_auth` platform adapters: decode, typed-error plumbing and
  timeout policy over an injected platform channel.
