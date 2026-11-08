import 'package:flutter/material.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../servicos/premium_gate.dart';
import '../servicos/subscription_service.dart';
import 'offline_license_sheet.dart';

class PaywallSheet extends StatefulWidget {
  const PaywallSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const PaywallSheet(),
    );
  }

  @override
  State<PaywallSheet> createState() => _PaywallSheetState();
}

class _PaywallSheetState extends State<PaywallSheet> {
  final SubscriptionService _subscriptions = SubscriptionService.instance;
  String _selectedProductId = SubscriptionService.yearlyProductId;
  bool _purchaseStarting = false;

  @override
  void initState() {
    super.initState();
    PremiumGate.instance.premiumNotifier.addListener(_onPremiumChanged);
    if (_subscriptions.productsNotifier.value.isEmpty) {
      _subscriptions.loadProducts();
    }
  }

  @override
  void dispose() {
    PremiumGate.instance.premiumNotifier.removeListener(_onPremiumChanged);
    super.dispose();
  }

  void _onPremiumChanged() {
    if (!PremiumGate.instance.currentValue || !mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ValueListenableBuilder<List<ProductDetails>>(
          valueListenable: _subscriptions.productsNotifier,
          builder: (context, products, _) {
            return ValueListenableBuilder<bool>(
              valueListenable: _subscriptions.loadingNotifier,
              builder: (context, loadingProducts, _) {
                return ValueListenableBuilder<String?>(
                  valueListenable: _subscriptions.errorNotifier,
                  builder: (context, error, _) {
                    return _buildContent(
                      context,
                      products,
                      loadingProducts,
                      error,
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    List<ProductDetails> products,
    bool loadingProducts,
    String? error,
  ) {
    final monthly = _productById(
      products,
      SubscriptionService.monthlyProductId,
    );
    final yearly = _productById(products, SubscriptionService.yearlyProductId);
    final selected =
        _productById(products, _selectedProductId) ?? yearly ?? monthly;
    final selectedProductId = selected?.id;
    final busy = loadingProducts || _purchaseStarting;

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Cronos Edital Premium',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          const Text(
            'Estude sem anúncios e cadastre quantos editais precisar.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          const _BenefitRow(
            icon: Icons.all_inclusive,
            text: 'Editais ilimitados',
          ),
          const SizedBox(height: 8),
          const _BenefitRow(icon: Icons.block, text: 'Sem anúncios'),
          const SizedBox(height: 20),
          if (products.isEmpty && loadingProducts)
            const Center(child: CircularProgressIndicator())
          else if (products.isEmpty)
            const Text(
              'A compra pelo Google Play não está disponível nesta instalação. '
              'Se você já recebeu uma licença do Cronos Edital, ative-a abaixo '
              'usando o código deste aparelho.',
              key: Key('paywall_sem_play'),
              textAlign: TextAlign.center,
            )
          else ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _PlanCard(
                    title: 'Mensal',
                    price: monthly?.price,
                    selected:
                        selectedProductId ==
                        SubscriptionService.monthlyProductId,
                    enabled: !busy && monthly != null,
                    onTap: () => setState(
                      () => _selectedProductId =
                          SubscriptionService.monthlyProductId,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _PlanCard(
                    title: 'Anual',
                    price: yearly?.price,
                    selected:
                        selectedProductId ==
                        SubscriptionService.yearlyProductId,
                    enabled: !busy && yearly != null,
                    badge: 'Melhor valor',
                    onTap: () => setState(
                      () => _selectedProductId =
                          SubscriptionService.yearlyProductId,
                    ),
                  ),
                ),
              ],
            ),
            if (error != null) ...[
              const SizedBox(height: 14),
              Text(
                error,
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: !busy && selected != null
                  ? () => _purchase(selected.id)
                  : null,
              child: _purchaseStarting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      selected == null
                          ? 'Plano indisponível'
                          : 'Assinar por ${selected.price}',
                    ),
            ),
            TextButton(
              onPressed: busy ? null : _restorePurchases,
              child: const Text('Restaurar compras'),
            ),
          ],
          if (products.isEmpty) ...[
            const SizedBox(height: 20),
            FilledButton(
              onPressed: busy ? null : () => OfflineLicenseSheet.show(context),
              child: const Text('Ativar licença offline'),
            ),
          ] else
            TextButton(
              onPressed: busy ? null : () => OfflineLicenseSheet.show(context),
              child: const Text('Ativar licença offline'),
            ),
          TextButton(
            onPressed: busy ? null : () => Navigator.of(context).pop(),
            child: const Text('Agora não'),
          ),
        ],
      ),
    );
  }

  Future<void> _purchase(String productId) async {
    setState(() => _purchaseStarting = true);
    try {
      final started = await _subscriptions.purchase(productId);
      if (!started && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível iniciar a compra.')),
        );
      }
    } catch (error, stackTrace) {
      debugPrint('PaywallSheet._purchase: $error\n$stackTrace');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível iniciar a compra.')),
        );
      }
    } finally {
      if (mounted) setState(() => _purchaseStarting = false);
    }
  }

  Future<void> _restorePurchases() async {
    setState(() => _purchaseStarting = true);
    try {
      await _subscriptions.restorePurchases();
    } catch (error, stackTrace) {
      debugPrint('PaywallSheet._restorePurchases: $error\n$stackTrace');
    } finally {
      if (mounted) setState(() => _purchaseStarting = false);
    }
  }

  ProductDetails? _productById(
    List<ProductDetails> products,
    String productId,
  ) {
    for (final product in products) {
      if (product.id == productId) return product;
    }
    return null;
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.title,
    required this.price,
    required this.selected,
    required this.enabled,
    required this.onTap,
    this.badge,
  });

  final String title;
  final String? price;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Material(
      color: selected
          ? colors.primaryContainer
          : colors.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              if (badge != null) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    badge!,
                    style: TextStyle(color: colors.onPrimary, fontSize: 11),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(
                price ?? 'Indisponível',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BenefitRow extends StatelessWidget {
  const _BenefitRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
      ],
    );
  }
}
