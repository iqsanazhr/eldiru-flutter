import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../models/eldiru_models.dart';
import 'codex_aurora_bar.dart';

/// Live AI Status Bar with pulsing emerald dot, PID/Provider chip, elapsed timer,
/// Codex cosmic aurora shimmer bar, and live monospace log box.
class LiveAiStatusCard extends StatelessWidget {
  final AiLiveState state;
  final VoidCallback? onAbort;

  const LiveAiStatusCard({
    super.key,
    required this.state,
    this.onAbort,
  });

  String _formatSeconds(int s) {
    if (s < 60) return '${s}d';
    final m = s ~/ 60;
    final rem = (s % 60).toString().padLeft(2, '0');
    return '${m}m ${rem}d';
  }

  @override
  Widget build(BuildContext context) {
    if (!state.running && state.error == null) {
      return const SizedBox.shrink();
    }

    if (!state.running && state.error != null) {
      return Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.errBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.errBorder),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: AppColors.errInk, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                state.error!,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.errInk),
              ),
            ),
          ],
        ),
      );
    }

    final badgeText = state.pid != null ? '${state.providerLabel} • PID ${state.pid}' : state.providerLabel;
    final shortSession = state.conversationId.length >= 8 ? state.conversationId.substring(0, 8) : state.conversationId;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.blueBorder),
        boxShadow: AppColors.copilotCardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.okInk,
                      boxShadow: [BoxShadow(color: AppColors.okInk.withOpacity(0.4), blurRadius: 6)],
                    ),
                  ),
                  const SizedBox(width: 7),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.blueSoft,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.blueBorder),
                    ),
                    child: Text(
                      badgeText,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.blueTop),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.okBg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.okBorder),
                ),
                child: Text(
                  _formatSeconds(state.elapsedSeconds),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: AppColors.okInk,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            state.statusText.isEmpty ? 'AI sedang mengerjakan soal...' : state.statusText,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.ink),
          ),
          const SizedBox(height: 8),
          const CodexAuroraLoadingBar(height: 8),
          if (state.logs.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 72),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.surfaceSoftBlue,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.ink.withOpacity(0.08)),
              ),
              child: SingleChildScrollView(
                reverse: true,
                child: Text(
                  state.logs.join('\n'),
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    height: 1.45,
                    color: AppColors.inkMuted,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  [
                    if (state.model.isNotEmpty) 'Model: ${state.model}',
                    if (shortSession.isNotEmpty) 'Sesi #$shortSession',
                  ].join(' • '),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, color: AppColors.inkMuted),
                ),
              ),
              if (onAbort != null)
                SizedBox(
                  height: 30,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                    ),
                    onPressed: onAbort,
                    child: const Text('Batalkan', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
