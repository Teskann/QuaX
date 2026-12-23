"""Moves an F-Droid recipe of QuaX to the version of pubspec.yaml, and changes nothing else in it.

Run: python3 tool/update_fdroid_recipe.py <recipe> <commit or tag to build>
"""

import pathlib
import re
import sys

PUBSPEC_PATH = pathlib.Path(__file__).parent.parent / "pubspec.yaml"


def updated_recipe(recipe: str, version: str, build_number: int, commit: str) -> str:
    # The last digit of a versionCode is the ABI, which stays (android/app/build.gradle)
    recipe = re.sub(r"(ersionCode: )\d+(\d)$", rf"\g<1>{build_number}\g<2>", recipe, flags=re.MULTILINE)
    recipe = re.sub(r"(versionName|CurrentVersion): .+", rf"\g<1>: {version}", recipe)
    return re.sub(r"^( +commit): .+", rf"\g<1>: {commit}", recipe, flags=re.MULTILINE)


def main() -> None:
    recipe_path, commit = pathlib.Path(sys.argv[1]), sys.argv[2]
    version, build_number = re.search(r"^version: ([\d.]+)\+(\d+)$", PUBSPEC_PATH.read_text(), re.MULTILINE).groups()
    recipe_path.write_text(updated_recipe(recipe_path.read_text(), version, int(build_number), commit))
    print(f"{recipe_path} set to {version}")


if __name__ == "__main__":
    main()
