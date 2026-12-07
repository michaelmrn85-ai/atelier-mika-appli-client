#!/bin/bash
# Signature de publication : la clé vient des variables AM_KEYSTORE_FILE, AM_KEYSTORE_MDP, AM_KEY_ALIAS (secrets GitHub), jamais du dépôt
set -e
cd appli
f=android/app/build.gradle.kts
python3 - "$f" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
bloc = '''    signingConfigs {
        create("release") {
            storeFile = file(System.getenv("AM_KEYSTORE_FILE") ?: "")
            storePassword = System.getenv("AM_KEYSTORE_MDP")
            keyAlias = System.getenv("AM_KEY_ALIAS")
            keyPassword = System.getenv("AM_KEYSTORE_MDP")
        }
    }
'''
assert 'buildTypes {' in s, 'buildTypes introuvable'
s = s.replace('    buildTypes {', bloc + '    buildTypes {', 1)
s = s.replace('signingConfigs.getByName("debug")', 'signingConfigs.getByName("release")')
open(p, 'w').write(s)
PY
grep -n 'signingConfig' "$f"
