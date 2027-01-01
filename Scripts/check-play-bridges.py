#!/usr/bin/env python3
"""Compiles AndroidKit's bridges to Google's Play and Firebase libraries, and checks the Swift calls to them.

The bridges in Android/java-play are compiled into an app only when it lists their library in its Gradle
DEPENDENCIES, so no ordinary build compiles them. This script downloads the libraries' AARs named below from
Google's Maven repository (checking each one's SHA-256), compiles every bridge with Android/java's PlayLibraries
against them and android.jar, and checks that each `call("<Bridge>", "<operation>"` in Sources/ names a public static
`<operation>(Activity, long, JSONObject)` of that bridge, and each `isAvailable("<Bridge>")` a bridge, as
PlayLibraries finds them by reflection at run time.

The downloads are kept in .build/play-aars. The JDK is JAVA_HOME's or the one on PATH. To move a bridge to a newer
library, change its version in Android/java-play/dependencies.txt and here, with the new file's SHA-256.

Usage: check-play-bridges.py [android.jar]   (default: the newest platform in ANDROID_HOME or ~/Library/Android/sdk)
"""
import glob
import hashlib
import os
import re
import subprocess
import sys
import tempfile
import urllib.request
import zipfile

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
cache = os.path.join(root, ".build", "play-aars")
maven = "https://dl.google.com/dl/android/maven2"

# The libraries the bridges compile against: those in dependencies.txt, and the Play services ones they use.
AARS = {
    "com.google.android.play:review:2.0.2": "1602026678231dba0f7482d1244e45ff83d9ff22fc8b6d6be8961228ac7a32dd",
    "com.android.billingclient:billing:9.2.1": "6b337b7c7231ac09fa0eb60d7dba45d4f33f1912875192d2a5ec282c136ddbbb",
    "com.google.android.play:integrity:1.7.0": "b6bd5b7e589635bdf8d25ac6375f444cff1e77964b771da382c51cd2986b54cd",
    "com.google.android.play:age-signals:0.0.6": "d4cd5e5db6b53f3c51b784bd9ae648b1a2b4eb51b5d9b5dee276809bf0a8e36d",
    "com.google.android.gms:play-services-wallet:20.0.0": "95893fcdda3c5391ee8c49115238369623fade96f86df4cbe83728a867466e58",
    "androidx.credentials:credentials:1.6.0": "9051922592ee3c92370ce3f942d66661f1e9050ac5b370932c71f0a380acf227",
    "com.google.firebase:firebase-messaging:26.0.3": "ba602eaf3086ec20423470d32936899e00ce18ef981bf64c658c7a6c0869a886",
    "com.google.firebase:firebase-common:22.0.1": "33c4cbac4692f61c49ec5dde9111ae0a295e6c0e7f0c3d722498edd67947995c",
    "com.google.android.gms:play-services-tasks:18.4.1": "e8e3a012e50209f80ce2d988ad3b31927d20fee155d0b6538859bc0d903673d2",
    "com.google.android.gms:play-services-basement:18.9.0": "c6ed7236b1b3ce0296b508a5c0a09108fd52d83559d35cad2639505cd04ab255",
    "com.google.android.gms:play-services-base:18.11.1": "07f3a7cc24ecaed8b59b5f9ee909a7d7ced547984554ef31e84ac6efeb26b3ad",
}


def android_jar():
    if len(sys.argv) > 1:
        return sys.argv[1]
    sdk = os.path.expanduser(os.environ.get("ANDROID_HOME") or "~/Library/Android/sdk")
    jars = sorted(glob.glob(os.path.join(sdk, "platforms", "android-*", "android.jar")),
                  key=lambda p: int(re.sub(r"\D", "", os.path.basename(os.path.dirname(p))) or 0))
    if not jars:
        sys.exit(f"No platforms/android-*/android.jar in {sdk}: install a platform or pass android.jar")
    return jars[-1]


def tool(name):
    home = os.environ.get("JAVA_HOME")
    return os.path.join(home, "bin", name) if home else name


