<h1 align="center">GazeMap</h1>

<p align="center">See where you’re looking across multiple Mac displays using your webcam.</p>

<p align="center">Working with <a href="https://openai.com/index/meet-skydive/">OpenAI’s Skydive</a>? Give it a visual cue about which window you mean without having to name it every time.</p>

<p align="center">
  <img src="docs/gazemap.webp" alt="GazeMap showing four displays. The highlighted upper middle display has a gaze dot near its lower-right corner.">
</p>

<p align="center">
  <a href="https://github.com/jscholler/GazeMap/actions/workflows/macos.yml"><img alt="macOS build and tests" src="https://github.com/jscholler/GazeMap/actions/workflows/macos.yml/badge.svg"></a>
  <img alt="Requires macOS 14 or later" src="https://img.shields.io/badge/macOS-14%2B-30363d">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-66dfbe"></a>
</p>

GazeMap floats above your windows and mirrors the arrangement in **System Settings → Displays**. The highlighted rectangle shows which display you’re looking at. The dot estimates the region within it. You can shift your attention between screens while leaving the pointer in place.

**Try it with Skydive.** Keep the map visible to Skydive, look at a window, and say “Use the GazeMap dot to find the window I’m looking at and summarize it.” If windows overlap, give Skydive a little more context.

## Get started

You’ll need **macOS 14 or later**, a webcam, and the Xcode Command Line Tools. If you need the tools, run `xcode-select --install` and finish the installer first.

Build and launch from Terminal:

```sh
git clone https://github.com/jscholler/GazeMap.git
cd GazeMap
./build.sh
open build/GazeMap.app
```

The build script signs the app locally. You can reopen it from the `build` folder.

### Calibrate once for your setup

1. Click **Start** and allow camera access. Sit where you normally work.
2. Click **Calibrate**. Look at the dot until the ring fills. It moves automatically through nine targets on each display.
3. Look from one screen to another to check the highlight. Drag the map to a convenient corner.

Next time, click **Start eye tracking** to reuse your saved calibration.

## Controls

| To… | Use… |
| --- | --- |
| Open or close the settings drawer | Click the map |
| Start, stop, or recalibrate | Click the eye in the macOS menu bar |
| Pause and keep calibration | Choose **Stop** |
| Erase calibration and restore the default map position | Click the map and choose **Reset everything** |

## Troubleshooting

- **Camera access denied?** Enable GazeMap under **System Settings → Privacy & Security → Camera**, then reopen it.
- **Calibration stalls?** Read the message beside the dot. Keep your face in view, improve front lighting, and make sure only one person is visible.
- **The dot drifts?** Webcam tracking estimates broad regions. Recalibrate after moving your chair, changing the lid angle, or rearranging displays.
- **The dot disappears?** GazeMap hides the estimate when it loses sight of your eyes or predicts a point outside the displays.

## Privacy and tracking

GazeMap processes camera frames on your Mac and discards them. It saves calibration data, the camera identifier, and display layout in macOS preferences. Diagnostic logs record frame counts, detection issues, target progress, and calibration quality. Tracking works offline.

Apple Vision locates facial landmarks. GazeMap combines pupil position and available head pose data, then fits a regression model to the calibration targets. It checks predictions against held-out targets before saving the model.

## Contributing

[Open an issue](https://github.com/jscholler/GazeMap/issues/new) or send a pull request. For tracking issues, include your macOS version, camera model, display arrangement, and steps to reproduce. A description of what happened is enough. Please keep camera footage and personal calibration data private.

Run the [local checks](CONTRIBUTING.md) before submitting changes.

## License and credits

GazeMap is available under the [MIT License](LICENSE). Its pupil estimator adapts the threshold and centroid method from Antoine Lamé’s [GazeTracking](https://github.com/antoinelame/GazeTracking). The [third-party notice](THIRD-PARTY-NOTICES) is included in the app bundle.
