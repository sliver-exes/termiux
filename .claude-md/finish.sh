#!/bin/bash
# Commit+push HANDOFF.md if changed, then power off (instance stops).
cd ~/termiux || exit 1
if [ -n "$(git status --porcelain .claude-md/HANDOFF.md 2>/dev/null)" ]; then
  git add .claude-md/HANDOFF.md
  git commit -m "Update worker handoff" >/dev/null 2>&1
  git push origin HEAD >/dev/null 2>&1
fi
sudo shutdown -h now