def classes_jar(coordinate, sha256):
    """The AAR's classes.jar, downloaded once."""
    group, name, version = coordinate.split(":")
    aar = os.path.join(cache, f"{name}-{version}.aar")
    if not os.path.exists(aar):
        os.makedirs(cache, exist_ok=True)
        url = f"{maven}/{group.replace('.', '/')}/{name}/{version}/{name}-{version}.aar"
        with urllib.request.urlopen(url, timeout=120) as response:
            data = response.read()
        if hashlib.sha256(data).hexdigest() != sha256:
            sys.exit(f"{url} doesn't have the expected SHA-256")
        with open(aar + ".part", "wb") as file:
            file.write(data)
        os.replace(aar + ".part", aar)
    with open(aar, "rb") as file:
        if hashlib.sha256(file.read()).hexdigest() != sha256:
            sys.exit(f"{aar} doesn't have the expected SHA-256: delete it to download it again")
    jar = os.path.join(cache, f"{name}-{version}.jar")
    if not os.path.exists(jar):
        with zipfile.ZipFile(aar) as archive, open(jar, "wb") as out:
            out.write(archive.read("classes.jar"))
    return jar


def bridges():
    """Each `# bridge <folder> <group:name>` line of dependencies.txt."""
    with open(os.path.join(root, "Android", "java-play", "dependencies.txt")) as file:
        return [line.split()[2:4] for line in file if line.startswith("# bridge ")]


def main():
    jar = android_jar()
    classpath = os.pathsep.join([jar] + [classes_jar(c, s) for c, s in AARS.items()])
    pinned = {c.rsplit(":", 1)[0] for c in AARS}
    problems = []
    with tempfile.TemporaryDirectory() as out:
        operations = {}
        for folder, library in bridges():
            if library not in pinned:
                problems.append(f"dependencies.txt: {library} (bridge {folder}) has no AAR pinned in this script")
                continue
            sources = glob.glob(os.path.join(root, "Android", "java-play", folder, "**", "*.java"), recursive=True)
            sources.append(os.path.join(root, "Android", "java", "com", "soumyamahunt", "androidkit", "PlayLibraries.java"))
            built = os.path.join(out, folder)
            compiled = subprocess.run([tool("javac"), "--release", "11", "-nowarn", "-Xlint:none", "-classpath", classpath,
                                       "-d", built] + sources, capture_output=True, text=True)
            if compiled.returncode:
                problems.append(f"Android/java-play/{folder} doesn't compile:\n{compiled.stderr}")
                continue
            for path in glob.glob(os.path.join(built, "com", "soumyamahunt", "androidkit", "play", "*.class")):
                name = os.path.basename(path)[:-6]
                if "$" in name:
                    continue
                listing = subprocess.run([tool("javap"), "-public", "-classpath", built, f"com.soumyamahunt.androidkit.play.{name}"],
                                         capture_output=True, text=True, check=True).stdout
                operations.setdefault(name, set()).update(re.findall(
                    r"public static void (\w+)\(android\.app\.Activity, long, org\.json\.JSONObject\)", listing))
                if "public static boolean isAvailable(android.content.Context)" in listing:
                    operations[name].add("isAvailable")

        calls = 0
        for path in glob.glob(os.path.join(root, "Sources", "**", "*.swift"), recursive=True):
            with open(path) as file:
                text = file.read()
            where = os.path.relpath(path, root)
            for bridge, operation in re.findall(r'\.call\("(\w+)", "(\w+)"', text):
                calls += 1
                if bridge not in operations:
                    problems.append(f"{where}: no bridge {bridge} in Android/java-play")
                elif operation not in operations[bridge]:
                    problems.append(f"{where}: {bridge} has no public static {operation}(Activity, long, JSONObject)")
            for bridge in re.findall(r'isAvailable\("(\w+)"\)', text):
                calls += 1
                if "isAvailable" not in operations.get(bridge, set()):
                    problems.append(f"{where}: {bridge} has no public static isAvailable(Context)")
    print(f"Compiled {len(bridges())} Play library bridges and checked {calls} Swift calls to them: {len(problems)} problem(s)")
    for problem in problems:
        print(problem)
    sys.exit(1 if problems else 0)


main()
