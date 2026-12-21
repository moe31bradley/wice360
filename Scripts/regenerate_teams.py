#!/usr/bin/env python3
"""Download official transparent demo marks and generate the team catalog."""

from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
from urllib.request import urlopen
from xml.etree.ElementTree import fromstring


ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "Data"
ASSETS = ROOT / "App" / "TeamLogos.xcassets"
NCAA = "https://www.ncaa.com/sites/default/files/images/logos/schools/bgl/"
PWHL = "https://res.cloudinary.com/pwhl-low/image/upload/c_limit,w_384,f_png/"
SDHL_LOGOS = "https://sportality.cdn.s8y.se/team-logos/"
SDHL = (
    (100001, "Brynäs IF", "BIF", "171717", "E30613", "bif1_bif"),
    (100002, "Djurgårdens IF", "DIF", "003B71", "FECB00", "dif1_dif"),
    (100003, "Frölunda HC", "FHC", "00643C", "CE2028", "fhc1_fhc"),
    (100004, "Färjestad BK", "FBK", "00594C", "A69968", "fbk1_fbk"),
    (100005, "HV 71", "HV71", "003C71", "FFD100", "hv711_hv71"),
    (100006, "Linköping HC", "LHC", "005CA9", "D71920", "lhc1_lhc"),
    (100007, "Luleå HF", "LHF", "D71920", "F8D648", "lhf1_lhf"),
    (100008, "MoDo Hockey", "MODO", "D71920", "008853", "modo1_modo"),
    (100009, "SDE HF", "SDE", "151515", "F6CB00", "sde1_sde"),
    (100010, "Skellefteå AIK", "SAIK", "151515", "F8C800", "saik1_saik"),
)

SCHOOLS = """\
99|Mercyhurst|AHA|00563F|233E99|mercyhurst
100|Minnesota Duluth|WCHA|7A0019|FFCC33|minn-duluth
101|RPI|ECAC|D6001C|000000|rensselaer
102|Minnesota State|WCHA|512698|F0B323|minn-st-mankato
103|St. Cloud State|WCHA|C8102E|000000|st-cloud-st
104|Lindenwood|AHA|151515|B9985A|lindenwood
105|Post|NEWHA|9D2235|122654|post
106|St. Thomas|WCHA|510C76|FFFFFF|st-thomas-mn
107|New Hampshire|Hockey East|00244E|A1A5A7|new-hampshire
108|Syracuse|AHA|F76900|000E54|syracuse
109|Penn State|AHA|041E42|FFFFFF|penn-st
110|St. Lawrence|ECAC|BA0C2F|A89061|st-lawrence
111|Minnesota|WCHA|7A0019|FFCC33|minnesota
113|Holy Cross|Hockey East|602D89|FFFFFF|holy-cross
114|UConn|Hockey East|000E2F|E4002B|uconn
115|RIT|AHA|F76902|000000|rochester-inst
116|Quinnipiac|ECAC|0C2340|FFB81C|quinnipiac
117|Maine|Hockey East|003263|B0D7FF|maine
118|Delaware|AHA|00539F|FFD200|delaware
120|Union|ECAC|73243D|FFFFFF|union-ny
121|Franklin Pierce|NEWHA|811A2B|BE9969|franklin-pierce
122|Merrimack|Hockey East|003768|F9CA00|merrimack
123|Clarkson|ECAC|004D38|FFCC33|clarkson
126|Robert Morris|AHA|14234B|A6192E|robert-morris
127|Assumption|NEWHA|00539B|A7A9AC|assumption
128|Bemidji State|WCHA|00573D|FFFFFF|bemidji-st
129|Wisconsin|WCHA|C5050C|FFFFFF|wisconsin
130|Providence|Hockey East|151515|B1B3B3|providence
131|Sacred Heart|NEWHA|AB0033|8A8D8F|sacred-heart
132|Stonehill|NEWHA|462D74|FFFFFF|stonehill
133|Boston University|Hockey East|CC0000|FFFFFF|boston-u
134|Vermont|Hockey East|154734|FFC72C|vermont
136|Colgate|ECAC|821019|FFFFFF|colgate
137|Ohio State|WCHA|BA0C2F|A7B1B7|ohio-st
138|Princeton|ECAC|E77500|000000|princeton
139|Cornell|ECAC|B31B1B|FFFFFF|cornell
140|Brown|ECAC|4E3629|C00404|brown
141|Harvard|ECAC|A51C30|1E1E1E|harvard
142|Dartmouth|ECAC|00693E|FFFFFF|dartmouth
143|Yale|ECAC|00356B|FFFFFF|yale"""

