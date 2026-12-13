import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../models/eldiru_models.dart';
import 'emil_design_primitives.dart';

enum DashboardFilter {
  all,
  ongoing,
  deadline,
  completed,
  courses,
}

extension DashboardFilterExt on DashboardFilter {
  String get label {
    switch (this) {
      case DashboardFilter.all:
        return 'Semua';
      case DashboardFilter.ongoing:
        return 'Berlangsung';
      case DashboardFilter.deadline:
        return 'Tenggat';
      case DashboardFilter.completed:
        return 'Selesai';
      case DashboardFilter.courses:
        return 'Mata Kuliah';
    }
  }
}

/// Redesigned Native Eldiru Dashboard built with /emil-design-eng craft & KasKu Atmospheric tokens.
/// Displays ALL academic tasks & quizzes across statuses (Semua, Berlangsung, Tenggat H-3/Terlewat,
/// Selesai) plus Course Syllabus 1–16 and Assignment Inspector with AI analysis.
class EldiruDashboardView extends StatefulWidget {
  final String studentName;
  final List<EldiruCourse> courses;
  final List<EldiruAssignment> tasks;
  final int contextFileCount;
  final EldiruCourseDetails? selectedCourseDetails;
  final EldiruAssignmentDetail? selectedAssignmentDetail;
  final bool loadingOverview;
  final bool loadingCourseDetail;
  final bool loadingAssignmentDetail;
  final bool aiRunning;
  final String? notice;

  final VoidCallback onRefresh;
  final VoidCallback onOpenFullscreenWeb;
  final VoidCallback onOpenContextTab;
  final Widget? heroActions;
  final ValueChanged<EldiruCourse> onOpenCourse;
  final VoidCallback onCloseCourseDetail;
  final ValueChanged<EldiruAssignment> onTapTask;
  final void Function(String url, String courseName) onOpenAssignmentByUrl;
  final VoidCallback onCloseAssignmentDetail;
  final ValueChanged<EldiruAssignmentDetail> onAnalyzeAssignmentWithAi;
  final ValueChanged<String> onOpenUrlInWebEldiru;
  final ValueChanged<EldiruMaterialItem> onAttachMaterialToContext;
  final ValueChanged<EldiruMaterialItem> onSummarizeMaterialWithAi;

  const EldiruDashboardView({
    super.key,
    required this.studentName,
    required this.courses,
    required this.tasks,
    required this.contextFileCount,
    required this.selectedCourseDetails,
    required this.selectedAssignmentDetail,
    required this.loadingOverview,
    required this.loadingCourseDetail,
    required this.loadingAssignmentDetail,
    required this.aiRunning,
    required this.notice,
    required this.onRefresh,
    required this.onOpenFullscreenWeb,
    required this.onOpenContextTab,
    this.heroActions,
    required this.onOpenCourse,
    required this.onCloseCourseDetail,
    required this.onTapTask,
    required this.onOpenAssignmentByUrl,
    required this.onCloseAssignmentDetail,
    required this.onAnalyzeAssignmentWithAi,
    required this.onOpenUrlInWebEldiru,
    required this.onAttachMaterialToContext,
    required this.onSummarizeMaterialWithAi,
  });

  @override
  State<EldiruDashboardView> createState() => _EldiruDashboardViewState();
}

class _EldiruDashboardViewState extends State<EldiruDashboardView> {
  DashboardFilter _filter = DashboardFilter.all;

  String _greeting() {
    final h = DateTime.now().hour;
    if (h >= 4 && h <= 10) return 'Selamat Pagi';
    if (h >= 11 && h <= 14) return 'Selamat Siang';
    if (h >= 15 && h <= 18) return 'Selamat Sore';
    return 'Selamat Malam';
  }

  String _displayStudentName() {
    final raw = widget.studentName.trim();
    if (raw.isEmpty) return 'Dashboard Eldiru';
    final parts = raw.replaceAll('.', ' ').split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return raw;
    return parts.map((p) => p[0].toUpperCase() + p.substring(1)).join(' ');
  }

