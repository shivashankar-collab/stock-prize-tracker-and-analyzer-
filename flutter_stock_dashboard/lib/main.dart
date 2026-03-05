import 'dart:convert';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

void main() {
  runApp(const StockDashboardApp());
}

class StockDashboardApp extends StatelessWidget {
  const StockDashboardApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Stock Trend Analyzer',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2563EB)),
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF1F5F9),
      ),
      home: const DashboardPage(),
    );
  }
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final TextEditingController _queryController = TextEditingController(text: 'Apple');
  String _historyWindow = '1y';
  int _forecastDays = 30;

  bool _isLoading = false;
  String? _error;
  String? _symbol;
  String? _companyName;

  List<StockPoint> _points = [];
  List<double?> _ma20 = [];
  List<double?> _ma50 = [];
  List<double?> _rsi14 = [];
  List<double> _forecast = [];

  @override
  void initState() {
    super.initState();
    _analyze();
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _analyze() async {
    final query = _queryController.text.trim();
    if (query.isEmpty) {
      setState(() => _error = 'Enter a company name or symbol.');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final resolved = await _resolveSymbol(query);
      if (resolved == null) {
        throw Exception('Could not identify this company/symbol.');
      }

      final points = await _fetchHistory(resolved.symbol, _historyWindow);
      if (points.length < 40) {
        throw Exception('Not enough market data for analysis.');
      }

      final closes = points.map((e) => e.close).toList();
      final ma20 = _movingAverage(closes, 20);
      final ma50 = _movingAverage(closes, 50);
      final rsi = _computeRsi(closes, 14);
      final forecast = _linearForecast(closes, _forecastDays);

      setState(() {
        _symbol = resolved.symbol;
        _companyName = resolved.companyName;
        _points = points;
        _ma20 = ma20;
        _ma50 = ma50;
        _rsi14 = rsi;
        _forecast = forecast;
      });
    } catch (e) {
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isWide = size.width > 1100;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFF8FAFF), Color(0xFFEFF4FF), Color(0xFFF1F5F9)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(),
              const SizedBox(height: 14),
              _buildControls(),
              const SizedBox(height: 14),
              _buildSummary(),
              const SizedBox(height: 14),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: _isLoading
                    ? const Center(
                        key: ValueKey('loading'),
                        child: Padding(padding: EdgeInsets.all(28), child: CircularProgressIndicator()),
                      )
                    : (_error != null)
                        ? _buildErrorCard(_error!)
                        : (_points.isNotEmpty)
                            ? (isWide ? _buildChartsWide() : _buildChartsNarrow())
                            : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Stack(
      children: [
        Container(
          height: 136,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              colors: [Color(0xFF0B1B45), Color(0xFF123A8A)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        Positioned(
          right: -25,
          top: -22,
          child: Container(
            width: 140,
            height: 140,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [Color(0x66FFFFFF), Color(0x00FFFFFF)],
              ),
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.all(20),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Stock Trend Analyzer',
                style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w700),
              ),
              SizedBox(height: 8),
              Text(
                'Enter company name, inspect market behavior, and project near-term trend.',
                style: TextStyle(color: Color(0xFFDCE7FF), fontSize: 16),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildControls() {
    return HoverLift(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: _cardDecoration(),
        child: Wrap(
          runSpacing: 12,
          spacing: 14,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            SizedBox(
              width: 320,
              child: TextField(
                controller: _queryController,
                decoration: const InputDecoration(
                  labelText: 'Company Name / Symbol',
                  hintText: 'Apple, Tesla, Microsoft, AAPL',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            SizedBox(
              width: 160,
              child: DropdownButtonFormField<String>(
                value: _historyWindow,
                decoration: const InputDecoration(
                  labelText: 'History Window',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: '6mo', child: Text('6 months')),
                  DropdownMenuItem(value: '1y', child: Text('1 year')),
                  DropdownMenuItem(value: '2y', child: Text('2 years')),
                  DropdownMenuItem(value: '5y', child: Text('5 years')),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _historyWindow = value);
                  }
                },
              ),
            ),
            SizedBox(
              width: 260,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Forecast Days: $_forecastDays', style: const TextStyle(fontWeight: FontWeight.w600)),
                  Slider(
                    value: _forecastDays.toDouble(),
                    min: 7,
                    max: 60,
                    divisions: 53,
                    onChanged: (value) => setState(() => _forecastDays = value.round()),
                  ),
                ],
              ),
            ),
            GlowActionButton(
              onTap: _isLoading ? null : _analyze,
              label: 'Analyze',
              icon: Icons.analytics_outlined,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummary() {
    if (_points.isEmpty || _symbol == null) {
      return const SizedBox.shrink();
    }

    final latest = _points.last;
    final prev = _points[_points.length - 2];
    final dailyReturn = ((latest.close - prev.close) / prev.close) * 100;
    final volatility = _annualizedVolatility(_points.map((e) => e.close).toList(), 20) * 100;
    final latestRsi = _rsi14.lastWhere((v) => v != null, orElse: () => null);
    final ma20 = _ma20.lastWhere((v) => v != null, orElse: () => null);
    final ma50 = _ma50.lastWhere((v) => v != null, orElse: () => null);

    final trendBias = _forecast.isNotEmpty && _forecast.last > latest.close ? 'Bullish' : 'Bearish';
    final maSignal = (ma20 != null && ma50 != null && ma20 > ma50) ? 'Bullish MA' : 'Bearish/Neutral MA';
    final rsiSignal = latestRsi == null
        ? 'RSI N/A'
        : (latestRsi >= 70)
            ? 'Overbought'
            : (latestRsi <= 30)
                ? 'Oversold'
                : 'Neutral RSI';

    return HoverLift(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: _cardDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Detected: $_symbol${_companyName != null && _companyName!.isNotEmpty ? ' ($_companyName)' : ''}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text('Signals: $trendBias | $maSignal | $rsiSignal', style: const TextStyle(color: Color(0xFF334155))),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _metricCard('Latest Close', '\$${latest.close.toStringAsFixed(2)}'),
                _metricCard('Daily Return', '${dailyReturn.toStringAsFixed(2)}%'),
                _metricCard('20D Volatility', '${volatility.toStringAsFixed(2)}%'),
                _metricCard('RSI(14)', latestRsi?.toStringAsFixed(2) ?? 'N/A'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChartsWide() {
    return Column(
      key: const ValueKey('chartsWide'),
      children: [
        Row(
          children: [
            Expanded(child: _chartPanel('Price Trend', _priceChart())),
            const SizedBox(width: 14),
            Expanded(child: _chartPanel('Trading Volume', _volumeChart())),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(child: _chartPanel('RSI (14)', _rsiChart())),
            const SizedBox(width: 14),
            Expanded(child: _chartPanel('Forecast', _forecastChart())),
          ],
        ),
      ],
    );
  }

  Widget _buildChartsNarrow() {
    return Column(
      key: const ValueKey('chartsNarrow'),
      children: [
        _chartPanel('Price Trend', _priceChart()),
        const SizedBox(height: 14),
        _chartPanel('Trading Volume', _volumeChart()),
        const SizedBox(height: 14),
        _chartPanel('RSI (14)', _rsiChart()),
        const SizedBox(height: 14),
        _chartPanel('Forecast', _forecastChart()),
      ],
    );
  }

  Widget _chartPanel(String title, Widget chart) {
    return HoverLift(
      child: Container(
        height: 300,
        padding: const EdgeInsets.all(12),
        decoration: _cardDecoration(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            Expanded(child: chart),
          ],
        ),
      ),
    );
  }

  BoxDecoration _cardDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      boxShadow: const [
        BoxShadow(color: Color(0x1A000000), blurRadius: 10, offset: Offset(0, 3)),
      ],
    );
  }

  Widget _metricCard(String title, String value) {
    return HoverLift(
      lift: 4,
      child: Container(
        width: 145,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFF8FAFC), Color(0xFFEFF6FF)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(color: Color(0xFF64748B), fontSize: 12)),
            const SizedBox(height: 6),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorCard(String text) {
    return Container(
      key: const ValueKey('error'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFCA5A5)),
      ),
      child: Text(text, style: const TextStyle(color: Color(0xFF9F1239), fontWeight: FontWeight.w600)),
    );
  }

  Widget _priceChart() {
    final closeSpots = _points.asMap().entries.map((e) => FlSpot(e.key.toDouble(), e.value.close)).toList();
    final ma20Spots = _maSpots(_ma20);
    final ma50Spots = _maSpots(_ma50);

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: (_points.length - 1).toDouble(),
        lineTouchData: LineTouchData(enabled: true),
        gridData: FlGridData(show: true, drawVerticalLine: false, horizontalInterval: _yInterval(_points.map((e) => e.close).toList())),
        titlesData: _titlesData(),
        borderData: FlBorderData(show: false),
        lineBarsData: [
          LineChartBarData(spots: closeSpots, isCurved: true, color: const Color(0xFF2563EB), barWidth: 2.2, dotData: const FlDotData(show: false)),
          LineChartBarData(spots: ma20Spots, isCurved: true, color: const Color(0xFFF97316), barWidth: 2.0, dashArray: [6, 4], dotData: const FlDotData(show: false)),
          LineChartBarData(spots: ma50Spots, isCurved: true, color: const Color(0xFF7C3AED), barWidth: 2.0, dashArray: [2, 5], dotData: const FlDotData(show: false)),
        ],
      ),
    );
  }

  Widget _volumeChart() {
    final bars = <BarChartGroupData>[];
    for (var i = 0; i < _points.length; i++) {
      bars.add(
        BarChartGroupData(
          x: i,
          barRods: [BarChartRodData(toY: _points[i].volume, width: 3, color: const Color(0xFF0EA5E9))],
        ),
      );
    }

    return BarChart(
      BarChartData(
        barTouchData: BarTouchData(enabled: true),
        minY: 0,
        titlesData: _titlesData(showLeft: false, showBottom: false),
        borderData: FlBorderData(show: false),
        gridData: FlGridData(show: true, drawVerticalLine: false),
        barGroups: bars,
      ),
    );
  }

  Widget _rsiChart() {
    final spots = _maSpots(_rsi14);

    return LineChart(
      LineChartData(
        minY: 0,
        maxY: 100,
        minX: 0,
        maxX: (_points.length - 1).toDouble(),
        titlesData: _titlesData(showLeft: false),
        borderData: FlBorderData(show: false),
        extraLinesData: ExtraLinesData(horizontalLines: [
          HorizontalLine(y: 70, color: Colors.redAccent, dashArray: [5, 4], strokeWidth: 1.2),
          HorizontalLine(y: 30, color: Colors.green, dashArray: [5, 4], strokeWidth: 1.2),
        ]),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            color: const Color(0xFF16A34A),
            barWidth: 2.2,
            dotData: const FlDotData(show: false),
          ),
        ],
      ),
    );
  }

  Widget _forecastChart() {
    final closeSpots = _points.asMap().entries.map((e) => FlSpot(e.key.toDouble(), e.value.close)).toList();
    final forecastSpots = _forecast
        .asMap()
        .entries
        .map((e) => FlSpot((_points.length + e.key).toDouble(), e.value))
        .toList();

    final allY = <double>[..._points.map((e) => e.close), ..._forecast];

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: (_points.length + _forecast.length - 1).toDouble(),
        minY: allY.reduce(math.min) * 0.95,
        maxY: allY.reduce(math.max) * 1.05,
        titlesData: _titlesData(),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(enabled: true),
        gridData: FlGridData(show: true, drawVerticalLine: false),
        lineBarsData: [
          LineChartBarData(spots: closeSpots, isCurved: true, color: const Color(0xFF1D4ED8), barWidth: 2.2, dotData: const FlDotData(show: false)),
          LineChartBarData(spots: forecastSpots, isCurved: true, color: const Color(0xFFDC2626), barWidth: 2.2, dashArray: [6, 4], dotData: const FlDotData(show: false)),
        ],
      ),
    );
  }

  FlTitlesData _titlesData({bool showLeft = true, bool showBottom = true}) {
    return FlTitlesData(
      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      leftTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: showLeft,
          reservedSize: 46,
          getTitlesWidget: (value, meta) => Text(value.toStringAsFixed(0), style: const TextStyle(fontSize: 10)),
        ),
      ),
      bottomTitles: AxisTitles(
        sideTitles: SideTitles(
          showTitles: showBottom,
          reservedSize: 34,
          interval: math.max(1, (_points.length / 6).floor()).toDouble(),
          getTitlesWidget: (value, meta) {
            final idx = value.toInt();
            if (idx < 0 || idx >= _points.length) {
              return const SizedBox.shrink();
            }
            final label = DateFormat('yy-MMM').format(_points[idx].date);
            return Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Transform.rotate(
                angle: -0.5,
                child: Text(label, style: const TextStyle(fontSize: 10)),
              ),
            );
          },
        ),
      ),
    );
  }

  List<FlSpot> _maSpots(List<double?> values) {
    final spots = <FlSpot>[];
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      if (v != null) {
        spots.add(FlSpot(i.toDouble(), v));
      }
    }
    return spots;
  }

  double _yInterval(List<double> values) {
    if (values.isEmpty) {
      return 1;
    }
    final minV = values.reduce(math.min);
    final maxV = values.reduce(math.max);
    final span = (maxV - minV).abs();
    if (span == 0) {
      return (maxV.abs() * 0.05).clamp(1, double.infinity).toDouble();
    }
    return (span / 5).clamp(1, double.infinity).toDouble();
  }
}

