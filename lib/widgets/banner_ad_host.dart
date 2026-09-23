import 'dart:async';

import 'package:flutter/material.dart';

import '../servicos/ads_consent_service.dart';
import '../servicos/premium_gate.dart';
import 'banner_ad_widget.dart';

class BannerAdHost extends StatelessWidget {
  const BannerAdHost({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: PremiumGate.instance.premiumNotifier,
      builder: (context, isPremium, _) {
        return ValueListenableBuilder<bool>(
          valueListenable:
              AdsConsentService.instance.privacyOptionsRequiredNotifier,
          builder: (context, privacyOptionsRequired, _) {
            return ValueListenableBuilder<bool>(
              valueListenable: AdsConsentService.instance.canRequestAdsNotifier,
              builder: (context, canRequestAds, _) {
                final keyboardVisible =
                    MediaQuery.viewInsetsOf(context).bottom > 0;
                final showBanner = !isPremium && canRequestAds;

                if (keyboardVisible ||
                    (!showBanner && !privacyOptionsRequired)) {
                  return child;
                }

                return Column(
                  children: [
                    Expanded(child: child),
                    if (privacyOptionsRequired)
                      SafeArea(
                        top: false,
                        bottom: false,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () => unawaited(
                              AdsConsentService.instance.showPrivacyOptions(),
                            ),
                            icon: const Icon(
                              Icons.privacy_tip_outlined,
                              size: 16,
                            ),
                            label: const Text('Privacidade dos anúncios'),
                          ),
                        ),
                      ),
                    if (showBanner) const BannerAdWidget(),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }
}
