import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../data/repository.dart';
import '../../domain/inr_engine.dart';
import '../../domain/models.dart';

// ---------------------------------------------------------------------------
// Layout helpers
// ---------------------------------------------------------------------------

class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    this.title,
    this.icon,
    required this.child,
    this.color,
    this.onTap,
    this.trailing,
  });

  final String? title;
  final IconData? icon;
  final Widget child;
  final Color? color;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: color,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(children: [
                    if (icon != null) ...[
                      Icon(icon, color: CC.teal, size: 24),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Text(title!,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: CC.navy, fontWeight: FontWeight.w700)),
                    ),
                    if (trailing != null) trailing!,
                  ]),
                ),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

class LabelValue extends StatelessWidget {
  const LabelValue(this.label, this.value, {super.key, this.valueColor});
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
              flex: 5,
              child: Text(label, style: const TextStyle(color: CC.muted, fontSize: 15))),
          const SizedBox(width: 8),
          Expanded(
            flex: 6,
            child: Text(value,
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w600, color: valueColor ?? CC.ink)),
          ),
        ],
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.alert, this.label, {super.key, this.large = false});
  final AlertLevel alert;
  final String label;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final (fg, bg, icon) = CC.forAlert(alert);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: large ? 14 : 10, vertical: large ? 8 : 5),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(30)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: fg, size: large ? 22 : 16),
        const SizedBox(width: 6),
        Flexible(
          child: Text(label,
              style: TextStyle(
                  color: fg, fontWeight: FontWeight.w700, fontSize: large ? 16 : 13)),
        ),
      ]),
    );
  }
}

class ReviewBadge extends StatelessWidget {
  const ReviewBadge(this.status, this.t, {super.key});
  final ReviewStatus status;
  final Strings t;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (status) {
      ReviewStatus.pending => (Icons.schedule_rounded, CC.grey),
      ReviewStatus.verified => (Icons.verified_rounded, CC.teal),
      ReviewStatus.rejected => (Icons.block_rounded, CC.red),
    };
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 16, color: color),
      const SizedBox(width: 4),
      Flexible(
        child: Text(t.get('inr.review.${status.name}'),
            style: TextStyle(fontSize: 13, color: color, fontWeight: FontWeight.w600)),
      ),
    ]);
  }
}

class SyntheticBanner extends StatelessWidget {
  const SyntheticBanner(this.t, {super.key});
  final Strings t;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
        color: CC.saffronSoft,
        child: Text(t.get('app.synthetic'),
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: CC.amber, fontWeight: FontWeight.w700, fontSize: 13)),
      );
}

/// Renders a list of translation keys as patient instructions. For draft
/// dialects, each safety-critical message is followed by its Hindi version.
class SafetyMessages extends StatelessWidget {
  const SafetyMessages(this.keys, this.t, {super.key, this.color});
  final List<String> keys;
  final Strings t;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (final k in keys) {
      items.add(Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Icon(Icons.circle, size: 8, color: color ?? CC.navy),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.get(k), style: const TextStyle(fontSize: 17, height: 1.45)),
              if (t.safetyCompanion(k) != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('${t.get('lang.hindiCopy')} ${t.safetyCompanion(k)}',
                      style: const TextStyle(
                          fontSize: 15, color: CC.muted, fontStyle: FontStyle.italic)),
                ),
            ]),
          ),
        ]),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: items);
  }
}

class DraftLanguageNotice extends StatelessWidget {
  const DraftLanguageNotice(this.t, {super.key});
  final Strings t;

  @override
  Widget build(BuildContext context) {
    if (!t.isDraftDialect) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: CC.saffronSoft, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        const Icon(Icons.translate_rounded, color: CC.amber),
        const SizedBox(width: 10),
        Expanded(child: Text(t.get('lang.draftWarning'), style: const TextStyle(fontSize: 14))),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------
// Emergency call buttons
// ---------------------------------------------------------------------------

Future<void> dial(String number) async {
  final uri = Uri(scheme: 'tel', path: number);
  await launchUrl(uri);
}

class EmergencyCard extends StatelessWidget {
  const EmergencyCard(this.t, {super.key, this.contactName, this.contactPhone});
  final Strings t;
  final String? contactName;
  final String? contactPhone;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: CC.redSoft,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.emergency_rounded, color: CC.red, size: 28),
            const SizedBox(width: 10),
            Text(t.get('home.emergencyTitle'),
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w800, color: CC.red)),
          ]),
          const SizedBox(height: 8),
          SafetyMessages(const ['home.emergencyBody'], t, color: CC.red),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: CC.red),
            onPressed: () => dial('108'),
            icon: const Icon(Icons.call_rounded),
            label: Text(t.get('home.call108')),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: CC.red),
            onPressed: () => dial('112'),
            icon: const Icon(Icons.call_rounded),
            label: Text(t.get('home.call112')),
          ),
          if (contactPhone != null && contactPhone!.isNotEmpty) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => dial(contactPhone!),
              icon: const Icon(Icons.family_restroom_rounded),
              label: Text(t.get('home.callContact', {'name': contactName ?? ''})),
            ),
          ],
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// INR trend chart (no third-party chart library)
// ---------------------------------------------------------------------------

class InrChart extends StatelessWidget {
  const InrChart({super.key, required this.results, this.lower, this.upper, required this.t});
  final List<InrResult> results; // any order
  final double? lower;
  final double? upper;
  final Strings t;

