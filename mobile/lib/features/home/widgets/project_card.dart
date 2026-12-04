import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../models/project.dart';

/// A saved room tile; image URL and headers come from `ProjectsState`.
class ProjectCard extends StatelessWidget {
  const ProjectCard({
    super.key,
    required this.project,
    required this.imageUrl,
    required this.headers,
    required this.dateLabel,
    required this.onTap,
    required this.onLongPress,
  });

  final Project project;
  final String imageUrl;
  final Map<String, String> headers;
  final String dateLabel;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CachedNetworkImage(
              imageUrl: imageUrl,
              httpHeaders: headers,
              fit: BoxFit.cover,
              placeholder: (_, _) => const ColoredBox(color: Color(0xFFE9E2D6)),
              errorWidget: (_, _, _) => const ColoredBox(
                color: Color(0xFFE9E2D6),
                child: Icon(Icons.broken_image_outlined, color: muted),
              ),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xCC1B1815)],
                  stops: [0.45, 1],
                ),
              ),
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        project.hasMask
                            ? Icons.check_circle
                            : Icons.brush_outlined,
                        size: 14,
                        color: project.hasMask
                            ? const Color(0xFFBFD3B8)
                            : Colors.white70,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        project.hasMask ? 'Mask ready' : 'Needs a mask',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    dateLabel,
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
