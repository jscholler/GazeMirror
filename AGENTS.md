# GazeMirror development rules

## Keep GazeMirror 100% local

Every app feature must work offline on the user's Mac. This applies to new code, dependencies, bundled resources, helpers, tests, and changes to the build and signing configuration.

- Never add incoming or outgoing network calls. This includes DNS, HTTP, sockets, local network discovery, localhost services, and connections through other apps or helper processes.
- Keep camera capture, feature extraction, inference, calibration, and rendering on the Mac. Use installed Apple frameworks and bundled assets. Never download models, configuration, or updates at runtime.
- Do not add telemetry, analytics, remote crash reporting, cloud sync, remote content, or network entitlements. Review third-party code for implicit network activity before introducing it.
- Keep Skydive support visual. The user controls screen sharing. Do not send anything to OpenAI or another service.
- Process camera frames in memory and discard them. Never save or log frames, video, face images, live gaze coordinates, or gaze history. Keep saved calibration and preferences local. Preserve Stop and Reset everything.
- Keep the local build and self-test offline. GitHub hosting, repository checkout, and CI orchestration are separate from the app. Never use real camera or calibration data in CI.

## Before submitting changes

1. Review changed code, dependencies, resources, and entitlements for direct and indirect network access. If a feature needs connectivity, stop and propose a local design.
2. Run `./build.sh`, `./scripts/check-local-only.sh`, and `build/GazeMirror.app/Contents/MacOS/GazeMirror --self-test`. Fix failures at their source. Never weaken the check to admit networking.
3. For changes to capture, inference, storage, or dependencies, verify the affected paths offline and inspect the running app for network activity. State which paths you tested and any limits.
4. Keep the README and camera permission text accurate. The automated check catches common mistakes and cannot establish the behavior of every framework or future dependency.
