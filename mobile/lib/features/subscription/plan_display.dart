class PlanDisplayInfo {
  final String productId;
  final String title;
  final String subtitle;
  final String mockPriceString;
  final List<String> features;
  final bool highlighted;
  final String? highlightLabel;

  const PlanDisplayInfo({
    required this.productId,
    required this.title,
    required this.subtitle,
    required this.mockPriceString,
    required this.features,
    this.highlighted = false,
    this.highlightLabel,
  });
}

const planDisplayInfos = [
  PlanDisplayInfo(
    productId: 'com.finmind.mobile.scanforecast.monthly',
    title: 'Smart Scan & Forecast',
    subtitle: 'Unlimited scanning & budget forecasts',
    mockPriceString: 'RM7.90/month',
    features: [
      'Unlimited receipt scans',
      'Unlimited Forecast Agent queries',
      'Smart auto-categorization',
    ],
  ),
  PlanDisplayInfo(
    productId: 'com.finmind.mobile.grouppool.monthly',
    title: 'Group Pool',
    subtitle: 'For frequent group trips',
    mockPriceString: 'RM4.90/month',
    features: [
      'Unlimited groups',
      'Unlimited group receipt scans',
      'Itemized bill splitting',
      'Settle-up summaries',
    ],
  ),
  PlanDisplayInfo(
    productId: 'com.finmind.mobile.allaccess.monthly',
    title: 'All Access',
    subtitle: 'Everything, for less',
    mockPriceString: 'RM9.90/month',
    features: [
      'Unlimited receipt scans',
      'Unlimited Forecast Agent queries',
      'Smart auto-categorization',
      'Unlimited groups',
      'Unlimited group receipt scans',
      'Itemized bill splitting',
      'Settle-up summaries',
    ],
    highlighted: true,
    highlightLabel: 'Best value',
  ),
];
