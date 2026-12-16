import json
import os
import sys
from pathlib import Path


class Commit:
    def __init__(self, git_log: str):
        self.sha, self.author, self.message = git_log.split("\n", 2)
        if not self._is_from_owner():
            self._set_name_to_github_username()

    def _is_from_owner(self) -> bool:
        return self.author.lower() == "teskann"

    def _set_name_to_github_username(self) -> None:
        import os
        import requests

        url = f"https://api.github.com/repos/teskann/quax/commits/{self.sha}"
        github_token = os.getenv('GITHUB_TOKEN')
        headers = {
            "Accept": "application/vnd.github+json",
        }
        if github_token is not None:
            headers["Authorization"] = f"Bearer {github_token}"

        response = requests.get(url, headers=headers)
        if response.status_code == 200:
            data = response.json()
            try:
                self.author = f'@{data['author']['login']}'
            except (KeyError, ValueError):
                pass

    def _get_credits(self) -> str:
        if self._is_from_owner():
            return ""
        return f" (by {self.author})"

    def note(self) -> str:
        return f"{self.message}{self._get_credits()}"

    def __repr__(self) -> str:
        return f"  - {self.note()} <sup>[[view modified code]](https://github.com/teskann/quax/commit/{self.sha})</sup>"


def generate_changelog_content(commits: list[Commit]) -> str:
    version = sys.argv[1]
    changelog_content = f"## QuaX v{version}\n\nWhat's new in QuaX v{version}:\n"
    for commit in commits:
        changelog_content += f"{commit}\n"
    return changelog_content


def prepend_to_changelog_file(changelog_content: str) -> None:
    changelog_path = Path("./changelog.md")
    existing_content = changelog_path.read_text() if changelog_path.exists() else ""
    changelog_path.write_text(changelog_content + "\n" + existing_content)


def update_changelog(commits: list[Commit]) -> None:
    changelog_content = generate_changelog_content(commits)
    prepend_to_changelog_file(changelog_content)


def prepend_to_release_notes_json(commits: list[Commit]) -> None:
    json_path = Path("./assets/release_notes.json")
    versions = json.loads(json_path.read_text()) if json_path.exists() else []
    new_version = {"version": sys.argv[1], "notes": [commit.note() for commit in commits]}
    json_path.write_text(json.dumps([new_version, *versions], indent=2, ensure_ascii=False) + "\n")


FASTLANE_CHANGELOGS = Path("./fastlane/metadata/android/en-US/changelogs")
FASTLANE_CHANGELOG_MAX_LENGTH = 500
FULL_CHANGELOG_LINK = "Full changelog: https://github.com/Teskann/QuaX/blob/HEAD/changelog.md"


def pubspec_build_number() -> int:
    version_line = next(line for line in Path("./pubspec.yaml").read_text().splitlines() if line.startswith("version:"))
    return int(version_line.split("+")[1])


def fastlane_changelog_content(commits: list[Commit]) -> str:
    lines = [f"- {commit.note()}" for commit in commits]
    content = "\n".join(lines)
    if len(content) <= FASTLANE_CHANGELOG_MAX_LENGTH:
        return content + "\n"
    kept = []
    for line in lines:
        if len("\n".join([*kept, line, FULL_CHANGELOG_LINK])) > FASTLANE_CHANGELOG_MAX_LENGTH:
            break
        kept.append(line)
    return "\n".join([*kept, FULL_CHANGELOG_LINK]) + "\n"


def create_fastlane_changelogs(commits: list[Commit]) -> None:
    content = fastlane_changelog_content(commits)
    # android/app/build.gradle computes that versionCode as the build number × 10 + the ABI's code
    for abi_code in (1, 2, 3):
        (FASTLANE_CHANGELOGS / f"{pubspec_build_number() * 10 + abi_code}.txt").write_text(content)


def get_custom_message_block() -> str:
    # GitHub's workflow_dispatch string input is single-line, so allow the
    # literal escapes \n and \t to be typed and expand them to real characters.
    custom_message = (
        os.getenv("CUSTOM_RELEASE_MESSAGE", "")
        .replace("\\n", "\n")
        .replace("\\t", "\t")
        .strip()
    )
    if not custom_message:
        return ""
    return f"{custom_message}\n\n---\n\n"


def generate_release_notes_content(commits: list[Commit]) -> str:
    release_notes_content = f"""{generate_changelog_content(commits)}

---

{get_custom_message_block()}First download ? Click the button below to install it with Obtainium ! 👇

[![Get it on Obtainium](https://github.com/teskann/quax/blob/master/assets/readme/get-it-on-obtainium.png)](https://apps.obtainium.imranr.dev/redirect?r=obtainium://add/https://github.com/Teskann/QuaX)

APK Certificate fingerprints:
```text
{Path("./certificate-fingerprints.txt").read_text()}
```

---

Missed an update ? See [full changelog](https://github.com/teskann/quax/blob/master/changelog.md) for more details.
    
[![Join us on Discord](https://github.com/teskann/quax/blob/master/assets/discord.png)](https://discord.gg/K7UHuywPWD)

👉 Read the [wiki](https://github.com/teskann/quax/blob/master/docs/QuaX.md) to learn more about the app and how it works.
"""
    return release_notes_content


def create_release_notes_file(commits: list[Commit]) -> None:
    release_notes_path = Path("./release-notes.md")
    release_notes_path.write_text(generate_release_notes_content(commits))


def parse_commits() -> list[Commit]:
    return [Commit(log) for log in sys.argv[2].split("\n\n")]


if __name__ == "__main__":
    new_commits = parse_commits()
    update_changelog(new_commits)
    prepend_to_release_notes_json(new_commits)
    create_release_notes_file(new_commits)
    create_fastlane_changelogs(new_commits)