PROS = """\
145|Minnesota Frost|250E62|A77BCA|PWHLMinnesotaFrost-Logo-Primary_qgglsu
147|Vancouver Goldeneyes|10457F|E4AE38|VAN-GE-11.4.25-Primary-logo
148|Seattle Torrent|0A5458|9CE5D7|SEA-t-11.4.25-logo-RGB-Lock-up-Primary_qhe8r8
152|Montréal Victoire|041E42|8A1538|montreal-victoire_yyay53
155|Hamilton Havoc|64111D|D4A04F|HAM-Secondary-11.6.26
156|San Jose Sea Lions|0072CE|F9BB20|SJ-Logo-Primary-11.6.26"""


def write(path, contents):
    path.write_text(json.dumps(contents, ensure_ascii=False, indent=2) + "\n")


def install(logo):
    team_id, kind, url = logo
    with urlopen(url, timeout=20) as response:
        contents = response.read()
    if kind == "png":
        if not contents.startswith(b"\x89PNG\r\n\x1a\n") or len(contents) < 33:
            raise ValueError(f"Expected PNG from {url}")
        if contents[25] not in (4, 6):
            raise ValueError(f"Expected a PNG with an alpha channel from {url}")
    if kind == "svg" and fromstring(contents).tag != "{http://www.w3.org/2000/svg}svg":
        raise ValueError(f"Expected SVG from {url}")
    if url.startswith(SDHL_LOGOS):
        contents = b"\n".join(line.rstrip() for line in contents.splitlines()) + b"\n"
    folder = ASSETS / f"team-{team_id}.imageset"
    folder.mkdir(exist_ok=True)
    filename = f"mark.{kind}"
    (folder / filename).write_bytes(contents)
    catalog = {"images": [{"filename": filename, "idiom": "universal"}], "info": {"author": "xcode", "version": 1}}
    if kind == "svg":
        catalog["properties"] = {"preserves-vector-representation": True}
    write(folder / "Contents.json", catalog)


def main():
    teams = {}
    for fixture in ("sportapi-dec5.json", "sportapi-score.json", "sdhl-demo.json"):
        for game in json.loads((DATA / fixture).read_text())["data"]:
            for side in ("away", "home"):
                team = game[side]
                teams[team["id"]] = {key: team[key] for key in ("id", "name", "abbreviation")}
                teams[team["id"]]["league"] = game["league"]["slug"]

    marks = {}
    for row in SCHOOLS.splitlines():
        team_id, short, conference, primary, secondary, slug = row.split("|")
        marks[int(team_id)] = (short, conference, primary, secondary, "svg", NCAA + slug + ".svg")
    for row in PROS.splitlines():
        team_id, short, primary, secondary, asset = row.split("|")
        marks[int(team_id)] = (short, None, primary, secondary, "png", PWHL + asset)
    for team_id, short, _, primary, secondary, slug in SDHL:
        marks[team_id] = (short, None, primary, secondary, "svg", SDHL_LOGOS + slug + ".svg")
    if teams.keys() != marks.keys():
        raise ValueError(f"Team catalog and schedule disagree: {sorted(teams.keys() ^ marks.keys())}")

    logos = []
    for team_id, team in sorted(teams.items()):
        short, conference, primary, secondary, kind, url = marks[team_id]
        team.update(shortName=short, conference=conference, primaryColor=primary, secondaryColor=secondary,
                    logoAsset=f"team-{team_id}", logoSource=url)
        logos.append((team_id, kind, url))

    ASSETS.mkdir(exist_ok=True)
    write(ASSETS / "Contents.json", {"info": {"author": "xcode", "version": 1}})
    with ThreadPoolExecutor(max_workers=8) as workers:
        list(workers.map(install, logos))
    write(DATA / "teams.json", list(teams.values()))
    print(f"Bundled {len(teams)} teams with official marks.")


if __name__ == "__main__":
    main()
