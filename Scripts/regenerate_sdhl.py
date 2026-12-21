#!/usr/bin/env python3
"""Snapshot the official SDHL game day nearest the app's Saturday slate."""

from datetime import date, datetime
from html.parser import HTMLParser
import re
from urllib.request import urlopen
from zoneinfo import ZoneInfo

from regenerate_teams import DATA, SDHL, write


TARGET = date(2026, 12, 5)
SITE = "https://stats.swehockey.se"
SCHEDULE = SITE + "/ScheduleAndResults/Schedule/20960"
STOCKHOLM = ZoneInfo("Europe/Stockholm")


class ScheduleRows(HTMLParser):
    def __init__(self):
        super().__init__()
        self.rows = []
        self.row = None
        self.cell = None

    def handle_starttag(self, tag, attrs):
        if tag == "tr":
            self.row = []
            self.game_id = None
        elif tag == "td" and self.row is not None:
            self.cell = []
        elif tag == "a" and self.cell is not None:
            link = dict(attrs).get("href", "")
            if match := re.search(r"/Game/Events/(\d+)", link):
                self.game_id = int(match[1])

    def handle_endtag(self, tag):
        if tag == "td" and self.cell is not None:
            self.row.append(" ".join("".join(self.cell).split()))
            self.cell = None
        elif tag == "tr" and self.row is not None:
            if len(self.row) == 8:
                self.rows.append((self.row, self.game_id))
            self.row = None

    def handle_startendtag(self, tag, attrs):
        self.handle_starttag(tag, attrs)
        self.handle_endtag(tag)

    def handle_data(self, data):
        if self.cell is not None:
            self.cell.append(data)


def fetch(url):
    with urlopen(url, timeout=20) as response:
        return response.read().decode("utf-8-sig")


def snapshot(schedule):
    parser = ScheduleRows()
    parser.feed(schedule)
    days = {}
    current = None
    for (day, _, time, matchup, result, periods, _, venue), game_id in parser.rows:
        if re.fullmatch(r"\d{4}-\d{2}-\d{2}", day):
            current = date.fromisoformat(day)
        if current is not None and game_id and re.fullmatch(r"\d+ - \d+", result):
            days.setdefault(current, []).append((game_id, time, matchup, result, periods, venue))
    selected = min(days, key=lambda day: (abs(day - TARGET), -len(days[day]), day))
    clubs = {row[1]: row for row in SDHL}
    games = []
    for game_id, time, matchup, result, periods, venue in days[selected]:
        starts = datetime.fromisoformat(f"{selected}T{time}").replace(tzinfo=STOCKHOLM)
        box_score = f"{SITE}/Game/Events/{game_id}"
        shots = re.findall(r">Shots</td>\s*<td[^>]*>\s*<strong>(\d+)</strong>", fetch(box_score))
        scores = [int(value) for value in result.split(" - ")]
        splits = [tuple(map(int, pair)) for pair in re.findall(r"(\d+)-(\d+)", periods)]
        if len(splits) not in (3, 4, 5) or [sum(side) for side in zip(*splits)] != scores:
            raise ValueError(f"Period scores don't match the result for {game_id}")
        game = dict(id=game_id, start=starts.isoformat(), league={"slug": "sdhl"}, venue=venue,
                    status={3: "FT", 4: "AOT", 5: "AP"}[len(splits)], demoBoxScoreURL=box_score)
        for index, (side, name) in enumerate(zip(("home", "away"), matchup.split(" - ", 1))):
            team_id, _, code, _, _, slug = clubs[name]
            team = dict(id=team_id, name=name, abbreviation=code, slug=slug,
                        score=scores[index], periods=[pair[index] for pair in splits[:4]])
            if len(splits) == 5:
                team["shootout"] = splits[4][index]
            if len(shots) == 2:
                team["demoShots"] = int(shots[index])
            game[side] = team
        games.append(game)
    return dict(date=str(selected), sourceURL=SCHEDULE, data=sorted(games, key=lambda game: (game["start"], game["id"])))


if __name__ == "__main__":
    slate = snapshot(fetch(SCHEDULE))
    write(DATA / "sdhl-demo.json", slate)
    print(f"Bundled {len(slate['data'])} official SDHL results from {slate['date']}.")
