#!/usr/bin/env python3
"""Validate the repository's MADR records and decision index."""

import re
import sys
from pathlib import Path
from urllib.parse import unquote, urlsplit


ROOT = Path(__file__).resolve().parents[1]
DECISIONS = ROOT / "Docs" / "decisions"
INDEX = DECISIONS / "README.md"
TEMPLATE = DECISIONS / "adr-template.md"
FILENAME = re.compile(r"([0-9]{4})-[a-z0-9]+(?:-[a-z0-9]+)*\.md")
INDEX_ENTRY = re.compile(r"[*-] \[ADR-([0-9]{4}): .+\]\(([^\s)]+)\)")
SUPERSEDED = re.compile(r"superseded by ADR-([0-9]{4})")
STATUSES = {"proposed", "accepted", "rejected", "deprecated"}
SECTIONS = ("Context and Problem Statement", "Considered Options", "Decision Outcome")
DESTINATION = r"(?:<([^>\n]+)>|((?:\\[()]|\([^()\n]*\)|[^\s()<>\\])+))"
INLINE_LINK = re.compile(r"(?<!\\)\]\(\s*" + DESTINATION + r"(?:[ \t]+[\"'][^\n]*?[\"'])?[ \t]*\)")
REFERENCE_LINK = re.compile(r"^ {0,3}\[(?!\^)[^\]\n]+\]:[ \t]*" + DESTINATION + r"(?=[ \t]|$)", re.M)


def read_document(path, errors):
    try:
        if path.is_symlink():
            raise ValueError("ADR documentation must be a regular file, not a symlink")
        return path.read_text(encoding="utf-8")
    except (OSError, ValueError) as error:
        errors.append(f"{path.relative_to(ROOT)}: {error}")
        return ""


def markdown_prose(text):
    """Keep headings and links in prose, excluding comments and fenced examples."""
    lines = []
    fence = None
    for line in re.sub(r"<!--.*?-->", "", text, flags=re.S).splitlines():
        marker = re.match(r"^ {0,3}(`{3,}|~{3,})(.*)$", line)
        if fence is None:
            if marker:
                fence = marker[1]
            else:
                lines.append(line)
        elif marker and marker[1].startswith(fence) and not marker[2].strip():
            fence = None
    return "\n".join(lines)


def validate_record(path, placeholders, errors):
    text = read_document(path, errors)
    if not text:
        errors.append(f"{path.name}: empty ADR")
        return None, set()

    metadata, separator, body = text[3:].partition("\n---\n")
    status = None
    if text.startswith("---\n") and separator:
        values = re.findall(r"^status:[ \t]*(.*)$", metadata, flags=re.M)
        if len(values) == 1:
            status = re.split(r"[ \t]+#", values[0], maxsplit=1)[0].strip()
            if len(status) >= 2 and status[0] in "\"'" and status[-1] == status[0]:
                status = status[1:-1]
    else:
        errors.append(f"{path.name}: missing or unclosed YAML front matter")
        body = text

    superseded = SUPERSEDED.fullmatch(status or "")
    if status not in STATUSES and not superseded:
        errors.append(f"{path.name}: invalid or missing front matter status ({status!r})")

    prose = markdown_prose(body)
    if len(re.findall(r"^#[ \t]+\S.*$", prose, flags=re.M)) != 1:
        errors.append(f"{path.name}: expected exactly one '# Title' heading")
    headings = re.findall(r"^##[ \t]+(.+?)[ \t]*$", prose, flags=re.M)
    for section in SECTIONS:
        if headings.count(section) != 1:
            errors.append(f"{path.name}: expected exactly one '## {section}' section")

    prose = re.sub(r"(`+)[^\n]*?\1", "", prose)
    for placeholder in placeholders:
        if placeholder in prose:
            errors.append(f"{path.name}: replace template placeholder {placeholder}")

    targets = set()
    for pattern in (INLINE_LINK, REFERENCE_LINK):
        for match in pattern.finditer(prose):
            destination = match[1] or match[2]
            try:
                url = urlsplit(re.sub(r"\\([()])", r"\1", destination))
                if url.scheme or url.netloc or not url.path:
                    continue
                link_path = unquote(url.path)
                base = ROOT if link_path.startswith("/") else path.parent
                target = (base / link_path.lstrip("/")).resolve()
                if not target.is_relative_to(ROOT) or not target.exists():
                    errors.append(f"{path.name}: broken repository-relative link: {destination}")
                else:
                    targets.add(target)
            except (OSError, ValueError, RuntimeError):
                errors.append(f"{path.name}: invalid link target: {destination}")
    return superseded[1] if superseded else None, targets


