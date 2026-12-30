import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../services/update_service.dart';
import '../theme/kignit_theme.dart';

/// Floating card offering a newer Kignit release, shown above the dock.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({
    super.key,
    required this.controller,
    required this.strings,
  });

  final UpdateController controller;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final update = controller.update;
        if (!controller.visible || update == null) {
          return const SizedBox.shrink();
        }
        final c = context.kignit;
        final s = strings;
        final stage = controller.stage;
        final downloading = stage == UpdateStage.downloading;
        final pct = (controller.progress * 100).floor();

        final body = switch (stage) {
          UpdateStage.downloading => s.updateDownloading(pct),
          UpdateStage.needsPermission => s.updateNeedsPermission,
          UpdateStage.ready => s.updateReady,
          UpdateStage.failed => s.updateFailed,
          _ => s.updateAvailableBody,
        };
        final action = switch (stage) {
          UpdateStage.needsPermission || UpdateStage.ready => s.updateInstallBtn,
          UpdateStage.failed => s.updateRetryBtn,
          _ => s.updateBtn,
        };

        return Material(
          color: c.card2,
          elevation: 8,
          shadowColor: c.shadow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: c.line),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.updateAvailableTitle(update.version),
                  style: KignitTheme.display(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: c.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: KignitTheme.mono(
                    fontSize: 11.5,
                    color: stage == UpdateStage.failed ? c.dangerFg : c.mute,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 10),
                if (downloading)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: controller.progress,
                      minHeight: 6,
                      backgroundColor: c.track,
                      valueColor: AlwaysStoppedAnimation<Color>(c.acc),
                    ),
                  )
                else
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: controller.dismiss,
                        child: Text(
                          s.updateLaterBtn,
                          style: KignitTheme.display(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: c.mute,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: controller.start,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: c.acc,
                          foregroundColor: c.onAcc,
                          elevation: 0,
                        ),
                        child: Text(
                          action,
                          style: KignitTheme.display(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: c.onAcc,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
