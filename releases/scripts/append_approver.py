#!/usr/bin/env python3
"""Bulk action to append approver to a range of commits"""

import argparse
import subprocess
import sys

import git_filter_repo as gfr

def append_approver(commit_msg, approver):
    """Adds provided approver the first line of commit message"""
    lines = commit_msg.split(b"\n")
    if not b"a=" in lines[0]:
        lines[0] += f" a={approver}".encode()
    return b"\n".join(lines)


def main():
    parser = argparse.ArgumentParser(
          prog="append-approver",
          description="Append Approver to a commit range",
          formatter_class=argparse.ArgumentDefaultsHelpFormatter
    )
    parser.add_argument("approver")
    parser.add_argument("-b", "--base", help="Exclusive base of range", default="@{upstream}")
    parser.add_argument("-e", "--end", help="Inclusive end of range", default="HEAD")
    args = parser.parse_args()

    print(f"Appending approver ({args.approver}) to commits")
    subprocess.call(["git", "log", "--oneline", f"{args.base}..{args.end}"])
    while True:
        ans = input("Ok to proceed? [y/N] ").strip().lower()
        if ans in ("n", "no", ""):
            return
        if ans in ("y", "yes"):
            break
        print("Please answer yes or no")

    # git filter repo expects a fresh clone. Force bypasses that check, allowing us to amend
    fr_args = gfr.FilteringOptions.parse_args(
        ["--refs", f"{args.base}..{args.end}", "--force"])
    repo_filter = gfr.RepoFilter(
       args=fr_args,
       message_callback=lambda msg: append_approver(msg, args.approver)
   )
    repo_filter.run()

if __name__ == "__main__":
    sys.exit(main())
