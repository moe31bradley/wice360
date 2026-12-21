# wice360

A native iPhone score centre for women’s hockey. The Saturday, December 5, 2026 slate shows 23 scores across the PWHL and NCAA Division I. The December 9 tab replays Princeton vs. Penn State.

## Try it on iPhone or the simulator

1. Clone this repository and open `wice360.xcodeproj` in Xcode. Select the **wice360** scheme and an iPhone running iOS 17 or later.
2. On a physical iPhone, add your Apple account in Xcode and select your team in **Signing & Capabilities**. If the bundle ID is unavailable to your team, choose a unique one.
3. Press **Run**. Browse **Sat Dec 5**, filter by league, and tap any result to see scoring by period. For the replay, switch to **Wed Dec 9**, open Princeton vs. Penn State, and press **Play**. No key is required for either bundled date.

## Test the SportAPI.ai integration

For a private, local **Debug** build, duplicate `Config/Secrets.example.xcconfig` as `Config/Secrets.xcconfig` and set `SPORTAPI_AI_KEY` to your key. The file is Git-ignored. Alternatively, pass the key as the app's `SPORTAPI_AI_KEY` process environment variable (for example via Xcode’s local Run configuration or the simulator's `SIMCTL_CHILD_SPORTAPI_AI_KEY` environment). Prefer the process environment if you don't want the key written into a local build. Do not distribute a Debug build containing a key. Release uses offline mode; for distribution, a Cloudflare Worker should keep the key server-side.

The app requests one SportAPI.ai schedule per selected date, in Eastern Time, so late Saturday games are not lost at midnight UTC. It caches successful responses on-device by date; pull down on **Scores** to explicitly refresh. Opening games and playing the replay make no additional requests. The scores screen indicates **SportAPI.ai**, **SportAPI.ai · cached**, or **Offline SportAPI.ai snapshot**. Bundled scores are available while the first request is in flight; if a request fails, the app keeps the cached or bundled slate visible and shows an error with a retry. Request paths, HTTP statuses, and game counts are logged without the key. Backgrounding pauses the replay; reopening the game after relaunch restores its paused position.

## Data sources

- **SportAPI.ai** supplies all 23 December 5 scores (3 PWHL, 20 NCAA Division I), including three overtime results. The slate reports no box-score coverage or shots on goal; the game centres show the results and period scores only. All three PWHL venues are absent from the feed. For the December 9 replay, SportAPI supplies the 5–3 result and period scores but no events, play-by-play or player stats.
- **Demo-only SDHL scores** come from the [Swedish Ice Hockey Association's public results](https://stats.swehockey.se/ScheduleAndResults/Schedule/20960), not SportAPI.ai. No SDHL games were played December 5; December 4 and 6 are equally close, so the app shows the fuller slate of five games from **Sunday, December 6, 2026**. Game centres include official period scores, overtime/shootout results, shots on goal and links to the full public box scores. The app bundles this snapshot and does not scrape the site at runtime.
- **Demo-only enrichment** from [Princeton Athletics’ official box score](https://goprincetontigers.com/sports/womens-ice-hockey/stats/2026-27/penn-state/boxscore/21796) provides goal times, scorers, assists, penalties, shots on goal and goaltending. If the official goals do not match the SportAPI period scores, the score moves only at period breaks, without invented goal times.
- **Demo-only rosters** come from [Princeton Athletics](https://goprincetontigers.com/sports/womens-ice-hockey/roster/2026-27) and [Penn State Athletics](https://gopsusports.com/sports/womens-ice-hockey/roster/season/2026-27). This is a demonstration, not a licensed player feed for launch.

- **Demo-only team logos** from the [NCAA](https://www.ncaa.com/sports/icehockey-women/d1), [PWHL](https://www.thepwhl.com/en/) and [SDHL](https://www.sdhl.se/) cover all 56 teams. The bundled SVG and PNG marks retain their original transparency. Logos are trademarks of their respective owners; inclusion in this demo does not imply endorsement or a license for release. Each mark's download URL is recorded in `Data/teams.json`.

Run `python3 Scripts/regenerate.py enrichment` to fetch the demo-only school data. Supply `SPORTAPI_AI_KEY` in the environment and run `python3 Scripts/regenerate.py scores` to refresh both SportAPI offline score snapshots. Run `python3 Scripts/regenerate_sdhl.py` to refresh the SDHL snapshot from the public results and then `python3 Scripts/regenerate_teams.py` to rebuild the team and logo asset catalogs from the snapshots and official sources.

## Checks

```sh
xcodebuild -project wice360.xcodeproj -scheme wice360 \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' build
swiftc App/Replay.swift Tests/ReplayTests.swift -o /tmp/wice360-replay-tests
/tmp/wice360-replay-tests
swiftc -D DEBUG App/Replay.swift App/SportAPI.swift Tests/SportAPITests.swift -o /tmp/wice360-sportapi-tests
/tmp/wice360-sportapi-tests
```
