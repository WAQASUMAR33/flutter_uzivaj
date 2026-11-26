import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '/theme/app_theme.dart';
import '/l10n/app_strings.dart';
import '/screens/order_summary_screen.dart';
import '/screens/login.dart';
import '/services/apiService.dart';
import '/services/userStorageService.dart';
import 'package:provider/provider.dart';
import '/providers/locale_provider.dart';
import '/utils/image_url.dart';
import '/screens/terms_screen.dart';
import 'package:url_launcher/url_launcher.dart';

class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  List<SubscriptionPackage> _packages = [];
  bool _loading = true;
  bool _cancelling = false;
  String? _error;
  int? _ownedPackageId;
  Map<String, dynamic>? _subStatus;

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await Future.wait([
        _fetchPackages(),
        _fetchOwnedPackage(),
      ]);
    } catch (_) {}
    if (mounted) {
      setState(() => _loading = false);
    }
  }

  /// Loads the package the account already holds so it can't be bought twice.
  Future<void> _fetchOwnedPackage() async {
    try {
      final user = await UserStorageService().getUser();
      final id = (user?['id'] as num?)?.toInt();
      if (id == null) return;
      final status = await ApiService().getSubscriptionStatus(customerId: id);
      if (mounted) {
        setState(() {
          _subStatus = status;
          if (status['subscribed'] == true) {
            final pkg = status['subscriptionPackage'] as Map<String, dynamic>?;
            final pkgId = (pkg?['id'] as num?)?.toInt();
            if (pkgId != null) {
              _ownedPackageId = pkgId;
            }
          } else {
            _ownedPackageId = null;
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _confirmCancelSubscription(BuildContext context, bool isEn) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange.shade700, size: 26),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                isEn ? 'Cancel Subscription?' : 'Otkaži pretplatu?',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ),
          ],
        ),
        content: Text(
          isEn
              ? 'Are you sure you want to cancel your subscription? Your access will remain active until the end of your billing period, and your card will not be charged again.'
              : 'Jeste li sigurni da želite otkazati pretplatu? Vaš pristup ostaje aktivan do kraja obračunskog razdoblja, i više vam se neće naplaćivati.',
          style: const TextStyle(fontSize: 14, color: Colors.black87, height: 1.4),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              isEn ? 'Keep Subscription' : 'Zadrži pretplatu',
              style: TextStyle(color: Colors.grey.shade700, fontWeight: FontWeight.w600),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: Text(
              isEn ? 'Yes, Cancel' : 'Da, otkaži',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      await _cancelSubscription(isEn);
    }
  }

  Future<void> _cancelSubscription(bool isEn) async {
    setState(() => _cancelling = true);
    try {
      final user = await UserStorageService().getUser();
      final id = (user?['id'] as num?)?.toInt();
      if (id == null) {
        throw Exception(isEn ? 'Please log in again.' : 'Molimo prijavite se ponovno.');
      }
      await ApiService().cancelSubscription(customerId: id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isEn
                  ? 'Your subscription has been cancelled.'
                  : 'Vaša pretplata je otkazana.',
            ),
            backgroundColor: Colors.red.shade700,
          ),
        );
        await _fetchOwnedPackage();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e.toString().replaceAll('Exception: ', '').replaceAll('ApiException: ', ''),
            ),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _cancelling = false);
      }
    }
  }

  Future<void> _fetchPackages() async {
    try {
      final res = await http.get(
        Uri.parse('$appBaseUrl/api/subscription-packages'),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as List<dynamic>;
        if (mounted) {
          setState(() {
            _packages = data
                .where((e) => e['isActive'] == true)
                .map((e) => SubscriptionPackage.fromJson(e as Map<String, dynamic>))
                .toList();
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _error = 'Failed to load plans';
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Failed to load plans';
        });
      }
    }
  }

  String _formatDate(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    try {
      final dt = DateTime.parse(iso);
      const months = [
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
      ];
      return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppStrings.of(context);
    final isEn = context.watch<LocaleProvider>().isEnglish;
    final isSubscribed = _subStatus?['subscribed'] == true;

    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      body: Column(
        children: [
          // ── Blue header ───────────────────────────────────────────────
          Container(
            color: Apptheme.bluecolor,
            padding: EdgeInsets.only(
              top: MediaQuery.of(context).padding.top + 12,
              left: 16,
              right: 20,
              bottom: 20,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: Colors.white.withValues(alpha: 0.2),
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.arrow_back, color: Colors.white, size: 18),
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          isSubscribed ? l.mySubscriptions : l.chooseYourPlan,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      if (!isSubscribed)
                        Text(l.annualOnly,
                            style: const TextStyle(color: Colors.white70, fontSize: 13)),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ── Content ───────────────────────────────────────────────────
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!,
                                style: const TextStyle(color: Colors.grey, fontSize: 14)),
                            const SizedBox(height: 12),
                            ElevatedButton(
                              onPressed: () {
                                setState(() {
                                  _loading = true;
                                  _error = null;
                                });
                                _fetchPackages();
                              },
                              style: ElevatedButton.styleFrom(
                                  backgroundColor: Apptheme.bluecolor),
                              child: const Text('Retry',
                                  style: TextStyle(color: Colors.white)),
                            ),
                          ],
                        ),
                      )
                    : isSubscribed
                        ? _buildActiveSubscriptionView(isEn, l)
                        : _buildChoosePlanView(isEn, l),
          ),
        ],
      ),
    );
  }

  /// Read-only view for users who already have an active subscription.
  Widget _buildActiveSubscriptionView(bool isEn, AppStrings l) {
    final subPlan = _subStatus?['plan'] as String?;
    final subStatusLabel = _subStatus?['status'] as String?;
    final subEndDate = _formatDate(_subStatus?['endDate'] as String?);
    final subPrice = _subStatus?['price'];
    final subCurrency = _subStatus?['currency'] as String? ?? 'EUR';
    final daysRemaining = _subStatus?['daysRemaining'] as int? ?? 0;
    final subPackage =
        _subStatus?['subscriptionPackage'] as Map<String, dynamic>?;
    final packageTitle = subPackage?['title'] as String? ??
        subPackage?['titleEn'] as String? ??
        '';

    // Try to find the matching package from the fetched list for features
    SubscriptionPackage? matchedPkg;
    if (_ownedPackageId != null) {
      for (final p in _packages) {
        if (p.id == _ownedPackageId) {
          matchedPkg = p;
          break;
        }
      }
    }

    final currencySymbol = subCurrency == 'EUR' ? '€' : subCurrency;

    final subPromoCode = _subStatus?['promoCode'] as String? ?? _subStatus?['coupon'] as String?;
    final subDiscount = _subStatus?['discountAmount'];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
      child: Column(
        children: [
          // ── Active plan card ────────────────────────────────────────
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.green.shade400, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.green.withValues(alpha: 0.10),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Green "Active" banner ──────────────────────────────
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.green.shade600,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(16),
                      topRight: Radius.circular(16),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.check_circle, color: Colors.white, size: 18),
                      const SizedBox(width: 8),
                      Text(
                        isEn ? 'ACTIVE PLAN' : 'AKTIVAN PLAN',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Package name & price ─────────────────────────
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  packageTitle,
                                  style: const TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.black87,
                                  ),
                                ),
                                if (subPlan != null) ...[
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: Apptheme.bluecolor.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      subPlan.replaceAll('_', ' '),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: Apptheme.bluecolor,
                                      ),
                                    ),
                                  ),
                                ],
                                if (subPromoCode != null && subPromoCode.isNotEmpty) ...[
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: Colors.green.shade50,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: Colors.green.shade200),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.local_offer, size: 12, color: Colors.green.shade700),
                                        const SizedBox(width: 4),
                                        Text(
                                          subDiscount != null ? '$subPromoCode (-$currencySymbol$subDiscount)' : subPromoCode,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: Colors.green.shade800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (subPrice != null)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '$currencySymbol$subPrice',
                                  style: const TextStyle(
                                    fontSize: 32,
                                    fontWeight: FontWeight.w900,
                                    color: Apptheme.bluecolor,
                                    height: 1,
                                  ),
                                ),
                                Text(
                                  isEn ? 'per year' : 'godišnje',
                                  style: const TextStyle(
                                      fontSize: 12, color: Colors.grey),
                                ),
                              ],
                            ),
                        ],
                      ),

                      // ── Features (from matched package) ──────────────
                      if (matchedPkg != null &&
                          matchedPkg.features(isEn).isNotEmpty) ...[
                        const SizedBox(height: 16),
                        ...matchedPkg.features(isEn).map((f) => _Feature(f)),
                      ],

                      // ── Subscription details ─────────────────────────
                      const SizedBox(height: 18),
                      const Divider(height: 1, color: Color(0xFFEEEEEE)),
                      const SizedBox(height: 14),

                      // Expiry + Days remaining + Status row
                      Row(
                        children: [
                          if (subEndDate.isNotEmpty)
                            Expanded(
                              child: _DetailChip(
                                icon: Icons.calendar_today,
                                label: isEn ? 'Expires' : 'Istječe',
                                value: subEndDate,
                              ),
                            ),
                          if (daysRemaining > 0)
                            Expanded(
                              child: _DetailChip(
                                icon: Icons.timer_outlined,
                                label: isEn ? 'Days left' : 'Preostalo dana',
                                value: '$daysRemaining',
                                valueColor: daysRemaining < 30
                                    ? Colors.orange
                                    : Colors.green.shade600,
                              ),
                            ),
                          if (subStatusLabel != null)
                            Expanded(
                              child: _DetailChip(
                                icon: Icons.verified_outlined,
                                label: isEn ? 'Status' : 'Status',
                                value: subStatusLabel,
                                valueColor: Colors.green.shade600,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          Text(
            l.annualNoAutoRenewal,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const TermsScreen()),
                ),
                child: const Text(
                  'Terms & Conditions',
                  style: TextStyle(
                    fontSize: 12,
                    color: Apptheme.bluecolor,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
              const Text('  ·  ', style: TextStyle(color: Colors.grey)),
              GestureDetector(
                onTap: () async {
                  final uri = Uri.parse('https://uzivajlife.online/privacy');
                  if (await canLaunchUrl(uri)) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
                child: const Text(
                  'Privacy Policy',
                  style: TextStyle(
                    fontSize: 12,
                    color: Apptheme.bluecolor,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // ── Cancel Subscription Option ─────────────────────────
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _cancelling
                  ? null
                  : () => _confirmCancelSubscription(context, isEn),
              icon: _cancelling
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.red,
                      ),
                    )
                  : const Icon(Icons.cancel_outlined, size: 18, color: Colors.red),
              label: Text(
                _cancelling
                    ? (isEn ? 'Cancelling...' : 'Otkazivanje...')
                    : (isEn ? 'Cancel Subscription' : 'Otkaži pretplatu'),
                style: const TextStyle(
                  color: Colors.red,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: Colors.red.shade200, width: 1.2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(vertical: 14),
                backgroundColor: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Purchase flow for users who don't yet have a subscription.
  Widget _buildChoosePlanView(bool isEn, AppStrings l) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
      child: Column(
        children: [
          // ── Plan cards (yearly only) ───────────────
          ..._packages.asMap().entries.map((entry) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _PlanCard(
                package: entry.value,
                featured: entry.key == 0,
                isEn: isEn,
                alreadyOwned:
                    entry.value.id == _ownedPackageId,
              ),
            );
          }),

          Text(
            l.annualNoAutoRenewal,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const TermsScreen()),
                ),
                child: const Text(
                  'Terms & Conditions',
                  style: TextStyle(
                    fontSize: 12,
                    color: Apptheme.bluecolor,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
              const Text('  ·  ', style: TextStyle(color: Colors.grey)),
              GestureDetector(
                onTap: () async {
                  final uri = Uri.parse('https://uzivajlife.online/privacy');
                  if (await canLaunchUrl(uri)) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
                child: const Text(
                  'Privacy Policy',
                  style: TextStyle(
                    fontSize: 12,
                    color: Apptheme.bluecolor,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Data model ────────────────────────────────────────────────────────────────

class SubscriptionPackage {
  final int id;
  final String titleEn;
  final String titleHr;
  final double priceMonthly;
  final double priceYearly;
  final List<String> featuresEn;
  final List<String> featuresHr;

  SubscriptionPackage({
    required this.id,
    required this.titleEn,
    required this.titleHr,
    required this.priceMonthly,
    required this.priceYearly,
    required this.featuresEn,
    required this.featuresHr,
  });

  factory SubscriptionPackage.fromJson(Map<String, dynamic> json) {
    final descEn = json['descriptionEn'] as String? ?? json['description'] as String? ?? '';
    final descHr = json['descriptionHr'] as String? ?? json['description'] as String? ?? '';
    return SubscriptionPackage(
      id: json['id'] as int,
      titleEn: (json['titleEn'] as String? ?? json['title'] as String? ?? '').trim(),
      titleHr: (json['titleHr'] as String? ?? json['title'] as String? ?? '').trim(),
      priceMonthly: (json['priceMonthly'] as num).toDouble(),
      priceYearly: (json['priceYearly'] as num).toDouble(),
      featuresEn: _parseFeatures(descEn),
      featuresHr: _parseFeatures(descHr),
    );
  }

  String title(bool isEn) => isEn ? titleEn : titleHr;
  List<String> features(bool isEn) => isEn ? featuresEn : featuresHr;

  static List<String> _parseFeatures(String html) {
    final liPattern =
        RegExp(r'<li[^>]*>(.*?)</li>', caseSensitive: false, dotAll: true);
    final matches = liPattern.allMatches(html);
    if (matches.isNotEmpty) {
      return matches
          .map((m) => _stripHtml(m.group(1) ?? ''))
          .where((s) => s.isNotEmpty)
          .toList();
    }
    final plain = _stripHtml(html);
    return plain.isNotEmpty ? [plain] : [];
  }

  static String _stripHtml(String html) {
    return html
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .trim();
  }
}

// ── Widgets ───────────────────────────────────────────────────────────────────

class _PlanCard extends StatelessWidget {
  final SubscriptionPackage package;
  final bool featured;
  final bool isEn;
  final bool alreadyOwned;

  const _PlanCard({
    required this.package,
    required this.featured,
    required this.isEn,
    this.alreadyOwned = false,
  });

  @override
  Widget build(BuildContext context) {
    final isMonthly = package.titleEn.toLowerCase().contains('monthly') ||
        package.titleHr.toLowerCase().contains('mjesečno');

    // Ribbon tag
    final ribbonTag = isMonthly
        ? (isEn ? 'REGULAR MONTHLY' : 'MJESEČNO ČLANSTVO')
        : (isEn ? 'FOUNDER ANNUAL' : 'GODIŠNJE ČLANSTVO ZA PRVE ČLANOVE');

    // Title
    final planTitle = isMonthly
        ? (isEn ? 'Regular Monthly' : 'Mjesečno članstvo')
        : (isEn ? 'Founder Annual' : 'Godišnje članstvo za prve članove');

    // Big Price
    final priceStr = isMonthly ? '5' : (isEn ? '3.25' : '3,25');
    final perMonthUnit = isEn ? '/month' : '/mj.';

    // Billing line
    final billingLine = isMonthly
        ? (isEn ? 'Billed monthly. Cancel anytime.' : 'Plaća se mjesečno. Otkaži bilo kada.')
        : (isEn ? 'Billed annually: €39 upfront' : '39 € godišnje, plaćanje unaprijed');

    // Features
    final featuresList = isMonthly
        ? <String>[]
        : (isEn
            ? ['Founder price locked in. First 1,000 members only']
            : [
                'Posebna cijena ostaje ti trajno.',
                'Dostupno samo za prvih 1.000 članova.',
              ]);

    // Button text
    final buttonText = isMonthly
        ? (isEn ? 'Start Monthly' : 'Odaberi mjesečno članstvo')
        : (isEn ? 'Become a Founder' : 'Budi među prvima');

    const orangeColor = Color(0xFFE5A035);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: orangeColor.withValues(alpha: 0.8), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: orangeColor.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: const BoxDecoration(
              color: orangeColor,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
              ),
            ),
            child: Center(
              child: Text(
                ribbonTag,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  planTitle,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      isEn ? '€$priceStr' : '$priceStr €',
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF4F46E5),
                        height: 1,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      perMonthUnit,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF4F46E5),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  billingLine,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: Colors.grey.shade800,
                  ),
                ),

                if (featuresList.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  ...featuresList.map((f) => _Feature(f)),
                ],

                const SizedBox(height: 18),

                SizedBox(
                  width: double.infinity,
                  child: alreadyOwned
                      ? ElevatedButton(
                          onPressed: null,
                          style: ElevatedButton.styleFrom(
                            disabledBackgroundColor: Colors.green.shade50,
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            elevation: 0,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.check_circle,
                                  color: Colors.green.shade600, size: 20),
                              const SizedBox(width: 8),
                              Text(
                                isEn ? 'Current plan' : 'Trenutni plan',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.green.shade700,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ElevatedButton(
                          onPressed: () => _goToSummary(context),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: orangeColor,
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            elevation: 0,
                          ),
                          child: Text(
                            buttonText,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _goToSummary(BuildContext context) async {
    // Guests must log in with their own credentials before subscribing.
    final loggedIn = await UserStorageService().isLoggedIn();
    if (!context.mounted) return;
    if (!loggedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.of(context).loginToSubscribe)),
      );
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OrderSummaryScreen(package: package),
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  final String text;
  const _Feature(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.check, color: Colors.green, size: 16),
          const SizedBox(width: 8),
          Expanded(
              child: Text(text, style: const TextStyle(fontSize: 13, color: Colors.black87))),
        ],
      ),
    );
  }
}

class _DetailChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  const _DetailChip({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, size: 18, color: Colors.grey.shade400),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: valueColor ?? Colors.black87,
          ),
        ),
      ],
    );
  }
}
