import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:my_finance/app/my_finance_app.dart';
import 'package:my_finance/app/screens/main_screen.dart' show MainScreen;
import 'package:my_finance/app/screens/first_time_setup_screen.dart' show FirstTimeSetupScreen;
import 'package:my_finance/core/preferences/general_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:my_finance/app/screens/modules_tools_page.dart' show ModulesToolsPage;
import 'package:my_finance/core/startup/app_bootstrap_service.dart';
import 'package:my_finance/core/preferences/sound_settings_service.dart';

/// Flutter app ko initialize karke startup flow aur root widget launch karta hai.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppBootstrapService.initialize();
  await _loadJameelNooriNastaleeq();

  final prefs = await SharedPreferences.getInstance();
  const setupCompletedKey = 'first_time_setup_completed';
  var setupCompleted = prefs.getBool(setupCompletedKey) ?? false;
  // Existing installations that already chose a header name skip onboarding.
  if (!setupCompleted && (await GeneralPreferences.instance.yourName).trim().isNotEmpty) {
    setupCompleted = true;
    await prefs.setBool(setupCompletedKey, true);
  }

  runApp(
    MyFinanceApp(
      home: setupCompleted ? const MainScreen() : const FirstTimeSetupScreen(),
      routes: {'/modules-tools': (_) => const ModulesToolsPage()},
    ),
  );

  WidgetsBinding.instance.addPostFrameCallback((_) {
    SoundSettingsService.instance.play('app_start');
  });
}

/// Loads the bundled Urdu Nastaleeq font from its JSON-encoded TTF data.
Future<void> _loadJameelNooriNastaleeq() async {
  const assets = [
    'assets/fonts/signatures/jameel_noori_nastaleeq_01.json',
    'assets/fonts/signatures/jameel_noori_nastaleeq_02.json',
    'assets/fonts/signatures/jameel_noori_nastaleeq_03.json',
    'assets/fonts/signatures/jameel_noori_nastaleeq_04.json',
    'assets/fonts/signatures/jameel_noori_nastaleeq_05.json',
  ];
  final encoded = StringBuffer();
  for (final asset in assets) {
    final data = jsonDecode(await rootBundle.loadString(asset)) as Map<String, dynamic>;
    encoded.write(data['part'] as String);
  }
  final fontBytes = base64Decode(encoded.toString());
  final loader = FontLoader('JameelNooriNastaleeq')
    ..addFont(Future<ByteData>.value(ByteData.sublistView(fontBytes)));
  await loader.load();
}
