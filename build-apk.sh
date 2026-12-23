#!/usr/bin/env bash
# Build MazeDash APK from the command line (no Gradle needed).
# Requires: JDK 17 (JAVA_HOME) and Android SDK build-tools 34 + platform 34
# (ANDROID_SDK_ROOT or ANDROID_HOME).
set -euo pipefail
cd "$(dirname "$0")"

JAVA_HOME="${JAVA_HOME:?Set JAVA_HOME to a JDK 17}"
export PATH="$JAVA_HOME/bin:$PATH"   # d8/apksigner launchers call plain `java`
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:?Set ANDROID_SDK_ROOT to your Android SDK}}"
BT="$SDK/build-tools/34.0.0"
ANDROID_JAR="$SDK/platforms/android-34/android.jar"
APP=app/src/main
BUILD=build
APK="$BUILD/MazeDash-v1.0.apk"

KEYSTORE="${KEYSTORE:-debug.keystore}"
KEY_ALIAS="${KEY_ALIAS:-androiddebugkey}"
KEYSTORE_PASS="${KEYSTORE_PASS:-android}"
KEY_PASS="${KEY_PASS:-android}"

rm -rf "$BUILD"
mkdir -p "$BUILD/gen" "$BUILD/classes" "$BUILD/dex"

echo "== Resources =="
"$BT/aapt2" compile --dir "$APP/res" -o "$BUILD/res.zip"
"$BT/aapt2" link -o "$BUILD/unsigned.apk" \
  -I "$ANDROID_JAR" \
  --manifest "$APP/AndroidManifest.xml" \
  -A "$APP/assets" \
  --java "$BUILD/gen" \
  "$BUILD/res.zip"

echo "== Java =="
"$JAVA_HOME/bin/javac" -source 8 -target 8 -bootclasspath "$ANDROID_JAR" \
  -d "$BUILD/classes" \
  "$BUILD/gen/com/minhas/mazedash/R.java" \
  "$APP/java/com/minhas/mazedash/MainActivity.java"

echo "== Dex =="
"$BT/d8" --lib "$ANDROID_JAR" --output "$BUILD/dex" \
  $(find "$BUILD/classes" -name '*.class')

# Add classes.dex to the APK
(cd "$BUILD/dex" && zip -q ../unsigned.apk classes.dex)

echo "== Align & sign =="
"$BT/zipalign" -f 4 "$BUILD/unsigned.apk" "$BUILD/aligned.apk"
if [ ! -f "$KEYSTORE" ]; then
  echo "Creating local debug keystore (git-ignored, do not commit)"
  "$JAVA_HOME/bin/keytool" -genkeypair -keystore "$KEYSTORE" \
    -alias "$KEY_ALIAS" -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass "$KEYSTORE_PASS" -keypass "$KEY_PASS" \
    -dname "CN=Android Debug,O=Android,C=US"
fi
"$BT/apksigner" sign --ks "$KEYSTORE" --ks-key-alias "$KEY_ALIAS" \
  --ks-pass "pass:$KEYSTORE_PASS" --key-pass "pass:$KEY_PASS" \
  --out "$APK" "$BUILD/aligned.apk"
"$BT/apksigner" verify "$APK"
echo "Built $APK"
