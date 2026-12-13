import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/eldiru_models.dart';

/// Unified AI Orchestrator for EldiruKu Flutter:
/// 1. AGY CLI Remote Cloud Bridge (HTTPS Tunnel + Bearer Token + NDJSON live stream)
/// 2. Gemini Web (persistent InAppWebView on Android & iOS)
/// 3. Gemini REST API Key (direct multimodal fallback)
class AiOrchestratorService {
  static const _kConfigKey = 'eldiru_flutter_ai_config';
  static const _kModelsCacheKey = 'eldiru_flutter_agy_models';

  static const Map<String, int> _effortOrder = {
    'none': 0,
    'minimal': 1,
    'low': 2,
    'medium': 3,
    'high': 4,
    'xhigh': 5,
    'max': 6,
  };

  final http.Client _client;

  AiOrchestratorService({http.Client? client}) : _client = client ?? http.Client();

  Future<AiConfig> loadConfig() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kConfigKey);
    if (raw == null || raw.isEmpty) return const AiConfig();
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return AiConfig(
        provider: AiProviderTypeExt.fromId(m['provider']?.toString()),
        agyCloudUrl: (m['agyCloudUrl'] ?? 'http://127.0.0.1:48321').toString(),
        agyCloudToken: (m['agyCloudToken'] ?? '').toString(),
        agyModel: (m['agyModel'] ?? 'gemini-4-neon-medium').toString(),
        agyUseRemoteAgent: m['agyUseRemoteAgent'] == true,
        geminiApiKey: (m['geminiApiKey'] ?? '').toString(),
        geminiApiModel: (m['geminiApiModel'] ?? 'gemini-2.5-flash').toString(),
        geminiWebUrl: (m['geminiWebUrl'] ?? 'https://gemini.google.com/app').toString(),
        autoFillAfterSolve: m['autoFillAfterSolve'] != false,
        multiPageQuizAll: m['multiPageQuizAll'] != false,
      );
    } catch (_) {
      return const AiConfig();
    }
  }

  Future<void> saveConfig(AiConfig cfg) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kConfigKey,
      jsonEncode({
        'provider': cfg.provider.id,
        'agyCloudUrl': cfg.agyCloudUrl.trim(),
        'agyCloudToken': cfg.agyCloudToken.trim(),
        'agyModel': cfg.agyModel.trim(),
        'agyUseRemoteAgent': cfg.agyUseRemoteAgent,
        'geminiApiKey': cfg.geminiApiKey.trim(),
        'geminiApiModel': cfg.geminiApiModel.trim(),
        'geminiWebUrl': cfg.geminiWebUrl.trim(),
        'autoFillAfterSolve': cfg.autoFillAfterSolve,
        'multiPageQuizAll': cfg.multiPageQuizAll,
      }),
    );
  }

  Future<List<AgyModelInfo>> loadCachedAgyModels() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kModelsCacheKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => AgyModelInfo.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveCachedAgyModels(List<AgyModelInfo> models) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kModelsCacheKey,
      jsonEncode(models.map((m) => {'id': m.id, 'name': m.name}).toList()),
    );
  }

  static String normalizeBridgeUrl(String raw) {
    final trimmed = raw.trim().replaceAll(RegExp(r'/+$'), '');
    return trimmed.isEmpty ? 'http://127.0.0.1:48321' : trimmed;
  }

  Map<String, String> _bridgeHeaders(AiConfig cfg) => {
        'Content-Type': 'application/json',
        if (cfg.agyCloudToken.trim().isNotEmpty) 'Authorization': 'Bearer ${cfg.agyCloudToken.trim()}',
      };

  Future<Map<String, dynamic>> checkAgyCloudHealth(AiConfig cfg) async {
    final url = '${normalizeBridgeUrl(cfg.agyCloudUrl)}/health';
    final resp = await _client
        .get(Uri.parse(url), headers: _bridgeHeaders(cfg))
        .timeout(const Duration(seconds: 8));
    final body = jsonDecode(resp.body) as Map<String, dynamic>;
    if (resp.statusCode != 200 || body['ok'] != true) {
      throw Exception(body['error'] ?? 'AGY Remote Bridge mengembalikan HTTP ${resp.statusCode}.');
    }
    return body;
  }

  Future<List<AgyModelInfo>> fetchAgyCloudModels(AiConfig cfg, {bool refresh = false}) async {
    final url = '${normalizeBridgeUrl(cfg.agyCloudUrl)}/models${refresh ? '?refresh=1' : ''}';
    final resp = await _client
        .get(Uri.parse(url), headers: _bridgeHeaders(cfg))
        .timeout(const Duration(seconds: 45));
    final body = jsonDecode(resp.body) as Map<String, dynamic>;
    if (resp.statusCode != 200 || body['ok'] != true) {
      throw Exception(body['error'] ?? 'Gagal memuat daftar model akun AGY (HTTP ${resp.statusCode}).');
    }
    final models = ((body['models'] as List?) ?? const [])
        .map((e) => AgyModelInfo.fromJson(Map<String, dynamic>.from(e as Map)))
        .where((m) => m.id.isNotEmpty)
        .toList();
    if (models.isNotEmpty) {
      await saveCachedAgyModels(models);
    }
    return models;
  }

  /// Groups flat AGY model list into families + ordered Reasoning Effort tiers.
  static List<AgyModelFamily> groupAgyModelsByFamily(List<AgyModelInfo> models) {
    final map = <String, List<AgyModelTier>>{};
    final familyDisplay = <String, String>{};
    final familyVendor = <String, String>{};

    for (final item in models) {
      if (item.id.isEmpty) continue;
      var familyName = item.name;
      var tierLabel = '';

      final paren = RegExp(r'^(.+?)\s*\(([^()]+)\)\s*$').firstMatch(item.name);
      if (paren != null) {
        familyName = paren.group(1)!.trim();
        tierLabel = paren.group(2)!.trim();
      } else {
        final slug = RegExp(r'^(.+?)-(none|minimal|low|medium|high|xhigh|max)$', caseSensitive: false)
            .firstMatch(item.id);
        if (slug != null) {
          final rawTier = slug.group(2)!;
          tierLabel = rawTier.toLowerCase() == 'xhigh'
              ? 'XHigh'
              : '${rawTier[0].toUpperCase()}${rawTier.substring(1).toLowerCase()}';
          familyName = item.name
              .replaceAll(RegExp(r'\s+(none|minimal|low|medium|high|xhigh|max)$', caseSensitive: false), '')
              .trim();
        }
      }

      final key = familyName.toLowerCase();
      familyDisplay[key] = familyName;
      familyVendor[key] = _detectVendor(item.id, familyName);
      final rank = _effortOrder[tierLabel.toLowerCase()] ?? 99;
      map.putIfAbsent(key, () => []);
      if (!map[key]!.any((t) => t.id == item.id)) {
        map[key]!.add(
          AgyModelTier(
            id: item.id,
            label: tierLabel.isEmpty ? 'Default' : tierLabel,
            name: item.name,
            rank: rank,
          ),
        );
      }
    }

    final out = <AgyModelFamily>[];
    for (final entry in map.entries) {
      final tiers = entry.value;
      final isEffort = tiers.isNotEmpty && tiers.every((t) => t.rank < 99);
      if (isEffort) {
        tiers.sort((a, b) => a.rank.compareTo(b.rank));
      }
      out.add(
        AgyModelFamily(
          key: entry.key,
          familyName: familyDisplay[entry.key]!,
          vendor: familyVendor[entry.key]!,
          isEffortFamily: isEffort,
          tiers: tiers,
        ),
      );
    }
    return out;
  }

  static String _detectVendor(String id, String familyName) {
    final p = '$id $familyName'.toLowerCase();
    if (p.contains('orchestrator')) return 'orchestrator';
    if (p.contains('claude')) return 'claude';
    if (p.contains('gemini')) return 'gemini';
    return 'other';
  }

  static String buildStrictQuizPrompt({
    required String quizMarkdown,
    List<CourseContextFile> contextFiles = const [],
    String extraNotes = '',
  }) {
    final buf = StringBuffer();
    buf.writeln('ATURAN MUTLAK OUTPUT:');
    buf.writeln('- DILARANG KERAS menjawab dengan teks biasa, daftar bernomor, penjelasan, salam, atau komentar apa pun.');
    buf.writeln('- Kembalikan HANYA SATU objek JSON valid berbentuk: {"answers": {"1": "a", "2": ["a", "c"]}}.');
    buf.writeln('- Pilihan ganda 1 jawaban: huruf opsi ("a", "b", "c", dst.).');
    buf.writeln('- Pilihan ganda banyak jawaban: array huruf (["a", "c"]).');
    buf.writeln('- Benar/Salah: "True" atau "False".');
    buf.writeln('- Isian singkat / numerik / esai: string jawaban langsung.');
    buf.writeln();

    if (contextFiles.isNotEmpty || extraNotes.trim().isNotEmpty) {
      buf.writeln('=== KONTEKS / MATERI REFERENSI KULIAH ===');
      if (extraNotes.trim().isNotEmpty) {
        buf.writeln(extraNotes.trim());
        buf.writeln();
      }
      for (final f in contextFiles) {
        if (f.textContent.trim().isNotEmpty) {
          final slice = f.textContent.length > 24000 ? f.textContent.substring(0, 24000) : f.textContent;
          buf.writeln('[Materi: ${f.name}]');
          buf.writeln(slice);
          buf.writeln();
        } else {
          buf.writeln('[File Materi Terlampir: ${f.name} — gunakan isi file lampiran ini sebagai konteks referensi utama]');
        }
      }
      buf.writeln('=== AKHIR KONTEKS MATERI ===');
      buf.writeln();
    }

    buf.writeln(quizMarkdown.trim());
    return buf.toString();
  }

  /// Builds a rich /eldiru-academic-engine prompt with live Eldiru courses,
  /// upcoming H-3 deadlines, assignment instructions, and downloaded course materials.
  String buildAcademicAssistantPrompt({
    required String userRequest,
    List<EldiruCourse> courses = const [],
    List<EldiruAssignment> upcomingAssignments = const [],
    EldiruAssignmentDetail? activeAssignment,
    EldiruCourseDetails? activeCourseDetails,
    List<CourseContextFile> contextFiles = const [],
    String extraNotes = '',
  }) {
    final buf = StringBuffer()
      ..writeln('Anda adalah EldiruKu AI — Asisten Akademik resmi berbasis /eldiru-academic-engine untuk mahasiswa Unsoed.')
      ..writeln('Jawab dalam Bahasa Indonesia yang jelas, terstruktur, akurat, dan langsung dapat dipakai untuk belajar atau mengerjakan tugas.')
      ..writeln('PATUHI SAFETY GUARDS: jangan menyarankan manipulasi pemilihan kelompok (choicegroup) dan jangan mengubah tugas yang sudah berstatus Submitted.')
      ..writeln();

    if (courses.isNotEmpty) {
      buf.writeln('=== MATA KULIAH AKTIF ELDIRU (${courses.length}) ===');
      for (final c in courses.take(20)) {
        buf.writeln('- ${c.name} (ID: ${c.id})');
      }
      buf.writeln();
    }

    if (upcomingAssignments.isNotEmpty) {
      buf.writeln('=== TUGAS & TENGGAT MENDATANG (${upcomingAssignments.length}) ===');
      for (final a in upcomingAssignments.take(15)) {
        final urg = a.isUrgentH3 ? ' [URGENT H-3]' : '';
        final courseTag = a.courseName.isNotEmpty ? ' • ${a.courseName}' : '';
        final dueTag = a.dueDateText.isNotEmpty ? ' • Tenggat: ${a.dueDateText}' : '';
        buf.writeln('- ${a.title}$courseTag$dueTag$urg');
      }
      buf.writeln();
    }

    if (activeAssignment != null) {
      buf.writeln('=== DETAIL TUGAS YANG SEDANG DIBEDAH ===');
      buf.writeln('Judul: ${activeAssignment.title}');
      if (activeAssignment.courseName.isNotEmpty) buf.writeln('Mata Kuliah: ${activeAssignment.courseName}');
      if (activeAssignment.dueDate.isNotEmpty) buf.writeln('Tenggat: ${activeAssignment.dueDate}');
      if (activeAssignment.timeRemaining.isNotEmpty) buf.writeln('Sisa Waktu: ${activeAssignment.timeRemaining}');
      buf.writeln('Status Pengumpulan: ${activeAssignment.submissionStatus}${activeAssignment.isImmutableSubmitted ? " [IMMUTABLE / SUDAH DIKUMPULKAN]" : ""}');
      if (activeAssignment.instructions.isNotEmpty) {
        buf.writeln('Instruksi Dosen:');
        buf.writeln(activeAssignment.instructions);
      }
      if (activeAssignment.attachments.isNotEmpty) {
        buf.writeln('Lampiran Soal: ${activeAssignment.attachments.map((e) => e.name).join(", ")}');
      }
      buf.writeln();
    }

    if (activeCourseDetails != null) {
      buf.writeln('=== SILABUS PERTEMUAN: ${activeCourseDetails.course.name} ===');
      for (final sec in activeCourseDetails.sections.take(16)) {
        final titles = sec.items.map((m) => '[${m.badge}] ${m.title}').join('; ');
        buf.writeln('- ${sec.name}: $titles');
      }
      buf.writeln();
    }

    if (contextFiles.isNotEmpty || extraNotes.trim().isNotEmpty) {
      buf.writeln('=== MATERI KULIAH & CATATAN TERLAMPIR ===');
      if (extraNotes.trim().isNotEmpty) {
        buf.writeln(extraNotes.trim());
        buf.writeln();
      }
      for (final f in contextFiles) {
        if (f.textContent.trim().isNotEmpty) {
          final slice = f.textContent.length > 24000 ? f.textContent.substring(0, 24000) : f.textContent;
          buf.writeln('[Materi: ${f.name}]');
          buf.writeln(slice);
          buf.writeln();
        } else {
          buf.writeln('[File Materi Terlampir: ${f.name} — gunakan isi file lampiran ini sebagai konteks referensi utama]');
        }
      }
    }

    buf.writeln('=== PERMINTAAN MAHASISWA ===');
    buf.writeln(userRequest.trim());
    return buf.toString();
  }

  /// Streams live NDJSON events from AGY Cloud Bridge (`POST /solve` with `stream: true`).
  Future<String> solveWithAgyCloudStream({
    required String prompt,
    required AiConfig cfg,
    List<CourseContextFile> contextFiles = const [],
    required void Function({int? pid, String? conversationId, String? statusText, String? logLine}) onEvent,
  }) async {
    final uri = Uri.parse('${normalizeBridgeUrl(cfg.agyCloudUrl)}/solve');
    final req = http.Request('POST', uri);
    req.headers.addAll(_bridgeHeaders(cfg));
    req.body = jsonEncode({
      'prompt': prompt,
      'model': cfg.agyModel,
      'timeoutSec': 240,
      'stream': true,
      'remoteAgent': cfg.agyUseRemoteAgent,
      'attachments': contextFiles
          .where((f) => f.base64Data.isNotEmpty)
          .map((f) => {'name': f.name, 'mimeType': f.mimeType, 'base64Data': f.base64Data})
          .toList(),
    });

    final streamedResp = await _client.send(req).timeout(const Duration(seconds: 260));
    if (streamedResp.statusCode != 200) {
      final errText = await streamedResp.stream.bytesToString();
      throw Exception('AGY Cloud Bridge error HTTP ${streamedResp.statusCode}: $errText');
    }

    final contentType = (streamedResp.headers['content-type'] ?? '').toLowerCase();
    if (!contentType.contains('application/x-ndjson')) {
      final full = await streamedResp.stream.bytesToString();
      final body = jsonDecode(full) as Map<String, dynamic>;
      if (body['ok'] != true) throw Exception(body['error'] ?? 'AGY Cloud Bridge gagal.');
      return (body['text'] ?? '').toString().trim();
    }

    String finalText = '';
    String streamErr = '';
    await for (final line in streamedResp.stream.transform(utf8.decoder).transform(const LineSplitter())) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      Map<String, dynamic>? ev;
      try {
        ev = jsonDecode(trimmed) as Map<String, dynamic>;
      } catch (_) {
        continue;
      }
      final type = (ev['type'] ?? '').toString();
      if (type == 'progress' || type == 'heartbeat') {
        onEvent(
          pid: ev['pid'] is int ? ev['pid'] as int : null,
          conversationId: ev['conversationId']?.toString(),
          statusText: ev['statusText']?.toString(),
          logLine: ev['log']?.toString(),
        );
      } else if (type == 'done') {
        finalText = (ev['text'] ?? '').toString().trim();
      } else if (type == 'error') {
        streamErr = (ev['error'] ?? 'AGY CLI gagal memproses.').toString();
      }
    }

    if (streamErr.isNotEmpty) throw Exception(streamErr);
    if (finalText.isEmpty) throw Exception('Stream AGY Cloud selesai tanpa teks jawaban.');
    return finalText;
  }

  /// Direct REST call to Google Gemini API (strict JSON for quiz mode, free-form text for Academic Assistant).
  Future<String> solveWithGeminiApi({
    required String prompt,
    required AiConfig cfg,
    List<CourseContextFile> contextFiles = const [],
    bool forceJson = true,
  }) async {
    if (cfg.geminiApiKey.trim().isEmpty) {
      throw Exception('Gemini API Key belum diisi di tab Pengaturan AI.');
    }
    final model = cfg.geminiApiModel.trim().isEmpty ? 'gemini-2.5-flash' : cfg.geminiApiModel.trim();
    final uri = Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent');

    final parts = <Map<String, dynamic>>[
      {'text': prompt},
    ];
    for (final f in contextFiles) {
      if (f.base64Data.isNotEmpty &&
          (f.mimeType == 'application/pdf' || f.mimeType.startsWith('image/'))) {
        parts.add({
          'inlineData': {'mimeType': f.mimeType, 'data': f.base64Data},
        });
      }
    }

    final genCfg = <String, dynamic>{
      'temperature': forceJson ? 0.1 : 0.3,
      if (forceJson) 'responseMimeType': 'application/json',
    };

    final resp = await _client
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'x-goog-api-key': cfg.geminiApiKey.trim(),
          },
          body: jsonEncode({
            'contents': [
              {'role': 'user', 'parts': parts}
            ],
            'generationConfig': genCfg,
          }),
        )
        .timeout(const Duration(seconds: 90));

    final body = jsonDecode(resp.body) as Map<String, dynamic>;
    if (resp.statusCode != 200) {
      final errMsg = body['error']?['message'] ?? 'Gemini API HTTP ${resp.statusCode}';
      throw Exception(errMsg);
    }

    final candidates = body['candidates'] as List?;
    final outParts = candidates?.first?['content']?['parts'] as List?;
    final text = outParts?.map((p) => (p['text'] ?? '').toString()).join('\n').trim() ?? '';
    if (text.isEmpty) throw Exception('Gemini API mengembalikan respons kosong.');
    return text;
  }

  /// Extracts `{"answers": {...}}` cleanly from raw JSON, markdown fenced JSON, or numbered lines.
  static Map<String, dynamic> parseStrictAnswersJson(String rawText) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return {};

    // 1. Fenced ```json block
    final fenced = RegExp(r'```(?:json)?\s*([\s\S]*?)```', caseSensitive: false).firstMatch(trimmed);
    final candidates = <String>[
      if (fenced != null) fenced.group(1)!.trim(),
      trimmed,
    ];

    final firstBrace = trimmed.indexOf('{');
    final lastBrace = trimmed.lastIndexOf('}');
    if (firstBrace != -1 && lastBrace > firstBrace) {
      candidates.add(trimmed.substring(firstBrace, lastBrace + 1));
    }

    for (final c in candidates) {
      try {
        final decoded = jsonDecode(c);
        if (decoded is Map<String, dynamic>) {
          final inner = decoded['answers'];
          if (inner is Map<String, dynamic>) {
            return inner.map((k, v) => MapEntry(k.replaceAll(RegExp(r'[^0-9]'), ''), v));
          }
          return decoded.map((k, v) => MapEntry(k.replaceAll(RegExp(r'[^0-9]'), ''), v));
        }
      } catch (_) {
        // try next candidate
      }
    }

    // Fallback: numbered lines like "1. a"
    final out = <String, dynamic>{};
    for (final line in trimmed.split('\n')) {
      final m = RegExp(r'^\s*(?:soal\s*)?(\d+)\s*[.):\-]\s*(.+?)\s*$', caseSensitive: false).firstMatch(line);
      if (m != null) {
        out[m.group(1)!] = m.group(2)!.trim();
      }
    }
    return out;
  }
}
