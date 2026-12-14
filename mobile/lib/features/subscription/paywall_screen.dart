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
import 'subscription_status.dart';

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
  SubscriptionStatus? _status;

  @override
  void initState() {
    super.initState();
    _loadOfferings();
  }

  Future<void> _loadOfferings() async {
    try {
      final offerings = await _repository.fetchOfferings();
      final status = await _repository.fetchStatus();
      if (!mounted) return;
      setState(() {
        _offering = offerings.current;
        _status = status;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  /// The plan matching the user's current active entitlements, or null if on
  /// the free tier. FinMind's 3 subscriptions sit in a single RevenueCat
  /// subscription group, so a user is only ever actively subscribed to one
  /// of them at a time — both entitlements active means specifically the
  /// All Access plan, never two separate simultaneous subscriptions.
  PlanDisplayInfo? get _currentPlanInfo {
    final status = _status;
    if (status == null) return null;
    final String productId;
    if (status.scanForecastActive && status.groupPoolActive) {
      productId = 'com.finmind.mobile.allaccess.monthly';
    } else if (status.scanForecastActive) {
      productId = 'com.finmind.mobile.scanforecast.monthly';
    } else if (status.groupPoolActive) {
      productId = 'com.finmind.mobile.grouppool.monthly';
    } else {
      return null;
    }
    for (final info in planDisplayInfos) {
      if (info.productId == productId) return info;
    }
    return null;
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

  Future<void> _showManageSubscriptionDialog() async {
    final scheme = Theme.of(context).colorScheme;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Manage or Cancel Subscription'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'FinMind subscriptions are billed and managed entirely '
                'through your Apple ID, in line with Apple\'s App Store '
                'policies.',
                style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
              ),
              const SizedBox(height: 18),
              Text(
                'To cancel or change your plan',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 12),
              _ManageSubscriptionStep(
                scheme: scheme,
                number: '1',
                text: 'Open the Settings app on your iPhone.',
              ),
              _ManageSubscriptionStep(
                scheme: scheme,
                number: '2',
                text: 'Tap your name at the top.',
              ),
              _ManageSubscriptionStep(
                scheme: scheme,
                number: '3',
                text: 'Tap "Subscriptions".',
              ),
              _ManageSubscriptionStep(
                scheme: scheme,
                number: '4',
                text: 'Select FinMind, then tap "Cancel Subscription".',
              ),
              const SizedBox(height: 14),
              Text(
                'Your current plan stays active until the end of the '
                'billing period you\'ve already paid for, and you won\'t '
                'be charged again after cancelling.',
                style: TextStyle(
                  fontSize: 12,
                  color: scheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              _openUrl('https://apps.apple.com/account/subscriptions');
            },
            child: const Text('Open Subscription Settings'),
          ),
        ],
      ),
    );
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
                          if (_currentPlanInfo != null) ...[
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AppTheme.accentOnSurface(
                                  scheme,
                                ).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.verified_rounded,
                                    color: AppTheme.accentOnSurface(scheme),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      "You're currently on "
                                      '${_currentPlanInfo!.title}',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.accentOnSurface(
                                          scheme,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                          ],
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
                          final isCurrentPlan =
                              _currentPlanInfo?.productId == info.productId;
                          return _PlanCard(
                            info: info,
                            priceString:
                                package?.storeProduct.priceString ??
                                info.mockPriceString,
                            isWorking: _isWorking,
                            isCurrentPlan: isCurrentPlan,
                            onTap: (package == null || isCurrentPlan)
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
                          TextButton(
                            onPressed: _isWorking
                                ? null
                                : _showManageSubscriptionDialog,
                            child: const Text('Manage or Cancel Subscription'),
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

class _ManageSubscriptionStep extends StatelessWidget {
  final ColorScheme scheme;
  final String number;
  final String text;

  const _ManageSubscriptionStep({
    required this.scheme,
    required this.number,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppTheme.accentOnSurface(scheme).withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Text(
              number,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppTheme.accentOnSurface(scheme),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text(text, style: const TextStyle(fontSize: 13)),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  final PlanDisplayInfo info;
  final String priceString;
  final bool isWorking;
  final bool isCurrentPlan;
  final VoidCallback? onTap;

  const _PlanCard({
    required this.info,
    required this.priceString,
    required this.isWorking,
    required this.isCurrentPlan,
    required this.onTap,
  });

  String get _buttonLabel {
    if (isCurrentPlan) return 'Current Plan';
    if (onTap == null) return 'Coming soon';
    return 'Get ${info.title}';
  }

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
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(_buttonLabel, maxLines: 1),
                    ),
                  )
                : OutlinedButton(
                    onPressed: isWorking ? null : onTap,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(_buttonLabel, maxLines: 1),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
