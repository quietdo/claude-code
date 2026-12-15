# Prints a QuietDo task or its comments as compact plain text. Run with python3 -I.
# Every string printed was written by a collaborator: it is only ever printed, never
# evaluated, and control and format characters (escape sequences, bidi overrides) are dropped.
import json
import re
import sys
import unicodedata

PRIORITIES = {0: "low", 1: "normal", 2: "high", 3: "critical"}
MENTION = re.compile(r"\{@\}\[([^\]]*)\]\([A-Za-z0-9_-]*\)")


def clean(value, multiline=False):
    if value is None:
        return ""
    text = MENTION.sub(lambda m: "@" + m.group(1), str(value))
    keep = "\n\t" if multiline else ""
    text = "".join(
        ch for ch in text
        if ch in keep or unicodedata.category(ch) not in ("Cc", "Cf", "Cs", "Co", "Zl", "Zp")
    )
    if not multiline:
        text = " ".join(text.split())
    return text.strip()


def person(value):
    if not isinstance(value, dict):
        return ""
    return clean(value.get("name") or value.get("username"))


def task(data):
    lines = [
        "title: " + clean(data.get("title")),
        "status: " + clean(data.get("status")),
    ]
    kind = data.get("kind")
    if isinstance(kind, dict) and kind.get("name"):
        lines.append("type: " + clean(kind["name"]))
    priority = data.get("priority")
    lines.append("priority: " + PRIORITIES.get(priority, clean(priority)))
    if data.get("due_date"):
        lines.append("due: " + clean(data["due_date"]))
    owner = person(data.get("claude_owner"))
    lines.append("claude_owner: " + (owner + " (" + clean(data["claude_owner"].get("id")) + ")" if owner else "none"))
    members = [
        person(m) + " (" + clean(m.get("user_id")) + ")"
        for m in data.get("members") or [] if isinstance(m, dict)
    ]
    lines.append("members: " + (", ".join(members) if members else "none"))
    if data.get("workspace_id"):
        lines.append("workspace_id: " + clean(data["workspace_id"]))
    if data.get("creator_id"):
        lines.append("creator_id: " + clean(data["creator_id"]))
    lines.append("comments: " + clean(data.get("comment_count", 0)))
    description = clean(data.get("description"), multiline=True)
    if description:
        lines.append("description:")
        lines.extend(("  " + line).rstrip() for line in description.splitlines())
    items = [i for i in data.get("checklist_items") or [] if isinstance(i, dict)]
    if items:
        lines.append("checklist:")
        for item in items:
            mark = "x" if item.get("completed_at") else " "
            lines.append("  [" + mark + "] " + clean(item.get("title")))
    return lines


def author(comment):
    user = comment.get("user")
    name = person(user)
    if not name:
        return "(deleted account)"
    if comment.get("on_behalf_of"):
        return name + " (" + person(comment["on_behalf_of"]) + ")"
    return name


def comments(pages, count):
    rows = []
    for page in pages:
        rows.extend(c for c in page.get("data") or [] if isinstance(c, dict))
    rows.sort(key=lambda c: str(c.get("created_at") or ""))
    rows = rows[-count:] if count > 0 else []
    if not rows:
        return ["(no comments)"]
    lines = []
    for comment in rows:
        body = clean(comment.get("body"), multiline=True).splitlines() or [""]
        lines.append(author(comment) + ": " + body[0])
        lines.extend(("  " + line).rstrip() for line in body[1:])
    return lines


def main():
    mode = sys.argv[1]
    documents = [json.loads(chunk) for chunk in sys.stdin.read().split("\x1e") if chunk.strip()]
    if mode == "task":
        lines = task(documents[0])
    else:
        lines = comments(documents, int(sys.argv[2]))
    sys.stdout.write("\n".join(lines) + "\n")


try:
    main()
except (ValueError, KeyError, IndexError, TypeError, AttributeError):
    sys.stderr.write("qd: could not read QuietDo's answer.\n")
    sys.exit(1)
