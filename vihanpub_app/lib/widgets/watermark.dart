import 'package:flutter/material.dart';

/// واترمارک مورب و کم‌رنگ. لمس را رد می‌کند تا صفحه‌گردانی کار کند.
class Watermark extends StatelessWidget {
  const Watermark({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final line = List.filled(3, text).join('        ');
    return IgnorePointer(
      child: Opacity(
        opacity: 0.12,
        child: Transform.rotate(
          angle: -0.5,
          child: OverflowBox(
            maxWidth: double.infinity,
            maxHeight: double.infinity,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 12; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 26),
                    child: Text(
                      line,
                      maxLines: 1,
                      softWrap: false,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.black,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
