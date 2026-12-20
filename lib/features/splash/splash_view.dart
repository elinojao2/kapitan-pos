import 'package:flutter/material.dart';

import '../../core/constants.dart';

/// Shown only while the local database is opening (usually milliseconds).
/// There is no artificial delay.
class SplashView extends StatelessWidget {
  const SplashView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(Assets.logo, width: 220, height: 220),
            const SizedBox(height: 16),
            const Text(AppInfo.name,
                style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0B47C9))),
            const SizedBox(height: 4),
            const Text(AppInfo.tagline,
                style: TextStyle(color: Color(0xFF555555))),
            const SizedBox(height: 28),
            const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 3)),
          ],
        ),
      ),
    );
  }
}
