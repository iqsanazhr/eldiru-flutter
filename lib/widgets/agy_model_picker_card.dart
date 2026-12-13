import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../models/eldiru_models.dart';
import '../services/ai_orchestrator_service.dart';
import 'codex_aurora_bar.dart';

/// Antigravity-style AGY Model Picker with family grouping & Codex Reasoning Effort slider.
class AgyModelPickerCard extends StatefulWidget {
  final List<AgyModelInfo> models;
  final String selectedModelId;
  final bool loading;
  final ValueChanged<String> onSelectedModelId;
  final VoidCallback onRefreshModels;

  const AgyModelPickerCard({
    super.key,
    required this.models,
    required this.selectedModelId,
    required this.loading,
    required this.onSelectedModelId,
    required this.onRefreshModels,
  });

  @override
  State<AgyModelPickerCard> createState() => _AgyModelPickerCardState();
}

class _AgyModelPickerCardState extends State<AgyModelPickerCard> {
  bool _expanded = false;

  IconData _vendorIcon(String vendor) {
    switch (vendor) {
      case 'claude':
        return Icons.flare_rounded;
      case 'orchestrator':
        return Icons.hub_rounded;
      default:
        return Icons.auto_awesome_rounded;
    }
  }

  Color _vendorColor(String vendor) {
    switch (vendor) {
      case 'claude':
        return const Color(0xFFC96A42);
      case 'orchestrator':
        return AppColors.effortIndigo;
      default:
        return AppColors.bluePrimary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final families = AiOrchestratorService.groupAgyModelsByFamily(widget.models);

    AgyModelFamily? activeFam;
    var activeTierIdx = 0;
    for (final f in families) {
      final idx = f.tiers.indexWhere((t) => t.id == widget.selectedModelId);
      if (idx != -1) {
        activeFam = f;
        activeTierIdx = idx;
        break;
      }
    }
    if (activeFam == null && families.isNotEmpty) {
      activeFam = families.first;
      activeTierIdx = 0;
    }

    final activeTier = activeFam != null && activeFam.tiers.isNotEmpty ? activeFam.tiers[activeTierIdx] : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'MODEL AGY CLI (SESUAI AKUN)',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
            color: AppColors.inkMuted,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => setState(() => _expanded = !_expanded),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: _expanded ? Colors.white : AppColors.bgCanvas,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _expanded ? AppColors.bluePrimary : AppColors.ink.withOpacity(0.18),
                      width: _expanded ? 1.4 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _vendorIcon(activeFam?.vendor ?? 'gemini'),
                        size: 18,
                        color: _vendorColor(activeFam?.vendor ?? 'gemini'),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                activeFam?.familyName ?? widget.selectedModelId,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                            if (activeTier != null && activeTier.label != 'Default') ...[
                              const SizedBox(width: 6),
                              Text(
                                activeTier.label,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.effortIndigo,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      AnimatedRotation(
                        duration: const Duration(milliseconds: 180),
                        turns: _expanded ? 0.5 : 0,
                        child: Icon(
                          Icons.keyboard_arrow_down_rounded,
                          size: 20,
                          color: _expanded ? AppColors.bluePrimary : AppColors.inkMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 40,
              height: 40,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  side: BorderSide(color: AppColors.ink.withOpacity(0.18)),
                ),
                onPressed: widget.loading ? null : widget.onRefreshModels,
                child: widget.loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 18, color: AppColors.ink),
              ),
            ),
          ],
        ),
        if (_expanded) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.blueBorder, width: 1.4),
              boxShadow: AppColors.copilotCardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Model',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.inkMuted),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${families.length} model',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.inkMuted),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (families.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Belum ada daftar model. Hubungkan ke AGY Cloud Bridge lalu tekan tombol muat ulang (↻).',
                      style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
                    ),
                  )
                else
                  ...families.map((fam) {
                    final isSelected = fam.key == activeFam?.key;
                    final displayTier = isSelected
                        ? activeTier
                        : fam.tiers.firstWhere(
                            (t) => t.label.toLowerCase() == 'medium',
                            orElse: () => fam.tiers.first,
                          );
                    return InkWell(
                      borderRadius: BorderRadius.circular(11),
                      onTap: () {
                        final curLabel = (activeTier?.label ?? 'medium').toLowerCase();
                        final match = fam.tiers.firstWhere(
                          (t) => t.label.toLowerCase() == curLabel,
                          orElse: () => fam.tiers.firstWhere(
                            (t) => t.label.toLowerCase() == 'medium',
                            orElse: () => fam.tiers.first,
                          ),
                        );
                        widget.onSelectedModelId(match.id);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                        margin: const EdgeInsets.only(bottom: 2),
                        decoration: BoxDecoration(
                          color: isSelected ? const Color(0xFFF1F4FB) : Colors.transparent,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: isSelected ? AppColors.effortIndigo.withOpacity(0.25) : Colors.transparent,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(_vendorIcon(fam.vendor), size: 17, color: _vendorColor(fam.vendor)),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      fam.familyName,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                                        color: AppColors.ink,
                                      ),
                                    ),
                                  ),
                                  if (displayTier != null && displayTier.label != 'Default') ...[
                                    const SizedBox(width: 7),
                                    Text(
                                      displayTier.label,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.effortIndigo,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (isSelected)
                              const Icon(Icons.check_rounded, size: 17, color: AppColors.blueTop),
                          ],
                        ),
                      ),
                    );
                  }),
                if (activeFam != null && activeFam.tiers.length > 1) ...[
                  const Divider(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        activeFam.isEffortFamily ? 'Reasoning Effort' : 'Varian Model',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.ink),
                      ),
                      Text(
                        activeTier?.label ?? '',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.effortIndigo,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  CodexReasoningEffortSlider(
                    labels: activeFam.tiers.map((t) => t.label).toList(),
                    selectedIndex: activeTierIdx,
                    onChanged: (idx) {
                      final t = activeFam!.tiers[idx];
                      widget.onSelectedModelId(t.id);
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}
