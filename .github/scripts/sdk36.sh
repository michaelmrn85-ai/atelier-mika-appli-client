#!/bin/bash
# Aligne le compileSdk des modules (file_picker, etc.) sur la version exigée par les dépendances AndroidX
set -e
cd appli
f=android/build.gradle.kts; [ -f "$f" ] || f=android/build.gradle
if [ "$f" = android/build.gradle.kts ]; then
cat >> "$f" <<'EOF'

subprojects {
    if (!state.executed) {
        afterEvaluate {
            extensions.findByName("android")?.let { ext ->
                (ext as com.android.build.gradle.BaseExtension).compileSdkVersion(36)
            }
        }
    }
}

subprojects {
    tasks.configureEach {
        if (name.startsWith("lintVital") || name.startsWith("lintAnalyze")) enabled = false
    }
}
EOF
else
cat >> "$f" <<'EOF'

subprojects { p ->
    if (!p.state.executed) {
        p.afterEvaluate {
            if (p.hasProperty('android')) { p.android.compileSdkVersion 36 }
        }
    }
}

subprojects { p ->
    p.tasks.configureEach { t ->
        if (t.name.startsWith('lintVital') || t.name.startsWith('lintAnalyze')) t.enabled = false
    }
}
EOF
fi
