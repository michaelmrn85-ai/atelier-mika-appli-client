#!/bin/bash
# Notifications locales : « desugaring » Java exigé par flutter_local_notifications + autorisation d'afficher des notifications
set -e
cd appli
m=android/app/src/main/AndroidManifest.xml
grep -q 'POST_NOTIFICATIONS' "$m" || sed -i '0,/<application/s##<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n    <application#' "$m"
f=android/app/build.gradle.kts
if [ -f "$f" ]; then
  sed -i '0,/compileOptions {/s##compileOptions {\n        isCoreLibraryDesugaringEnabled = true#' "$f"
  printf '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n' >> "$f"
else
  f=android/app/build.gradle
  sed -i '0,/compileOptions {/s##compileOptions {\n        coreLibraryDesugaringEnabled true#' "$f"
  printf '\ndependencies {\n    coreLibraryDesugaring "com.android.tools:desugar_jdk_libs:2.1.4"\n}\n' >> "$f"
fi
grep -n 'esugar' "$f"; grep -n 'POST_NOTIFICATIONS' "$m"