  List<EldiruAssignment> get _ongoingTasks =>
      widget.tasks.where((t) => !t.isCompleted).toList();

  List<EldiruAssignment> get _deadlineTasks =>
      widget.tasks.where((t) => !t.isCompleted && (t.isUrgentH3 || t.isOverdue)).toList();

  List<EldiruAssignment> get _completedTasks =>
      widget.tasks.where((t) => t.isCompleted).toList();

  List<EldiruAssignment> get _filteredTasks {
    switch (_filter) {
      case DashboardFilter.all:
        return widget.tasks;
      case DashboardFilter.ongoing:
        return _ongoingTasks;
      case DashboardFilter.deadline:
        return _deadlineTasks;
      case DashboardFilter.completed:
        return _completedTasks;
      case DashboardFilter.courses:
        return const [];
    }
  }

  void _selectFilter(DashboardFilter next) {
    if (_filter == next) return;
    setState(() => _filter = next);
  }

  @override
  Widget build(BuildContext context) {
    final isDrillingDetail = widget.selectedAssignmentDetail != null ||
        widget.loadingAssignmentDetail ||
        (_filter == DashboardFilter.courses && (widget.selectedCourseDetails != null || widget.loadingCourseDetail));

    return RefreshIndicator(
      color: AppColors.bluePrimary,
      onRefresh: () async => widget.onRefresh(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        padding: EdgeInsets.fromLTRB(16, 10, 16, 114 + MediaQuery.of(context).padding.bottom),
        children: [
          // 1. Atmospheric Floating Hero Greeting (directly on Cobalt backdrop)
          _buildHeroRow(),
          const SizedBox(height: 16),

          // 2. Signature Ceramic Academic Overview Card
          EmilStaggerReveal(
            index: 0,
            child: _buildOverviewCard(),
          ),

          if (widget.notice != null) ...[
            const SizedBox(height: 12),
            _buildNoticeBanner(widget.notice!),
          ],

          // 3. Urgent Deadline Spotlight Carousel (only when urgent/overdue tasks exist & not in detail view)
          if (!isDrillingDetail && _deadlineTasks.isNotEmpty) ...[
            const SizedBox(height: 20),
            EmilStaggerReveal(
              index: 1,
              child: _buildUrgentSpotlightSection(),
            ),
          ],

          const SizedBox(height: 20),

          // 4. Crisp Horizontal Filter Pill Strip
          _buildFilterPillStrip(),
          const SizedBox(height: 12),

          // 5. Smoothly Animated Content Region (Assignment Detail / Task List / Courses & Syllabus)
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            switchInCurve: EmilCurves.easeOut,
            switchOutCurve: EmilCurves.easeOut,
            child: _buildActiveSection(),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroRow() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _greeting(),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withOpacity(0.84),
                      letterSpacing: 0.1,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _displayStudentName(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -0.5,
                      height: 1.15,
                    ),
                  ),
                ],
              ),
            ),
            if (widget.heroActions != null) ...[
              const SizedBox(width: 8),
              widget.heroActions!,
            ],
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            _buildGlassChip(
              dotColor: const Color(0xFF4ADE80),
              label: 'SSO Aktif • Auto Re-Login',
            ),
            EmilPressableScale(
              onTap: widget.onOpenContextTab,
              child: _buildGlassChip(
                icon: Icons.layers_rounded,
                label: '${widget.contextFileCount} Konteks AI',
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildGlassChip({Color? dotColor, IconData? icon, required String label}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.17),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withOpacity(0.24), width: 0.7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dotColor != null) ...[
            Container(
              width: 6.5,
              height: 6.5,
              decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          if (icon != null) ...[
            Icon(icon, size: 12, color: Colors.white.withOpacity(0.92)),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewCard() {
    final total = widget.tasks.length;
    final ongoing = _ongoingTasks.length;
    final deadline = _deadlineTasks.length;
    final completed = _completedTasks.length;
    final pct = total == 0 ? 0.0 : (completed / total).clamp(0.0, 1.0);
    final pctInt = (pct * 100).round();

    return EmilSquircleCard(
      cornerRadius: 26,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'PROGRES AKADEMIK',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: AppColors.inkMuted,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      total == 0
                          ? '${widget.courses.length} Mata Kuliah Aktif'
                          : '$ongoing aktif dari $total tugas & kuis',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: completed > 0 ? AppColors.okBg : AppColors.blueSoft,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: completed > 0 ? AppColors.okBorder : AppColors.blueBorder,
                    width: 0.8,
                  ),
                ),
                child: Text(
                  '$pctInt% Selesai',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: completed > 0 ? AppColors.okInk : AppColors.blueTop,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Tooltip(
                message: 'Sinkron Tugas & Matkul Eldiru',
                child: EmilPressableScale(
                  pressedScale: 0.90,
                  onTap: widget.loadingOverview ? null : widget.onRefresh,
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.ink.withOpacity(0.08), width: 0.7),
                    ),
                    child: Center(
                      child: widget.loadingOverview
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(color: AppColors.bluePrimary, strokeWidth: 2),
                            )
                          : const Icon(Icons.sync_rounded, size: 15, color: AppColors.inkMuted),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Slim smooth completion progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: Container(
              height: 6,
              width: double.infinity,
              color: AppColors.surfaceElevated,
              child: Align(
                alignment: Alignment.centerLeft,
                child: AnimatedFractionallySizedBox(
                  duration: const Duration(milliseconds: 260),
                  curve: EmilCurves.easeOut,
                  widthFactor: total == 0 ? 0.0 : pct.clamp(0.04, 1.0),
                  child: Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [AppColors.bluePrimary, AppColors.okInk],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 14),
          Divider(height: 1, thickness: 0.6, color: AppColors.ink.withOpacity(0.07)),
          const SizedBox(height: 12),

          // Clean 4-column interactive metric strip (no nested boxes!)
          Row(
            children: [
              Expanded(
                child: _buildMetricColumn(
                  label: 'Semua',
                  count: total,
                  dotColor: AppColors.ink,
                  selected: _filter == DashboardFilter.all,
                  onTap: () => _selectFilter(DashboardFilter.all),
                ),
              ),
              _buildMetricDivider(),
              Expanded(
                child: _buildMetricColumn(
                  label: 'Berlangsung',
                  count: ongoing,
                  dotColor: AppColors.bluePrimary,
                  selected: _filter == DashboardFilter.ongoing,
                  onTap: () => _selectFilter(DashboardFilter.ongoing),
                ),
              ),
              _buildMetricDivider(),
              Expanded(
                child: _buildMetricColumn(
                  label: 'Tenggat',
                  count: deadline,
                  dotColor: deadline > 0 ? AppColors.errInk : AppColors.warnInk,
                  selected: _filter == DashboardFilter.deadline,
                  onTap: () => _selectFilter(DashboardFilter.deadline),
                ),
              ),
              _buildMetricDivider(),
              Expanded(
                child: _buildMetricColumn(
                  label: 'Selesai',
                  count: completed,
                  dotColor: AppColors.okInk,
                  selected: _filter == DashboardFilter.completed,
                  onTap: () => _selectFilter(DashboardFilter.completed),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricDivider() {
    return Container(
      width: 0.7,
      height: 28,
      color: AppColors.ink.withOpacity(0.08),
    );
  }

  Widget _buildMetricColumn({
    required String label,
    required int count,
    required Color dotColor,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return EmilPressableScale(
      pressedScale: 0.94,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: EmilCurves.easeOut,
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        decoration: BoxDecoration(
          color: selected ? AppColors.blueSoft.withOpacity(0.75) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
                ),
                const SizedBox(width: 5),
                Text(
                  '$count',
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                    color: AppColors.ink,
                    height: 1.1,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                color: selected ? AppColors.blueTop : AppColors.inkMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoticeBanner(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppColors.warnBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.warnBorder, width: 0.8),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, size: 17, color: AppColors.warnInk),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.warnInk),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUrgentSpotlightSection() {
    final items = _deadlineTasks.take(6).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              const Text(
                'TENGGAT TERDEKAT',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                  color: AppColors.inkMuted,
                ),
              ),
              const SizedBox(width: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.errBg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.errBorder, width: 0.7),
                ),
                child: Text(
                  '${_deadlineTasks.length}',
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    fontFeatures: [FontFeature.tabularFigures()],
                    color: AppColors.errInk,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 138,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, idx) {
              final task = items[idx];
              final isOverdue = task.isOverdue;
              return SizedBox(
                width: 248,
                child: EmilSquircleCard(
                  cornerRadius: 22,
                  padding: const EdgeInsets.all(14),
                  borderColor: isOverdue ? AppColors.errBorder : AppColors.warnBorder,
                  onTap: () => widget.onTapTask(task),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: isOverdue ? AppColors.errBg : AppColors.warnBg,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              isOverdue ? 'TERLEWAT' : 'H-3 MENDESAK',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.3,
                                color: isOverdue ? AppColors.errInk : AppColors.warnInk,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            task.isQuiz ? 'KUIS' : 'TUGAS',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: AppColors.inkMuted,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        task.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                          height: 1.25,
                        ),
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          Icon(
                            Icons.schedule_rounded,
                            size: 13,
                            color: isOverdue ? AppColors.errInk : AppColors.inkMuted,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              task.dueDateText.isNotEmpty
                                  ? task.dueDateText
                                  : (task.courseName.isNotEmpty ? task.courseName : 'Buka detail'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isOverdue ? AppColors.errInk : AppColors.inkMuted,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 15,
                            color: isOverdue ? AppColors.errInk : AppColors.bluePrimary,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFilterPillStrip() {
    final counts = <DashboardFilter, int>{
      DashboardFilter.all: widget.tasks.length,
      DashboardFilter.ongoing: _ongoingTasks.length,
      DashboardFilter.deadline: _deadlineTasks.length,
      DashboardFilter.completed: _completedTasks.length,
      DashboardFilter.courses: widget.courses.length,
    };

    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: DashboardFilter.values.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, idx) {
          final f = DashboardFilter.values[idx];
          final active = _filter == f;
          final cnt = counts[f] ?? 0;

          return EmilPressableScale(
            pressedScale: 0.95,
            onTap: () {
              if (widget.selectedAssignmentDetail != null) {
                widget.onCloseAssignmentDetail();
              }
              _selectFilter(f);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: EmilCurves.iosDrawer,
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              decoration: BoxDecoration(
                color: active ? AppColors.inkDark : Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: active ? AppColors.inkDark : AppColors.ink.withOpacity(0.09),
                  width: 0.8,
                ),
                boxShadow: active
                    ? [
                        BoxShadow(
                          color: AppColors.inkDark.withOpacity(0.16),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    f.label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: active ? Colors.white : AppColors.ink,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: active ? Colors.white.withOpacity(0.18) : AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$cnt',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: active ? Colors.white : AppColors.inkMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildActiveSection() {
    if (widget.loadingAssignmentDetail) {
      return const Padding(
        key: ValueKey('loading_assign'),
        padding: EdgeInsets.all(36),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
      );
    }

    if (widget.selectedAssignmentDetail != null) {
      return KeyedSubtree(
        key: ValueKey('assign_${widget.selectedAssignmentDetail!.url}'),
        child: _buildAssignmentInspector(widget.selectedAssignmentDetail!),
      );
    }

    if (_filter == DashboardFilter.courses) {
      return KeyedSubtree(
        key: ValueKey('courses_${widget.selectedCourseDetails?.course.id ?? 'list'}'),
        child: _buildCoursesSection(),
      );
    }

    return KeyedSubtree(
      key: ValueKey('tasks_${_filter.name}_${_filteredTasks.length}'),
      child: _buildTasksListCard(_filteredTasks),
    );
  }

  Widget _buildTasksListCard(List<EldiruAssignment> list) {
    if (widget.loadingOverview && list.isEmpty) {
      return const EmilSquircleCard(
        padding: EdgeInsets.symmetric(vertical: 28, horizontal: 20),
        child: Column(
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.bluePrimary),
            ),
            SizedBox(height: 12),
            Text(
              'Memindai seluruh tugas, kuis, dan progres Eldiru...',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.inkMuted),
            ),
          ],
        ),
      );
    }

    if (list.isEmpty) {
      final emptyMsg = switch (_filter) {
        DashboardFilter.completed => 'Belum ada tugas yang ditandai selesai di Eldiru.',
        DashboardFilter.deadline => 'Tidak ada tugas tenggat H-3 yang mendesak saat ini.',
        DashboardFilter.ongoing => 'Semua tugas aktif sudah selesai — kerja bagus!',
        _ => 'Belum ada tugas atau kuis yang terdeteksi. Tarik ke bawah untuk menyinkronkan ulang.',
      };
      return EmilSquircleCard(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: _filter == DashboardFilter.deadline || _filter == DashboardFilter.ongoing
                    ? AppColors.okBg
                    : AppColors.blueSoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                _filter == DashboardFilter.deadline || _filter == DashboardFilter.ongoing
                    ? Icons.check_circle_outline_rounded
                    : Icons.inbox_rounded,
                color: _filter == DashboardFilter.deadline || _filter == DashboardFilter.ongoing
                    ? AppColors.okInk
                    : AppColors.blueTop,
                size: 22,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              emptyMsg,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.inkMuted, height: 1.4),
            ),
          ],
        ),
      );
    }

    return EmilSquircleCard(
      cornerRadius: 24,
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: List.generate(list.length, (idx) {
          final task = list[idx];
          return Column(
            children: [
              EmilStaggerReveal(
                index: idx,
                staggerStep: const Duration(milliseconds: 30),
                child: _buildTaskRow(task),
              ),
              if (idx < list.length - 1)
                Divider(
                  height: 1,
                  thickness: 0.6,
                  indent: 68,
                  endIndent: 16,
                  color: AppColors.ink.withOpacity(0.07),
                ),
            ],
          );
        }),
      ),
    );
  }

  Widget _buildTaskRow(EldiruAssignment task) {
    final status = task.lifecycleStatus;
    final Color iconBg;
    final Color iconFg;
    final IconData iconData;
    final String chipLabel;
    final Color chipBg;
    final Color chipFg;

    switch (status) {
      case TaskLifecycleStatus.completed:
        iconBg = AppColors.okBg;
        iconFg = AppColors.okInk;
        iconData = Icons.check_rounded;
        chipLabel = task.gradeText.isNotEmpty ? 'Selesai • ${task.gradeText}' : 'Selesai';
        chipBg = AppColors.okBg;
        chipFg = AppColors.okInk;
        break;
      case TaskLifecycleStatus.overdue:
        iconBg = AppColors.errBg;
        iconFg = AppColors.errInk;
        iconData = Icons.warning_amber_rounded;
        chipLabel = 'Terlewat';
        chipBg = AppColors.errBg;
        chipFg = AppColors.errInk;
        break;
      case TaskLifecycleStatus.urgent:
        iconBg = AppColors.warnBg;
        iconFg = AppColors.warnInk;
        iconData = task.isQuiz ? Icons.quiz_rounded : Icons.bolt_rounded;
        chipLabel = 'H-3';
        chipBg = AppColors.warnBg;
        chipFg = AppColors.warnInk;
        break;
      case TaskLifecycleStatus.ongoing:
        iconBg = AppColors.blueSoft;
        iconFg = AppColors.blueTop;
        iconData = task.isQuiz ? Icons.quiz_outlined : Icons.assignment_outlined;
        chipLabel = task.isQuiz ? 'Kuis' : 'Aktif';
        chipBg = AppColors.blueSoft;
        chipFg = AppColors.blueTop;
        break;
    }

    final metaParts = [
      if (task.courseName.isNotEmpty) task.courseName,
      if (task.dueDateText.isNotEmpty) task.dueDateText,
      if (task.dueDateText.isEmpty && task.sectionName.isNotEmpty) task.sectionName,
    ];

    return EmilPressableScale(
      pressedScale: 0.985,
      onTap: () => widget.onTapTask(task),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(iconData, color: iconFg, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: status == TaskLifecycleStatus.completed ? AppColors.inkMuted : AppColors.ink,
                      height: 1.25,
                    ),
                  ),
                  if (metaParts.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      metaParts.join(' • '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: AppColors.inkMuted),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: chipBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    chipLabel,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: chipFg),
                  ),
                ),
                const SizedBox(height: 4),
                const Icon(Icons.chevron_right_rounded, size: 17, color: AppColors.inkTertiary),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAssignmentInspector(EldiruAssignmentDetail d) {
    return EmilSquircleCard(
      cornerRadius: 24,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              EmilPressableScale(
                pressedScale: 0.92,
                onTap: widget.onCloseAssignmentDetail,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: const Icon(Icons.arrow_back_rounded, size: 18, color: AppColors.ink),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (d.courseName.isNotEmpty)
                      Text(
                        d.courseName.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: AppColors.blueTop,
                        ),
                      ),
                    Text(
                      d.title,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: d.isImmutableSubmitted ? AppColors.okBg : AppColors.warnBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: d.isImmutableSubmitted ? AppColors.okBorder : AppColors.warnBorder,
                width: 0.8,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      d.isImmutableSubmitted ? Icons.verified_user_rounded : Icons.schedule_rounded,
                      size: 16,
                      color: d.isImmutableSubmitted ? AppColors.okInk : AppColors.warnInk,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        d.isImmutableSubmitted
                            ? 'IMMUTABLE GUARD • Sudah Dikumpulkan (${d.submissionStatus})'
                            : 'Berlangsung • ${d.submissionStatus}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: d.isImmutableSubmitted ? AppColors.okInk : AppColors.warnInk,
                        ),
                      ),
                    ),
                  ],
                ),
                if (d.dueDate.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text('Tenggat: ${d.dueDate}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.ink)),
                ],
                if (d.timeRemaining.isNotEmpty)
                  Text('Sisa Waktu: ${d.timeRemaining}', style: const TextStyle(fontSize: 11.5, color: AppColors.inkMuted)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Text(
            'INSTRUKSI DOSEN',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
              color: AppColors.inkMuted,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            d.instructions.isNotEmpty
                ? d.instructions
                : 'Tidak ada teks deskripsi langsung. Periksa lampiran atau buka halaman asli di Web Eldiru.',
            style: const TextStyle(fontSize: 13, color: AppColors.ink, height: 1.5),
          ),
          if (d.attachments.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: d.attachments
                  .map(
                    (a) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.blueSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.attach_file_rounded, size: 14, color: AppColors.blueTop),
                          const SizedBox(width: 5),
                          Text(
                            a.name,
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.blueTop),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: EmilPressableScale(
                  onTap: widget.aiRunning ? null : () => widget.onAnalyzeAssignmentWithAi(d),
                  child: Container(
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: AppColors.primaryButtonGradient,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.bluePrimary.withOpacity(0.28),
                          blurRadius: 12,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.auto_awesome_rounded, size: 17, color: Colors.white),
                        SizedBox(width: 7),
                        Text(
                          'Bedah Tugas + AI',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              EmilPressableScale(
                onTap: () => widget.onOpenUrlInWebEldiru(d.url),
                child: Container(
                  height: 46,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Center(
                    child: Text(
                      'Buka Web',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.ink),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCoursesSection() {
    if (widget.loadingCourseDetail) {
      return const Padding(
        padding: EdgeInsets.all(36),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
      );
    }

    if (widget.selectedCourseDetails != null) {
      final details = widget.selectedCourseDetails!;
      return EmilSquircleCard(
        cornerRadius: 24,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                EmilPressableScale(
                  pressedScale: 0.92,
                  onTap: widget.onCloseCourseDetail,
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(Icons.arrow_back_rounded, size: 18, color: AppColors.ink),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    details.course.name,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Divider(height: 1, thickness: 0.6, color: AppColors.ink.withOpacity(0.08)),
            ...details.sections.map(
              (sec) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 14, bottom: 6),
                    child: Text(
                      sec.name.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: AppColors.blueTop,
                      ),
                    ),
                  ),
                  ...sec.items.map(
                    (item) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: item.isGroupSelectionGuarded
                                  ? AppColors.errBg
                                  : (item.kind == 'assignment'
                                      ? AppColors.warnBg
                                      : (item.kind == 'quiz' ? const Color(0xFFF3EFFE) : AppColors.blueSoft)),
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Text(
                              item.badge,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: item.isGroupSelectionGuarded
                                    ? AppColors.errInk
                                    : (item.kind == 'assignment'
                                        ? AppColors.warnInk
                                        : (item.kind == 'quiz' ? AppColors.effortViolet : AppColors.blueTop)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.title,
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.ink),
                                ),
                                if (item.isGroupSelectionGuarded)
                                  const Text(
                                    'Terkunci — Group Selection Guard',
                                    style: TextStyle(fontSize: 10.5, color: AppColors.errInk, fontWeight: FontWeight.w600),
                                  ),
                              ],
                            ),
                          ),
                          if (item.isGroupSelectionGuarded)
                            const Icon(Icons.lock_rounded, size: 17, color: AppColors.errInk)
                          else if (item.kind == 'assignment')
                            TextButton(
                              onPressed: () => widget.onOpenAssignmentByUrl(item.url, details.course.name),
                              child: const Text('Bedah', style: TextStyle(fontWeight: FontWeight.w700)),
                            )
                          else if (item.kind == 'quiz')
                            TextButton(
                              onPressed: () => widget.onOpenUrlInWebEldiru(item.url),
                              child: const Text('Buka Kuis', style: TextStyle(fontWeight: FontWeight.w700)),
                            )
                          else if (item.isDownloadableContext)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextButton(
                                  onPressed: () => widget.onAttachMaterialToContext(item),
                                  child: const Text('+ Konteks', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                                ),
                                IconButton(
                                  tooltip: 'Ringkas materi dengan AI',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.auto_awesome_rounded, size: 17, color: AppColors.bluePrimary),
                                  onPressed: widget.aiRunning ? null : () => widget.onSummarizeMaterialWithAi(item),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (widget.courses.isEmpty) {
      return const EmilSquircleCard(
        padding: EdgeInsets.all(22),
        child: Text(
          'Belum ada daftar mata kuliah. Ketuk ikon Sinkron di kanan atas untuk menarik mata kuliah aktif Eldiru Anda.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12.5, color: AppColors.inkMuted, height: 1.45),
        ),
      );
    }

    const palette = [
      (Color(0xFFEDF3FF), Color(0xFF2A5BC4)),
      (Color(0xFFF3EFFE), Color(0xFF7456F2)),
      (Color(0xFFEAF9F0), Color(0xFF008F3C)),
      (Color(0xFFFFFBEB), Color(0xFFB45309)),
    ];

    return EmilSquircleCard(
      cornerRadius: 24,
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: List.generate(widget.courses.length, (idx) {
          final c = widget.courses[idx];
          final (bg, fg) = palette[idx % palette.length];
          final words = c.name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
          final initials = words.length >= 2
              ? '${words[0][0]}${words[1][0]}'.toUpperCase()
              : (c.name.isNotEmpty ? c.name.substring(0, c.name.length >= 2 ? 2 : 1).toUpperCase() : 'MK');

          return Column(
            children: [
              EmilStaggerReveal(
                index: idx,
                staggerStep: const Duration(milliseconds: 30),
                child: EmilPressableScale(
                  pressedScale: 0.985,
                  onTap: () => widget.onOpenCourse(c),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: bg,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Center(
                            child: Text(
                              initials,
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: fg),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                c.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.ink, height: 1.25),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                c.shortName.isNotEmpty ? c.shortName : 'Course ID ${c.id}',
                                style: const TextStyle(fontSize: 11, color: AppColors.inkMuted, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, size: 19, color: AppColors.inkTertiary),
                      ],
                    ),
                  ),
                ),
              ),
              if (idx < widget.courses.length - 1)
                Divider(
                  height: 1,
                  thickness: 0.6,
                  indent: 68,
                  endIndent: 16,
                  color: AppColors.ink.withOpacity(0.07),
                ),
            ],
          );
        }),
      ),
    );
  }
}
