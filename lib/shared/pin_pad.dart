import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Large on-screen numeric keypad with PIN dots. Used for login and setup.
class PinPad extends StatelessWidget {
  const PinPad({
    super.key,
    required this.pin,
    required this.onChanged,
    this.maxLength = 6,
    this.enabled = true,
    this.onSubmit,
  });

  final String pin;
  final ValueChanged<String> onChanged;
  final int maxLength;
  final bool enabled;
  final VoidCallback? onSubmit;

  void _add(String d) {
    if (!enabled || pin.length >= maxLength) return;
    HapticFeedback.selectionClick();
    onChanged(pin + d);
  }

  void _back() {
    if (!enabled || pin.isEmpty) return;
    onChanged(pin.substring(0, pin.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget key(String label, {VoidCallback? onTap, Widget? child}) => Padding(
          padding: const EdgeInsets.all(5),
          child: SizedBox(
            width: 76,
            height: 62,
            child: FilledButton.tonal(
              onPressed: enabled ? onTap : null,
              style: FilledButton.styleFrom(
                  padding: EdgeInsets.zero, minimumSize: const Size(76, 62)),
              child: child ?? Text(label, style: const TextStyle(fontSize: 24)),
            ),
          ),
        );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(maxLength, (i) {
            final filled = i < pin.length;
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 6),
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: filled ? scheme.secondary : Colors.transparent,
                border: Border.all(color: scheme.outline, width: 1.5),
              ),
            );
          }),
        ),
        const SizedBox(height: 16),
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [for (final d in row) key(d, onTap: () => _add(d))],
          ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            key('', onTap: _back, child: const Icon(Icons.backspace_outlined)),
            key('0', onTap: () => _add('0')),
            key('', onTap: onSubmit, child: const Icon(Icons.check)),
          ],
        ),
      ],
    );
  }
}