  @override
  Widget build(BuildContext context) {
    final pts = [...results]..sort((a, b) => a.sampleDate.compareTo(b.sampleDate));
    if (pts.length < 2) {
      return SizedBox(
        height: 60,
        child: Center(
            child: Text(pts.isEmpty ? t.get('inr.noResults') : '',
                style: const TextStyle(color: CC.muted))),
      );
    }
    return Semantics(
      label: t.get('inr.trend'),
      child: SizedBox(
        height: 200,
        child: CustomPaint(
          painter: _InrPainter(pts, lower, upper, t),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _InrPainter extends CustomPainter {
  _InrPainter(this.pts, this.lower, this.upper, this.t);
  final List<InrResult> pts;
  final double? lower;
  final double? upper;
  final Strings t;

  @override
  void paint(Canvas canvas, Size size) {
    const left = 34.0, bottom = 22.0, top = 8.0, right = 8.0;
    final w = size.width - left - right;
    final h = size.height - top - bottom;
    final values = pts.map((p) => p.value).toList();
    var maxV = values.reduce(math.max);
    var minV = values.reduce(math.min);
    if (upper != null) maxV = math.max(maxV, upper!);
    if (lower != null) minV = math.min(minV, lower!);
    maxV = (maxV + 0.5).ceilToDouble();
    minV = math.max(0, (minV - 0.5).floorToDouble());
    final span = math.max(0.5, maxV - minV);
    final t0 = pts.first.sampleDate.millisecondsSinceEpoch.toDouble();
    final t1 = pts.last.sampleDate.millisecondsSinceEpoch.toDouble();
    final tspan = math.max(1.0, t1 - t0);
    double x(DateTime d) => left + (d.millisecondsSinceEpoch - t0) / tspan * w;
    double y(double v) => top + h - (v - minV) / span * h;

    // Target band
    if (lower != null && upper != null) {
      canvas.drawRect(Rect.fromLTRB(left, y(upper!), left + w, y(lower!)),
          Paint()..color = CC.okSoft);
    }
    // Grid + labels
    final grid = Paint()
      ..color = const Color(0xFFE4E0D6)
      ..strokeWidth = 1;
    for (var v = minV; v <= maxV + 0.001; v += span > 4 ? 1 : 0.5) {
      canvas.drawLine(Offset(left, y(v)), Offset(left + w, y(v)), grid);
      _text(canvas, v.toStringAsFixed(1), Offset(0, y(v) - 8), 11, CC.muted);
    }
    // Line
    final line = Paint()
      ..color = CC.navy
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    final path = Path()..moveTo(x(pts.first.sampleDate), y(pts.first.value));
    for (final p in pts.skip(1)) {
      path.lineTo(x(p.sampleDate), y(p.value));
    }
    canvas.drawPath(path, line);
    // Points coloured by classification
    for (final p in pts) {
      final (fg, _, _) = CC.forAlert(CC.alertForClassification(p.classification));
      canvas.drawCircle(Offset(x(p.sampleDate), y(p.value)), 5.5, Paint()..color = fg);
      canvas.drawCircle(Offset(x(p.sampleDate), y(p.value)), 2.5, Paint()..color = Colors.white);
    }
    // X labels: first and last date
    _text(canvas, '${pts.first.sampleDate.day} ${t.month(pts.first.sampleDate.month)}',
        Offset(left, size.height - 16), 11, CC.muted);
    final lastLabel = '${pts.last.sampleDate.day} ${t.month(pts.last.sampleDate.month)}';
    _text(canvas, lastLabel, Offset(left + w - 44, size.height - 16), 11, CC.muted);
  }

  void _text(Canvas c, String s, Offset o, double size, Color color) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: TextStyle(fontSize: size, color: color)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, o);
  }

  @override
  bool shouldRepaint(covariant _InrPainter old) =>
      old.pts != pts || old.lower != lower || old.upper != upper;
}

// ---------------------------------------------------------------------------
// Async helpers
// ---------------------------------------------------------------------------

class AsyncBuilder<T> extends StatelessWidget {
  const AsyncBuilder({super.key, required this.future, required this.builder});
  final Future<T> future;
  final Widget Function(BuildContext, T) builder;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: future,
      builder: (ctx, snap) {
        if (snap.hasError) {
          final e = snap.error;
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                e is AccessDenied ? 'Access denied' : 'Error: $e',
                textAlign: TextAlign.center,
                style: const TextStyle(color: CC.red),
              ),
            ),
          );
        }
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        return builder(ctx, snap.data as T);
      },
    );
  }
}

void showSnack(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(msg, style: const TextStyle(fontSize: 16)),
    backgroundColor: error ? CC.red : CC.navy,
    behavior: SnackBarBehavior.floating,
  ));
}

Future<bool> confirmDialog(BuildContext context,
    {required String title, required String body, required String yes, required String no}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(body, style: const TextStyle(fontSize: 17)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(no)),
        FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(100, 48)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(yes)),
      ],
    ),
  );
  return r ?? false;
}

Future<DateTime?> pickDate(BuildContext context,
    {DateTime? initial, DateTime? first, DateTime? last}) {
  final now = DateTime.now();
  return showDatePicker(
    context: context,
    initialDate: initial ?? now,
    firstDate: first ?? DateTime(2000),
    lastDate: last ?? DateTime(now.year + 2),
  );
}

/// Shows an image inline, or opens a PDF in the phone's viewer.
Future<void> openAttachment(BuildContext context, String path, Strings t) async {
  final f = File(path);
  if (!await f.exists()) {
    if (context.mounted) showSnack(context, t.get('reports.fileMissing'), error: true);
    return;
  }
  if (path.toLowerCase().endsWith('.pdf')) {
    await OpenFilex.open(path, type: 'application/pdf');
    return;
  }
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => Scaffold(
      appBar: AppBar(),
      backgroundColor: Colors.black,
      body: InteractiveViewer(child: Center(child: Image.file(f))),
    ),
  ));
}

String fmtDateTime(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} '
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String fmtDate(DateTime? d) => d == null
    ? '-'
    : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
