import 'dart:convert';

import '../core/security/eldiru_safety_guards.dart';
import '../models/eldiru_models.dart';
import 'eldiru_portal_service.dart';

class EldiruSkillToolCall {
  final String tool;
  final Map<String, dynamic> args;

  const EldiruSkillToolCall({required this.tool, required this.args});
}

/// 100% On-Device Eldiru Academic Engine Skill Bridge for Real Gemini Web (Android & iOS — NO PC needed!).
/// Gives real `gemini.google.com/app` live read-only access to Eldiru courses, assignments,
/// instructions, and slide materials while enforcing all Absolute Safety Guards.
class EldiruSkillBridge {
  static const List<String> supportedTools = [
    'list_courses',
    'get_assignments',
    'get_course_details',
    'get_assignment_detail',
    'read_material',
  ];

  static String friendlyToolLabel(String tool) {
    switch (tool) {
      case 'list_courses':
        return 'Daftar Mata Kuliah';
      case 'get_assignments':
        return 'Daftar Tugas & Kuis';
      case 'get_course_details':
        return 'Silabus & Materi';
      case 'get_assignment_detail':
        return 'Instruksi Tugas';
      case 'read_material':
        return 'Membaca Slide Materi';
      default:
        return tool;
    }
  }

  /// Builds a clean single-turn or multi-turn prompt for the Invisible Native Chat + Auto-Tool Loop.
  static String buildInvisibleAgentPrompt({
    required String userRequest,
    required String studentName,
    required List<EldiruCourse> courses,
    required List<EldiruAssignment> tasks,
    required List<AcademicChatMessage> recentHistory,
    List<CourseContextFile> contextFiles = const [],
    String extraNotes = '',
  }) {
    final ongoing = tasks.where((t) => !t.isCompleted).toList();
    final urgent = ongoing.where((t) => t.isUrgentH3 || t.isOverdue).toList();
    final completed = tasks.where((t) => t.isCompleted).toList();

    final buf = StringBuffer()
      ..writeln('Anda adalah EldiruKu AI — Asisten Akademik pintar milik ${studentName.isNotEmpty ? studentName : "mahasiswa"} di Unsoed.')
      ..writeln('Jawab langsung, rapi, dan ramah dalam Bahasa Indonesia menggunakan Markdown ringkas (tebal, poin, inline `kode`).')
      ..writeln('PATUHI SAFETY GUARDS: dilarang menyentuh pemilihan kelompok (choicegroup), dilarang mengubah tugas Submitted, dilarang submit kuis.')
      ..writeln()
      ..writeln('TOOL ELDIRU (OPSIONAL — HANYA keluarkan jika butuh data detail dari portal Eldiru):')
      ..writeln('Jika Anda butuh data lebih detail (misal instruksi tugas, silabus matkul, atau isi slide), balas HANYA dengan satu blok JSON ini (tanpa teks lain):')
      ..writeln('```eldiru-tool')
      ..writeln('{"eldiru_tool": "NAMA_TOOL", ...parameter}')
      ..writeln('```')
      ..writeln('Tools: `list_courses`, `get_assignments` (`filter`: `ongoing|deadline|completed|all`), `get_course_details` (`course_keyword`), `get_assignment_detail` (`url`), `read_material` (`url`).')
      ..writeln('Jika snapshot di bawah sudah cukup untuk menjawab, JANGAN panggil tool — langsung jawab mahasiswa.')
      ..writeln()
      ..writeln('=== SNAPSHOT ELDIRU ===')
      ..writeln('Matkul (${courses.length}): ${courses.take(15).map((c) => "${c.name} [${c.id}]").join("; ")}')
      ..writeln('Tugas Berlangsung: ${ongoing.length} (Mendesak/Terlewat: ${urgent.length}) • Selesai: ${completed.length}');

    if (ongoing.isNotEmpty) {
      buf.writeln('Daftar Tugas Berlangsung:');
      for (final t in ongoing.take(12)) {
        buf.writeln('- [${t.lifecycleStatus.label}] ${t.title} (${t.courseName}${t.dueDateText.isNotEmpty ? ", ${t.dueDateText}" : ""}) | ${t.url}');
      }
    }

    if (contextFiles.isNotEmpty || extraNotes.trim().isNotEmpty) {
      buf.writeln();
      buf.writeln('=== MATERI KONTEKS TERLAMPIR ===');
      if (extraNotes.trim().isNotEmpty) buf.writeln(extraNotes.trim());
      for (final f in contextFiles) {
        if (f.textContent.trim().isNotEmpty) {
          final slice = f.textContent.length > 16000 ? f.textContent.substring(0, 16000) : f.textContent;
          buf.writeln('[File: ${f.name}]\n$slice');
        }
      }
    }

    if (recentHistory.isNotEmpty) {
      buf.writeln();
      buf.writeln('=== RIWAYAT CHAT TERAKHIR ===');
      for (final m in recentHistory.skip(recentHistory.length > 4 ? recentHistory.length - 4 : 0)) {
        final role = m.isUser ? 'Mahasiswa' : 'Asisten';
        final slice = m.text.length > 600 ? '${m.text.substring(0, 600)}...' : m.text;
        buf.writeln('$role: $slice');
      }
    }

    buf.writeln();
    buf.writeln('=== PESAN MAHASISWA ===');
    buf.writeln(userRequest.trim());
    return buf.toString();
  }

