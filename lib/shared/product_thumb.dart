import 'dart:io';

import 'package:flutter/material.dart';

/// Product photo, or a coloured initial when there is none.
class ProductThumb extends StatelessWidget {
  const ProductThumb(
      {super.key, required this.name, this.imagePath, this.size = 48});
  final String name;
  final String? imagePath;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      color: scheme.primaryContainer,
      child: Text(initial,
          style: TextStyle(
              fontSize: size * 0.42,
              fontWeight: FontWeight.w800,
              color: scheme.onPrimaryContainer)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: size,
        height: size,
        child: imagePath == null
            ? fallback
            : Image.file(File(imagePath!),
                fit: BoxFit.cover,
                cacheWidth: (size * 2).toInt(),
                errorBuilder: (_, __, ___) => fallback),
      ),
    );
  }
}
