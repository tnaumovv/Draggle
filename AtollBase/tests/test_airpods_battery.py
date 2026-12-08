import pathlib
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]


class AirPodsBatteryTests(unittest.TestCase):
    def test_component_readings(self):
        with tempfile.TemporaryDirectory() as directory:
            executable = pathlib.Path(directory) / "airpods-battery"
            subprocess.run(["swiftc", ROOT / "DynamicIsland/models/AirPodsBatteryLevels.swift",
                            ROOT / "tests/AirPodsBatteryRegression.swift", "-o", executable], check=True)
            subprocess.run([executable], check=True)
