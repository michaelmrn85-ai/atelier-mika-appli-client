#!/bin/bash
# Autorisations et nom de l'appli dans le manifeste Android généré par « flutter create »
# (sans la permission INTERNET, la version « release » ne peut joindre aucun serveur)
set -e
cd appli
f=android/app/src/main/AndroidManifest.xml
grep -q 'android.permission.INTERNET' "$f" || sed -i '0,/<application/s##<uses-permission android:name="android.permission.INTERNET"/>\n    <application#' "$f"
# Google Play : l'appli choisit les fichiers avec le sélecteur du système (aucun accès à la galerie) : on retire les autorisations photos/vidéos que des modules ajoutent
grep -q 'xmlns:tools' "$f" || sed -i '0,/<manifest /s##<manifest xmlns:tools="http://schemas.android.com/tools" #' "$f"
for perm in READ_MEDIA_IMAGES READ_MEDIA_VIDEO READ_MEDIA_AUDIO READ_EXTERNAL_STORAGE WRITE_EXTERNAL_STORAGE; do
  grep -q "tools:node=\"remove\".*$perm\|$perm.*tools:node=\"remove\"" "$f" || sed -i "0,/<application/s##<uses-permission android:name=\"android.permission.$perm\" tools:node=\"remove\"/>\n    <application#" "$f"
done
sed -i 's#android:label="[^"]*"#android:label="Atelier Mika"#' "$f"
# Icône des notifications reçues quand l'appli est fermée : le M blanc (drawable ic_stat_m) au lieu de l'icône colorée de l'appli
grep -q 'default_notification_icon' "$f" || sed -i 's#</application>#    <meta-data android:name="com.google.firebase.messaging.default_notification_icon" android:resource="@drawable/ic_stat_m"/>\n    </application>#' "$f"
grep -n 'INTERNET\|android:label' "$f"
# Mailing « Associations 2027 » : le lien de l'e-mail (ateliermika://asso/<id>) ouvre l'appli si elle est installée
grep -q 'android:scheme="ateliermika"' "$f" || sed -i '0,/<\/activity>/s##    <intent-filter>\n                <action android:name="android.intent.action.VIEW"/>\n                <category android:name="android.intent.category.DEFAULT"/>\n                <category android:name="android.intent.category.BROWSABLE"/>\n                <data android:scheme="ateliermika" android:host="asso"/>\n            </intent-filter>\n            <meta-data android:name="flutter_deeplinking_enabled" android:value="false"/>\n        </activity>#' "$f"
grep -n 'ateliermika' "$f"
