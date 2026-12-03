#!/usr/bin/env bash
# ============================================================
#  scaffold_apk.sh — генератор Android-проекта, который собирает APK
#  По умолчанию: WebView-обёртка вокруг сайта (легко превратить
#  в оффлайн-приложение, заменив MainActivity на свой экран).
#
#  НАСТРОЙКА (3 переменные ниже) -> chmod +x -> ./scaffold_apk.sh
# ============================================================
set -euo pipefail

APP_NAME="My Web App"          # название в лончере
START_URL="https://example.com" # что открывать
PKG="com.example.webapp"        # package / applicationId
DIR="webapp-apk"

PKG_PATH="${PKG//.//}"
GRADLE_VER="8.7"
COMPILE_SDK="34"
MIN_SDK="24"
AGP_VER="8.5.0"
KOTLIN_VER="1.9.24"

rm -rf "$DIR"
mkdir -p "$DIR"

w() { mkdir -p "$(dirname "$1")"; cat > "$1"; }

# ---------------- Gradle ----------------
w "$DIR/settings.gradle.kts" <<'EOF'
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "webapp"
include(":app")
EOF

w "$DIR/build.gradle.kts" <<EOF
plugins {
    id("com.android.application") version "$AGP_VER" apply false
    id("org.jetbrains.kotlin.android") version "$KOTLIN_VER" apply false
}
EOF

w "$DIR/gradle.properties" <<'EOF'
org.gradle.jvmargs=-Xmx2g -Dfile.encoding=UTF-8
org.gradle.caching=true
android.useAndroidX=true
android.nonTransitiveRClass=true
kotlin.code.style=official
EOF

w "$DIR/.gitignore" <<'EOF'
.gradle/
build/
local.properties
release.jks
*.iml
.idea/
EOF

# ---------------- app module ----------------
w "$DIR/app/build.gradle.kts" <<EOF
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "$PKG"
    compileSdk = $COMPILE_SDK

    defaultConfig {
        applicationId = "$PKG"
        minSdk = $MIN_SDK
        targetSdk = $COMPILE_SDK
        versionCode = 1
        versionName = "1.0"
    }

    // Релизная подпись подхватывается из окружения (CI или локально).
    // Активируется только если задан KEYSTORE_B64.
    val hasKey = !System.getenv("KEYSTORE_B64").isNullOrBlank()
    signingConfigs {
        if (hasKey) {
            create("release") {
                storeFile = file(System.getenv("KEYSTORE_FILE") ?: "release.jks")
                storePassword = System.getenv("KEYSTORE_PASSWORD")
                keyAlias = System.getenv("KEY_ALIAS")
                keyPassword = System.getenv("KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            signingConfig = signingConfigs.findByName("release")
        }
        debug {
            applicationIdSuffix = ".debug"
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions { jvmTarget = "17" }
}

dependencies {
    implementation("androidx.appcompat:appcompat:1.7.0")
    implementation("com.google.android.material:material:1.12.0")
    implementation("androidx.activity:activity-ktx:1.9.0")
}
EOF

w "$DIR/app/proguard-rules.pro" <<'EOF'
# пусто: minify выключен
EOF

# ---------------- manifest ----------------
w "$DIR/app/src/main/AndroidManifest.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <uses-permission android:name="android.permission.INTERNET" />

    <application
        android:allowBackup="true"
        android:icon="@drawable/ic_launcher"
        android:label="@string/app_name"
        android:supportsRtl="true"
        android:theme="@style/Theme.WebApp"
        android:usesCleartextTraffic="true">

        <activity
            android:name=".MainActivity"
            android:configChanges="orientation|screenSize|keyboardHidden"
            android:exported="true"
            android:launchMode="singleTop">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
EOF

# ---------------- Kotlin ----------------
w "$DIR/app/src/main/java/$PKG_PATH/MainActivity.kt" <<'EOF'
package __PKG__

import android.annotation.SuppressLint
import android.os.Bundle
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.OnBackPressedCallback
import androidx.appcompat.app.AppCompatActivity

class MainActivity : AppCompatActivity() {

    private lateinit var web: WebView

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)

        web = findViewById(R.id.web)
        web.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            databaseEnabled = true
            useWideViewPort = true
            loadWithOverviewMode = true
        }
        web.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(
                view: WebView,
                request: WebResourceRequest
            ): Boolean = false
        }

        if (savedInstanceState != null) {
            web.restoreState(savedInstanceState)
        } else {
            web.loadUrl(START_URL)
        }

        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() {
                if (web.canGoBack()) {
                    web.goBack()
                } else {
                    isEnabled = false
                    onBackPressedDispatcher.onBackPressed()
                }
            }
        })
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        web.saveState(outState)
    }

    companion object {
        private const val START_URL = "__START_URL__"
    }
}
EOF

