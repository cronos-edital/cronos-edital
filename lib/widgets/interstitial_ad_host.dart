import 'dart:async';

import 'package:flutter/material.dart';

import '../servicos/ad_service.dart';

class InterstitialAdHost extends StatefulWidget {
  const InterstitialAdHost({required this.child, super.key});

  static const Duration presentationDelay = Duration(milliseconds: 800);

  final Widget child;

  @override
  State<InterstitialAdHost> createState() => _InterstitialAdHostState();
}

class _InterstitialAdHostState extends State<InterstitialAdHost>
    with WidgetsBindingObserver {
  Timer? _presentationTimer;
  AppLifecycleState? _lifecycleState;
  bool _initialPresentationCompleted = false;
  bool _presentationInProgress = false;

  @override
  void initState() {
    super.initState();
    _lifecycleState = WidgetsBinding.instance.lifecycleState;
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _schedulePresentation(initial: true);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _lifecycleState = state;

    if (state == AppLifecycleState.resumed) {
      _schedulePresentation(initial: !_initialPresentationCompleted);
      return;
    }

    _presentationTimer?.cancel();
  }

  void _schedulePresentation({required bool initial}) {
    _presentationTimer?.cancel();
    _presentationTimer = Timer(InterstitialAdHost.presentationDelay, () async {
      if (!mounted || _presentationInProgress) return;
      if (_lifecycleState != null &&
          _lifecycleState != AppLifecycleState.resumed) {
        return;
      }

      _presentationInProgress = true;
      try {
        await AdService.instance.showInterstitialIfEligible();
      } finally {
        if (mounted) {
          _presentationInProgress = false;
          if (initial) _initialPresentationCompleted = true;
        }
      }
    });
  }

  @override
  void dispose() {
    _presentationTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
