# GazeMap

GazeMap is a floating mini-map that estimates where you’re looking across multiple Mac displays. It mirrors the layout in System Settings → Displays, highlights the active display, and draws a dot over the estimated region.

## Build and run

Use macOS 14 or later with the Xcode Command Line Tools installed. From the repository root, run

```sh
./build.sh
open build/GazeMap.app
```

The script builds an ad hoc signed app for your Mac using Swift and Apple frameworks.

## First use

1. Click **Start** and allow camera access.
2. Click **Calibrate**. Look at each dot until its ring fills. The app advances automatically through nine targets per display.
3. Drag the map to position it. Click it to open the settings drawer. The eye icon in the macOS menu bar also offers tracking and calibration controls.

**Stop** keeps your calibration. **Reset everything** stops the camera, clears calibration, and restores the default map position.

## How it works

GazeMap uses Apple Vision facial landmarks and an adaptation of [GazeTracking’s pupil estimator](https://github.com/antoinelame/GazeTracking). It fits a regression model to calibration samples and maps predictions into macOS desktop coordinates. See [third-party notices](THIRD-PARTY-NOTICES) for attribution.

Camera frames are processed locally and discarded. Calibration data is stored in macOS user preferences. The app logs detection counts and calibration quality to the macOS unified log.

Webcam gaze estimates work best for broad regions. Recalibrate after changing your seating position or moving the camera.

## Run the self-test

After building, run the following command to check display geometry, calibration validation, model persistence, and prediction bounds without using the camera.

```sh
build/GazeMap.app/Contents/MacOS/GazeMap --self-test
```
