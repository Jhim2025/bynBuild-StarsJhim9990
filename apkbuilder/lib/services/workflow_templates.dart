// قوالب سير العمل التي تُضاف تلقائيًا إلى كل مشروع قبل رفعه.
// كُتبت كنصوص خام حتى لا تُفسَّر تعابير GitHub داخل Dart.

String workflowFor(String type) => type == 'flutter' ? flutterWorkflow : gradleWorkflow;

const String flutterWorkflow = r'''
name: apkbuilder
on:
  push:
    branches: ['apkb-*']
  workflow_dispatch:
permissions:
  contents: read
jobs:
  build:
    runs-on: ubuntu-latest
    timeout-minutes: 60
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: '17'
      - uses: subosito/flutter-action@v2
        with:
          channel: stable
          flutter-version: '3.24.5'
          cache: true
      - name: Prepare Android platform
        run: |
          NAME=$(grep -m1 '^name:' pubspec.yaml | sed 's/^name:[[:space:]]*//' | tr -d '\r ')
          if [ ! -d android ]; then
            flutter create --platforms=android --project-name "$NAME" --org com.apkbuilder .
          fi
      - name: Ensure INTERNET permission
        run: |
          M=android/app/src/main/AndroidManifest.xml
          if ! grep -q 'android.permission.INTERNET' "$M"; then
            sed -i 's#<manifest xmlns:android="http://schemas.android.com/apk/res/android">#&\n    <uses-permission android:name="android.permission.INTERNET" />#' "$M"
          fi
      - name: Get dependencies
        run: flutter pub get
      - name: Build APK
        run: flutter build apk --release
      - name: Collect APK
        run: |
          mkdir -p out
          find . -name '*.apk' -path '*/outputs/*' -exec cp {} out/ \;
          ls -la out
      - uses: actions/upload-artifact@v4
        with:
          name: apk
          path: out/*.apk
          if-no-files-found: error
''';

const String gradleWorkflow = r'''
name: apkbuilder
on:
  push:
    branches: ['apkb-*']
  workflow_dispatch:
permissions:
  contents: read
jobs:
  build:
    runs-on: ubuntu-latest
    timeout-minutes: 60
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with:
          distribution: temurin
          java-version: '17'
      - uses: gradle/actions/setup-gradle@v4
        with:
          gradle-version: '8.7'
      - name: Build debug APK
        run: gradle assembleDebug --no-daemon
      - name: Collect APK
        run: |
          mkdir -p out
          find . -name '*.apk' -path '*/outputs/*' -exec cp {} out/ \;
          ls -la out
      - uses: actions/upload-artifact@v4
        with:
          name: apk
          path: out/*.apk
          if-no-files-found: error
''';