  /// Extracts a tool call JSON block (`{"eldiru_tool": "..."}`) from Gemini's reply text.
  static EldiruSkillToolCall? parseToolCallFromText(String text) {
    if (!text.contains('eldiru_tool')) return null;
    final fenced = RegExp(
      r'```(?:eldiru-tool|json)?\s*(\{[\s\S]*?"eldiru_tool"[\s\S]*?\})\s*```',
      caseSensitive: false,
    ).allMatches(text);
    String? candidate = fenced.isNotEmpty ? fenced.last.group(1) : null;
    candidate ??= RegExp(r'\{\s*"eldiru_tool"\s*:[^}]+\}').firstMatch(text)?.group(0);
    if (candidate == null) return null;

    try {
      final decoded = jsonDecode(candidate);
      if (decoded is Map<String, dynamic>) {
        final tool = (decoded['eldiru_tool'] ?? '').toString().trim();
        if (tool.isNotEmpty) {
          return EldiruSkillToolCall(tool: tool, args: decoded);
        }
      }
    } catch (_) {}
    return null;
  }

  /// Builds the 1-click Skill Activation prompt sent into real Gemini Web.
  static String buildSkillActivationPrompt({
    required String studentName,
    required List<EldiruCourse> courses,
    required List<EldiruAssignment> tasks,
  }) {
    final ongoing = tasks.where((t) => !t.isCompleted).toList();
    final urgent = ongoing.where((t) => t.isUrgentH3 || t.isOverdue).toList();
    final completed = tasks.where((t) => t.isCompleted).toList();

    final buf = StringBuffer()
      ..writeln('[ELDIRU_SKILL_ACTIVATE — /eldiru-academic-engine On-Device]')
      ..writeln('Anda sekarang terhubung langsung ke akun Eldiru Moodle Unsoed milik ${studentName.isNotEmpty ? studentName : "mahasiswa"} melalui Eldiru Skill Bridge di HP.')
      ..writeln()
      ..writeln('ATURAN KEAMANAN MUTLAK (WAJIB DIPATUHI):')
      ..writeln('1. Group Selection Guard: Dilarang keras memasuki/memilih/keluar dari modul kelompok (choicegroup/groupselect).')
      ..writeln('2. Submission Immutability Guard: Tugas berstatus Submitted / Selesai bersifat read-only.')
      ..writeln('3. Quiz No-Submit Guard: Jangan pernah melakukan finish/submit kuis otomatis.')
      ..writeln()
      ..writeln('PROTOKOL TOOL-CALLING ELDIRU (OTOMATIS DIEKSEKUSI APLIKASI):')
      ..writeln('Jika Anda butuh data real-time dari Eldiru, keluarkan SATU blok JSON persis seperti ini lalu berhenti dan tunggu hasil dari aplikasi:')
      ..writeln('```eldiru-tool')
      ..writeln('{"eldiru_tool": "NAMA_TOOL", ...parameter}')
      ..writeln('```')
      ..writeln('Daftar tool tersedia:')
      ..writeln('- `{"eldiru_tool": "list_courses"}` → daftar seluruh mata kuliah aktif')
      ..writeln('- `{"eldiru_tool": "get_assignments", "filter": "ongoing|deadline|completed|all"}` → daftar tugas & kuis beserta tenggat dan status')
      ..writeln('- `{"eldiru_tool": "get_course_details", "course_keyword": "nama/id matkul"}` → silabus pertemuan 1–16, materi PDF/PPTX, tugas, dan kuis')
      ..writeln('- `{"eldiru_tool": "get_assignment_detail", "url": "https://eldiru.unsoed.ac.id/mod/assign/view.php?id=..."}` → instruksi lengkap dosen, lampiran soal, & status pengumpulan')
      ..writeln('- `{"eldiru_tool": "read_material", "url": "https://eldiru.unsoed.ac.id/mod/resource/view.php?id=..."}` → ekstrak isi teks slide PPTX/DOCX/Halaman Eldiru')
      ..writeln()
      ..writeln('RINGKASAN SNAPSHOT SAAT INI:')
      ..writeln('- Mata kuliah aktif: ${courses.length}')
      ..writeln('- Tugas & kuis berlangsung (belum dikerjakan): ${ongoing.length} (Mendesak H-3/Terlewat: ${urgent.length})')
      ..writeln('- Sudah selesai: ${completed.length}');

    if (courses.isNotEmpty) {
      buf.writeln('- Daftar matkul: ${courses.take(15).map((c) => "${c.name} [${c.id}]").join("; ")}');
    }
    buf.writeln();
    buf.writeln('Konfirmasi singkat dalam Bahasa Indonesia bahwa Eldiru Skill sudah aktif dan tanyakan tugas atau mata kuliah mana yang ingin dibahas.');
    return buf.toString();
  }

