import sys
import unittest
from pathlib import Path
from datetime import datetime
sys.path.insert(0, str(Path(__file__).parent / "jvierine.skiwidget"))
import forecast as f


class ForecastTest(unittest.TestCase):
    day = "2026-12-19"
    row = dict(RegionId=3011, RegionName="Tromsø", DangerLevel="2",
               ValidFrom=day + "T00:00:00", ValidTo=day + "T23:59:59")

    def test_location(self):
        self.assertEqual(f.location(dict(name="Lyngseidet", lat=69.576, lon=20.218)),
                         ("Lyngseidet", "69.5760", "20.2180"))
        for invalid in [None, {}, f.DEFAULT | {"lat": True}, f.DEFAULT | {"lon": 181},
                        f.DEFAULT | {"lat": float("nan")}, f.DEFAULT | {"name": ""}]:
            with self.assertRaises(ValueError):
                f.location(invalid)

    def test_region_selection(self):
        other = self.row | dict(RegionId=3010, RegionName="Lyngen")
        self.assertEqual(f.region_for([other]), (3010, "Lyngen"))
        for bad in [[], [self.row, other], [other | dict(RegionName="../bad")]]:
            with self.assertRaises(ValueError):
                f.region_for(bad)

    def test_ratings(self):
        for n in range(1, 6):
            entry = dict(self.row, DangerLevel=str(n), IsTendency=True)
            out = f.warning([entry], self.day, (3011, "Tromsø"))
            self.assertEqual(out["level"], n)
            self.assertTrue(out["trend"])

    def test_no_fallback_to_low(self):
        for bad in [dict(RegionId=3012), dict(ValidFrom="2026-12-18T00:00:00"),
                    dict(ValidTo="2026-12-20T23:59:59"), dict(DangerLevel="0"),
                    dict(DangerLevel="6"), dict(DangerLevel="<img>")]:
            self.assertEqual(f.warning([self.row | bad], self.day, (3011, "Tromsø")), {})
        self.assertFalse(f.warning([self.row, self.row], self.day, (3011, "Tromsø")))
        self.assertFalse(f.warning([], self.day, (3011, "Tromsø")))

    def test_terrain(self):
        for band in range(1, 5):
            problem = dict(ValidExpositions="10000001", ExposedHeight1=900,
                           ExposedHeight2=400, ExposedHeightFill=band)
            parsed = f.terrain(dict(AvalancheProblems=[problem]))["problems"][0]
            self.assertEqual(parsed["mask"], "10000001")
            self.assertEqual(parsed["band"], band)
        bad = f.terrain(dict(AvalancheProblems=[dict(ValidExpositions="00")]))
        self.assertEqual(bad["problems"][0]["mask"], "")
        self.assertEqual(bad["problems"][0]["band"], 0)
        self.assertEqual(bad["winds"], [])

    def test_plain_text(self):
        payload = '<img src="https://example.invalid/tracker">'
        self.assertEqual(f.warning([dict(self.row, MainText=payload)], self.day, (3011, "Tromsø"))["summary"], payload)
        qml = Path(f.__file__).with_name("SkiPanel.qml").read_text()
        self.assertIn("textFormat: Text.PlainText", qml)
        self.assertIn('tooltipText: trn.t("tip").arg(root.danger)', qml)
        self.assertIn('tooltipText: trn.t("previous")', qml)
        self.assertIn('tooltipText: trn.t("next")', qml)
        self.assertEqual(qml.count("tooltipText:"), 3)
        self.assertNotIn("summary", qml.split("readonly property string danger:")[1].splitlines()[0])

    def test_local_midnight(self):
        def entry(hour):
            return dict(time=f"2026-12-19T{hour}:00:00Z", data=dict(
                instant=dict(details=dict(air_temperature=1, wind_from_direction=120, wind_speed=5)),
                next_1_hours=dict(summary=dict(symbol_code="snow"))))
        now = datetime(2026, 12, 19, 23, 30, tzinfo=f.OSLO)
        current, daily = f.weather(dict(properties=dict(timeseries=[entry(22), entry(23)])),
                                   now, [self.day, "2026-12-20"])
        self.assertEqual(current["hour"], 23)
        self.assertEqual(len(daily), 2)


if __name__ == "__main__":
    unittest.main()
