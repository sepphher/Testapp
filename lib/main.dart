import 'package:flutter/material.dart';
import 'package:no_screenshot/no_screenshot.dart';

import 'screens/app_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // کل اپ قفل اسکرین‌شات است؛ صفحه‌ی ورود و کتاب‌ها عکس‌برداری نمی‌شوند.
  await NoScreenshot.instance.screenshotOff();
  runApp(const VihanApp());
}

class VihanApp extends StatelessWidget {
  const VihanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ویهان',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFC62828)),
        useMaterial3: true,
      ),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const AppShell(),
    );
  }
}
