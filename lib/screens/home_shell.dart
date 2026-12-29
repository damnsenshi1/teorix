import 'dart:async';
import 'package:flutter/material.dart';
import 'home_screen.dart';
import 'study_screen.dart';
import 'exam_gate_screen.dart';
import 'stats_screen.dart';
import 'profile_screen.dart';
import '../core/theme.dart';
import '../services/ad_service.dart';
import '../services/fx.dart';
import '../services/reminder_planner.dart';
import '../services/sync_service.dart';
import '../core/app_localizations.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int index = 0;
  final epoch = List.filled(5, 0);
  final opened = <int>{0};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // İzin penceresi açılış ve kurulum adımlarının üstüne çıkmasın diye reklamlar burada başlar.
    unawaited(AdService.instance.initialize());
    unawaited(ReminderPlanner.refresh().then((_) {}, onError: (Object e) => debugPrint('Hatırlatıcı yenilenemedi: $e')));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      unawaited(SyncService.autoBackup());
      unawaited(ReminderPlanner.refresh().then((_) {}, onError: (Object _) {}));
    }
  }

  void _setTab(int value) => setState(() {
        index = value;
        // Yalnız açılan sekme yenilenir; beşini birden kurmak geçişi takıltıyordu.
        epoch[value]++;
        opened.add(value);
      });

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(key: ValueKey('home-${epoch[0]}'), onTabRequested: _setTab),
      StudyScreen(key: ValueKey('study-${epoch[1]}'), embedded: true),
      ExamGateScreen(key: ValueKey('exam-${epoch[2]}'), embedded: true),
      StatsScreen(key: ValueKey('stats-${epoch[3]}'), embedded: true),
      ProfileScreen(key: ValueKey('profile-${epoch[4]}')),
    ];

    return Scaffold(
      body: IndexedStack(index: index, children: [for (final (i, p) in pages.indexed) opened.contains(i) ? p : const SizedBox.shrink()]),
      bottomNavigationBar: NavigationBar(
        height: 72,
        selectedIndex: index,
        onDestinationSelected: (i) {
          Fx.tap();
          _setTab(i);
        },
        destinations: [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded, color: TxColors.red), label: TxText.t('home')),
          NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book_rounded, color: TxColors.red), label: TxText.t('lessons')),
          NavigationDestination(icon: Icon(Icons.assignment_outlined), selectedIcon: Icon(Icons.assignment_rounded, color: TxColors.red), label: TxText.t('exams')),
          NavigationDestination(icon: Icon(Icons.bar_chart_outlined), selectedIcon: Icon(Icons.bar_chart_rounded, color: TxColors.red), label: TxText.t('stats')),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person, color: TxColors.red), label: TxText.t('profile')),
        ],
      ),
    );
  }
}
