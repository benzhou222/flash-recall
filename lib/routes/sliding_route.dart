import 'package:flutter/material.dart';

/// A custom page route that behaves like MaterialPageRoute (horizontal slide)
/// but allows customizing transition duration for both forward and backward navigation.
class SlidingRoute<T> extends PageRoute<T> {
  final WidgetBuilder builder;
  final Duration _forwardDuration;
  final Duration _reverseDuration;

  /// When true, the page slides in from the left instead of the right.
  final bool reverseDirection;

  SlidingRoute({
    required this.builder,
    Duration forwardDuration = const Duration(milliseconds: 500),
    Duration reverseDuration = const Duration(milliseconds: 400),
    RouteSettings? settings,
    this.reverseDirection = false,
  })  : _forwardDuration = forwardDuration,
        _reverseDuration = reverseDuration,
        super(settings: settings ?? const RouteSettings());

  @override
  bool get opaque => true;

  @override
  bool get barrierDismissible => false;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => _forwardDuration;

  @override
  Duration get reverseTransitionDuration => _reverseDuration;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    // Build the page immediately (like MaterialPageRoute). Deferring the build
    // until the animation completes shows a blank rectangle sliding in and
    // out, which is a visible regression on every transition.
    return builder(context);
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // Use the same slide transition as MaterialPageRoute
    // reverseDirection: slide from left (-1.0) instead of right (1.0)
    final beginOffset =
        reverseDirection ? const Offset(-1.0, 0.0) : const Offset(1.0, 0.0);
    return SlideTransition(
      position: Tween<Offset>(
        begin: beginOffset,
        end: Offset.zero,
      ).animate(CurvedAnimation(
        parent: animation,
        curve: Curves.easeInOut,
        reverseCurve: Curves.easeInOut,
      )),
      child: child,
    );
  }
}


