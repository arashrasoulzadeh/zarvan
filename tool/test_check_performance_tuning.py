import unittest

from check_performance_tuning import case_key, regressions


class PerformanceComparisonTest(unittest.TestCase):
    def test_compares_process_medians_and_respects_noise_floor(self):
        key = case_key({"mode": "dirty"})
        reference = {key: [{"medianUs": 1000}, {"medianUs": 1000}, {"medianUs": 9000}]}
        current = {key: [{"medianUs": 1200}, {"medianUs": 1600}, {"medianUs": 1600}]}
        self.assertEqual(len(regressions(reference, current, ["medianUs"], 30, 500)), 1)
        self.assertEqual(regressions(reference, current, ["medianUs"], 30, 700), [])

    def test_missing_case_is_reported(self):
        key = case_key({"mode": "dirty"})
        self.assertEqual(
            regressions({key: [{"medianUs": 1}]}, {}, ["medianUs"], 30, 1),
            [(key, "missing case")],
        )


if __name__ == "__main__":
    unittest.main()
