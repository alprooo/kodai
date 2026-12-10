import 'package:flutter/material.dart';

/// Supplies a route and overlay to screens shown before the POS router mounts.
class GateNavigator extends StatelessWidget {
  final Widget child;

  const GateNavigator({super.key, required this.child});

  @override
  Widget build(BuildContext context) => Navigator(
        pages: [MaterialPage<void>(child: child)],
        onDidRemovePage: (_) {},
      );
}
