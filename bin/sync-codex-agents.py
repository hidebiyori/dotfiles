#!/usr/bin/env python3
"""Sync opt-in, environment-independent Codex guidance into a Git repository."""

import argparse
import difflib
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "src/.codex/AGENTS.md"
SOURCE_URL = "https://github.com/hidebiyori/dotfiles/blob/main/src/.codex/AGENTS.md"
DOCS_URL = "https://github.com/hidebiyori/dotfiles/blob/main/docs/"
BEGIN = "<!-- BEGIN:dotfiles-codex-common -->"
END = "<!-- END:dotfiles-codex-common -->"
HEADINGS = (
    "作業完了時のコミット・PR・マージ",
    "作業完了時のスレッド名",
    "秘密情報を出力・再掲しない",
)
# These paragraphs depend on tools and session files available only in some clients.
LOCAL_COMMIT_PREFIXES = ("- コミット時は `japanese-commit`", "- モデルと reasoning effort は")
ARTIFACT_DOC = "[リポジトリ共通の設定と保守](" + DOCS_URL + "repository-maintenance.md)"


def common_block(source):
    sections = {}
    for section in re.split(r"(?m)(?=^# )", source):
        if not section.startswith("# "):
            continue
        heading, _, content = section.partition("\n")
        heading = heading[2:].strip()
        if heading in sections:
            raise ValueError(f"duplicate source heading: {heading}")
        sections[heading] = content.strip()
    parts = [
        BEGIN,
        "## Codex 共通ルール",
        f"原本: [dotfiles の共通指示]({SOURCE_URL})。この範囲は同期コマンドで更新する。",
        "プロジェクト固有の指示とユーザーの明示的な指示を優先する。",
    ]
    for index, heading in enumerate(HEADINGS):
        content = sections.get(heading)
        if not content:
            raise ValueError(f"missing or empty source heading: {heading}")
        if index == 0:
            content = "\n".join(
                p for p in content.splitlines() if not p.startswith(LOCAL_COMMIT_PREFIXES)
            ).replace('`~/git/dotfiles/docs/repository-maintenance.md`', ARTIFACT_DOC)
        if re.search(r"~/|\\\\wsl\$|\]\(\.\.?/", content):
            raise ValueError(f"local path in portable section: {heading}")
        parts.append(f"### {heading}\n\n{content}")
    return "\n\n".join(parts) + "\n\n" + END


def sync(original, block):
    start = list(re.finditer(rf"(?m)^{re.escape(BEGIN)}\r?$", original))
    end = list(re.finditer(rf"(?m)^{re.escape(END)}\r?$", original))
    newline = "\r\n" if "\r\n" in original else "\n"
    block = block.replace("\n", newline)
    if not start and not end and BEGIN not in original and END not in original:
        # Append after any framework-managed header; the block explicitly defers to repo rules.
        separator = "" if not original else newline if original.endswith(("\n", "\r")) else newline * 2
        return original + separator + block + newline
    if (
        len(start) != 1 or len(end) != 1 or start[0].start() >= end[0].start()
        or original.count(BEGIN) != 1 or original.count(END) != 1
    ):
        raise ValueError("expected one complete managed block")
    return original[:start[0].start()] + block + original[end[0].start() + len(END):]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("repositories", type=Path, nargs="+")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--write", action="store_true", help="apply the managed block")
    mode.add_argument("--check", action="store_true", help="exit 1 if any file differs")
    args = parser.parse_args()
    try:
        block = common_block(SOURCE.read_text(encoding="utf-8"))
        changes = {}
        for repo in args.repositories:
            repo = repo.resolve()
            if not (repo / ".git").exists():
                raise ValueError(f"{repo}: specify a Git repository root")
            target = repo / "AGENTS.md"
            override = repo / "AGENTS.override.md"
            if target.is_symlink() or (target.exists() and not target.is_file()):
                raise ValueError(f"{target}: expected a regular file")
            if override.exists() or override.is_symlink():
                raise ValueError(f"{override}: resolves before AGENTS.md; review it first")
            original = target.read_bytes().decode("utf-8") if target.exists() else ""
            updated = sync(original, block)
            if updated != original:
                changes[target] = (original, updated)
        for target, (original, updated) in changes.items():
            if args.write:
                target.write_bytes(updated.encode("utf-8"))
                print(f"updated: {target}")
            else:
                sys.stdout.writelines(difflib.unified_diff(
                    original.splitlines(keepends=True), updated.splitlines(keepends=True),
                    str(target), str(target),
                ))
    except (OSError, ValueError) as exc:
        parser.exit(2, f"{exc}\n")
    return int(bool(args.check and changes))


if __name__ == "__main__":
    raise SystemExit(main())