  /// Builds a rich prompt to hand off a specific assignment directly into real Gemini Web.
  static String buildAssignmentHandoffPrompt(EldiruAssignmentDetail d) {
    final buf = StringBuffer()
      ..writeln('Tolong bedah dan bantu saya mengerjakan tugas Eldiru berikut secara terstruktur dalam Bahasa Indonesia:')
      ..writeln()
      ..writeln('**Judul Tugas:** ${d.title}');
    if (d.courseName.isNotEmpty) buf.writeln('**Mata Kuliah:** ${d.courseName}');
    if (d.dueDate.isNotEmpty) buf.writeln('**Tenggat Waktu:** ${d.dueDate}');
    if (d.timeRemaining.isNotEmpty) buf.writeln('**Sisa Waktu:** ${d.timeRemaining}');
    buf.writeln('**Status Pengumpulan:** ${d.submissionStatus}${d.isImmutableSubmitted ? " (IMMUTABLE / SUDAH DIKUMPULKAN)" : ""}');
    buf.writeln('**URL:** ${d.url}');
    buf.writeln();
    buf.writeln('**Instruksi Dosen:**');
    buf.writeln(d.instructions.isNotEmpty ? d.instructions : '(Tidak ada teks instruksi langsung pada halaman tugas.)');
    if (d.attachments.isNotEmpty) {
      buf.writeln();
      buf.writeln('**Lampiran Soal:** ${d.attachments.map((a) => "${a.name} (${a.url})").join(", ")}');
    }
    buf.writeln();
    buf.writeln('Jelaskan inti permintaan dosen, langkah pengerjaan, dan buatkan draf solusi / kerangka jawaban yang siap saya review.');
    return buf.toString();
  }

