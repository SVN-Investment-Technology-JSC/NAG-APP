import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:nguyenanh/app.dart';
import 'package:nguyenanh/core/l10n/language_provider.dart';
import 'package:nguyenanh/core/network/api_client.dart';
import 'package:nguyenanh/core/push/fleet_push.dart';
import 'package:nguyenanh/core/theme/theme_provider.dart';
import 'package:nguyenanh/features/chatbot/presentation/chatbot_provider.dart';
import 'package:nguyenanh/features/application_form/presentation/application_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // iPhone: portrait everywhere; only the full-screen day sheet turns landscape (Info.plist allows it for that screen)
  if (defaultTargetPlatform == TargetPlatform.iOS) {
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  }

  await initializeDateFormatting();

  await ApiClient.init();

  // Firebase push for fleet-monitoring alerts (off until Firebase is configured)
  await FleetPush.init();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => ChatbotProvider()),
        ChangeNotifierProvider(create: (_) => ApplicationProvider()),
      ],
      child: const VehicleApp(),
    ),
  );
}
