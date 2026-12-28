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
            "lib/rydeme/vans/control.luau",
            "lib/rydeme/passengers/pilot.luau",
            "lib/rydeme/passengers/wardrobe.luau",
            "rydeme/media/rdyeme_labels.png",
            "licenses/rdyeme_Catalogue-LICENSE.txt",
            *("lib/rydeme/pilot/"+key+".luau" for key in
              ("context","selector","phase3_01","phase4_02","phase_one_69","phase_two","phase_five")),
        })
        self.assertEqual(sum(k.startswith("lib/rydeme/") for k in files), 75)
        # dev.11 adds four vector icons to unused cells in the existing sheet.
        previous["rydeme/media/icons/rdyeme_menu.png"] = "8828dc0675727418af82730ccef2ce8056c27eff5c317449d3a281ce123ef77e"
        for name, digest in previous.items():
            if not name.endswith(".luau"):
                self.assertEqual(build.digest(files[name]), digest, name)

    def test_release_isolation(self):
        files = build.runtime_data()
        self.assertEqual(len(files), 91)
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