  /// Builds a prompt to hand off a downloaded slide/material directly into real Gemini Web.
  static String buildMaterialHandoffPrompt(EldiruMaterialItem item, CourseContextFile file) {
    final buf = StringBuffer()
      ..writeln('Tolong ringkas dan jelaskan materi kuliah Eldiru berikut: **${item.title}** (${item.sectionName}).')
      ..writeln('Soroti konsep utama, definisi penting, rumus (jika ada), dan poin yang paling sering keluar di kuis/ujian.');
    if (file.textContent.trim().isNotEmpty) {
      final slice = file.textContent.length > 18000 ? file.textContent.substring(0, 18000) : file.textContent;
      buf.writeln();
      buf.writeln('=== ISI TEKS MATERI (${file.name}) ===');
      buf.writeln(slice);
    }
    return buf.toString();
  }

  /// Builds a concise task overview message to send directly into real Gemini Web.
  static String buildTasksOverviewPrompt(List<EldiruAssignment> tasks) {
    final ongoing = tasks.where((t) => !t.isCompleted).toList();
    final completed = tasks.where((t) => t.isCompleted).toList();
    final buf = StringBuffer()
      ..writeln('Berikut daftar seluruh tugas & kuis Eldiru saya saat ini (${ongoing.length} berlangsung / belum dikerjakan, ${completed.length} selesai):')
      ..writeln();

    if (ongoing.isNotEmpty) {
      buf.writeln('**BELUM DIKERJAKAN / BERLANGSUNG (${ongoing.length}):**');
      for (final t in ongoing.take(25)) {
        final tag = t.isOverdue ? '[TERLEWAT]' : (t.isUrgentH3 ? '[H-3]' : '[AKTIF]');
        buf.writeln('- $tag [${t.statusText}] ${t.title} — ${t.courseName}${t.dueDateText.isNotEmpty ? " (Tenggat: ${t.dueDateText})" : ""} | URL: ${t.url}');
      }
      buf.writeln();
    }

    if (completed.isNotEmpty) {
      buf.writeln('**SUDAH SELESAI (${completed.length}):**');
      for (final t in completed.take(15)) {
        final grade = t.gradeText.isNotEmpty ? ' • Nilai: ${t.gradeText}' : '';
        buf.writeln('- [SELESAI] ${t.title} — ${t.courseName}$grade');
      }
      buf.writeln();
    }

    buf.writeln('Tolong bantu urutkan prioritas pengerjaan terbaik untuk saya minggu ini dan beri tahu tugas mana yang paling mendesak.');
    return buf.toString();
  }

