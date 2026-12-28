# Xchilp

- Read `docs/DESIGN.md` before touching any screen on either platform. It is a mirror of the project doc "Xchilp app design rules"; the project doc is the original.
- Build iPhone (`apple/`, SwiftUI) and Android (`src/`, Expo, plus `modules/xchilp-bloom` for what Android draws itself) in the same push.
- Show it working before reporting it: "Film the iPhone app" (`record-ios.yml`) and "Film the Android app" (`film-android.yml`) tap through the real app on cloud phones and push the recordings to the `test-video-*` branches. Look at the frames.
- Put `[skip build]` in commit messages so Expo's monthly builds are not used up. TestFlight uploads and the `android-latest` release happen only when their workflows are run by hand with those inputs.
- Keep `npx tsc --noEmit`, `npx jest` and `swift test --package-path apple/Packages/ChilpCore` clean.
