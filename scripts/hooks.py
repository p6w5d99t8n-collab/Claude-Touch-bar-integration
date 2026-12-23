#!/usr/bin/env python3
"""Adds the hooks to the Claude Code settings (add <hook program>) or takes them out again (remove).

Other settings and other people's hooks stay as they are. Every change leaves a backup next to the file.
"""
import json, os, shutil, sys, tempfile, time

# The second one is from versions 1.0 and 1.1, when the app had another name.
MARKS = ["TouchPet.app/Contents/MacOS/touchpet-hook", "Touchbar-Tierchen.app/Contents/MacOS/tierchen-hook"]
EVENTS = ["SessionStart", "UserPromptSubmit", "PreToolUse", "PostToolUse", "PostToolUseFailure", "PostToolBatch", "MessageDisplay",
          "PermissionDenied", "Notification", "Stop", "StopFailure", "Interrupt", "SessionEnd", "SubagentStart", "SubagentStop",
          "PreCompact", "PostCompact"]
BACKGROUND = ["PostToolBatch", "MessageDisplay"]


def ours(hook):
    return any(m in str(hook.get("command", "")) for m in MARKS)


def without_ours(hooks):
    out = {}
    for event, groups in hooks.items():
        kept = []
        for g in groups:
            rest = [h for h in g.get("hooks", []) if not ours(h)]
            if rest or not g.get("hooks"):
                kept.append({**g, "hooks": rest} if "hooks" in g else g)
        if kept or not groups:
            out[event] = kept
    return out


def with_ours(hooks, program):
    quoted = "'" + program.replace("'", "'\\''") + "'"
    # Does nothing if the app is gone. "exec" so that no process is left behind when a hook is cancelled.
    command = "[ ! -x " + quoted + " ] || exec " + quoted
    out = without_ours(hooks)
    for e in EVENTS:
        h = {"type": "command", "command": command, "timeout": 5}
        if e in BACKGROUND:
            h["async"] = True
        out.setdefault(e, []).append({"hooks": [h]})
    # Waits for your answer; the dialog in Claude can still be used meanwhile.
    out.setdefault("PermissionRequest", []).append({"hooks": [{"type": "command", "command": command + " --wait", "timeout": 3600}]})
    return out


def main():
    path = os.path.realpath(os.environ.get("TOUCHPET_SETTINGS") or os.path.expanduser("~/.claude/settings.json"))
    old = open(path, encoding="utf-8").read() if os.path.exists(path) else ""
    data = json.loads(old) if old.strip() else {}
    if not isinstance(data, dict) or not isinstance(data.get("hooks", {}), dict):
        sys.exit("The settings file doesn't look the way it should. Nothing was changed.")
    hooks = data.get("hooks", {})
    new = with_ours(hooks, sys.argv[2]) if sys.argv[1] == "add" else without_ours(hooks)
    if new == hooks:
        print("Claude Code settings: nothing to change")
        return
    data["hooks"] = new
    if not new:
        del data["hooks"]
    mode = 0o600
    if old:
        mode = os.stat(path).st_mode & 0o777
        backup = path + ".before-touch-pet-" + time.strftime("%Y%m%d-%H%M%S")
        shutil.copy2(path, backup)
        print("Backup:", backup)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path))
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write("\n")
    os.chmod(tmp, mode)
    os.replace(tmp, path)
    print("Claude Code settings:", "hooks added" if sys.argv[1] == "add" else "hooks removed")


main()
