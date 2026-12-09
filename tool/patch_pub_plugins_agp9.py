import os, glob, re
pub = os.path.expanduser('~/.pub-cache/hosted/pub.dev')
changed = []
for pat in ['*/android/build.gradle', '*/android/build.gradle.kts']:
    for p in glob.glob(os.path.join(pub, pat)):
        s = open(p, errors='ignore').read()
        s2 = s
        # remove kotlin-android plugin application
        s2 = re.sub(r"(?m)^\s*apply\s+plugin\s*:\s*['\"]kotlin-android['\"]\s*$\n?", '', s2)
        s2 = re.sub(r"(?m)^\s*apply\s+plugin\s*:\s*['\"]org.jetbrains.kotlin.android['\"]\s*$\n?", '', s2)
        s2 = re.sub(r"(?m)^\s*id\s*\(?['\"]org\.jetbrains\.kotlin\.android['\"]\)?[^\n]*$\n?", '', s2)
        s2 = re.sub(r"(?m)^\s*alias\s*\(\s*libs\.plugins\.kotlin\.android\s*\)[^\n]*$\n?", '', s2)

        # AGP 9+ has built-in Kotlin; kotlinOptions on android extension may fail in some plugin scripts.
        # Replace common kotlinOptions { jvmTarget = '17' } / "17" with kotlin { compilerOptions { ... } } is messy.
        # Safest minimal fix: wrap kotlinOptions blocks by removing them.
        s2 = re.sub(r"(?ms)^\s*kotlinOptions\s*\{.*?^\s*\}\s*\n?", '', s2)

        if s2 != s:
            open(p, 'w').write(s2)
            changed.append(p)
print('patched', len(changed))
for c in changed[:30]:
    print(' -', c)