def validate_index(records, errors):
    text = read_document(INDEX, errors)
    sections = re.split(r"^##[ \t]+", markdown_prose(text), flags=re.M)
    decisions = [section.partition("\n")[2] for section in sections[1:] if section.partition("\n")[0] == "Decisions"]
    if len(decisions) != 1:
        errors.append("README.md: expected exactly one '## Decisions' section")
        return

    indexed = set()
    for line in decisions[0].splitlines():
        if not line.strip():
            continue
        entry = INDEX_ENTRY.fullmatch(line.strip())
        if not entry:
            errors.append(f"README.md: expected '[ADR-NNNN: Title](NNNN-title.md)' list entry: {line}")
            continue
        number, filename = entry.groups()
        if number in indexed:
            errors.append(f"README.md: duplicate index entry for ADR-{number}")
        indexed.add(number)
        if number not in records:
            errors.append(f"README.md: ADR-{number} has no matching record")
        elif records[number].name != filename:
            errors.append(f"README.md: ADR-{number} must link to {records[number].name}, not {filename}")

    for number in sorted(records.keys() - indexed):
        errors.append(f"README.md: missing index entry for {records[number].name}")


def validate_supersession(records, superseded, links, errors):
    replacements = {}
    for number, replacement in superseded.items():
        if replacement is None:
            continue
        if replacement == number or replacement not in records:
            errors.append(f"{records[number].name}: invalid replacement ADR-{replacement}")
            continue
        replacements[number] = replacement
        if records[replacement] not in links[number] or records[number] not in links[replacement]:
            errors.append(f"{records[number].name}: ADR-{number} and ADR-{replacement} must link to each other")

    checked = set()
    for start in replacements:
        positions = {}
        current = start
        while current in replacements and current not in checked:
            if current in positions:
                cycle = list(positions)[positions[current]:] + [current]
                chain = " -> ".join(f"ADR-{number}" for number in cycle)
                errors.append(f"{records[current].name}: circular supersession: {chain}")
                break
            positions[current] = len(positions)
            current = replacements[current]
        checked.update(positions)


def main():
    errors = []
    records = {}
    for path in sorted(DECISIONS.glob("*")):
        if path in (INDEX, TEMPLATE) or path.suffix.lower() != ".md":
            continue
        filename = FILENAME.fullmatch(path.name)
        if not filename:
            errors.append(f"{path.name}: expected NNNN-title-with-dashes.md")
        elif filename[1] in records:
            errors.append(f"{path.name}: duplicate ADR number already used by {records[filename[1]].name}")
        else:
            records[filename[1]] = path

    if not records:
        errors.append("Docs/decisions: no ADR records found")

    placeholders = sorted(set(re.findall(r"\{[^{}\n]+\}", read_document(TEMPLATE, errors))))
    superseded, links = {}, {}
    for number, path in records.items():
        superseded[number], links[number] = validate_record(path, placeholders, errors)

    validate_supersession(records, superseded, links, errors)
    validate_index(records, errors)
    if errors:
        print("ADR validation failed:\n- " + "\n- ".join(errors), file=sys.stderr)
        return 1
    print(f"Validated {len(records)} ADRs and their index.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
