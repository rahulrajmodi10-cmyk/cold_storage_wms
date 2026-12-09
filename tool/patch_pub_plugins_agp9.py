import os, glob, re

# AGP 9 removed the external Kotlin plugin for Android projects:
#   * "apply plugin: 'kotlin-android'" (and the KTS equivalents) must go.
#   * "kotlinOptions { ... }" on the android extension no longer exists.
# Older Flutter plugins still contain both. This script strips them from
# the pub-cache copies so the AGP 9 built-in Kotlin support compiles the
# plugins' Kotlin sources instead.
#
# kotlinOptions blocks are removed with a brace-counting scanner (not a
# regex): some plugins nest closures inside kotlinOptions, e.g.
#   kotlinOptions {
#       tasks.withType(KotlinCompile).configureEach {
#           kotlinOptions.jvmTarget = "1.8"
#       }
#   }
# A lazy regex would stop at the inner closing brace and leave a stray
# "}" behind, corrupting the build script.
#
# Everything else (lintOptions, compileSdkVersion, minSdkVersion, the
# kotlin-gradle-plugin classpath, ...) is left untouched: AGP 9.3 still
# accepts those deprecated forms, as proven by the plugins that evaluate
# successfully once the two items above are removed.


def remove_kotlin_options_blocks(text):
    """Remove every `kotlinOptions { ... }` block, honoring nested braces."""
    pattern = re.compile(r"\bkotlinOptions\s*\{")
    out = []
    pos = 0
    while True:
        m = pattern.search(text, pos)
        if not m:
            out.append(text[pos:])
            break
        out.append(text[pos:m.start()])
        depth = 0
        i = m.end() - 1  # at the opening brace
        while i < len(text):
            ch = text[i]
            nxt = text[i + 1] if i + 1 < len(text) else ""
            if ch == "/" and nxt == "/":
                # line comment: skip to newline
                nl = text.find("\n", i)
                i = len(text) if nl == -1 else nl
                continue
            if ch == "/" and nxt == "*":
                end = text.find("*/", i + 2)
                i = len(text) if end == -1 else end + 2
                continue
            if ch in ("'", '"'):
                # string literal: skip to closing quote (honoring escapes)
                quote = ch
                i += 1
                while i < len(text):
                    if text[i] == "\\":
                        i += 2
                        continue
                    if text[i] == quote:
                        break
                    i += 1
                i += 1
                continue
            if ch == "{":
                depth += 1
            elif ch == "}":
                depth -= 1
                if depth == 0:
                    i += 1
                    break
            i += 1
        # swallow one trailing newline so no blank line is left behind
        if i < len(text) and text[i] == "\n":
            i += 1
        pos = i
    return "".join(out)


def patch(text):
    s = text
    # Groovy: apply plugin: 'kotlin-android' / "org.jetbrains.kotlin.android"
    s = re.sub(r"(?m)^\s*apply\s+plugin\s*:\s*['\"]kotlin-android['\"]\s*$\n?", "", s)
    s = re.sub(r"(?m)^\s*apply\s+plugin\s*:\s*['\"]org\.jetbrains\.kotlin\.android['\"]\s*$\n?", "", s)
    # Kotlin DSL: id("org.jetbrains.kotlin.android") ... / alias(libs.plugins.kotlin.android)
    s = re.sub(r"(?m)^\s*id\s*\(?['\"]org\.jetbrains\.kotlin\.android['\"]\)?[^\n]*$\n?", "", s)
    s = re.sub(r"(?m)^\s*alias\s*\(\s*libs\.plugins\.kotlin\.android\s*\)[^\n]*$\n?", "", s)
    # android { kotlinOptions { ... } } -- removed in AGP 9
    s = remove_kotlin_options_blocks(s)
    return s


def main():
    pub = os.path.expanduser("~/.pub-cache/hosted/pub.dev")
    changed = []
    for pat in ["*/android/build.gradle", "*/android/build.gradle.kts"]:
        for p in sorted(glob.glob(os.path.join(pub, pat))):
            with open(p, errors="ignore") as f:
                s = f.read()
            s2 = patch(s)
            if s2 != s:
                # Removing whole blocks must preserve overall brace balance.
                assert (s.count("{") - s.count("}")) == (s2.count("{") - s2.count("}")), p
                with open(p, "w") as f:
                    f.write(s2)
                changed.append(p)
    print("patched", len(changed))
    for c in changed:
        print(" -", c)


if __name__ == "__main__":
    main()
