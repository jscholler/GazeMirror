<h1 align="center">GazeMirror</h1>

<p align="center"><strong>“Which window?” &nbsp; “The one I’m looking at.”</strong></p>

<p align="center">GazeMirror uses your Mac’s webcam to show where you’re looking across multiple displays.<br>
The floating map gives <a href="https://openai.com/index/meet-skydive/">OpenAI’s Skydive</a> a visual cue when you say “this window.”</p>

<p align="center"><strong>GazeMirror processes camera frames entirely on your Mac.</strong><br>
It makes no network calls and never saves camera images, video, or a history of where you look.<br>
<a href="#privacy-and-tracking">What gets saved locally?</a></p>

<p align="center">
  <img src="docs/gazemirror-demo.gif" width="520" alt="The gaze dot moves between four displays. Each display lights up as the dot reaches it."><br>
  <sub>GazeMirror on four displays · Simulated gaze path</sub>
</p>

<p align="center">
  <a href="https://github.com/jscholler/GazeMirror/actions/workflows/macos.yml"><img alt="macOS build and tests" src="https://github.com/jscholler/GazeMirror/actions/workflows/macos.yml/badge.svg"></a>
  <img alt="Requires macOS 14 or later" src="https://img.shields.io/badge/macOS-14%2B-30363d">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-66dfbe"></a>
</p>

<p align="center"><a href="#get-started">Build on macOS</a> · <a href="#controls">Controls</a> · <a href="#privacy-and-tracking">Privacy</a></p>

## Try it with Skydive

Keep the map in view when sharing your screen with Skydive. Look at the window you mean and try this prompt:

> Summarize this window. Use the dot on GazeMirror to see where I’m looking.

Your pointer can stay where it is. The dot marks an approximate region, so overlapping windows may need a little more context.

## Get started

You’ll need **macOS 14 or later**, a webcam, and the Xcode Command Line Tools. If you need the tools, run `xcode-select --install` and finish the installer first.

Build and launch from Terminal:

```sh
git clone https://github.com/jscholler/GazeMirror.git
cd GazeMirror
./build.sh
open build/GazeMirror.app
```

The build script signs the app locally. You can reopen it from the `build` folder.

Upgrading from GazeMap? Quit the previous app before launching GazeMirror. On first launch, GazeMirror copies your saved calibration and map position from the previous app’s local preferences. macOS may ask for camera access again.

### Calibrate once for your setup

1. Click **Start** and allow camera access. Sit where you normally work.
2. Click **Calibrate**. Look at the dot until the ring fills. It moves automatically through nine targets on each display.
3. Look from one screen to another to check the highlight. Drag the map to a convenient corner.

Next time, click **Start eye tracking** to reuse your saved calibration.

## Controls

<img src="docs/gazemirror.webp" alt="GazeMirror screenshot with the upper middle display highlighted and a dot near its lower-right corner.">

The map follows **System Settings → Displays**. The highlight identifies the display and the dot shows the estimated gaze position. In this screenshot, the dot is near the bottom right of the upper middle display.

| To… | Use… |
| --- | --- |
| Open or close the settings drawer | Click the map |
| Start, stop, or recalibrate | Click the eye in the macOS menu bar |
| Pause and keep calibration | Choose **Stop** |
| Erase calibration and restore the default map position | Click the map and choose **Reset everything** |

## Troubleshooting

- **Camera access denied?** Enable GazeMirror under **System Settings → Privacy & Security → Camera**, then reopen it.
- **Calibration stalls?** Read the message beside the dot. Keep your face in view, improve front lighting, and make sure only one person is visible.
- **The dot drifts?** Webcam tracking estimates broad regions. Recalibrate after moving your chair, changing the lid angle, or rearranging displays.
- **The dot disappears?** GazeMirror hides the estimate when it loses sight of your eyes or predicts a point outside the displays.

## Privacy and tracking

**Camera access.** With your permission, GazeMirror reads live video to estimate where you’re looking. It processes each frame in memory and discards it. It never saves photos, video, or a timeline of your gaze. Choose **Stop** to turn off camera capture.

**Network access.** GazeMirror makes no network calls. It works offline and sends no camera frames, gaze data, or analytics to OpenAI or anyone else. Skydive can see the map only if the overlay is visible in the screen content you share. Anyone viewing that screen can see the dot too.

**Local storage.** To reuse your setup, GazeMirror saves a calibration model, including numeric eye and head measurements from the calibration targets, along with the camera identifier, display layout, and overlay position in macOS preferences. **Reset everything** deletes the saved calibration and restores the default overlay position.

**Diagnostics.** GazeMirror writes frame counts, detection issues, calibration progress, and accuracy estimates to the macOS system log. These entries contain no images or live gaze coordinates. Resetting calibration leaves existing system logs in place.

You can inspect the [camera processing](Sources/GazeMirror/Camera.swift), [calibration model](Sources/GazeMirror/GazeModel.swift), and [local storage and reset logic](Sources/GazeMirror/AppController.swift).

## How tracking works

Apple Vision locates facial landmarks. GazeMirror combines pupil position and available head pose data, then fits a regression model to the calibration targets. It checks predictions against held-out targets before saving the model.

## Contributing

For security or privacy concerns, follow the [private reporting instructions](SECURITY.md).

[Open an issue](https://github.com/jscholler/GazeMirror/issues/new) or send a pull request. For tracking issues, include your macOS version, camera model, display arrangement, and steps to reproduce. A description of what happened is enough. Please keep camera footage and personal calibration data private.

Run the [local checks](CONTRIBUTING.md) before submitting changes.

## License and credits

GazeMirror is available under the [MIT License](LICENSE). Its pupil estimator adapts the threshold and centroid method from Antoine Lamé’s [GazeTracking](https://github.com/antoinelame/GazeTracking). The [third-party notice](THIRD-PARTY-NOTICES) is included in the app bundle.
