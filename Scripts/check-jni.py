#!/usr/bin/env python3
"""Checks that every Java method the Swift sources look up through JNI exists with that signature.

Runs on the host, with a JDK and the Android SDK. AndroidKit's Swift code names Java methods as string pairs, a
name and a JNI descriptor (`"getCurrentLocation", "(Landroid/app/Activity;J)V"`), in calls like `callStatic` and
`method` and in `registerNatives` tables. A pair that matches no method only fails at run time on a device, where
the lookup returns null and the feature silently does nothing. This script compiles Android/java against
android.jar, lists the methods of those classes and of android.jar with javap, and reports each pair in Sources/
whose name exists but whose descriptor doesn't, and each name that exists nowhere. Natives registered from Swift
must be declared `native` in AndroidKit's Java.

It matches a pair against every method of every class: it doesn't check that the method belongs to the class the
Swift code looks it up on, or that a static lookup finds a static method, so a common pair such as "close", "()V"
looked up on the wrong class still passes.

The JDK is JAVA_HOME's, else the one on PATH, else (on macOS) the one /usr/libexec/java_home finds.

Usage: check-jni.py [android.jar]   (default: the newest platform in ANDROID_HOME or ~/Library/Android/sdk)
"""
import glob
import os
import re
import subprocess
import sys
import tempfile
import zipfile

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def android_jar():
    if len(sys.argv) > 1:
        return sys.argv[1]
    sdk = os.path.expanduser(os.environ.get("ANDROID_HOME") or "~/Library/Android/sdk")
    jars = sorted(glob.glob(os.path.join(sdk, "platforms", "android-*", "android.jar")),
                  key=lambda p: int(re.sub(r"\D", "", os.path.basename(os.path.dirname(p))) or 0))
    if not jars:
        sys.exit(f"No platforms/android-*/android.jar in {sdk}: install a platform or pass android.jar")
    return jars[-1]


def works(command):
    try:
        return subprocess.run(command + ["-version"], capture_output=True).returncode == 0
    except OSError:
        return False


def find_java_home():
    home = os.environ.get("JAVA_HOME")
    if home:
        return home
    if works(["javac"]):  # macOS's /usr/bin/javac is a stub that fails without a JDK
        return None
    if os.path.exists("/usr/libexec/java_home"):
        found = subprocess.run(["/usr/libexec/java_home"], capture_output=True, text=True)
        if found.returncode == 0 and works([os.path.join(found.stdout.strip(), "bin", "javac")]):
            return found.stdout.strip()
    sys.exit("No JDK found: set JAVA_HOME to one (for example JAVA_HOME=$(brew --prefix openjdk@17) make check-jni)")


java_home = None


def tool(name):
    return os.path.join(java_home, "bin", name) if java_home else name


member = re.compile(r"^\s*(?P<mods>(?:[\w$.<>\[\], ?]+ )*?)(?P<name>[\w$<>.]+)\(.*\)(?: throws [\w$., ]+)?;$")


def methods(classpath, classes):
    """{(name, descriptor): native?} for the classes, read from javap -s -p."""
    found = {}
    for start in range(0, len(classes), 400):
        out = subprocess.run([tool("javap"), "-s", "-p", "-cp", classpath] + classes[start:start + 400],
                             check=True, capture_output=True, text=True).stdout.splitlines()
        for line, nxt in zip(out, out[1:]):
            m = member.match(line)
            d = nxt.strip()
            if m and d.startswith("descriptor: ("):
                name = m.group("name")
                if "." in name:  # a constructor is printed with its class's full name
                    name = "<init>"
                key = (name, d[len("descriptor: "):])
                found[key] = found.get(key, False) or " native " in f" {m.group('mods')} "
    return found


def main():
    global java_home
    java_home = find_java_home()
    jar = android_jar()
    with tempfile.TemporaryDirectory() as out:
        sources = sorted(glob.glob(os.path.join(root, "Android", "java", "**", "*.java"), recursive=True))
        if subprocess.run([tool("javac"), "--release", "11", "-nowarn", "-classpath", jar, "-d", out] + sources).returncode:
            sys.exit("Android/java doesn't compile against " + jar)
        ours = sorted(os.path.relpath(p, out)[:-6].replace(os.sep, ".")
                      for p in glob.glob(os.path.join(out, "**", "*.class"), recursive=True))
        kit = methods(out, ours)
    with zipfile.ZipFile(jar) as z:
        framework_classes = [n[:-6].replace("/", ".") for n in z.namelist()
                             if n.endswith(".class") and n.startswith(("android/", "java/", "javax/", "dalvik/"))]
    framework = methods(jar, framework_classes)
    known = {**framework, **kit}
    names = {name for name, _ in known}

    pair = re.compile(r'"([A-Za-z_$<][\w$<>]*)"\s*,\s*"(\([^"]*\)[^"]+)"')
    native_table = re.compile(r'\(\s*"([\w$]+)"\s*,\s*"(\([^"]*\)[^"]+)"\s*,\s*unsafeBitCast')
    problems = []
    checked = 0
    for path in sorted(glob.glob(os.path.join(root, "Sources", "**", "*.swift"), recursive=True)):
        text = open(path, encoding="utf-8").read()
        natives = {m.span() for m in native_table.finditer(text)}
        for m in pair.finditer(text):
            name, descriptor = m.groups()
            line = text.count("\n", 0, m.start()) + 1
            where = f"{os.path.relpath(path, root)}:{line}"
            checked += 1
            is_native = any(s <= m.start() < e for s, e in natives)
            if is_native:
                if not kit.get((name, descriptor)):
                    problems.append(f"{where}: native {name}{descriptor} isn't declared native in Android/java")
            elif "\\(" in descriptor:
                # A class name interpolated in Swift (`L\(cls.name);`) matches any class.
                parts = re.split(r"\\\(.*?\)", descriptor)
                shape = re.compile("[^;]+".join(re.escape(part) for part in parts) + "$")
                if not any(n == name and shape.match(d) for n, d in known):
                    problems.append(f"{where}: {name}{descriptor}: no method of that name has that shape")
            elif (name, descriptor) not in known:
                hint = "no method has that name" if name not in names else "no method of that name has that signature"
                problems.append(f"{where}: {name}{descriptor}: {hint}")
    for p in problems:
        print(p)
    print(f"Checked {checked} JNI method lookups against {len(kit)} AndroidKit and {len(framework)} framework methods: "
          f"{len(problems)} problem(s)")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
