import 'package:flutter/services.dart';
import '../models.dart';

class ApkInstaller {
  static const MethodChannel _channel = MethodChannel('apkbuilder/install');

  static Future<void> install(String path) async {
    try {
      await _channel.invokeMethod<bool>('installApk', {'path': path});
    } catch (_) {
      throw AppException(
        'تعذّر فتح المثبّت. فعّل "السماح بالتثبيت من هذا التطبيق" من إعدادات الهاتف ثم أعد المحاولة.',
      );
    }
  }
}
