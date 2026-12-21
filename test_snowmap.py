import os
import sys
import unittest
from datetime import date
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).parent / "jvierine.skiwidget"))
import snowmap as snow


class SnowTest(unittest.TestCase):
    def test_range(self):
        today = date(2027, 1, 2)
        self.assertEqual(snow.map_date(6, today), "2026-12-27")
        self.assertEqual(snow.map_date(0, today), "2027-01-02")
        for offset in [-1, 7]:
            with self.assertRaises(ValueError):
                snow.map_date(offset, today)

    def test_cache_dates(self):
        with (
            TemporaryDirectory() as folder,
            patch.dict(os.environ, XDG_CACHE_HOME=folder),
            patch.object(snow, "download", return_value=b"map") as fetch,
        ):
            current = snow.maps(0)
            self.assertEqual(current, snow.maps(0))
            self.assertEqual(fetch.call_count, 2)
            previous = snow.maps(1)
            self.assertEqual(previous["terrain"], current["terrain"])
            self.assertNotEqual(previous["depth"], current["depth"])
            self.assertIn("TIME=" + previous["day"], fetch.call_args.args[0])
            self.assertEqual(fetch.call_count, 3)
            snow.maps(1, True)
            self.assertEqual(fetch.call_count, 4)

    def test_wms_error(self):
        with patch.object(snow, "build_opener") as opener:
            opener.return_value.open.return_value.__enter__.return_value.read.return_value = b"<ServiceException/>"
            with self.assertRaises(ValueError):
                snow.download(snow.SNOW)
