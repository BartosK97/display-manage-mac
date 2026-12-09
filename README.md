# DisplayManage

Menu bar app that dims external monitors via DDC/CI (works through the Anker Prime TB5 dock, HDMI).

- Brightness slider per display and for all displays, contrast optional
- Presets: Hell 100, Tag 80, Abend 40, Nacht 15
- Daily schedule with smooth fades (default 07:00 80 %, 17:00 55 %, 20:00 30 %, 22:00 15 %, 30 min transition).
  A manual change pauses the schedule until the next point.
- Brightness keys control all external displays (needs Accessibility permission).
  Option+Shift for fine steps.
- Re-applies after wake and when displays reconnect.

Uses the private `IOAVService` API (Apple Silicon), like MonitorControl / BetterDisplay. Not App Store compatible.

## Build

```bash
scripts/build-app.sh            # build + sign into build/
scripts/build-app.sh --install  # also copy to /Applications
```

Debug: `DisplayManage.app/Contents/MacOS/DisplayManage --list` prints detected displays and their DDC values.
