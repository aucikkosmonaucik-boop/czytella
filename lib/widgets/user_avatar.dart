import 'package:flutter/material.dart';
import '../services/api_service.dart';

/// Circular user avatar that displays a resolved network image with an initial fallback.
class UserAvatar extends StatelessWidget {
  final String? avatarUrl;
  final String name;
  final double radius;
  final Color? backgroundColor;
  final Color? textColor;
  final double? fontSize;

  const UserAvatar({
    super.key,
    required this.avatarUrl,
    required this.name,
    this.radius = 20,
    this.backgroundColor,
    this.textColor,
    this.fontSize,
  });

  @override
  Widget build(BuildContext context) {
    final resolvedUrl = ApiService.resolveImageUrl(avatarUrl);
    final initial = name.isNotEmpty ? name.substring(0, 1).toUpperCase() : '?';
    final fallback = Text(
      initial,
      style: TextStyle(
        fontWeight: FontWeight.bold,
        color: textColor,
        fontSize: fontSize,
      ),
    );

    return CircleAvatar(
      radius: radius,
      backgroundColor: backgroundColor,
      child: resolvedUrl == null
          ? fallback
          : ClipOval(
              child: Image.network(
                resolvedUrl,
                width: radius * 2,
                height: radius * 2,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => fallback,
              ),
            ),
    );
  }
}
