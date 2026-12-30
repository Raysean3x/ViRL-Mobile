import re
from pathlib import Path

PROJECT = Path("Moblin.xcodeproj/project.pbxproj")


def main():
    text = PROJECT.read_text(encoding="utf-8")
    target = re.search(
        r"(\w{24}) /\* MoblinWatch \*/ = \{\s*isa = PBXNativeTarget;", text
    )
    if target is None:
        raise SystemExit("The watch app is not in the project")
    dependency = re.search(
        r"(\w{24}) /\* PBXTargetDependency \*/ = \{\s*isa = PBXTargetDependency;"
        r"(?:(?!\};).)*?target = " + target[1],
        text,
        re.DOTALL,
    )
    if dependency is None:
        raise SystemExit("The app does not depend on the watch app")
    text, dependencies = re.subn(
        rf"\t+{dependency[1]} /\* PBXTargetDependency \*/,\n", "", text
    )
    text, embeds = re.subn(
        r"\t+\w{24} /\* Embed Watch Content \*/,\n", "", text
    )
    if dependencies != 1 or embeds != 1:
        raise SystemExit(f"Unexpected project: {dependencies}, {embeds}")
    PROJECT.write_text(text, encoding="utf-8")
    print("The watch app is left out")


if __name__ == "__main__":
    main()
