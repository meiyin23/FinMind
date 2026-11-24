import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_theme.dart';
import '../../core/semantic_colors.dart';
import 'paywall_launcher.dart';
import 'plan_display.dart';
import 'subscription_constants.dart';
import 'subscription_repository.dart';

const _termsUrl = 'https://finmind-23013634.web.app/terms.html';
const _privacyUrl = 'https://finmind-23013634.web.app/privacy.html';

class PaywallScreen extends StatefulWidget {
  final PaywallTrigger trigger;
  const PaywallScreen({super.key, required this.trigger});

  @override
  State<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends State<PaywallScreen> {
  final _repository = SubscriptionRepository();
  bool _isLoading = true;
  bool _isWorking = false;
  String? _errorMessage;
  Offering? _offering;

  @override
  void initState() {
    super.initState();
    _loadOfferings();
  }

  Future<void> _loadOfferings() async {
    try {
      final offerings = await _repository.fetchOfferings();
      if (!mounted) return;
      setState(() {
        _offering = offerings.current;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  Package? _packageFor(String productId) {
    final packages = _offering?.availablePackages;
    if (packages == null) return null;
    for (final package in packages) {
      if (package.storeProduct.identifier == productId) return package;
    }
    return null;
  }

  void _showError(String message) {
    setState(() {
      _isWorking = false;
      _errorMessage = message;
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _purchase(Package package) async {
    setState(() {
      _isWorking = true;
      _errorMessage = null;
    });
    try {
      await _repository.purchase(package);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on PlatformException catch (e) {
      final code = PurchasesErrorHelper.getErrorCode(e);
      if (code == PurchasesErrorCode.purchaseCancelledError) {
        if (mounted) setState(() => _isWorking = false);
        return;
      }
      if (!mounted) return;
      _showError('Purchase failed. Please try again.');
    } catch (e) {
      if (!mounted) return;
      _showError('Purchase failed. Please try again.');
    }
  }

  Future<void> _restore() async {
    setState(() {
      _isWorking = true;
      _errorMessage = null;
    });
    try {
      await _repository.restore();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      _showError('Could not restore purchases.');
    }
  }

  Future<void> _openUrl(String url) async {
    final ok = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Could not open the link.')));
    }
  }

  String get _headline {
    switch (widget.trigger) {
      case PaywallTrigger.scanLimit:
        return 'Unlock Unlimited Scanning';
      case PaywallTrigger.forecastLimit:
        return 'Unlock Unlimited Forecasts';
      case PaywallTrigger.groupLimit:
        return 'Unlock Unlimited Groups';
      case PaywallTrigger.groupScanLimit:
        return 'Unlock Unlimited Group Scanning';
      case PaywallTrigger.general:
        return 'Make Every Ringgit Count';
    }
  }

  String get _subheadline {
    switch (widget.trigger) {
      case PaywallTrigger.scanLimit:
        return 'You\'ve reached your $freeScanLimit free receipt scans for '
            'this month. Upgrade to keep scanning without interruption.';
      case PaywallTrigger.forecastLimit:
        return 'You\'ve reached your $freeForecastLimit free Forecast Agent '
            'questions for this month. Upgrade for unlimited budget insights.';
      case PaywallTrigger.groupLimit:
        return 'You\'ve reached the free plan\'s $freeGroupLimit-group '
            'limit. Upgrade to create unlimited Group Pool groups.';
      case PaywallTrigger.groupScanLimit:
        return 'You\'ve reached your $freeGroupScanLimit free group receipt '
            'scans for this month. Upgrade for unlimited itemized scanning.';
      case PaywallTrigger.general:
        return 'Choose a plan to unlock unlimited scanning, Forecast Agent '
            'queries, or Group Pool creation.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('FinMind Premium')),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _headline,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  color:
                                      widget.trigger == PaywallTrigger.general
                                      ? incomeColor
                                      : AppTheme.accentOnSurface(scheme),
                                  fontWeight: FontWeight.w700,
                                ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            _subheadline,
                            style: TextStyle(color: scheme.onSurfaceVariant),
                            textAlign: TextAlign.center,
                          ),
                          if (_errorMessage != null) ...[
                            const SizedBox(height: 16),
                            Text(
                              _errorMessage!,
                              style: TextStyle(color: scheme.error),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      height: 500,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        itemCount: planDisplayInfos.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 14),
                        itemBuilder: (context, index) {
                          final info = planDisplayInfos[index];
                          final package = _packageFor(info.productId);
                          return _PlanCard(
                            info: info,
                            priceString:
                                package?.storeProduct.priceString ??
                                info.mockPriceString,
                            isWorking: _isWorking,
                            onTap: package == null
                                ? null
                                : () => _purchase(package),
                          );
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 16),
                          TextButton(
                            onPressed: _isWorking ? null : _restore,
                            child: const Text('Restore Purchases'),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Subscriptions renew automatically unless '
                            'cancelled at least 24 hours before the end of '
                            'the current period. Manage or cancel anytime in '
                            'your iOS Settings > [your name] > Subscriptions.',
                            style: TextStyle(
                              fontSize: 11,
                              color: scheme.onSurfaceVariant,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              TextButton(
                                onPressed: () => _openUrl(_termsUrl),
                                child: const Text(
                                  'Terms of Use',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                              TextButton(
                                onPressed: () => _openUrl(_privacyUrl),
                                child: const Text(
                                  'Privacy Policy',
                                  style: TextStyle(fontSize: 11),
                                ),
                              ),
                            ],
                          ),
                          if (_isWorking)
                            const Padding(
                              padding: EdgeInsets.only(top: 12),
                              child: Center(child: CircularProgressIndicator()),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  final PlanDisplayInfo info;
  final String priceString;
  final bool isWorking;
  final VoidCallback? onTap;

  const _PlanCard({
    required this.info,
    required this.priceString,
    required this.isWorking,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = AppTheme.accentOnSurface(scheme);
    final highlighted = info.highlighted;
    return Container(
      width: 240,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: highlighted ? accent : scheme.outlineVariant,
          width: highlighted ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  info.title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (info.highlightLabel != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    info.highlightLabel!,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: accent,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            info.subtitle,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          Text(
            priceString,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: accent,
            ),
          ),
          const SizedBox(height: 16),
          for (final feature in info.features)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.check, size: 16, color: accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(feature, style: const TextStyle(fontSize: 12)),
                  ),
                ],
              ),
            ),
          const Spacer(),
          SizedBox(
            width: double.infinity,
            child: highlighted
                ? FilledButton(
                    onPressed: isWorking ? null : onTap,
                    child: Text(
                      onTap == null ? 'Coming soon' : 'Get ${info.title}',
                    ),
                  )
                : OutlinedButton(
                    onPressed: isWorking ? null : onTap,
                    child: Text(
                      onTap == null ? 'Coming soon' : 'Get ${info.title}',
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