class StockPoint {
  final DateTime date;
  final double close;
  final double volume;

  StockPoint({required this.date, required this.close, required this.volume});
}

class SymbolResult {
  final String symbol;
  final String? companyName;

  SymbolResult(this.symbol, this.companyName);
}

class HoverLift extends StatefulWidget {
  final Widget child;
  final double lift;
  final Duration duration;

  const HoverLift({
    super.key,
    required this.child,
    this.lift = 6,
    this.duration = const Duration(milliseconds: 180),
  });

  @override
  State<HoverLift> createState() => _HoverLiftState();
}

class _HoverLiftState extends State<HoverLift> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: widget.duration,
        curve: Curves.easeOutCubic,
        transform: Matrix4.identity()..translate(0.0, _hovered ? -widget.lift : 0.0),
        child: AnimatedScale(
          duration: widget.duration,
          curve: Curves.easeOutCubic,
          scale: _hovered ? 1.01 : 1.0,
          child: widget.child,
        ),
      ),
    );
  }
}

class GlowActionButton extends StatefulWidget {
  final VoidCallback? onTap;
  final String label;
  final IconData icon;

  const GlowActionButton({
    super.key,
    required this.onTap,
    required this.label,
    required this.icon,
  });

  @override
  State<GlowActionButton> createState() => _GlowActionButtonState();
}

