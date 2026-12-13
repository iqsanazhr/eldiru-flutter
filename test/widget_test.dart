import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:eldiru_flutter/core/security/eldiru_safety_guards.dart';
import 'package:eldiru_flutter/main.dart';
import 'package:eldiru_flutter/models/eldiru_models.dart';
import 'package:eldiru_flutter/services/ai_orchestrator_service.dart';
import 'package:eldiru_flutter/services/eldiru_portal_service.dart';
import 'package:eldiru_flutter/services/eldiru_skill_bridge.dart';
import 'package:eldiru_flutter/widgets/gemini_chat_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('EldiruSafetyGuards (/eldiru-academic-engine)', () {
    test('blocks group selection activities and leave/save actions', () {
      expect(
        EldiruSafetyGuards.isGroupSelectionActivity(
          'https://eldiru.unsoed.ac.id/mod/choicegroup/view.php?id=99&action=delchoice',
        ),
        isTrue,
      );
      expect(EldiruSafetyGuards.isGroupSelectionActivity('Pemilihan Kelompok Proyek'), isTrue);
      expect(
        () => EldiruSafetyGuards.assertSafeReadUrl(
          'https://eldiru.unsoed.ac.id/mod/groupselect/view.php?id=12',
        ),
        throwsA(isA<GroupSelectionGuardError>()),
      );
      expect(
        EldiruSafetyGuards.isGroupSelectionActivity('https://eldiru.unsoed.ac.id/mod/resource/view.php?id=55'),
        isFalse,
      );
    });

    test('blocks mutating submitted assignments and auto-finishing quizzes', () {
      expect(
        () => EldiruSafetyGuards.assertSubmissionMutable('Submitted for grading'),
        throwsA(isA<SubmissionGuardError>()),
      );
      expect(() => EldiruSafetyGuards.assertSubmissionMutable('Belum Dikumpulkan'), returnsNormally);
      expect(
        () => EldiruSafetyGuards.assertNotQuizFinish(
          'https://eldiru.unsoed.ac.id/mod/quiz/processattempt.php?finishattempt=1',
        ),
        throwsA(isA<QuizNoSubmitGuardError>()),
      );
    });
  });

  group('EldiruPortalService HTML & Office parsers', () {
    test('parses courses, sections, materials, and marks choicegroup locked', () {
      const courseHtml = '''
        <ul>
          <li id="section-1" class="section main">
            <h3 class="sectionname">Pertemuan 1 - Basis Data</h3>
            <ul>
              <li class="activity modtype_resource">
                <a class="aalink" href="/mod/resource/view.php?id=101">
                  <span class="instancename">Modul Normalisasi.pdf<span class="accesshide"> File</span></span>
                </a>
              </li>
              <li class="activity modtype_choicegroup">
                <a class="aalink" href="/mod/choicegroup/view.php?id=102">
                  <span class="instancename">Pemilihan Kelompok</span>
                </a>
              </li>
            </ul>
          </li>
        </ul>
      ''';
      const course = EldiruCourse(
        id: '742',
        name: 'Sistem Basis Data',
        url: 'https://eldiru.unsoed.ac.id/course/view.php?id=742',
      );
      final details = EldiruPortalService.parseCourseDetailsFromHtml(course, courseHtml);
      expect(details.sections.length, 1);
      expect(details.sections.first.items.length, 2);
      expect(details.sections.first.items[0].title, 'Modul Normalisasi.pdf');
      expect(details.sections.first.items[0].isDownloadableContext, isTrue);
      expect(details.sections.first.items[1].isGroupSelectionGuarded, isTrue);
      expect(details.sections.first.items[1].isDownloadableContext, isFalse);
    });

    test('extracts PPTX slide text from zip bytes on-device', () {
      final archive = Archive();
      final xmlBytes = utf8.encode('<p:sld><a:p><a:t>Normalisasi 3NF Unsoed</a:t></a:p></p:sld>');
      archive.addFile(ArchiveFile('ppt/slides/slide1.xml', xmlBytes.length, xmlBytes));
      final zipped = Uint8List.fromList(ZipEncoder().encode(archive)!);
      final extracted = EldiruPortalService.extractOfficeTextFromZipBytes(zipped, 'pptx');
      expect(extracted, contains('Normalisasi 3NF Unsoed'));
    });
  });

  group('AiOrchestratorService models & JSON parsing', () {
    test('groups AGY models by family and sorts Reasoning Effort tiers', () {
      final grouped = AiOrchestratorService.groupAgyModelsByFamily(const [
        AgyModelInfo(id: 'gemini-4-neon-high', name: 'Gemini 4 Neon (High)'),
        AgyModelInfo(id: 'gemini-4-neon-low', name: 'Gemini 4 Neon (Low)'),
        AgyModelInfo(id: 'gemini-4-neon-xhigh', name: 'Gemini 4 Neon (XHigh)'),
        AgyModelInfo(id: 'gemini-4-neon-medium', name: 'Gemini 4 Neon (Medium)'),
        AgyModelInfo(id: 'claude-sonnet-5-5-medium', name: 'Claude Sonnet 5.5 (Medium)'),
      ]);
      expect(grouped.length, 2);
      expect(grouped.first.familyName, 'Gemini 4 Neon');
      expect(grouped.first.tiers.map((t) => t.label).toList(), ['Low', 'Medium', 'High', 'XHigh']);
    });

    test('parses strict JSON answers from fenced or raw AI output', () {
      final parsed = AiOrchestratorService.parseStrictAnswersJson(
        '```json\n{"answers":{"1":"b","2":["a","c"]}}\n```',
      );
      expect(parsed['1'], 'b');
      expect(parsed['2'], ['a', 'c']);
    });

    test('persists multiPageQuizAll setting in AiOrchestratorService config', () async {
      SharedPreferences.setMockInitialValues({});
      final svc = AiOrchestratorService();
      final def = await svc.loadConfig();
      expect(def.multiPageQuizAll, isTrue);

      await svc.saveConfig(def.copyWith(multiPageQuizAll: false));
      final reloaded = await svc.loadConfig();
      expect(reloaded.multiPageQuizAll, isFalse);
    });
  });

  test('parseCasLoginForm extracts hidden CAS fields and form action URL', () {
    const casHtml = '''
      <form action="/login?service=https%3A%2F%2Feldiru.unsoed.ac.id" method="post">
        <input type="hidden" name="execution" value="e1s1_token_xyz" />
        <input type="hidden" name="_eventId" value="submit" />
      </form>
    ''';
    final parsed = EldiruPortalService.parseCasLoginForm(
      casHtml,
      'https://kori.unsoed.ac.id/login?service=https://eldiru.unsoed.ac.id/login/index.php?authCAS=CAS',
    );
    expect(parsed.hiddenFields['execution'], 'e1s1_token_xyz');
    expect(parsed.hiddenFields['_eventId'], 'submit');
    expect(parsed.actionUrl, startsWith('https://kori.unsoed.ac.id/login'));
  });

  test('detects expired session login URLs and persists local SSO credentials for auto-relogin', () async {
    SharedPreferences.setMockInitialValues({});
    expect(EldiruPortalService.isLoginRedirectUrl('https://kori.unsoed.ac.id/login?service=https://eldiru.unsoed.ac.id'), isTrue);
    expect(EldiruPortalService.isLoginRedirectUrl('https://eldiru.unsoed.ac.id/login/index.php'), isTrue);
    expect(EldiruPortalService.isLoginRedirectUrl('https://eldiru.unsoed.ac.id/mod/quiz/attempt.php?attempt=1'), isFalse);

    final svc = EldiruPortalService();
    await svc.saveCredentials(username: 'mhs@mhs.unsoed.ac.id', password: 'secret', remember: true);
    final loaded = await svc.loadSavedCredentials();
    expect(loaded.username, 'mhs@mhs.unsoed.ac.id');
    expect(loaded.password, 'secret');
    expect(loaded.remember, isTrue);
  });

  test('parses upcoming H-3 assignments and assignment details with Submission Immutability Guard', () {
    const calendarHtml = '''
      <div class="event" data-type="event">
        <h3 class="name">Tugas 3 - Normalisasi ERD</h3>
        <div class="date">Tomorrow, 23:59</div>
        <a href="/course/view.php?id=742">Sistem Basis Data</a>
        <div class="card-footer"><a href="/mod/assign/view.php?id=501">Add submission</a></div>
      </div>
    ''';
    final upcoming = EldiruPortalService.parseUpcomingAssignmentsFromHtml(calendarHtml);
    expect(upcoming.length, 1);
    expect(upcoming.first.title, 'Tugas 3 - Normalisasi ERD');
    expect(upcoming.first.courseName, 'Sistem Basis Data');
    expect(upcoming.first.isUrgentH3, isTrue);

    const assignHtml = '''
      <div id="region-main">
        <h2>Tugas 3 - Normalisasi ERD</h2>
        <div class="activity-description">Buatlah skema 3NF lengkap beserta ERD.</div>
        <table class="generaltable">
          <tr><th>Submission status</th><td>Submitted for grading</td></tr>
          <tr><th>Due date</th><td>Sunday, 14 December 2026, 11:59 PM</td></tr>
        </table>
      </div>
    ''';
    final detail = EldiruPortalService.parseAssignmentDetailFromHtml(
      'https://eldiru.unsoed.ac.id/mod/assign/view.php?id=501',
      assignHtml,
      courseName: 'Sistem Basis Data',
    );
    expect(detail.title, 'Tugas 3 - Normalisasi ERD');
    expect(detail.instructions, contains('3NF'));
    expect(detail.isImmutableSubmitted, isTrue);
  });

  test('classifies ongoing, urgent H-3, overdue, and completed tasks from timeline & course HTML', () {
    const now = 1765600000;
    final timeline = EldiruPortalService.parseTimelineEventsJson([
      {
        'id': 1,
        'activityname': 'Kuis Urgent 24 Jam',
        'url': 'https://eldiru.unsoed.ac.id/mod/quiz/view.php?id=801',
        'timesort': now + 3600 * 12,
        'course': {'fullname': 'Pembekalan KKN'},
      },
      {
        'id': 2,
        'activityname': 'Tugas Terlewat',
        'url': 'https://eldiru.unsoed.ac.id/mod/assign/view.php?id=802',
        'timesort': now - 3600 * 5,
        'overdue': true,
        'course': {'fullname': 'Basis Data'},
      },
    ], nowEpochSec: now);
    expect(timeline.length, 2);
    expect(timeline[0].lifecycleStatus, TaskLifecycleStatus.urgent);
    expect(timeline[1].lifecycleStatus, TaskLifecycleStatus.overdue);

    const courseHtml = '''
      <ul>
        <li id="section-1" class="section">
          <h3 class="sectionname">Pertemuan 1</h3>
          <ul class="section">
            <li class="activity modtype_assign">
              <a class="aalink" href="/mod/assign/view.php?id=901"><span class="instancename">Tugas 1 Selesai</span></a>
              <div class="activity-information"><button class="btn btn-success">Done</button></div>
            </li>
            <li class="activity modtype_quiz">
              <a class="aalink" href="/mod/quiz/view.php?id=902"><span class="instancename">Kuis 2 Berlangsung</span></a>
              <div class="activity-information"><button class="btn btn-outline-secondary">Mark as done</button></div>
            </li>
          </ul>
        </li>
      </ul>
    ''';
    const course = EldiruCourse(id: '10', name: 'Algoritma', url: 'https://eldiru.unsoed.ac.id/course/view.php?id=10');
    final parsed = EldiruPortalService.parseCourseTasksFromHtml(course, courseHtml);
    expect(parsed.length, 2);
    expect(parsed[0].lifecycleStatus, TaskLifecycleStatus.completed);
    expect(parsed[1].lifecycleStatus, TaskLifecycleStatus.ongoing);
  });

  test('parses /mod/assign/index.php and /mod/quiz/index.php real Selesai vs Berlangsung vs Tenggat status', () {
    const course = EldiruCourse(
      id: '23232',
      name: 'Kriptografi A',
      url: 'https://eldiru.unsoed.ac.id/course/view.php?id=23232',
    );
    final nowEpoch = DateTime(2026, 12, 13, 21, 0).millisecondsSinceEpoch ~/ 1000;

    const assignIndexHtml = '''
      <table class="generaltable">
        <thead>
          <tr><th>Section</th><th>Assignments</th><th>Due date</th><th>Submission</th><th>Grade</th></tr>
        </thead>
        <tbody>
          <tr>
            <td>Pertemuan 3</td>
            <td><a href="view.php?id=1001">Tugas Cipher Klasik</a></td>
            <td>Monday, 1 December 2026, 11:59 PM</td>
            <td>Submitted for grading</td>
            <td>95.00</td>
          </tr>
          <tr>
            <td>Pertemuan 6</td>
            <td><a href="view.php?id=1002">Tugas AES &amp; DES</a></td>
            <td>Selasa, 15 Desember 2026, 23:55</td>
            <td>No submission</td>
            <td>-</td>
          </tr>
          <tr>
            <td>Pertemuan 8</td>
            <td><a href="view.php?id=1003">Proyek Akhir RSA</a></td>
            <td>Wednesday, 30 December 2026, 11:55 PM</td>
            <td>Belum ada pengumpulan</td>
            <td>-</td>
          </tr>
        </tbody>
      </table>
    ''';

    final assigns = EldiruPortalService.parseAssignIndexHtml(course, assignIndexHtml, nowEpochSec: nowEpoch);
    expect(assigns.length, 3);
    expect(assigns[0].isCompleted, isTrue);
    expect(assigns[0].gradeText, '95.00');
    expect(assigns[0].lifecycleStatus, TaskLifecycleStatus.completed);

    expect(assigns[1].isCompleted, isFalse);
    expect(assigns[1].isUrgentH3, isTrue);
    expect(assigns[1].lifecycleStatus, TaskLifecycleStatus.urgent);

    expect(assigns[2].isCompleted, isFalse);
    expect(assigns[2].isUrgentH3, isFalse);
    expect(assigns[2].lifecycleStatus, TaskLifecycleStatus.ongoing);

    const quizIndexHtml = '''
      <table class="generaltable">
        <thead>
          <tr><th>Section</th><th>Name</th><th>Quiz closes</th><th>Grade</th></tr>
        </thead>
        <tbody>
          <tr>
            <td>Pertemuan 4</td>
            <td><a href="view.php?id=2001">Kuis 1 Kriptografi</a></td>
            <td>Rabu, 10 Desember 2026, 23:55</td>
            <td>88.00 / 100.00</td>
          </tr>
          <tr>
            <td>Pertemuan 10</td>
            <td><a href="view.php?id=2002">Kuis 2 Kriptografi</a></td>
            <td>Rabu, 30 Desember 2026, 23:55</td>
            <td>-</td>
          </tr>
        </tbody>
      </table>
    ''';

    final quizzes = EldiruPortalService.parseQuizIndexHtml(course, quizIndexHtml, nowEpochSec: nowEpoch);
    expect(quizzes.length, 2);
    expect(quizzes[0].isCompleted, isTrue);
    expect(quizzes[0].gradeText, '88.00 / 100.00');
    expect(quizzes[1].isCompleted, isFalse);
    expect(quizzes[1].lifecycleStatus, TaskLifecycleStatus.ongoing);
  });

  test('detects finished quizzes with hidden grades via /mod/quiz/view.php and Indonesian submitted status', () {
    // Hidden-grade finished quiz (common for UTS/UAS/CPMK where lecturer disables marks)
    const finishedHiddenGradeQuizHtml = '''
      <div id="region-main">
        <h2>Ujian Akhir Semester</h2>
        <table class="generaltable quizattemptsummary">
          <thead><tr><th>Attempt</th><th>State</th><th>Review</th></tr></thead>
          <tbody>
            <tr>
              <td class="cell c0">1</td>
              <td class="cell c1">Finished<span class="statedetails">Submitted Thursday, 3 December 2026, 10:15 AM</span></td>
              <td class="cell c2">Not permitted</td>
            </tr>
          </tbody>
        </table>
      </div>
    ''';
    final finishedCheck = EldiruPortalService.parseQuizViewAttemptStatus(finishedHiddenGradeQuizHtml);
    expect(finishedCheck.isFinished, isTrue);
    expect(finishedCheck.statusLabel, 'Selesai dikerjakan');

    // Moodle 4.4+ vertical Attempt card ("Your attempts -> Attempt 1 -> Status: Finished / Completed: ... / Review not permitted")
    const moodle44AttemptCardHtml = '''
      <div id="region-main">
        <h3>Your attempts</h3>
        <div class="card">
          <div class="card-header">Attempt 1</div>
          <table class="generaltable">
            <tbody>
              <tr><th>Status</th><td>Finished</td></tr>
              <tr><th>Started</th><td>Thursday, 17 September 2026, 7:21 AM</td></tr>
              <tr><th>Completed</th><td>Thursday, 17 September 2026, 7:49 AM</td></tr>
              <tr><th>Duration</th><td>27 mins 28 secs</td></tr>
            </tbody>
          </table>
          <div>Review not permitted</div>
        </div>
      </div>
    ''';
    final moodle44Check = EldiruPortalService.parseQuizViewAttemptStatus(moodle44AttemptCardHtml);
    expect(moodle44Check.isFinished, isTrue);
    expect(moodle44Check.statusLabel, 'Selesai dikerjakan');

    // Unattempted closed quiz
    const unattemptedQuizHtml = '''
      <div id="region-main">
        <h2>SUSULAN UTS</h2>
        <div class="quizinfo"><p>This quiz closed on Tuesday, 3 November 2026.</p></div>
      </div>
    ''';
    final unattemptedCheck = EldiruPortalService.parseQuizViewAttemptStatus(unattemptedQuizHtml);
    expect(unattemptedCheck.isFinished, isFalse);

    // Indonesian Moodle assignment statuses
    expect(EldiruSafetyGuards.isSubmittedStatus('Diajukan untuk dinilai'), isTrue);
    expect(EldiruSafetyGuards.isSubmittedStatus('Terkumpul'), isTrue);
    expect(EldiruSafetyGuards.isSubmittedStatus('Tidak ada pengajuan'), isFalse);
  });

  test('EldiruSkillBridge parses on-device tool calls and builds skill prompts', () {
    const reply = '''
Baik, saya cek dulu daftar tugas berlangsung Anda di Eldiru.
```eldiru-tool
{"eldiru_tool": "get_assignments", "filter": "ongoing"}
```
''';
    final call = EldiruSkillBridge.parseToolCallFromText(reply);
    expect(call, isNotNull);
    expect(call!.tool, 'get_assignments');
    expect(call.args['filter'], 'ongoing');

    final prompt = EldiruSkillBridge.buildSkillActivationPrompt(
      studentName: 'iqsan.nuryadi',
      courses: const [EldiruCourse(id: '1', name: 'Kriptografi A', url: 'https://eldiru.unsoed.ac.id/course/view.php?id=1')],
      tasks: const [],
    );
    expect(prompt, contains('ELDIRU_SKILL_ACTIVATE'));
    expect(prompt, contains('Group Selection Guard'));
    expect(prompt, contains('Kriptografi A'));
    expect(EldiruSkillBridge.friendlyToolLabel('get_assignment_detail'), 'Instruksi Tugas');

    final invisiblePrompt = EldiruSkillBridge.buildInvisibleAgentPrompt(
      userRequest: 'Cek tugas saya',
      studentName: 'iqsan.nuryadi',
      courses: const [EldiruCourse(id: '1', name: 'Kriptografi A', url: 'https://eldiru.unsoed.ac.id/course/view.php?id=1')],
      tasks: const [],
      recentHistory: const [],
    );
    expect(invisiblePrompt, contains('SNAPSHOT ELDIRU'));
    expect(invisiblePrompt, contains('Cek tugas saya'));
  });

  testWidgets('EldiruFlutterApp enforces strict native SSO Login Screen before Home App', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const EldiruFlutterApp(enableWebViews: false, startAuthenticated: false));
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 150));

    expect(find.text('Login SSO Eldiru'), findsOneWidget);
    expect(find.text('Masuk ke Eldiru'), findsOneWidget);
    // Strict login gate: no skip button into home app
    expect(find.textContaining('Masuk tanpa login'), findsNothing);
    expect(find.byTooltip('Beranda'), findsNothing);
  });

  testWidgets('EldiruFlutterApp renders Native Dashboard, AI Akademik, Fullscreen Web Eldiru, and AGY Model Picker',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const EldiruFlutterApp(enableWebViews: false, startAuthenticated: true));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Dashboard Eldiru'), findsOneWidget);
    expect(find.text('PROGRES AKADEMIK'), findsOneWidget);
    expect(find.byTooltip('Provider AI: Gemini Web'), findsOneWidget);
    expect(find.byTooltip('Keluar / Ganti Akun SSO'), findsOneWidget);
    expect(find.text('Berlangsung'), findsWidgets);
    expect(find.text('Tenggat'), findsWidgets);
    expect(find.text('Selesai'), findsWidgets);
    expect(find.text('Mata Kuliah'), findsOneWidget);
    expect(find.byTooltip('Beranda'), findsOneWidget);
    expect(find.byTooltip('Web Eldiru'), findsOneWidget);

    // Tap detached Cobalt Orb on Home to open Web Eldiru Fullscreen directly, then exit back
    await tester.tap(find.byTooltip('Buka Web Eldiru Fullscreen (Cookies Sama)'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byTooltip('Keluar Fullscreen'), findsOneWidget);

    await tester.tap(find.byTooltip('Keluar Fullscreen'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byTooltip('Keluar / Ganti Akun SSO'), findsOneWidget);

    // Switch to Gemini tab (1:1 Native Google Gemini Mobile Chat UI + Slide Drawer + Hidden Engine)
    await tester.tap(find.byTooltip('Gemini'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Gemini'), findsWidgets);
    expect(find.text('Ask Gemini'), findsOneWidget);

    // Open 1:1 Gemini Slide-Over Drawer via 2-line hamburger
    await tester.tap(find.byTooltip('Menu Gemini'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('New chat'), findsOneWidget);
    expect(find.text('Antigravity Remote'), findsOneWidget);

    // Open Antigravity Remote overlay from drawer, then return cleanly to 1:1 Native Gemini Chat (icon-only top bar)
    await tester.tap(find.text('Antigravity Remote'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byTooltip('Kembali ke Chat'), findsOneWidget);
    expect(find.byTooltip('Buka Gemini Web'), findsOneWidget);
    expect(find.text('Kembali ke Chat'), findsNothing);
    expect(find.textContaining('antigravity.google.com/remote'), findsOneWidget);

    await tester.tap(find.byTooltip('Kembali ke Chat'));
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('Ask Gemini'), findsOneWidget);

    // Switch to AI & Konteks tab and verify clean standalone 2-provider switcher (Gemini Web & Gemini API, no AGY Cloud)
    await tester.tap(find.byTooltip('AI & Konteks'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Koneksi AI Langsung'), findsOneWidget);
    expect(find.text('AGY Cloud'), findsNothing);
    expect(find.text('Gemini Web'), findsWidgets);
    expect(find.text('Gemini API'), findsOneWidget);

    await tester.tap(find.text('Gemini API'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Gemini API Key (Google AI Studio)'), findsOneWidget);
    expect(find.text('Mode Petir (⚡): Ambil & isi semua halaman kuis'), findsOneWidget);

    // Tapping 'Ambil dari Eldiru' opens the material picker sheet right inside AI & Konteks (never redirects to Gemini Chat!)
    await tester.ensureVisible(find.text('Ambil dari Eldiru'));
    await tester.tap(find.text('Ambil dari Eldiru'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Pilih Materi dari Eldiru'), findsOneWidget);
    expect(find.text('Ask Gemini'), findsNothing);
    await tester.tap(find.byTooltip('Tutup'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('Koneksi AI Langsung'), findsOneWidget);
  });

  testWidgets('GeminiChatView renders rich Markdown blocks, inline code pills, and clickable Eldiru links',
      (tester) async {
    String? tappedUrl;
    final ctrl = TextEditingController();
    addTearDown(ctrl.dispose);

    const sampleGeminiMarkdown = '''
Untuk mata kuliah **Kriptografi A**, saat ini ada **1 tugas** yang berstatus terlewat:

- **Nama Tugas:** `Activity`
- **Status:** Terlewat
- **Tautan:** [Buka di Eldiru](https://eldiru.unsoed.ac.id/mod/assign/view.php?id=500407)

Mau saya cek detail instruksi tugas `Activity` tersebut?
''';

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GeminiChatView(
            studentName: 'Iqsan Nuryadi',
            coursesCount: 7,
            ongoingCount: 3,
            urgentCount: 1,
            contextFiles: const [],
            messages: [
              AcademicChatMessage(
                isUser: false,
                text: sampleGeminiMarkdown,
                timestamp: DateTime(2026, 12, 13, 22, 0),
                toolSteps: const ['Daftar Tugas Eldiru'],
              ),
            ],
            chatHistory: const [],
            activeSessionId: 'sess-1',
            promptController: ctrl,
            isRunning: false,
            liveStatusText: '',
            liveToolSteps: const [],
            activeProvider: AiProviderType.geminiWeb,
            activeProviderLabel: 'Gemini Web',
            onSendPrompt: (_) {},
            onAbort: () {},
            onAttachFile: () {},
            onRemoveContextFile: (_) {},
            onNewChat: () {},
            onSelectChatSession: (_) {},
            onDeleteChatSession: (_) {},
            onOpenProviderSettings: () {},
            onOpenGeminiLoginWeb: () {},
            onOpenAgyRemoteWeb: () {},
            onLogout: () {},
            onCopyText: (_) {},
            onOpenUrl: (url) => tappedUrl = url,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    // Inline code pill rendered as distinct Text widget
    expect(find.text('Activity'), findsWidgets);
    // Clickable Markdown link label rendered & opens Eldiru URL on tap
    final linkFinder = find.text('Buka di Eldiru');
    expect(linkFinder, findsOneWidget);
    await tester.tap(linkFinder);
    await tester.pump();
    expect(tappedUrl, 'https://eldiru.unsoed.ac.id/mod/assign/view.php?id=500407');
  });
}
