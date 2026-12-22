import 'package:flutter/services.dart';

Future<void> showToast(String message) =>
    const MethodChannel('browser_resolver').invokeMethod<void>('showToast', message);
