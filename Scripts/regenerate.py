#!/usr/bin/env python3
"""Regenerate the independent SportAPI snapshot and demo-only school data."""

import argparse
import json
import os
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlencode
from urllib.request import Request, urlopen


DESTINATION = Path(__file__).resolve().parents[1] / "Data"
DATE = "2026-12-09"
SAMPLE_DATE = "2026-12-05"
BOX_SCORE = "https://goprincetontigers.com/sports/womens-ice-hockey/stats/2026-27/penn-state/boxscore/21796"
ROSTERS = {
    "home": "https://goprincetontigers.com/sports/womens-ice-hockey/roster/2026-27",
    "away": "https://gopsusports.com/sports/womens-ice-hockey/roster/season/2026-27",
}


def download(url, headers=None):
    with urlopen(Request(url, headers=headers or {}), timeout=30) as response:
        return response.read().decode()


def write(name, data):
    (DESTINATION / name).write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")


def compact_game(game):
    return {
        **{key: game[key] for key in ("id", "league", "start", "venue", "status")},
        **{
            side: {key: game[side][key] for key in ("id", "name", "slug", "abbreviation", "score", "periods", "shootout")}
            for side in ("home", "away")
        },
    }


def score_snapshot(key, date, leagues, game_id=None):
    query = urlencode({"league": leagues, "tz": "America/New_York"})
    url = f"https://sportapi.ai/api/hockey/games/date/{date}?{query}"
    payload = json.loads(download(url, {"X-Api-Key": key}))
    games = [compact_game(game) for game in payload["data"] if game_id is None or game["id"] == game_id]
    if not games:
        raise ValueError(f"No matching games returned for {date}")
    return {"date": date, "data": games}


class TableParser(HTMLParser):
    def __init__(self):
        super().__init__()
        self.tables = []
        self.table = self.row = self.cell = None

    def handle_starttag(self, tag, attrs):
        if tag == "table":
            self.table = []
        elif tag == "tr" and self.table is not None:
            self.row = []
        elif tag in ("td", "th") and self.row is not None:
            self.cell = []

    def handle_data(self, data):
        if self.cell is not None and data.strip():
            self.cell.append(data.strip())

    def handle_endtag(self, tag):
        if tag in ("td", "th") and self.cell is not None:
            self.row.append(" ".join(self.cell))
            self.cell = None
        elif tag == "tr" and self.row is not None:
            self.table.append(self.row)
            self.row = None
        elif tag == "table" and self.table is not None:
            self.tables.append(self.table)
            self.table = None


def tables(url):
    parser = TableParser()
    parser.feed(download(url))
    return parser.tables


def position(period, clock):
    minute, second = clock.split(":")
    return (int(period[0]) - 1) * 1200 + int(minute) * 60 + float(second)


def name(text):
    last, first = text.split(",", 1)
    return f"{first.strip()} {last.strip()}"


def side(team):
    return {"Princeton": "home", "Penn St.": "away"}[team]


def roster(team):
    rows = tables(ROSTERS[team])[0]
    players = []
    for row in rows:
        if not row or not row[0].isdigit():
            continue
        if team == "home":
            number, player, _, year, role, _, _, location, *_ = row
            location = location.split(" / ", 1)[0]
            role = {"G": "Goaltender", "D": "Defense", "F": "Forward"}.get(role, role)
        else:
            number, player, role, year, _, location, *_ = row
        players.append(dict(number=number, name=player, position=role, year=year, hometown=location))
    return players


def enrichment():
    source = tables(BOX_SCORE)
    goals = next(table for table in source if "Scored By" in table[0])
    penalties = next(table for table in source if "Offense" in table[0])
    events = []
    for team, period, clock, kind, scorer, assists, *_ in goals[1:]:
        if not team:
            continue
        events.append(dict(
            side=side(team), kind="goal", seconds=position(period, clock),
            player=name(scorer), assists=[name(assist) for assist in assists.split(";") if assist.strip() and assist.strip() != "None"],
            detail=kind if kind != "None" else "Even strength",
        ))
    for team, period, player, duration, offense, _, clock, _ in penalties[1:]:
        events.append(dict(
            side=side(team), kind="penalty", seconds=position(period, clock),
            player=name(player), assists=[], detail=f"{offense} · {int(duration.split(':')[0])} min",
        ))

    shooting = [table for table in source if any("Shots by Period" in row for row in table[:2])]
    goaltending = [table for table in source if "GA" in table[0] and "Minutes" in table[0]]
    stats = {}
    if len(shooting) != 2 or len(goaltending) != 2:
        raise ValueError("Expected shooting and goaltending tables for both teams")
    for team, shots, goalies in zip(("away", "home"), shooting, goaltending):
        total, = (row for row in shots if row[0] == "Totals")
        stats[team] = dict(
            shots=int(total[7]),
            shotsByPeriod=[int(x) for x in total[4:7]],
            goalies=[
                dict(name=name(row[1]), minutes=row[3], saves=int(row[-1]), goalsAgainst=int(row[4]))
                for row in goalies[1:] if row[0].isdigit()
            ],
        )
    return dict(
        gameID=8246, boxScoreURL=BOX_SCORE, rosterURLs=ROSTERS,
        events=sorted(events, key=lambda event: event["seconds"]),
        stats=stats, rosters={team: roster(team) for team in ROSTERS},
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("fixture", choices=("scores", "enrichment", "all"))
    args = parser.parse_args()
    if args.fixture in ("scores", "all"):
        key = os.environ.get("SPORTAPI_AI_KEY") or parser.error("Set SPORTAPI_AI_KEY to regenerate scores")
        write("sportapi-dec5.json", score_snapshot(key, SAMPLE_DATE, "pwhl,ncaa-women"))
        write("sportapi-score.json", score_snapshot(key, DATE, "ncaa-women", 8246))
    if args.fixture in ("enrichment", "all"):
        write("demo-enrichment.json", enrichment())