class _GlowActionButtonState extends State<GlowActionButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 170),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            colors: enabled
                ? (_hovered
                    ? const [Color(0xFF1D4ED8), Color(0xFF3730A3)]
                    : const [Color(0xFF2563EB), Color(0xFF4338CA)])
                : const [Color(0xFF94A3B8), Color(0xFF94A3B8)],
          ),
          boxShadow: _hovered && enabled
              ? const [BoxShadow(color: Color(0x663B82F6), blurRadius: 16, offset: Offset(0, 8))]
              : const [],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(widget.icon, color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    widget.label,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

bool _looksLikeTicker(String text) {
  return RegExp(r'^[A-Za-z.\-]{1,8}$').hasMatch(text);
}

Future<SymbolResult?> _resolveSymbol(String input) async {
  final query = input.trim();
  if (query.isEmpty) {
    return null;
  }

  if (_looksLikeTicker(query) && !query.contains(' ')) {
    return SymbolResult(query.toUpperCase(), null);
  }

  final uri = Uri.parse('https://query1.finance.yahoo.com/v1/finance/search?q=${Uri.encodeQueryComponent(query)}');
  final map = await _getJson(uri) as Map<String, dynamic>?;
  if (map == null) {
    return null;
  }
  final quotes = (map['quotes'] as List<dynamic>? ?? []);

  for (final item in quotes) {
    final q = item as Map<String, dynamic>;
    final type = (q['quoteType'] ?? '').toString().toUpperCase();
    final symbol = (q['symbol'] ?? '').toString().toUpperCase();
    if (symbol.isNotEmpty && (type == 'EQUITY' || type == 'ETF')) {
      final name = (q['shortname'] ?? q['longname'] ?? '').toString();
      return SymbolResult(symbol, name);
    }
  }

  for (final item in quotes) {
    final q = item as Map<String, dynamic>;
    final symbol = (q['symbol'] ?? '').toString().toUpperCase();
    if (symbol.isNotEmpty) {
      final name = (q['shortname'] ?? q['longname'] ?? '').toString();
      return SymbolResult(symbol, name);
    }
  }

  return null;
}

Future<List<StockPoint>> _fetchHistory(String symbol, String range) async {
  final uri = Uri.parse('https://query1.finance.yahoo.com/v8/finance/chart/$symbol?range=$range&interval=1d');
  final body = await _getJson(uri) as Map<String, dynamic>?;
  if (body == null) {
    throw Exception('Unable to fetch market data. CORS/network blocked on web. Try Windows target.');
  }
  final chart = (body['chart'] ?? {}) as Map<String, dynamic>;
  final resultList = (chart['result'] as List<dynamic>? ?? []);
  if (resultList.isEmpty) {
    throw Exception('No market data found for this symbol.');
  }

  final result = resultList.first as Map<String, dynamic>;
  final timestamps = (result['timestamp'] as List<dynamic>? ?? []);
  final indicators = (result['indicators'] as Map<String, dynamic>? ?? {});
  final quoteList = (indicators['quote'] as List<dynamic>? ?? []);
  if (quoteList.isEmpty) {
    throw Exception('No quote data available.');
  }

  final quote = quoteList.first as Map<String, dynamic>;
  final closes = (quote['close'] as List<dynamic>? ?? []);
  final volumes = (quote['volume'] as List<dynamic>? ?? []);

  final points = <StockPoint>[];
  final n = math.min(timestamps.length, math.min(closes.length, volumes.length));
  for (var i = 0; i < n; i++) {
    final close = (closes[i] as num?)?.toDouble();
    final volume = (volumes[i] as num?)?.toDouble();
    if (close == null || volume == null) {
      continue;
    }

    final ts = (timestamps[i] as num).toInt();
    points.add(StockPoint(date: DateTime.fromMillisecondsSinceEpoch(ts * 1000, isUtc: true).toLocal(), close: close, volume: volume));
  }

  return points;
}

Future<dynamic> _getJson(Uri url) async {
  Future<dynamic> tryFetch(Uri uri) async {
    final response = await http.get(uri);
    if (response.statusCode != 200) {
      return null;
    }
    return jsonDecode(response.body);
  }

  // Native targets can usually call Yahoo directly.
  if (!kIsWeb) {
    return tryFetch(url);
  }

  // Browser builds may hit CORS; use proxy fallbacks.
  final proxyUrls = <Uri>[
    Uri.parse('https://api.allorigins.win/raw?url=${Uri.encodeComponent(url.toString())}'),
    Uri.parse('https://cors.isomorphic-git.org/${url.toString()}'),
    Uri.parse('https://api.codetabs.com/v1/proxy/?quest=${Uri.encodeComponent(url.toString())}'),
    Uri.parse('https://corsproxy.io/?${Uri.encodeComponent(url.toString())}'),
  ];

  for (final p in proxyUrls) {
    try {
      final data = await tryFetch(p);
      if (data != null) {
        return data;
      }
    } catch (_) {
      // try next fallback
    }
  }

  return null;
}

List<double?> _movingAverage(List<double> values, int window) {
  final out = List<double?>.filled(values.length, null);
  if (values.length < window) {
    return out;
  }

  var running = 0.0;
  for (var i = 0; i < values.length; i++) {
    running += values[i];
    if (i >= window) {
      running -= values[i - window];
    }
    if (i >= window - 1) {
      out[i] = running / window;
    }
  }
  return out;
}

List<double?> _computeRsi(List<double> values, int period) {
  final out = List<double?>.filled(values.length, null);
  if (values.length <= period) {
    return out;
  }

  for (var i = period; i < values.length; i++) {
    var gains = 0.0;
    var losses = 0.0;
    for (var j = i - period + 1; j <= i; j++) {
      final delta = values[j] - values[j - 1];
      if (delta >= 0) {
        gains += delta;
      } else {
        losses += -delta;
      }
    }

    final avgGain = gains / period;
    final avgLoss = losses / period;
    if (avgLoss == 0) {
      out[i] = 100;
      continue;
    }
    final rs = avgGain / avgLoss;
    out[i] = 100 - (100 / (1 + rs));
  }

  return out;
}

double _annualizedVolatility(List<double> closes, int window) {
  if (closes.length <= window) {
    return 0;
  }

  final returns = <double>[];
  for (var i = 1; i < closes.length; i++) {
    returns.add((closes[i] - closes[i - 1]) / closes[i - 1]);
  }

  final recent = returns.length > window ? returns.sublist(returns.length - window) : returns;
  final mean = recent.reduce((a, b) => a + b) / recent.length;
  final variance = recent.map((e) => (e - mean) * (e - mean)).reduce((a, b) => a + b) / recent.length;
  return math.sqrt(variance) * math.sqrt(252);
}

List<double> _linearForecast(List<double> closes, int futureDays) {
  final n = closes.length;
  if (n < 2) {
    return [];
  }

  var sumX = 0.0;
  var sumY = 0.0;
  var sumXY = 0.0;
  var sumXX = 0.0;

  for (var i = 0; i < n; i++) {
    final x = i.toDouble();
    final y = closes[i];
    sumX += x;
    sumY += y;
    sumXY += x * y;
    sumXX += x * x;
  }

  final slopeDenominator = (n * sumXX - sumX * sumX);
  if (slopeDenominator == 0) {
    return List<double>.filled(futureDays, closes.last);
  }

  final slope = (n * sumXY - sumX * sumY) / slopeDenominator;
  final intercept = (sumY - slope * sumX) / n;

  final out = <double>[];
  for (var i = 0; i < futureDays; i++) {
    final x = (n + i).toDouble();
    out.add(intercept + slope * x);
  }
  return out;
}
