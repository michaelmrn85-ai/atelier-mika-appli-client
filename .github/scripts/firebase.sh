#!/bin/bash
# Firebase (notifications instantanées) : fichier google-services.json (secret GitHub) + plugin Gradle « google-services »
# Usage : firebase.sh <dossier de l'appli>   (variable d'environnement FIREBASE_JSON = contenu du fichier)
set -e
cd "$1"
if [ -z "$FIREBASE_JSON" ]; then echo "FIREBASE_JSON absent : notifications instantanées non incluses"; exit 0; fi
printf '%s' "$FIREBASE_JSON" > android/app/google-services.json
s=android/settings.gradle.kts; a=android/app/build.gradle.kts
if [ -f "$s" ]; then
  sed -i '/id("com.android.application")/a\    id("com.google.gms.google-services") version "4.4.3" apply false' "$s"
  sed -i '0,/id("com.android.application")/s##id("com.android.application")\n    id("com.google.gms.google-services")#' "$a"
else
  s=android/settings.gradle; a=android/app/build.gradle
  sed -i "/id \"com.android.application\"/a\\    id \"com.google.gms.google-services\" version \"4.4.3\" apply false" "$s"
  sed -i "0,/id \"com.android.application\"/s##id \"com.android.application\"\\n    id \"com.google.gms.google-services\"#" "$a"
fi
grep -n 'google-services' "$s" "$a"
