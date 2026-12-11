import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'screens/collections_screen.dart';
import 'screens/dictionary_screen.dart';
import 'screens/study_screen.dart';
import 'services/tts.dart';
import 'state/store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppStore.load();
  runApp(const KotobakoApp());
}

class KotobakoApp extends StatefulWidget {
  const KotobakoApp({super.key});

  @override
  State<KotobakoApp> createState() => _KotobakoAppState();
}

class _KotobakoAppState extends State<KotobakoApp> with WidgetsBindingObserver {
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Tts.unavailable.addListener(_noVoice);
  }

  void _noVoice() {
    if (!Tts.unavailable.value) return;
    Tts.unavailable.value = false; // say it again next time too
    _messenger.currentState?.showSnackBar(const SnackBar(
      content: Text('No Japanese voice found. Install Japanese in your device’s text-to-speech settings.'),
    ));
  }

  @override
  void dispose() {
    Tts.unavailable.removeListener(_noVoice);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // flush pending changes before the OS may kill the app
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      AppStore.instance.save();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kotobako',
      scaffoldMessengerKey: _messenger,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      builder: (context, child) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: context.pal.bg,
          ),
          child: child!,
        );
      },
      home: const HomeShell(),
    );
  }
}

class HomeShell extends StatelessWidget {
  const HomeShell({super.key});

  static const _dests = [
    (Icons.style_outlined, Icons.style, 'Study'),
    (Icons.search, Icons.search, 'Dictionary'),
    (Icons.collections_bookmark_outlined, Icons.collections_bookmark, 'Collections'),
  ];

  @override
  Widget build(BuildContext context) {
    final store = AppStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final pages = IndexedStack(
          index: store.tab,
          children: const [StudyScreen(), DictionaryScreen(), CollectionsScreen()],
        );
        final wide = MediaQuery.sizeOf(context).width >= 840;
        if (wide) {
          return Scaffold(
            body: Row(
              children: [
                NavigationRail(
                  selectedIndex: store.tab,
                  onDestinationSelected: store.showTab,
                  labelType: NavigationRailLabelType.all,
                  leading: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Image(image: AssetImage('assets/icon/icon.png'), width: 40, height: 40),
                  ),
                  destinations: [
                    for (final d in _dests)
                      NavigationRailDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: Text(d.$3)),
                  ],
                ),
                VerticalDivider(width: 1, color: context.pal.line),
                Expanded(child: pages),
              ],
            ),
          );
        }
        return Scaffold(
          body: pages,
          bottomNavigationBar: DecoratedBox(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: context.pal.line))),
            child: NavigationBar(
              selectedIndex: store.tab,
              onDestinationSelected: (i) {
                FocusManager.instance.primaryFocus?.unfocus();
                store.showTab(i);
              },
              destinations: [
                for (final d in _dests)
                  NavigationDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: d.$3),
              ],
            ),
          ),
        );
      },
    );
  }
}
