import 'package:flutter/material.dart';

/// واترمارک مورب و کم‌رنگ. لایه‌ی جداگانه دارد تا هنگام ورق زدن دوباره کشیده نشود.
class Watermark extends StatelessWidget {
  const Watermark({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final line = List.filled(3, text).join('      ');
    final style = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.bold,
      color: Colors.black.withAlpha(28),
    );
    return RepaintBoundary(
      child: IgnorePointer(
        child: Center(
          child: Transform.rotate(
            angle: -0.5,
            child: OverflowBox(
              maxWidth: double.infinity,
              maxHeight: double.infinity,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 9; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 30),
                      child: Text(line, maxLines: 1, softWrap: false, style: style),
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
