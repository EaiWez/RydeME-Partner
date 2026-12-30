"""Compare the reviewed package paths to source without generating an installer."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import build


def receipt(version):
    return json.loads((build.ROOT/"tools/baselines"/(version+".json")).read_bytes())


class Inventory(unittest.TestCase):
    def test_historical_migration(self):
        old, moved = receipt("0.5.2-dev.7"), receipt("0.5.2-dev.8")
        build.check_relocation(old, moved)
        self.assertEqual(sum(k.startswith("lib/rydeme/") for k in moved), 65)
        for name, digest in old.items():
            if not name.endswith(".luau"):
                self.assertEqual(moved[name], digest)

    def test_current_files(self):
        files = build.runtime_data()
        previous = receipt("0.5.4")
        self.assertEqual(set(files), (set(previous) - {"lib/rydeme/locations/survey.luau"}) | {
            "lib/rydeme/career/allowance.luau",
            "lib/rydeme/dispatch/curb.luau",
            "lib/rydeme/dispatch/taxi_radio.luau",
            "lib/rydeme/economy/taxi.luau",
            "lib/rydeme/locations/demand_map.luau",
            "lib/rydeme/vans/control.luau",
            "lib/rydeme/passengers/pilot.luau",
            "lib/rydeme/passengers/wardrobe.luau",
            "rydeme/media/rdyeme_labels.png",
            "rydeme/media/icons/rdyeme_partnerlogo.png",
            "rydeme/media/icons/rydeme_airport.png",
            "rydeme/media/icons/rydeme_business.png",
            "rydeme/media/icons/rydeme_general.png",
            "rydeme/media/icons/rydeme_hotel.png",
            "rydeme/media/icons/rydeme_leisure.png",
            "rydeme/media/icons/rydeme_residential.png",
            "rydeme/media/icons/rydeme_shopping.png",
            "rydeme/media/branding/rdyeme_taxi.png",
            "rydeme/media/rentals/allander.png",
            "rydeme/media/rentals/granger.png",
            "rydeme/media/rentals/sojourn.png",
            "rydeme/media/rentals/stanier.png",
            "rydeme/media/rentals/vivanite.png",
            "rydeme/media/icons/rydeme_hub.png",
            "rydeme/media/icons/rydeme_office.png",
            "rydeme/media/icons/rydeme_rentals.png",
            "rydeme/media/icons/rydeme_taxi.png",
            "rydeme/media/icons/rydeme_taxi_sms.png",
            "rydeme/media/icons/rydeme_transport.png",
            "rydeme/media/icons/rydeme_demand.png",
            "rydeme/media/icons/rydeme_nightlife.png",
            "licenses/rdyeme_Catalogue-LICENSE.txt",
            *("lib/rydeme/pilot/"+key+".luau" for key in
              ("context","selector","phase3_01","phase4_02","phase_one_69","phase_two","phase_five")),
        })
        self.assertEqual(sum(k.startswith("lib/rydeme/") for k in files), 79)
        # dev.11 adds four vector icons to unused cells in the existing sheet.
        previous["rydeme/media/icons/rdyeme_menu.png"] = "8828dc0675727418af82730ccef2ce8056c27eff5c317449d3a281ce123ef77e"
        previous["rydeme/media/icons/rdyeme_icon.png"] = "c887a893fc915b01f27e0a76aaf0b07e3fe1bb37e15e0eeef95e55e6987fc606"
        # Session 196 artwork, verified against the installed runtime.
        previous["rydeme/media/branding/rdyeme_mark.png"] = "30e8513fd15543cf5b3822784da0f56888784a4864e5b4021e7e07e951c224ae"
        previous["rydeme/media/icons/rydeme_taxi_sms.png"] = "809ccd31e66ac4b7ceeaae500af6787fbb52eaeb30e5dc083b94061616de1307"
        previous["rydeme/media/rentals/vivanite.png"] = "e8401d08ba6cbbf91aa3b8d0b80f8614730e72a8b949adb18644beb95dc9af70"
        self.assertEqual(files["rydeme/media/icons/rdyeme_partnerlogo.png"], files["rydeme/media/icons/rdyeme_icon.png"])
        for name, digest in previous.items():
            if not name.endswith(".luau"):
                self.assertEqual(build.digest(files[name]), digest, name)

    def test_map_icons(self):
        files = build.runtime_data()
        for kind, digest in {
            "business": "0f5967d1e718740aa650998b7d74ab89d16e4962bd885eebccd8bb902619f4c4",
            "general": "72daa48c393e23d5e42333321489fbb2c75163adc4b0ebb0dd25a97530f66469",
            "hotel": "7c641d5d966dc63ce7ada5d81c744d972133736537bb1ffc544d28ff007babb9",
            "leisure": "84ab34a8d1963e7451b0532f4686e42a2e74024055500be2ddb817eb9c196fff",
            "residential": "6aaa68fe0e35523697a8d3676d01998791b3831a03d452ecd7b1998af1aca91f",
            "shopping": "8a26c9640135e67b3b40315790c174fe72482de07e41d8d619178a1595c29d32",
            "taxi": "22e4d666cbf31ef99a6a78e3909c3c006dd7d904e43da2def51b718a4d7c4d30",
            "transport": "42175643bd7f1f479dc2a401addf29799d0efc2b3fb812bb6c91183568523f68",
            "airport": "b378b52904a765391d0375cea40578797cad194ecdb9247786d9d23caf199688",
            "demand": "0f413fa89b199265c8bb31a360e03c7519d1b3659e59d670cc37749a120e6089",
            "nightlife": "8bead0df909b549b1e54d1191d45579e7653cb94f6a4f0912006141e3d7702c0",
        }.items():
            icon = files[f"rydeme/media/icons/rydeme_{kind}.png"]
            self.assertEqual(icon[16:24], bytes.fromhex("0000010000000100"))
            self.assertEqual(build.digest(icon), digest)

    def test_release_isolation(self):
        files = build.runtime_data()
        self.assertEqual(len(files), 117)
        for name, data in files.items():
            self.assertNotRegex(name.lower(), r"coordinate|survey|teleport|diagnostic|overlay|\.data|\.json")
            if name.endswith(".luau"):
                self.assertNotRegex(data.decode(), r'coordinate_(test|travel|booking|locations)|rydeme_coordinates|rydeme\.survey\.|survey_\d|vans/diagnostics|locations/survey|\bF2\b|START_PLAYER_TELEPORT')
        self.assertEqual({n for n in files if n.endswith(".luau") and not n.startswith("lib/")},
                         {"rdyeme_drivers.luau", "rdyeme_partner.luau"})

    def test_populated_transitions(self):
        # Run the actual transaction planner against in-memory payloads. No installer or ZIP output.
        old = build.stable056()
        current = build.runtime_data()
        template = (build.ROOT/"tools/update.py.in").read_text(encoding="utf8")
        api = {"__name__": "synthetic_upgrade"}
        for key, val in {"VERSION":build.VERSION, "CREDITS":"None", "SCHEMA":"{}", "HINTS":"{}",
                         "PACKAGE":"None","MESSAGES":repr((build.ROOT/"scripts/rydeme/config/messages.json").read_bytes())}.items():
            template = template.replace("@"+key+"@",val)
        exec(compile(template, "update.py.in", "exec"),api)
        previous = ".rdyeme-0.5.6.json"
        api["MANUAL"] = (previous,)
        hashes = lambda files: {k:build.digest(v) for k,v in files.items()}
        api["package"] = lambda: ({previous:hashes(old),api["NEW"]:hashes(current)},current)
        records = {
            ".data/rdyeme_partner.json": json.dumps({"rdyeme_profiles_v1":{"created":True,"stats":"Jason"},
                "pro_trip_1":"saved", "rydeme_dev_tools_v1":{"Booking":"Solo"},"pro_disabled":{"Moto":True}}).encode(),
            ".data/rdyeme_drivers.json": b'{"Lucia":123,"Jason":456}',
            ".data/rydeme_coordinates.json": b'{"private":42}',
            ".data/rts_mouse.json": b'{"squads":[1]}',
            "rydeme/config/messages.json": b'{"custom":"local override"}',
            "rydeme/config/RydeME.ini": b"[Gameplay]\nspeed=99\n",
            "lib/game_ui.luau":b"host", "lib/vise_helpers.luau":b"host",
            "lib/rts_mouse.luau":b"unrelated", "saves/SARC0015":b"story"}
        for mode in ("fresh","manual","managed"):
            with self.subTest(mode=mode), tempfile.TemporaryDirectory() as tmp:
                scripts = Path(tmp)/"scripts"
                files = dict(records)
                if mode!="fresh":
                    files.update(old)
                if mode=="managed":
                    files[previous]=json.dumps({"files":hashes(old),"from":""}).encode()
                for name, raw in files.items():
                    dest=scripts/name
                    dest.parent.mkdir(exist_ok=True,parents=True)
                    dest.write_bytes(raw)
                for action in ("1","2","3"):
                    api["apply"](tmp,action)
                    self.assertEqual(hashes(records),{k:build.digest((scripts/k).read_bytes()) for k in records})
                    for k in records:
                        if k.endswith(".json"):
                            self.assertEqual(json.loads((scripts/k).read_bytes()),json.loads(records[k]))
                self.assertEqual(hashes(files),{p.relative_to(scripts).as_posix():build.digest(p.read_bytes())
                                               for p in scripts.rglob("*") if p.is_file()})
                (scripts/api["OLD_DATA"]).write_bytes(b'{"legacy":1}')
                with self.assertRaisesRegex(ValueError,"older Pro profile"):
                    api["apply"](tmp,"1")
                self.assertEqual((scripts/api["OLD_DATA"]).read_bytes(),b'{"legacy":1}')
                self.assertEqual((scripts/api["NEW_DATA"]).read_bytes(),records[api["NEW_DATA"]])

    def test_reject_drift(self):
        # Empty stand-ins suffice. Inventory failures must precede payload reads.
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            manifest = root/"tools/runtime-files.txt"
            manifest.parent.mkdir()
            names = (build.ROOT/"tools/runtime-files.txt").read_text().splitlines()
            for name in names + ["rydeme/config/messages.json"]:
                path = root/build.source_file(name).relative_to(build.ROOT)
                path.parent.mkdir(parents=True, exist_ok=True)
                path.touch()
            with patch.object(build, "ROOT", root):
                for bad in [names[:-1], names[:-1] + [names[0].upper()],
                            names[:-1] + ["lib/rydeme/pilot/unreviewed.luau"],
                            names[:-1] + [".data/rdyeme_partner.json"],
                            names[:-1] + ["lib/rydeme/vans/diagnostics.luau"]]:
                    manifest.write_text("\n".join(bad))
                    with self.assertRaisesRegex(ValueError, "inventory|package path"):
                        build.runtime_data()
                manifest.write_text("\n".join(names))
                build.source_file("rydeme/media/rdyeme_labels.png").unlink()
                with self.assertRaisesRegex(ValueError, "rdyeme_labels"):
                    build.runtime_data()
                build.source_file("rydeme/media/rdyeme_labels.png").touch()
                build.source_file("unreviewed.luau").touch()
                with self.assertRaisesRegex(ValueError, "unreviewed"):
                    build.runtime_data()


if __name__ == "__main__":
    unittest.main()
