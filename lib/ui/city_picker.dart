import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../data/cities.dart';
import 'bits.dart';

/// A bottom sheet with the city list. Returns the chosen city, or null if dismissed.
Future<String?> pickCity(BuildContext context, {String? current}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: C.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
    ),
    builder: (sheet) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(color: C.faint, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 22, S.pad, 4),
              child: Text('Your city', style: T.display(28)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(S.pad, 0, S.pad, 12),
              child: Text('Your votes count for it in the City War, and city-only battles open to you.',
                  style: T.body(14, color: C.muted)),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 12),
                children: [
                  for (final city in kCities)
                    Pressable(
                      dim: true,
                      onTap: () => Navigator.of(sheet).pop(city),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: S.pad, vertical: 15),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(city,
                                  style: T.body(17, w: city == current ? FontWeight.w700 : FontWeight.w500)),
                            ),
                            if (city == current) Icon(Icons.check, size: 20, color: C.ink),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
