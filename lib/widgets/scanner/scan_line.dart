import 'package:flutter/material.dart';

/// A glowing line that sweeps up and down inside the viewfinder, so the
/// cashier can see the barcode scanner is live and looking.
class ScanLine extends StatefulWidget {
  final double width;
  final double height;
  final Color color;

  const ScanLine({
    super.key,
    this.width = 250,
    this.height = 150,
    this.color = Colors.redAccent,
  });

  @override
  State<ScanLine> createState() => _ScanLineState();
}

class _ScanLineState extends State<ScanLine>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const inset = 10.0;
    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: AnimatedBuilder(
        animation: _sweep,
        builder: (context, _) {
          final t = Curves.easeInOut.transform(_sweep.value);
          return Stack(
            children: [
              Positioned(
                left: inset,
                right: inset,
                top: inset + t * (widget.height - 2 * inset - 2),
                child: Container(
                  height: 2,
                  decoration: BoxDecoration(
                    color: widget.color,
                    boxShadow: [
                      BoxShadow(
                        color: widget.color.withValues(alpha: 0.6),
                        blurRadius: 8,
                        spreadRadius: 1,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
