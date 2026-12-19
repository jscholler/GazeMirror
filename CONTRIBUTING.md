# Contributing to GazeMirror

Use macOS 14 or later and the Xcode Command Line Tools. Fork the repository, create a branch from `main`, and keep each pull request focused on one change.

## Local checks

Run these commands from the repository root.

```sh
./build.sh
./scripts/check-local-only.sh
build/GazeMirror.app/Contents/MacOS/GazeMirror --self-test
```

The build verifies the ad hoc signature. The [local-only check](scripts/check-local-only.sh) flags common networking APIs and entitlements. Review [the privacy rules](AGENTS.md) before changing the app or its dependencies. The self-test uses synthetic data to check display geometry, calibration validation, model persistence, and prediction bounds. GitHub Actions runs these commands on macOS.

## Testing with a camera

For changes to tracking or the overlay, launch the app with `open build/GazeMirror.app` and exercise the affected controls.

- Check that the map matches the display arrangement, including any vertical offsets.
- Calibrate and look at the center and corners of each display. Check that the highlight follows you and clears when you leave the camera view.
- Drag the map to the bottom edge of a screen. Open and close the drawer and check that the map returns to its original position.
- Stop tracking from the menu bar and restart it with the saved calibration.

In your pull request, describe the change, how you tested it, and which checks you skipped. For UI changes, a cropped screenshot of the overlay helps reviewers. Exclude private desktop content, camera frames, local preferences, and build output.
