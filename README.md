# مستودع المشروعين

يحتوي المستودع على مشروعين، كل واحد في مجلده:
- `jhim_stars_android/`: تطبيق jhim-stars-image للأندرويد.
- `apkbuilder/`: تطبيق ApkBuilder.

## الرفع إلى GitHub
1. أنشئ مستودعًا جديدًا على GitHub (خاصًا أو عامًا).
2. فك ضغط الملف، ثم ارفع **محتويات المجلد** (مجلد `.github` والمجلدين `jhim_stars_android` و`apkbuilder` وملف README) إلى جذر المستودع.
3. لا ترفع ملف ZIP نفسه، لأن GitHub لا يفك الضغط عند الرفع.

## البناء
- يعمل سير العمل `build-apps` تلقائيًا عند كل دفع إلى `main`، أو يدويًا من تبويب Actions.
- ينتج ملفين: `jhim-stars-image-apk` و`apkbuilder-apk`، ويظهران في صفحة التشغيل.
