# zuraffa_auth_platform_interface example

Offline self-verifying example exercising every exported symbol in
`package:zuraffa_auth_platform_interface/zuraffa_auth_platform_interface.dart`
using fake `ChannelInvoke` and `ChannelListen` seams.

## Run

```bash
dart pub get
dart format --output=none --set-exit-if-changed .
dart analyze --fatal-infos
dart run
```

## Coverage

| Requirement | Public Surface | Assertions |
| ----------- | -------------- | ---------- |
| REQ-05 | `AuthPlatformPort`, `UnimplementedAuthPlatform`, `AuthPlatformVerifyToken`, `authPlatform` | Default `platform_unimplemented` failure, `verifyToken` valid/invalid/malformed handling, registry register & `resetForTesting` |
| REQ-06 | `ChannelInvoke`, `ChannelListen`, `PlatformErrorMapper`, `PlatformAuthEnvelope` | Success/null/non-map decode, thrown `channel_error`, `no_credentials` -> `invalid_credentials`, custom `PlatformErrorMapper`, timeout policy, `ChannelListen` event stream |

## Known Gaps & Workarounds

None.
