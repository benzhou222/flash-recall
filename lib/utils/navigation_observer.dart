import 'package:flutter/material.dart';

/// A global NavigatorObserver that unfocuses the search field when
/// navigation occurs (push/pop). Registered in MaterialApp and wired
/// up by HomeScreen to control the search TextField focus.
class GlobalSearchUnfocusObserver extends NavigatorObserver {
  VoidCallback? onNavigationChange;

  GlobalSearchUnfocusObserver({this.onNavigationChange});

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    onNavigationChange?.call();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    onNavigationChange?.call();
  }
}

/// Global instance shared between main.dart and HomeScreen.
final globalNavigatorObserver = GlobalSearchUnfocusObserver();
