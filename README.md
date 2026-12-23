# Chilp

A voice notebook that runs entirely on the phone. Hold the button, talk, the list edits itself. No cloud, no account, no meter.

This is the software twin of the Chilp device: the phone app proves the interaction and the on-device model before the hardware exists.

## How it works

1. Hold to talk. Audio is captured at 16 kHz while the button is down.
2. Speech to text on the phone: NVIDIA Parakeet TDT 0.6B through `whisper.rn` (whisper.cpp).
3. A deterministic router (`src/core/router.ts`) turns everyday phrasings into operations in under a millisecond. It returns nothing when unsure.
4. Only then does a 1B language model (LFM2 1.2B through `llama.rn`, llama.cpp) read the list and emit a short JSON list of operations. The output is grammar-constrained; the model never writes the list.
5. Every operation is verified in code (`src/core/ops.ts`). Items that do not exist are rejected, regroups that would lose items are rejected.
6. A haptic tick confirms. Every turn is logged locally to `sessions.jsonl` with timings. That log is the test set.

Models (about 1.1 GB) download on first launch and stay on the phone.

## Native apps

The product apps are native. `apple/` is the SwiftUI app (iOS 26, Liquid Glass, Apple's on-device SpeechAnalyzer for speech and the Foundation Models framework for intent on iPhone 15 Pro and newer). The core logic (router, ops, test set) is the Swift package `apple/Packages/ChilpCore`, a line-for-line port of `src/core`, with the same tests. The React Native app at the repo root is the first throwaway proof.

iOS builds run on GitHub's free macOS machines (`.github/workflows/ios.yml`): core tests, then a simulator build on every push to `apple/`. Run the workflow by hand with "testflight" ticked to archive, sign and upload to TestFlight. For that, add four repo secrets from App Store Connect → Users and Access → Integrations → App Store Connect API: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8_BASE64` (the .p8 file, base64), and `APPLE_TEAM_ID`. Create the app record once in App Store Connect with bundle id `com.sgops.chilp`.

## Build in the cloud (Expo proof)

Nothing here needs a Mac.

- `npm test` runs the 99 core tests. `npm run typecheck` runs TypeScript.
- Pushing to `main` runs the tests on GitHub Actions and then starts an EAS build: an Android APK (`preview` profile, installable from the link on expo.dev) and an iOS build submitted to TestFlight (`production` profile).

One-time setup:

1. Create an account at expo.dev, make an access token (Account settings → Access tokens), and add it to this repo as the secret `EXPO_TOKEN`.
2. On expo.dev, create the project (slug `chilp`) and paste its project ID into `app.json` under `extra.eas.projectId`, or let the workflow's `eas init` do it.
3. For iOS, connect the Apple developer account: on expo.dev → project → Credentials, add an App Store Connect API key. EAS handles signing and TestFlight from there.

## Test set

`src/core/testset.ts` holds the utterances the app must get right, marked `code` (router must handle) or `model` (the real exam). Add a case there before adding a feature.

## Pass criteria (iPhone 12 mini floor, airplane mode, p95 over 20 sessions)

- add or check: under 1.5 s from end of speech to screen
- regroup by section: under 6 s
- 95% correct operations on the test set
- 0 items lost or invented on regroup
- peak memory under 1.5 GB
