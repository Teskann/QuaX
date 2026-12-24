"""Run: python3 tool/update_fdroid_recipe_test.py"""

import unittest

from update_fdroid_recipe import updated_recipe

RECIPE = """\
Builds:
  - versionName: 4.24.5
    versionCode: 400003001
    commit: v4.24.5
    binary: https://github.com/Teskann/QuaX/releases/download/v%v/quax-v%v_x86_64.apk

  - versionName: 4.24.5
    versionCode: 400003003
    commit: v4.24.5

UpdateCheckData: pubspec.yaml|version:\\s.+\\+(\\d+)|.|version:\\s(.+)\\+
CurrentVersion: 4.24.5
CurrentVersionCode: 400003003
"""


class UpdatedRecipeTest(unittest.TestCase):
    def test_should_move_every_build_to_the_new_version(self):
        expected = RECIPE.replace("4.24.5", "4.25.0").replace("40000300", "40000301").replace("v4.25.0", "abc123")
        self.assertEqual(
            updated_recipe(RECIPE, "4.25.0", 40000301, "abc123"),
            expected,
            "Only the versions and the commits should change, and each build should keep the digit of its ABI",
        )

    def test_should_change_nothing_when_up_to_date(self):
        self.assertEqual(
            updated_recipe(RECIPE, "4.24.5", 40000300, "v4.24.5"),
            RECIPE,
            "A second run for the same version should leave no commit to push",
        )


if __name__ == "__main__":
    unittest.main()
