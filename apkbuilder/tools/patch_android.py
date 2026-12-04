#!/usr/bin/env python3
"""يطبّق إعدادات Android المخصصة بعد توليد منصة Android بواسطة flutter create."""
import pathlib
import re
import shutil
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
APP = ROOT / 'android' / 'app'
MAIN = APP / 'src' / 'main'
MANIFEST = MAIN / 'AndroidManifest.xml'


def fail(message):
    print('خطأ:', message)
    sys.exit(1)


if not MANIFEST.exists():
    fail('ملف AndroidManifest.xml غير موجود. شغّل flutter create أولًا.')

# 1) الصلاحيات ومزوّد الملفات في المانيفست
text = MANIFEST.read_text(encoding='utf-8')
for permission in ['android.permission.INTERNET', 'android.permission.REQUEST_INSTALL_PACKAGES']:
    if permission not in text:
        text = re.sub(
            r'(<manifest[^>]*>)',
            lambda m, p=permission: m.group(1) + '\n    <uses-permission android:name="' + p + '" />',
            text,
            count=1,
        )

if 'FileProvider' not in text:
    provider = (
        '        <provider\n'
        '            android:name="androidx.core.content.FileProvider"\n'
        '            android:authorities="${applicationId}.fileprovider"\n'
        '            android:exported="false"\n'
        '            android:grantUriPermissions="true">\n'
        '            <meta-data\n'
        '                android:name="android.support.FILE_PROVIDER_PATHS"\n'
        '                android:resource="@xml/file_paths" />\n'
        '        </provider>\n'
    )
    text = text.replace('</application>', provider + '    </application>', 1)

MANIFEST.write_text(text, encoding='utf-8')

# 2) ملف مسارات FileProvider
xml_dir = MAIN / 'res' / 'xml'
xml_dir.mkdir(parents=True, exist_ok=True)
shutil.copy(ROOT / 'android_overrides' / 'file_paths.xml', xml_dir / 'file_paths.xml')

# 3) MainActivity مع قناة التثبيت
kotlin_files = list(MAIN.glob('kotlin/**/MainActivity.kt'))
if not kotlin_files:
    fail('لم يُعثر على MainActivity.kt.')
main_kt = kotlin_files[0]
package = re.search(r'^package\s+([\w.]+)', main_kt.read_text(encoding='utf-8'), re.M).group(1)
template = (ROOT / 'android_overrides' / 'MainActivity.kt.tpl').read_text(encoding='utf-8')
main_kt.write_text(template.replace('__PACKAGE__', package), encoding='utf-8')

# 4) اعتماد androidx.core لتوفير FileProvider
dependency = "    implementation 'androidx.core:core:1.13.1'"
for gradle_name in ['build.gradle', 'build.gradle.kts']:
    gradle = APP / gradle_name
    if not gradle.exists():
        continue
    content = gradle.read_text(encoding='utf-8')
    if 'androidx.core:core' in content:
        break
    if re.search(r'^dependencies\s*\{', content, re.M):
        content = re.sub(r'^(dependencies\s*\{)', lambda m: m.group(1) + '\n' + dependency, content, count=1, flags=re.M)
    else:
        content += '\ndependencies {\n' + dependency + '\n}\n'
    gradle.write_text(content, encoding='utf-8')
    break

print('تم تطبيق إعدادات Android بنجاح. الحزمة:', package)
