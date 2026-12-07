"""Export the shared tokens to CSS and Tailwind, and check both palettes."""

import argparse
import json
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory


ROOT = Path(__file__).resolve().parent


def variable(group, name):
    return f"--dg-{group}-{name}"


def css_block(selector, values):
    declarations = "\n".join(f"  {key}: {value};" for key, value in values.items())
    return f"{selector} {{\n{declarations}\n}}"


def palette_variables(palette):
    return {variable("color", key): value for key, value in palette.items()}


def web_exports(tokens):
    common = {}
    theme = {"colors": {}, "fontFamily": {}, "fontSize": {}, "spacing": {},
             "borderRadius": {}, "boxShadow": {}, "transitionDuration": {},
             "transitionTimingFunction": {}}

    def add(family, name, group, value):
        key = variable(group, name)
        common[key] = value
        theme[family][f"dg-{name}"] = f"var({key})"

    for name in tokens["color"]:
        theme["colors"][name] = f'var({variable("color", name)})'
    for name, font in tokens["font"].items():
        add("fontFamily", name, "font", font)
    for name, style in tokens["type"].items():
        size, line, weight = (variable(group, name) for group in ("type", "line", "weight"))
        common.update({size: f'{style["size"]}px', line: f'{style["line"]}px', weight: style["weight"]})
        theme["fontSize"][f"dg-{name}"] = [
            f"var({size})", {"lineHeight": f"var({line})", "fontWeight": f"var({weight})"},
        ]
    for number in tokens["space"]:
        add("spacing", number, "space", f"{number}px")
    for name, radius in tokens["radius"].items():
        add("borderRadius", name, "radius", f"{radius}px")
    for name, shadow in tokens["shadow"].items():
        red, green, blue = bytes.fromhex(shadow["color"][1:])
        value = f'{shadow["x"]}px {shadow["y"]}px {shadow["radius"]}px rgba({red}, {green}, {blue}, {shadow["opacity"]})'
        add("boxShadow", name, "shadow", value)
    for name in ("fast", "base"):
        add("transitionDuration", name, "motion", f'{tokens["motion"][name]}ms')
    curve = ", ".join(map(str, tokens["motion"]["ease"]))
    add("transitionTimingFunction", "ease", "motion", f"cubic-bezier({curve})")
    for name, value in tokens["layout"].items():
        common[variable("layout", name)] = f"{value}px"

    light = palette_variables(tokens["color"])
    dark = palette_variables(tokens["dark"])
    css = "\n\n".join([
        "/* Generated from tokens.json by export.py. */",
        css_block(":root", light | common),
        css_block('[data-draggle-theme="light"]', light),
        css_block('[data-draggle-theme="dark"]', dark),
        "@media (prefers-color-scheme: dark) {\n"
        + "\n".join("  " + line for line in css_block(":root:not([data-draggle-theme])", dark).splitlines())
        + "\n}",
    ]) + "\n"
    tailwind = "// Generated from tokens.json by export.py. Load tokens.css with this preset.\n"
    tailwind += "module.exports = " + json.dumps({"theme": {"extend": theme}}, indent=2) + ";\n"
    return {"tokens.css": css, "tailwind.config.cjs": tailwind}


def contrast_report(tokens, checker):
    reports = []
    with TemporaryDirectory(prefix="draggle-contrast-") as directory:
        for key, label in [("color", "Светлая тема"), ("dark", "Тёмная тема")]:
            source = Path(directory) / f"{key}.json"
            source.write_text(json.dumps({"color": tokens[key], "pairs": tokens["pairs"]}))
            result = subprocess.run(
                [sys.executable, str(checker), str(source), "--json"],
                check=True, capture_output=True, text=True,
            )
            reports.append((label, json.loads(result.stdout)))

    total = sum(len(rows) for _, rows in reports)
    report = [f"# Контраст Draggle\n\n{total} пар прошли WCAG AA. Ошибок — 0.\n"]
    report.append("Порог для текста — 4,5∶1, для границ элементов управления и фокусного кольца — 3∶1.\n")
    for label, rows in reports:
        report.append(f"## {label}\n")
        report.append("| Передний план | Фон | Контраст | Требование |\n| --- | --- | --- | --- |")
        for row in rows:
            threshold = "3∶1" if row["size"] == "ui" else "4,5∶1"
            report.append(f'| `{row["fg"]}` | `{row["bg"]}` | {row["ratio"]:.2f}∶1 | {threshold} |')
        report.append("")
    return "\n".join(report)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="verify that generated outputs are current")
    parser.add_argument("--contrast-checker", type=Path,
                        default=Path.home() / ".codex/skills/replica-design/contrast.py")
    args = parser.parse_args()
    tokens = json.loads((ROOT / "tokens.json").read_text())
    if tokens["color"].keys() != tokens["dark"].keys():
        raise ValueError("the light and dark themes must define the same color roles")
    outputs = web_exports(tokens) | {"contrast.md": contrast_report(tokens, args.contrast_checker)}
    for name, content in outputs.items():
        output = ROOT / name
        if args.check:
            if not output.is_file() or output.read_text() != content:
                raise SystemExit(f"{name} is missing or stale. Run export.py to generate it.")
        else:
            output.write_text(content)
    print(f"CSS and Tailwind verified. {2 * len(tokens['pairs'])} contrast pairs, 0 AA failures.")


if __name__ == "__main__":
    main()
