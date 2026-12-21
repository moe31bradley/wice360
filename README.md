# wice360

A native iPhone score centre for women’s hockey. The first build replays Princeton vs. Penn State from December 9, 2026.

## Try it on iPhone or the simulator

1. Clone this repository and open `wice360.xcodeproj` in Xcode. Select the **wice360** scheme and an iPhone running iOS 17 or later.
2. On a physical iPhone, add your Apple account in Xcode and select your team in **Signing & Capabilities**. If the bundle ID is unavailable to your team, choose a unique one.
3. Press **Run**. Open the game from **Scores**, then press **Play**. Change speed, scrub to any game-clock position, or open the box score and either team's roster. No key is required for the bundled offline replay.

## Test the SportAPI.ai integration

For a private, local **Debug** build, duplicate `Config/Secrets.example.xcconfig` as `Config/Secrets.xcconfig` and set `SPORTAPI_AI_KEY` to your key. The file is Git-ignored. Alternatively, pass the key as the app's `SPORTAPI_AI_KEY` process environment variable (for example via Xcode’s local Run configuration or the simulator's `SIMCTL_CHILD_SPORTAPI_AI_KEY` environment). Prefer the process environment if you don't want the key written into a local build. Do not distribute a Debug build containing a key. Release uses offline mode; for distribution, a Cloudflare Worker should keep the key server-side.

The app requests the NCAA women’s date schedule from SportAPI.ai, locates game `8246`, and uses the final and period scores as the source of truth. A successful response is cached on-device; pull down on **Scores** to explicitly refresh. There is no polling during playback. The scores screen indicates **SportAPI.ai**, **SportAPI.ai · cached**, or **Offline SportAPI.ai snapshot**. Request paths, HTTP status, and the selected game ID are logged without the key. Configured requests that fail show an error rather than silently using the bundle.

## Data sources

- **SportAPI.ai** supplies the 5–3 result and the period-by-period scoring. For this game its events, play-by-play and player endpoints return no entries, and the stats endpoint has no home/away stats.
- **Demo-only enrichment** from [Princeton Athletics’ official box score](https://goprincetontigers.com/sports/womens-ice-hockey/stats/2026-27/penn-state/boxscore/21796) provides goal times, scorers, assists, penalties, shots on goal and goaltending. If the official goals do not match the SportAPI period scores, the score moves only at period breaks, without invented goal times.
- **Demo-only rosters** come from [Princeton Athletics](https://goprincetontigers.com/sports/womens-ice-hockey/roster/2026-27) and [Penn State Athletics](https://gopsusports.com/sports/womens-ice-hockey/roster/season/2026-27). This is a demonstration, not a licensed player feed for launch.

The fixtures in `Data/` are independent. Run `python3 Scripts/regenerate.py enrichment` to fetch the demo-only school data, or supply `SPORTAPI_AI_KEY` in the environment and run `python3 Scripts/regenerate.py scores` to refresh the offline score snapshot.

## Checks

```sh
xcodebuild -project wice360.xcodeproj -scheme wice360 \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' build
swiftc App/Replay.swift Tests/ReplayTests.swift -o /tmp/wice360-replay-tests
/tmp/wice360-replay-tests
```