# ---------------- ресурсы ----------------
w "$DIR/app/src/main/res/layout/activity_main.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<FrameLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:layout_width="match_parent"
    android:layout_height="match_parent">

    <WebView
        android:id="@+id/web"
        android:layout_width="match_parent"
        android:layout_height="match_parent" />
</FrameLayout>
EOF

w "$DIR/app/src/main/res/values/strings.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">__APP_NAME__</string>
</resources>
EOF

w "$DIR/app/src/main/res/values/themes.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="Theme.WebApp" parent="Theme.Material3.DayNight.NoActionBar">
        <item name="android:statusBarColor">?attr/colorSurface</item>
    </style>
</resources>
EOF

w "$DIR/app/src/main/res/drawable/ic_launcher.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <path
        android:fillColor="#1E88E5"
        android:pathData="M0,0h108v108h-108z" />
    <path
        android:fillColor="#FFFFFF"
        android:pathData="M54,28l26,15v22l-26,15l-26,-15v-22z" />
</vector>
EOF

w "$DIR/app/src/main/res/xml/network_security_config.xml" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<network-security-config>
    <base-config cleartextTrafficPermitted="true" />
</network-security-config>
EOF

# ---------------- CI ----------------
w "$DIR/.github/workflows/build.yml" <<'EOF'
name: build-apk

on:
  push:
  workflow_dispatch:

jobs:
  build:
    runs-on: ubuntu-latest
    env:
      KEYSTORE_FILE: ${{ github.workspace }}/release.jks
      KEYSTORE_B64: ${{ secrets.KEYSTORE_B64 }}
      KEYSTORE_PASSWORD: ${{ secrets.KEYSTORE_PASSWORD }}
      KEY_ALIAS: ${{ secrets.KEY_ALIAS }}
      KEY_PASSWORD: ${{ secrets.KEY_PASSWORD }}
    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: '17'

      - name: Gradle 8.7
        run: |
          curl -sSLO https://services.gradle.org/distributions/gradle-8.7-bin.zip
          unzip -q gradle-8.7-bin.zip

      - name: Debug APK
        run: ./gradle-8.7/bin/gradle assembleDebug --no-daemon --stacktrace

      - uses: actions/upload-artifact@v4
        with:
          name: apk-debug
          path: app/build/outputs/apk/debug/*.apk
          if-no-files-found: error

      # --- релизная сборка (если заданы секреты) ---
      - name: Decode keystore
        if: env.KEYSTORE_B64 != ''
        run: echo "$KEYSTORE_B64" | base64 -d > release.jks

      - name: Release APK
        if: env.KEYSTORE_B64 != ''
        run: ./gradle-8.7/bin/gradle assembleRelease --no-daemon --stacktrace

      - uses: actions/upload-artifact@v4
        if: env.KEYSTORE_B64 != ''
        with:
          name: apk-release
          path: app/build/outputs/apk/release/*.apk
          if-no-files-found: error
EOF

w "$DIR/README.md" <<EOF
# $APP_NAME

Собрать APK:

\`\`\`bash
# 1) SDK + JDK 17
export ANDROID_SDK_ROOT=\${ANDROID_SDK_ROOT:-\$HOME/Android/Sdk}
sdkmanager "platforms;android-$COMPILE_SDK" "build-tools;$COMPILE_SDK.0.0" "platform-tools"
yes | sdkmanager --licenses

# 2) Gradle
curl -sSLO https://services.gradle.org/distributions/gradle-$GRADLE_VER-bin.zip
unzip -q gradle-$GRADLE_VER-bin.zip

# 3) Сборка
./gradle-$GRADLE_VER/bin/gradle assembleDebug
# -> app/build/outputs/apk/debug/app-debug.apk
\`\`\`

Установка: \`adb install -r app/build/outputs/apk/debug/app-debug.apk\`

Точка входа: \`app/src/main/java/$PKG_PATH/MainActivity.kt\`.
EOF

# ---------------- подстановки ----------------
grep -rl "__PKG__" "$DIR" | xargs -r sed -i "s|__PKG__|$PKG|g"
grep -rl "__START_URL__" "$DIR" | xargs -r sed -i "s|__START_URL__|$START_URL|g"
grep -rl "__APP_NAME__" "$DIR" | xargs -r sed -i "s|__APP_NAME__|$APP_NAME|g"

echo "Готово: $DIR"
echo "Дальше:"
echo "  push в GitHub -> Actions 'build-apk' -> скачать artifact apk-debug"
echo "  или локально: см. $DIR/README.md"