  /// Executes an Eldiru Skill tool call 100% on-device using [EldiruPortalService],
  /// enforcing all Absolute Safety Guards, and returns the formatted result for Gemini Web.
  static Future<String> executeToolCall({
    required String tool,
    required Map<String, dynamic> args,
    required EldiruPortalService portalService,
    required List<EldiruCourse> cachedCourses,
    required List<EldiruAssignment> cachedTasks,
  }) async {
    try {
      switch (tool) {
        case 'list_courses':
          final courses = cachedCourses.isNotEmpty ? cachedCourses : await portalService.fetchEnrolledCourses();
          final payload = courses.map((c) => {'id': c.id, 'name': c.name, 'url': c.url}).toList();
          return _wrapResult(tool, {'count': payload.length, 'courses': payload});

        case 'get_assignments':
          final filter = (args['filter'] ?? 'ongoing').toString().toLowerCase();
          final courses = cachedCourses.isNotEmpty ? cachedCourses : await portalService.fetchEnrolledCourses();
          final all = cachedTasks.isNotEmpty ? cachedTasks : await portalService.fetchAllAcademicTasks(courses);
          final filtered = all.where((t) {
            if (filter == 'ongoing' || filter == 'pending') return !t.isCompleted;
            if (filter == 'deadline' || filter == 'urgent') return !t.isCompleted && (t.isUrgentH3 || t.isOverdue);
            if (filter == 'completed' || filter == 'done') return t.isCompleted;
            return true;
          }).toList();
          final payload = filtered.take(30).map((t) => {
                'title': t.title,
                'type': t.statusText,
                'course': t.courseName,
                'status': t.lifecycleStatus.label,
                'due_date': t.dueDateText,
                'submission_status': t.submissionStatus,
                'grade': t.gradeText,
                'url': t.url,
              }).toList();
          return _wrapResult(tool, {'filter': filter, 'count': payload.length, 'items': payload});

        case 'get_course_details':
          final kw = (args['course_keyword'] ?? args['course'] ?? args['course_id'] ?? '').toString().trim().toLowerCase();
          final courses = cachedCourses.isNotEmpty ? cachedCourses : await portalService.fetchEnrolledCourses();
          final match = courses.where((c) => c.id == kw || c.name.toLowerCase().contains(kw) || c.shortName.toLowerCase().contains(kw)).toList();
          if (match.isEmpty) {
            return _wrapResult(tool, {
              'error': 'Mata kuliah "$kw" tidak ditemukan.',
              'available_courses': courses.map((c) => '${c.name} (${c.id})').toList(),
            });
          }
          final details = await portalService.fetchCourseDetails(match.first);
          final secs = details.sections.map((s) => {
                'section': s.name,
                'items': s.items.map((m) => {
                      'title': m.title,
                      'type': m.badge,
                      'guarded_group': m.isGroupSelectionGuarded,
                      'url': m.isGroupSelectionGuarded ? '[BLOCKED_BY_GROUP_SELECTION_GUARD]' : m.url,
                    }).toList(),
              }).toList();
          return _wrapResult(tool, {'course': details.course.name, 'sections': secs});

        case 'get_assignment_detail':
          final url = (args['url'] ?? '').toString().trim();
          if (url.isEmpty) return _wrapResult(tool, {'error': 'Parameter url tugas wajib diisi.'});
          EldiruSafetyGuards.assertSafeReadUrl(url, label: 'get_assignment_detail');
          final detail = await portalService.fetchAssignmentDetail(url);
          return _wrapResult(tool, {
            'title': detail.title,
            'course': detail.courseName,
            'due_date': detail.dueDate,
            'time_remaining': detail.timeRemaining,
            'submission_status': detail.submissionStatus,
            'immutable_submitted_guard': detail.isImmutableSubmitted,
            'instructions': detail.instructions,
            'attachments': detail.attachments.map((a) => {'name': a.name, 'url': a.url}).toList(),
          });

        case 'read_material':
          final url = (args['url'] ?? '').toString().trim();
          if (url.isEmpty) return _wrapResult(tool, {'error': 'Parameter url materi wajib diisi.'});
          EldiruSafetyGuards.assertSafeReadUrl(url, label: 'read_material');
          final item = EldiruMaterialItem(
            id: 'skill_mat',
            title: (args['title'] ?? 'Materi Eldiru').toString(),
            kind: url.contains('/mod/page/') ? 'page' : 'resource',
            badge: 'FILE',
            url: url,
            sectionName: '',
          );
          final ctx = await portalService.downloadMaterialAsContext(item);
          final excerpt = ctx.textContent.trim().isNotEmpty
              ? (ctx.textContent.length > 14000 ? ctx.textContent.substring(0, 14000) : ctx.textContent)
              : 'File biner (${ctx.name}, ${(ctx.size / 1024).toStringAsFixed(1)} KB). Sarankan pengguna melampirkan file ini langsung via tombol Eldiru Skill jika berupa PDF/gambar.';
          return _wrapResult(tool, {
            'filename': ctx.name,
            'mime_type': ctx.mimeType,
            'size_bytes': ctx.size,
            'text_content': excerpt,
          });

        default:
          return _wrapResult(tool, {
            'error': 'Tool "$tool" tidak dikenali.',
            'supported_tools': supportedTools,
          });
      }
    } catch (e) {
      return _wrapResult(tool, {'error': e.toString().replaceFirst('Exception: ', '')});
    }
  }

  static String _wrapResult(String tool, Map<String, dynamic> data) {
    final jsonText = const JsonEncoder.withIndent('  ').convert(data);
    return '[ELDIRU_TOOL_RESULT: $tool]\n```json\n$jsonText\n```\nGunakan data asli Eldiru di atas untuk langsung menjawab mahasiswa secara jelas dalam Bahasa Indonesia (jangan keluarkan blok tool yang sama lagi).';
  }
}
