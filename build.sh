#!/usr/bin/env bash
# يبني تطبيقين APK: لوحة المدير وبرنامج المندوب، ويجهز ملف التحقق assetlinks.json
set -euo pipefail
OWNER="${GITHUB_REPOSITORY_OWNER:?}"
SITE="https://${OWNER,,}.github.io"
ROOT="$PWD"; W="$(mktemp -d)"; cd "$W"
mkdir -p app/src/main/res/values app/src/admin/res/drawable app/src/rep/res/drawable
RAW="https://raw.githubusercontent.com/$OWNER/mandoub/main"
curl -fsSL "$RAW/admin.png" -o app/src/admin/res/drawable/ic_app.png
curl -fsSL "$RAW/rep.png" -o app/src/rep/res/drawable/ic_app.png

# مفتاح التوقيع يتولد هنا ولا ينحفظ في المستودع
PASS="$(openssl rand -hex 16)"; export PASS
keytool -genkeypair -keystore key.jks -storetype PKCS12 -alias app -keyalg RSA -keysize 2048 -validity 10000 -storepass "$PASS" -dname "CN=Mandoub" >/dev/null 2>&1
SHA="$(keytool -list -v -keystore key.jks -alias app -storepass "$PASS" 2>/dev/null | sed -n 's/^[[:space:]]*SHA256: //p' | head -1)"
[ -n "$SHA" ]

cat > settings.gradle <<'G'
pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement { repositories { google(); mavenCentral() } }
rootProject.name = 'mandoub'
include ':app'
G
cat > gradle.properties <<'G'
android.useAndroidX=true
org.gradle.jvmargs=-Xmx3g -Dfile.encoding=UTF-8
G
cat > app/build.gradle <<G
plugins { id 'com.android.application' version '8.7.3' }
android {
  namespace 'com.sadiqmagid.app'
  compileSdk 35
  defaultConfig { minSdk 23; targetSdk 35; versionCode ${GITHUB_RUN_NUMBER:-1}; versionName '1.${GITHUB_RUN_NUMBER:-1}' }
  signingConfigs { release { storeFile file('../key.jks'); storePassword System.getenv('PASS'); keyAlias 'app'; keyPassword System.getenv('PASS') } }
  buildTypes { release { signingConfig signingConfigs.release; minifyEnabled false } }
  flavorDimensions 'app'
  productFlavors {
    admin { dimension 'app'; applicationId 'com.sadiqmagid.admin'; manifestPlaceholders = [pageUrl: '$SITE/mandoub/admin.html'] }
    rep { dimension 'app'; applicationId 'com.sadiqmagid.mandoub'; manifestPlaceholders = [pageUrl: '$SITE/mandoub/index.html'] }
  }
  compileOptions { sourceCompatibility JavaVersion.VERSION_1_8; targetCompatibility JavaVersion.VERSION_1_8 }
  lint { checkReleaseBuilds false; abortOnError false }
}
dependencies { implementation 'com.google.androidbrowserhelper:androidbrowserhelper:2.5.0' }
G
name(){ mkdir -p "app/src/$1/res/values"; printf '<?xml version="1.0" encoding="utf-8"?>\n<resources><string name="app_name">%s</string></resources>\n' "$2" > "app/src/$1/res/values/name.xml"; }
name admin 'لوحة المدير'
name rep 'برنامج المندوب'
cat > app/src/main/res/values/strings.xml <<G
<?xml version="1.0" encoding="utf-8"?>
<resources>
  <color name="bar">#131c2e</color>
  <string name="asset_statements" translatable="false">[{\"relation\":[\"delegate_permission/common.handle_all_urls\"],\"target\":{\"namespace\":\"web\",\"site\":\"$SITE\"}}]</string>
</resources>
G
cat > app/src/main/AndroidManifest.xml <<'G'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
  <application android:label="@string/app_name" android:icon="@drawable/ic_app" android:supportsRtl="true" android:allowBackup="false">
    <meta-data android:name="asset_statements" android:resource="@string/asset_statements" />
    <activity android:name="com.google.androidbrowserhelper.trusted.LauncherActivity" android:exported="true" android:label="@string/app_name" android:theme="@android:style/Theme.Translucent.NoTitleBar">
      <meta-data android:name="android.support.customtabs.trusted.DEFAULT_URL" android:value="${pageUrl}" />
      <meta-data android:name="android.support.customtabs.trusted.STATUS_BAR_COLOR" android:resource="@color/bar" />
      <meta-data android:name="android.support.customtabs.trusted.NAVIGATION_BAR_COLOR" android:resource="@color/bar" />
      <intent-filter>
        <action android:name="android.intent.action.MAIN" />
        <category android:name="android.intent.category.LAUNCHER" />
      </intent-filter>
    </activity>
  </application>
</manifest>
G
gradle --no-daemon --console=plain :app:assembleRelease
mkdir -p "$ROOT/out" "$ROOT/.well-known"
cp app/build/outputs/apk/admin/release/app-admin-release.apk "$ROOT/out/admin.apk"
cp app/build/outputs/apk/rep/release/app-rep-release.apk "$ROOT/out/mandoub.apk"
st(){ printf '{"relation":["delegate_permission/common.handle_all_urls"],"target":{"namespace":"android_app","package_name":"%s","sha256_cert_fingerprints":["%s"]}}' "$1" "$SHA"; }
printf '[%s,%s]\n' "$(st com.sadiqmagid.admin)" "$(st com.sadiqmagid.mandoub)" > "$ROOT/.well-known/assetlinks.json"
touch "$ROOT/.nojekyll"
echo "تم البناء"
