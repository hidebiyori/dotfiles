#!/usr/bin/env python3
"""Sync a short Cloud-only reference to the canonical Codex guidance."""

import argparse
import difflib
import re
import sys
from pathlib import Path

SOURCE_URL = "https://github.com/hidebiyori/dotfiles/blob/main/src/.codex/AGENTS.md"
BEGIN = "<!-- BEGIN:dotfiles-codex-common -->"
END = "<!-- END:dotfiles-codex-common -->"


def common_block():
    return "\n".join((
        BEGIN,
        "## Codex Cloud の共通指示",
        "",
        "- ローカル・リモートPCでは追加取得せず、端末の共通指示を使う。",
        "- Codex Cloud ではタスクの初回作業前に、/workspace/.codex-dotfiles/src/.codex/AGENTS.md を参照する。",
        f"  なければ [公開dotfilesの原本]({SOURCE_URL}) を取得する。",
        "  必要なら公開リポジトリを /workspace/.codex-dotfiles に浅く clone してタスク内で再利用する。",
        "  一括インストールはせず、作業リポジトリや Git 管理に持ち込まない。",
        "- 必要な節を読み、文章作成・報告では『読みやすい文章のルール』も参照する。",
        "  Windows / WSL など環境限定の手順は該当時のみ。作業リポジトリ固有の規則を優先する。",
        "  取得できない場合はその事実を伝え、作業リポジトリの指示に従う。",
        "",
        END,
    ))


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
        block = common_block()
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
