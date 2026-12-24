import 'package:barcode/barcode.dart';
import 'package:flutter/material.dart';

import '../../domain/models/product.dart';
import '../common/document_kit.dart';
import '../common/ui_kit.dart';

/// Draws [data] as a Code 128 barcode, the kind every shop scanner reads.
class BarcodeBars extends StatelessWidget {
  const BarcodeBars(this.data, {super.key, this.height = 36});

  final String data;
  final double height;

  static bool canDraw(String data) => data.isNotEmpty && Barcode.code128().isValid(data);

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: CustomPaint(painter: _BarsPainter(data), size: Size.infinite),
      );
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.data);

  final String data;

  @override
  void paint(Canvas canvas, Size size) {
    if (!BarcodeBars.canDraw(data)) return;
    final ink = Paint()..color = Colors.black;
    for (final e in Barcode.code128().make(data, width: size.width, height: size.height)) {
      if (e is BarcodeBar && e.black) canvas.drawRect(Rect.fromLTWH(e.left, e.top, e.width, e.height), ink);
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.data != data;
}

/// One A4 sheet of price labels, three across and eight down, for sticky
/// label paper. Each label has the shop's name, the product, its price and
/// its barcode.
class LabelSheetPage extends StatelessWidget {
  const LabelSheetPage({super.key, required this.doc, required this.labels});

  static const perSheet = 24;

  final DocumentContext doc;
  final List<Product> labels;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(18, 24, 18, 24),
      child: GridView.count(
        crossAxisCount: 3,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 186 / 98,
        mainAxisSpacing: 0,
        crossAxisSpacing: 0,
        children: [
          for (final p in labels.take(perSheet))
            Container(
              margin: const EdgeInsets.all(3),
              padding: const EdgeInsets.fromLTRB(6, 4, 6, 3),
              decoration: BoxDecoration(border: Border.all(color: paperLine, width: 0.6), borderRadius: BorderRadius.circular(4)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(doc.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: paperText(6.5, color: paperMuted, height: 1.2)),
                Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: paperText(8.5, weight: FontWeight.w600, height: 1.25)),
                Text(formatMoney(p.sellingPriceMinor, doc.locale), style: paperText(11, weight: FontWeight.bold, color: doc.accent, height: 1.2)),
                const Spacer(),
                if (p.barcode != null) BarcodeBars(p.barcode!, height: 26),
                if (p.barcode != null) Text(p.barcode!, textAlign: TextAlign.center, style: paperText(6.5, height: 1.2)),
              ]),
            ),
        ],
      ),
    );
  }
}
