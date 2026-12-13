# Upstream baseline record

- Source: pristine `insidegui/DarkModeBuddy` `main` worktree, commit `1ff08ef`.
- Machine: MacBook Air, arm64, macOS 27.3.
- Xcode: 27.2 (build 27B52).
- Shared schemes: `DarkModeBuddy` and `DarkModeBuddyCore`.
- Project signing: Automatic signing with a development team configured. Verification commands used `CODE_SIGNING_ALLOWED=NO`; local signing was not needed for the build.

## Unmodified upstream build

The normal command fails because both upstream targets declare macOS 10.15, below Xcode 27.2's supported deployment-target minimum of 12.0:

```sh
xcodebuild -project DarkModeBuddy.xcodeproj -scheme DarkModeBuddy -configuration Debug -destination 'platform=macOS' -derivedDataPath ./build/DerivedData CODE_SIGNING_ALLOWED=NO build
```

A pristine upstream worktree builds successfully when the deployment target is overridden at the command line (no source changes):

```sh
xcodebuild -quiet -project DarkModeBuddy.xcodeproj -scheme DarkModeBuddy -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath ./build/DerivedData CODE_SIGNING_ALLOWED=NO MACOSX_DEPLOYMENT_TARGET=12.0 build
```

The build completed with one deprecation warning for `kIOMasterPortDefault`. The upstream executable launched and remained running for a two-second smoke check, then that temporary process was stopped before the appearance persistence timer could fire.

## Fork build and tests

The fork sets its app and core targets to macOS 12.0, so no command-line deployment override is needed. The full app command succeeds on this host:

```sh
xcodebuild -quiet -project DarkModeBuddy.xcodeproj -scheme DarkModeBuddy -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath ./build/DerivedData CODE_SIGNING_ALLOWED=NO build
```

The curve tests were run with:

```sh
xcodebuild -quiet -project DarkModeBuddy.xcodeproj -scheme DarkModeBuddyCoreTests -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath ./build/DerivedData CODE_SIGNING_ALLOWED=NO test
```

Xcode's result bundle reports 3 passed, 0 failed on the MacBook Air.
