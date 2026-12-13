import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/security/eldiru_safety_guards.dart';
import '../models/eldiru_models.dart';

class EldiruLoginResult {
  final bool ok;
  final String displayName;
  final String? error;
  final Map<String, String> eldiruCookies;

  const EldiruLoginResult({
    required this.ok,
    this.displayName = '',
    this.error,
    this.eldiruCookies = const {},
  });
}

/// Native Dart implementation of /eldiru-academic-engine for Android & iOS.
/// Supports direct SSO Kori (CAS) login without showing the raw Kori web page,
/// syncs MoodleSession cookies to InAppWebView, and enforces all Absolute Safety Guards.
class EldiruPortalService {
  static const String baseUrl = 'https://eldiru.unsoed.ac.id';
  static const String casLoginUrl = 'https://kori.unsoed.ac.id/login';
  static const String serviceUrl = '$baseUrl/login/index.php?authCAS=CAS';
  static const String userAgent =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

  static const _kSavedUser = 'eldiru_sso_username';
  static const _kSavedPass = 'eldiru_sso_password';
  static const _kRemember = 'eldiru_sso_remember';

  // Domain-scoped cookie jar (host -> {name: value})
  final Map<String, Map<String, String>> _cookieJar = {};
  final http.Client _client;
  String _displayName = '';
  String _sesskey = '';
  Future<EldiruLoginResult>? _activeReloginFuture;

  /// Optional callback invoked whenever silent re-auth refreshes MoodleSession cookies.
  void Function(EldiruLoginResult result)? onSessionRefreshed;

  EldiruPortalService({http.Client? client, this.onSessionRefreshed}) : _client = client ?? http.Client();

  bool get hasSession => getEldiruCookies().isNotEmpty;
  String get displayName => _displayName;
  String get sesskey => _sesskey;

  Map<String, String> getEldiruCookies() {
    return Map<String, String>.from(_cookieJar['eldiru.unsoed.ac.id'] ?? const {});
  }

  void setCookieHeader(String cookieHeader, {String host = 'eldiru.unsoed.ac.id'}) {
    final map = _cookieJar.putIfAbsent(host, () => {});
    for (final part in cookieHeader.split(';')) {
      final idx = part.indexOf('=');
      if (idx <= 0) continue;
      final k = part.substring(0, idx).trim();
      final v = part.substring(idx + 1).trim();
      if (k.isNotEmpty) map[k] = v;
    }
  }

  String _cookieHeaderForHost(String host) {
    final map = _cookieJar[host];
    if (map == null || map.isEmpty) return '';
    return map.entries.map((e) => '${e.key}=${e.value}').join('; ');
  }

  void _storeResponseCookies(Uri uri, http.BaseResponse resp) {
    final rawSetCookie = resp.headers['set-cookie'];
    if (rawSetCookie == null || rawSetCookie.isEmpty) return;

    // Split multiple Set-Cookie headers safely (ignoring commas inside Expires=Wed, 21 Oct ...)
    final parts = rawSetCookie.split(RegExp(r',(?=\s*[A-Za-z0-9_\-]+=)'));
    final jar = _cookieJar.putIfAbsent(uri.host, () => {});
    for (final raw in parts) {
      final firstPair = raw.split(';').first.trim();
      final eq = firstPair.indexOf('=');
      if (eq <= 0) continue;
      final name = firstPair.substring(0, eq).trim();
      final val = firstPair.substring(eq + 1).trim();
      if (name.isEmpty) continue;
      if (val.isEmpty || val.toLowerCase() == 'deleted') {
        jar.remove(name);
      } else {
        jar[name] = val;
      }
    }
  }

  Future<http.Response> _sendWithManualRedirects({
    required String method,
    required Uri initialUri,
    Map<String, String>? formBody,
    int maxRedirects = 12,
  }) async {
    var currentUri = initialUri;
    var currentMethod = method.toUpperCase();
    var currentForm = formBody;

    for (var hop = 0; hop <= maxRedirects; hop += 1) {
      final req = http.Request(currentMethod, currentUri)..followRedirects = false;
      req.headers['User-Agent'] = userAgent;
      final cookieHdr = _cookieHeaderForHost(currentUri.host);
      if (cookieHdr.isNotEmpty) {
        req.headers['Cookie'] = cookieHdr;
      }
      if (currentMethod == 'POST' && currentForm != null) {
        req.headers['Content-Type'] = 'application/x-www-form-urlencoded';
        req.bodyFields = currentForm;
      }

      final streamed = await _client.send(req).timeout(const Duration(seconds: 30));
      final resp = await http.Response.fromStream(streamed);
      _storeResponseCookies(currentUri, resp);

      final isRedirect = resp.statusCode == 301 ||
          resp.statusCode == 302 ||
          resp.statusCode == 303 ||
          resp.statusCode == 307 ||
          resp.statusCode == 308;
      final loc = resp.headers['location'];

      if (isRedirect && loc != null && loc.isNotEmpty) {
        currentUri = currentUri.resolve(loc);
        // Standard browser behavior on 301/302/303: follow with GET
        if (resp.statusCode != 307 && resp.statusCode != 308) {
          currentMethod = 'GET';
          currentForm = null;
        }
        continue;
      }

      return resp;
    }

    throw Exception('Terlalu banyak pengalihan (redirect) saat login SSO Kori.');
  }

  /// Extracts hidden CAS fields & form action URL from Kori login HTML.
  static ({String actionUrl, Map<String, String> hiddenFields}) parseCasLoginForm(
    String htmlContent,
    String pageUrl,
  ) {
    final doc = html_parser.parse(htmlContent);
    final form = doc.querySelector('form');
    final hidden = <String, String>{};
    for (final inp in doc.querySelectorAll('input[type="hidden"]')) {
      final name = inp.attributes['name'] ?? '';
      if (name.isNotEmpty) {
        hidden[name] = inp.attributes['value'] ?? '';
      }
    }
    final rawAction = form?.attributes['action'] ?? '';
    final actionUrl = rawAction.isNotEmpty ? Uri.parse(pageUrl).resolve(rawAction).toString() : pageUrl;
    return (actionUrl: actionUrl, hiddenFields: hidden);
  }

  /// Performs native SSO Kori CAS authentication (exact protocol from /eldiru-academic-engine).
  Future<EldiruLoginResult> loginWithSsoKori({
    required String username,
    required String password,
    bool remember = true,
  }) async {
    final u = username.trim();
    final p = password;
    if (u.isEmpty || p.isEmpty) {
      return const EldiruLoginResult(ok: false, error: 'Username dan password SSO Unsoed wajib diisi.');
    }

    _cookieJar.clear();
    _displayName = '';
    _sesskey = '';

    try {
      final casUri = Uri.parse(casLoginUrl).replace(queryParameters: {'service': serviceUrl});
      final getResp = await _sendWithManualRedirects(method: 'GET', initialUri: casUri);
      if (getResp.statusCode != 200) {
        return EldiruLoginResult(ok: false, error: 'Gagal membuka SSO Kori (HTTP ${getResp.statusCode}).');
      }

      final parsedForm = parseCasLoginForm(getResp.body, getResp.request?.url.toString() ?? casUri.toString());
      final payload = <String, String>{
        ...parsedForm.hiddenFields,
        'username': u,
        'password': p,
      };
      payload.putIfAbsent('_eventId', () => 'submit');

      final postResp = await _sendWithManualRedirects(
        method: 'POST',
        initialUri: Uri.parse(parsedForm.actionUrl),
        formBody: payload,
      );

      final finalUrl = postResp.request?.url.toString() ?? '';
      final body = postResp.body;
      final lowerBody = body.toLowerCase();

      if (lowerBody.contains('invalid credentials') ||
          lowerBody.contains('username atau password salah') ||
          lowerBody.contains('authentication failed') ||
          (finalUrl.contains('kori.unsoed.ac.id') && lowerBody.contains('invalid'))) {
        return const EldiruLoginResult(
          ok: false,
          error: 'Username atau password SSO Kori Unsoed tidak valid. Periksa kembali akun @unsoed.ac.id Anda.',
        );
      }

      final loggedIn = body.contains('Log out') ||
          body.contains('Logout') ||
          body.contains('Keluar') ||
          finalUrl.contains('/my/') ||
          (finalUrl.contains('eldiru.unsoed.ac.id') && !finalUrl.contains('login'));

      if (!loggedIn && getEldiruCookies().isEmpty) {
        return const EldiruLoginResult(
          ok: false,
          error: 'Login SSO belum berhasil masuk ke Eldiru. Pastikan format email @mhs.unsoed.ac.id benar.',
        );
      }

      final skMatch = RegExp(r'"sesskey":"([^"]+)"').firstMatch(body) ?? RegExp(r'sesskey=([^&"]+)').firstMatch(body);
      if (skMatch != null) _sesskey = skMatch.group(1)!;

      final nameMatch = RegExp(r'You are logged in as\s+([^<(]+)', caseSensitive: false).firstMatch(body) ??
          RegExp(r'class="usertext[^"]*"[^>]*>([^<]+)<', caseSensitive: false).firstMatch(body);
      _displayName = (nameMatch?.group(1) ?? u.split('@').first).trim();

      await saveCredentials(username: u, password: p, remember: remember);

      final result = EldiruLoginResult(
        ok: true,
        displayName: _displayName,
        eldiruCookies: getEldiruCookies(),
      );
      onSessionRefreshed?.call(result);
      return result;
    } catch (e) {
      return EldiruLoginResult(
        ok: false,
        error: 'Gagal terhubung ke SSO Kori Unsoed: ${e.toString().replaceFirst('Exception: ', '')}',
      );
    }
  }

  Future<void> saveCredentials({
    required String username,
    required String password,
    required bool remember,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kRemember, remember);
    if (remember) {
      await prefs.setString(_kSavedUser, username);
      await prefs.setString(_kSavedPass, password);
    } else {
      await prefs.remove(_kSavedUser);
      await prefs.remove(_kSavedPass);
    }
  }

  Future<({String username, String password, bool remember})> loadSavedCredentials() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      username: prefs.getString(_kSavedUser) ?? '',
      password: prefs.getString(_kSavedPass) ?? '',
      remember: prefs.getBool(_kRemember) ?? true,
    );
  }

  Future<void> logout({bool clearSaved = false}) async {
    _cookieJar.clear();
    _displayName = '';
    _sesskey = '';
    if (clearSaved) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_kSavedUser);
      await prefs.remove(_kSavedPass);
    }
  }

  /// Single-flight silent re-authentication using locally saved SSO credentials
  /// whenever Eldiru cookies expire.
  Future<EldiruLoginResult> reloginFromSavedCredentials() async {
    if (_activeReloginFuture != null) {
      return _activeReloginFuture!;
    }
    final completerFuture = _doReloginFromSaved();
    _activeReloginFuture = completerFuture;
    try {
      return await completerFuture;
    } finally {
      _activeReloginFuture = null;
    }
  }

  Future<EldiruLoginResult> _doReloginFromSaved() async {
    final saved = await loadSavedCredentials();
    if (!saved.remember || saved.username.isEmpty || saved.password.isEmpty) {
      return const EldiruLoginResult(
        ok: false,
        error: 'Kredensial SSO tidak tersimpan lokal. Silakan login kembali.',
      );
    }
    return loginWithSsoKori(
      username: saved.username,
      password: saved.password,
      remember: true,
    );
  }

  static bool isLoginRedirectUrl(String url) {
    final lower = url.toLowerCase();
    return lower.contains('kori.unsoed.ac.id/login') ||
        lower.contains('eldiru.unsoed.ac.id/login/index.php') ||
        lower.contains('eldiru.unsoed.ac.id/login/?');
  }

  Future<http.Response> _authenticatedGet(
    Uri uri, {
    Duration timeout = const Duration(seconds: 20),
    bool allowRelogin = true,
  }) async {
    var resp = await _client.get(uri, headers: _headers()).timeout(timeout);
    final finalUrl = resp.request?.url.toString() ?? uri.toString();
    final contentType = (resp.headers['content-type'] ?? '').toLowerCase();
    final expired = resp.statusCode == 401 ||
        resp.statusCode == 403 ||
        isLoginRedirectUrl(finalUrl) ||
        (contentType.contains('text/html') && _looksLikeLoginPage(resp.body));

    if (expired && allowRelogin) {
      final relogin = await reloginFromSavedCredentials();
      if (relogin.ok) {
        resp = await _client.get(uri, headers: _headers()).timeout(timeout);
      }
    }
    return resp;
  }

  Map<String, String> _headers() {
    final cookieHdr = _cookieHeaderForHost('eldiru.unsoed.ac.id');
    return {
      'User-Agent': userAgent,
      if (cookieHdr.isNotEmpty) 'Cookie': cookieHdr,
    };
  }

  Future<List<EldiruCourse>> fetchEnrolledCourses() async {
    final uri = Uri.parse('$baseUrl/my/');
    final resp = await _authenticatedGet(uri, timeout: const Duration(seconds: 20));
    if (resp.statusCode != 200) {
      throw Exception('Gagal memuat daftar mata kuliah Eldiru (HTTP ${resp.statusCode}).');
    }
    if (_looksLikeLoginPage(resp.body)) {
      throw Exception('Sesi Eldiru belum aktif. Silakan login ulang dengan akun SSO Anda.');
    }

    final sessMatch = RegExp(r'"sesskey":"([^"]+)"').firstMatch(resp.body) ??
        RegExp(r'sesskey=([^&"]+)').firstMatch(resp.body);
    final activeSesskey = sessMatch?.group(1) ?? _sesskey;
    if (activeSesskey.isNotEmpty) {
      _sesskey = activeSesskey;
      try {
        final ajaxUri = Uri.parse(
          '$baseUrl/lib/ajax/service.php?sesskey=$activeSesskey&info=core_course_get_enrolled_courses_by_timeline_classification',
        );
        final payload = [
          {
            'index': 0,
            'methodname': 'core_course_get_enrolled_courses_by_timeline_classification',
            'args': {
              'offset': 0,
              'limit': 99,
              'classification': 'inprogress',
              'sort': 'fullname',
            },
          }
        ];
        final ajaxResp = await _client
            .post(
              ajaxUri,
              headers: {..._headers(), 'Content-Type': 'application/json'},
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: 15));
        if (ajaxResp.statusCode == 200) {
          final decoded = jsonDecode(ajaxResp.body);
          if (decoded is List && decoded.isNotEmpty && decoded[0]['error'] != true) {
            final rawCourses = (decoded[0]['data']?['courses'] as List?) ?? const [];
            if (rawCourses.isNotEmpty) {
              return rawCourses
                  .map(
                    (c) => EldiruCourse(
                      id: '${c['id']}',
                      name: '${c['fullname'] ?? 'Mata Kuliah'}'.trim(),
                      shortName: '${c['shortname'] ?? ''}'.trim(),
                      url: '$baseUrl/course/view.php?id=${c['id']}',
                    ),
                  )
                  .toList();
            }
          }
        }
      } catch (_) {}
    }

    return parseCoursesFromHtml(resp.body);
  }

  static List<EldiruCourse> parseCoursesFromHtml(String htmlContent) {
    final doc = html_parser.parse(htmlContent);
    final links = doc.querySelectorAll('a[href*="/course/view.php?id="]');
    final seen = <String>{};
    final out = <EldiruCourse>[];

    for (final a in links) {
      final href = a.attributes['href'] ?? '';
      final match = RegExp(r'id=(\d+)').firstMatch(href);
      if (match == null) continue;
      final cid = match.group(1)!;
      if (cid == '1' || seen.contains(cid)) continue;
      final name = a.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (name.isEmpty || name.toLowerCase().contains('dashboard')) continue;
      seen.add(cid);
      out.add(EldiruCourse(id: cid, name: name, url: '$baseUrl/course/view.php?id=$cid'));
    }
    return out;
  }

  Future<EldiruCourseDetails> fetchCourseDetails(EldiruCourse course) async {
    EldiruSafetyGuards.assertSafeReadUrl(course.url, label: course.name);
    final resp = await _authenticatedGet(Uri.parse(course.url), timeout: const Duration(seconds: 20));
    if (resp.statusCode != 200) {
      throw Exception('Gagal membuka course ${course.name} (HTTP ${resp.statusCode}).');
    }
    if (_looksLikeLoginPage(resp.body)) {
      throw Exception('Sesi Eldiru habis. Silakan login ulang.');
    }
    return parseCourseDetailsFromHtml(course, resp.body);
  }

  static EldiruCourseDetails parseCourseDetailsFromHtml(EldiruCourse course, String htmlContent) {
    final doc = html_parser.parse(htmlContent);
    var secEls = doc.querySelectorAll('li.section');
    if (secEls.isEmpty) {
      secEls = doc.querySelectorAll('div.section');
    }

    final sections = <EldiruSection>[];
    final seenUrls = <String>{};
    var idx = 0;

    for (var s = 0; s < secEls.length; s += 1) {
      final sec = secEls[s];
      final nameEl = sec.querySelector('h3.sectionname, h4.sectionname, .sectionname');
      final secName =
          _cleanText(nameEl?.text ?? '').isNotEmpty ? _cleanText(nameEl!.text) : (s == 0 ? 'Materi Umum' : 'Pertemuan $s');
      final items = <EldiruMaterialItem>[];

      for (final act in sec.querySelectorAll('li.activity')) {
        final cls = act.className;
        final linkEl = act.querySelector('a.aalink[href], .activityname a[href], a[href*="/mod/"]');
        final rawHref = linkEl?.attributes['href'] ?? '';
        if (rawHref.isEmpty || rawHref.startsWith('#')) continue;
        final absUrl = Uri.parse(course.url).resolve(rawHref).toString();
        if (seenUrls.contains(absUrl)) continue;

        final titleNode = act.querySelector('.instancename') ?? linkEl;
        titleNode?.querySelectorAll('.accesshide, .sr-only').forEach((n) => n.remove());
        final title = _cleanText(titleNode?.text ?? '');
        if (title.isEmpty) continue;

        final probe = '$cls $absUrl $title';
        if (EldiruSafetyGuards.isGroupSelectionActivity(probe)) {
          seenUrls.add(absUrl);
          idx += 1;
          items.add(
            EldiruMaterialItem(
              id: 'mat_$idx',
              title: title,
              kind: 'choicegroup',
              badge: 'GRUP',
              url: absUrl,
              sectionName: secName,
              isGroupSelectionGuarded: true,
            ),
          );
          continue;
        }

        String kind = '';
        if (absUrl.contains('/mod/resource/view.php') || cls.contains('modtype_resource')) {
          kind = 'resource';
        } else if (absUrl.contains('/mod/folder/view.php') || cls.contains('modtype_folder')) {
          kind = 'folder';
        } else if (absUrl.contains('/mod/page/view.php') || cls.contains('modtype_page')) {
          kind = 'page';
        } else if (absUrl.contains('/mod/assign/view.php') || cls.contains('modtype_assign')) {
          kind = 'assignment';
        } else if (absUrl.contains('/mod/quiz/view.php') || cls.contains('modtype_quiz')) {
          kind = 'quiz';
        } else if (absUrl.contains('pluginfile.php')) {
          kind = 'file';
        } else {
          continue;
        }

        seenUrls.add(absUrl);
        idx += 1;
        final iconSrc = act.querySelector('img.activityicon, img.icon')?.attributes['src'] ?? '';
        items.add(
          EldiruMaterialItem(
            id: 'mat_$idx',
            title: title,
            kind: kind,
            badge: _inferBadge(kind, title, absUrl, iconSrc),
            url: absUrl,
            sectionName: secName,
          ),
        );
      }

      if (items.isNotEmpty) {
        sections.add(EldiruSection(id: sec.id.isNotEmpty ? sec.id : 'sec_$s', name: secName, items: items));
      }
    }

    return EldiruCourseDetails(course: course, sections: sections);
  }

  /// Fetches ALL tasks & quizzes across ALL enrolled courses using Moodle's fast
  /// `/mod/assign/index.php?id=<cid>` & `/mod/quiz/index.php?id=<cid>` tables (exact
  /// submission status, due dates, and grades — same strategy as /eldiru-academic-engine's
  /// `get_all_assignments_fast`), merged with Moodle Timeline AJAX & Upcoming Calendar.
  Future<List<EldiruAssignment>> fetchAllAcademicTasks(List<EldiruCourse> courses) async {
    final byUrl = <String, EldiruAssignment>{};

    void upsert(EldiruAssignment item) {
      final key = _normalizeActivityUrl(item.url);
      final existing = byUrl[key];
      if (existing == null) {
        byUrl[key] = item;
      } else {
        final mergedCompleted = existing.isCompleted || item.isCompleted;
        final mergedEpoch = existing.dueEpochSec ?? item.dueEpochSec;
        final mergedOverdue = !mergedCompleted && (existing.isOverdue || item.isOverdue);
        final mergedUrgent = !mergedCompleted && !mergedOverdue && (existing.isUrgentH3 || item.isUrgentH3);
        byUrl[key] = existing.copyWith(
          title: (existing.title.toLowerCase() == 'activity' || existing.title.length < item.title.length)
              ? item.title
              : existing.title,
          courseName: existing.courseName.isNotEmpty ? existing.courseName : item.courseName,
          dueDateText: existing.dueDateText.isNotEmpty ? existing.dueDateText : item.dueDateText,
          dueEpochSec: mergedEpoch,
          isUrgentH3: mergedUrgent,
          isCompleted: mergedCompleted,
          isOverdue: mergedOverdue,
          submissionStatus: existing.submissionStatus.isNotEmpty ? existing.submissionStatus : item.submissionStatus,
          gradeText: existing.gradeText.isNotEmpty ? existing.gradeText : item.gradeText,
          sectionName: existing.sectionName.isNotEmpty ? existing.sectionName : item.sectionName,
        );
      }
    }

    // 1. Scan ALL active courses via fast /mod/assign/index.php and /mod/quiz/index.php (batches of 4)
    for (var i = 0; i < courses.length; i += 4) {
      final chunk = courses.skip(i).take(4).toList();
      final chunkResults = await Future.wait(
        chunk.map((c) async {
          final found = <EldiruAssignment>[];
          final resPair = await Future.wait([
            _authenticatedGet(Uri.parse('$baseUrl/mod/assign/index.php?id=${c.id}'), timeout: const Duration(seconds: 12))
                .catchError((_) => http.Response('', 500)),
            _authenticatedGet(Uri.parse('$baseUrl/mod/quiz/index.php?id=${c.id}'), timeout: const Duration(seconds: 12))
                .catchError((_) => http.Response('', 500)),
          ]);
          final assignResp = resPair[0];
          if (assignResp.statusCode == 200 && !_looksLikeLoginPage(assignResp.body)) {
            found.addAll(parseAssignIndexHtml(c, assignResp.body));
          }
          final quizResp = resPair[1];
          if (quizResp.statusCode == 200 && !_looksLikeLoginPage(quizResp.body)) {
            found.addAll(parseQuizIndexHtml(c, quizResp.body));
          }
          return found;
        }),
      );
      for (final list in chunkResults) {
        for (final item in list) {
          upsert(item);
        }
      }
    }

    // 2. Merge Moodle Timeline AJAX & Calendar Upcoming (enriches exact timesort / urgent deadlines)
    final metaLists = await Future.wait([
      _fetchTimelineActionEvents().catchError((_) => <EldiruAssignment>[]),
      fetchUpcomingAssignments().catchError((_) => <EldiruAssignment>[]),
    ]);
    for (final list in metaLists) {
      for (final item in list) {
        upsert(item);
      }
    }

    // 3. Verify ungraded quizzes via /mod/quiz/view.php (catches completed quizzes whose grades are hidden by lecturers!)
    final unverifiedQuizzes = byUrl.entries
        .where((e) => e.value.isQuiz && !e.value.isCompleted)
        .toList();
    for (var i = 0; i < unverifiedQuizzes.length; i += 5) {
      final batch = unverifiedQuizzes.skip(i).take(5).toList();
      await Future.wait(
        batch.map((entry) async {
          try {
            final resp = await _authenticatedGet(Uri.parse(entry.value.url), timeout: const Duration(seconds: 10));
            if (resp.statusCode != 200 || _looksLikeLoginPage(resp.body)) return;
            final check = parseQuizViewAttemptStatus(resp.body);
            if (check.isFinished) {
              byUrl[entry.key] = entry.value.copyWith(
                isCompleted: true,
                isOverdue: false,
                isUrgentH3: false,
                gradeText: check.gradeText.isNotEmpty ? check.gradeText : entry.value.gradeText,
                submissionStatus: check.statusLabel,
              );
            }
          } catch (_) {}
        }),
      );
    }

    final merged = byUrl.values.toList();
    merged.sort((a, b) {
      int rank(TaskLifecycleStatus s) {
        switch (s) {
          case TaskLifecycleStatus.urgent:
            return 0;
          case TaskLifecycleStatus.overdue:
            return 1;
          case TaskLifecycleStatus.ongoing:
            return 2;
          case TaskLifecycleStatus.completed:
            return 3;
        }
      }

      final r = rank(a.lifecycleStatus).compareTo(rank(b.lifecycleStatus));
      if (r != 0) return r;
      if (a.dueEpochSec != null && b.dueEpochSec != null) {
        return a.dueEpochSec!.compareTo(b.dueEpochSec!);
      }
      if (a.dueEpochSec != null) return -1;
      if (b.dueEpochSec != null) return 1;
      return a.title.compareTo(b.title);
    });
    return merged;
  }

  /// Parses Moodle `/mod/assign/index.php?id=<cid>` table with exact Submission status, Due date, and Grade.
  static List<EldiruAssignment> parseAssignIndexHtml(
    EldiruCourse course,
    String htmlContent, {
    int? nowEpochSec,
  }) {
    final now = nowEpochSec ?? (DateTime.now().millisecondsSinceEpoch ~/ 1000);
    final doc = html_parser.parse(htmlContent);
    final table = doc.querySelector('table.generaltable');
    if (table == null) return const [];

    final headers = table.querySelectorAll('thead th, tr th').map((th) => _cleanText(th.text).toLowerCase()).toList();
    final rows = table.querySelectorAll('tbody tr').isNotEmpty ? table.querySelectorAll('tbody tr') : table.querySelectorAll('tr');
    final out = <EldiruAssignment>[];
    var idx = 0;

    for (final row in rows) {
      final tds = row.querySelectorAll('td');
      if (tds.length < 2) continue;

      String section = '';
      String name = '';
      String url = '';
      String dueText = '';
      String subStatus = '';
      String grade = '';

      for (var i = 0; i < tds.length; i += 1) {
        final td = tds[i];
        final h = i < headers.length ? headers[i] : 'col_$i';
        final text = _cleanText(td.text);
        final link = td.querySelector('a[href]');
        final href = link?.attributes['href'] ?? '';

        if (href.isNotEmpty && (href.contains('/mod/assign/view.php') || h.contains('assign') || h.contains('tugas') || url.isEmpty)) {
          url = Uri.parse('$baseUrl/mod/assign/index.php?id=${course.id}').resolve(href).toString();
          name = _cleanText(link!.text);
        }
        if (h.contains('section') || h.contains('topic') || h.contains('topik') || h.contains('minggu') || i == 0 && href.isEmpty) {
          if (section.isEmpty) section = text;
        } else if (h.contains('due') || h.contains('batas') || h.contains('jatuh tempo')) {
          dueText = text;
        } else if (h.contains('submission') ||
            h.contains('pengumpulan') ||
            h.contains('pengajuan') ||
            h.contains('kiriman') ||
            h.contains('status')) {
          subStatus = text;
        } else if (h.contains('grade') || h.contains('nilai')) {
          grade = text;
        }
      }

      if (url.isEmpty || name.isEmpty) continue;
      final cleanDue = (dueText == '-' || dueText.isEmpty) ? '' : dueText;
      final cleanGrade = _cleanGradeText(grade);
      final dueEpoch = parseMoodleDueDateEpoch(cleanDue);
      final isSubmitted = EldiruSafetyGuards.isSubmittedStatus(subStatus) || cleanGrade.isNotEmpty;
      final isOverdue = !isSubmitted && dueEpoch != null && dueEpoch < now;
      final isUrgent = !isSubmitted && !isOverdue && dueEpoch != null && (dueEpoch - now) <= 72 * 3600;

      idx += 1;
      out.add(
        EldiruAssignment(
          id: 'assign_${course.id}_$idx',
          title: name,
          courseName: course.name,
          url: url,
          dueDateText: cleanDue,
          dueEpochSec: dueEpoch,
          isUrgentH3: isUrgent,
          isCompleted: isSubmitted,
          isOverdue: isOverdue,
          statusText: 'Tugas',
          submissionStatus: subStatus,
          gradeText: cleanGrade,
          sectionName: section == '-' ? '' : section,
        ),
      );
    }
    return out;
  }

  /// Parses Moodle `/mod/quiz/index.php?id=<cid>` table with exact Quiz closes date and Grade (non-empty grade = Selesai).
  static List<EldiruAssignment> parseQuizIndexHtml(
    EldiruCourse course,
    String htmlContent, {
    int? nowEpochSec,
  }) {
    final now = nowEpochSec ?? (DateTime.now().millisecondsSinceEpoch ~/ 1000);
    final doc = html_parser.parse(htmlContent);
    final table = doc.querySelector('table.generaltable');
    if (table == null) return const [];

    final headers = table.querySelectorAll('thead th, tr th').map((th) => _cleanText(th.text).toLowerCase()).toList();
    final rows = table.querySelectorAll('tbody tr').isNotEmpty ? table.querySelectorAll('tbody tr') : table.querySelectorAll('tr');
    final out = <EldiruAssignment>[];
    var idx = 0;

    for (final row in rows) {
      final tds = row.querySelectorAll('td');
      if (tds.length < 2) continue;

      String section = '';
      String name = '';
      String url = '';
      String closesText = '';
      String grade = '';

      for (var i = 0; i < tds.length; i += 1) {
        final td = tds[i];
        final h = i < headers.length ? headers[i] : 'col_$i';
        final text = _cleanText(td.text);
        final link = td.querySelector('a[href]');
        final href = link?.attributes['href'] ?? '';

        if (href.isNotEmpty && (href.contains('/mod/quiz/view.php') || h.contains('name') || h.contains('nama') || url.isEmpty)) {
          url = Uri.parse('$baseUrl/mod/quiz/index.php?id=${course.id}').resolve(href).toString();
          name = _cleanText(link!.text);
        }
        if (h.contains('section') || h.contains('topic') || h.contains('topik') || h.contains('minggu') || (i == 0 && href.isEmpty)) {
          if (section.isEmpty) section = text;
        } else if (h.contains('close') || h.contains('tutup') || h.contains('due') || h.contains('batas')) {
          closesText = text;
        } else if (h.contains('grade') || h.contains('nilai')) {
          grade = text;
        }
      }

      if (url.isEmpty || name.isEmpty) continue;
      final cleanDue = (closesText == '-' || closesText.isEmpty) ? '' : closesText;
      final cleanGrade = _cleanGradeText(grade);
      final dueEpoch = parseMoodleDueDateEpoch(cleanDue);
      final isDone = cleanGrade.isNotEmpty;
      final isOverdue = !isDone && dueEpoch != null && dueEpoch < now;
      final isUrgent = !isDone && !isOverdue && dueEpoch != null && (dueEpoch - now) <= 72 * 3600;

      idx += 1;
      out.add(
        EldiruAssignment(
          id: 'quiz_${course.id}_$idx',
          title: name,
          courseName: course.name,
          url: url,
          dueDateText: cleanDue,
          dueEpochSec: dueEpoch,
          isUrgentH3: isUrgent,
          isCompleted: isDone,
          isOverdue: isOverdue,
          statusText: 'Kuis',
          submissionStatus: isDone ? 'Sudah dikerjakan ($cleanGrade)' : 'Belum dikerjakan',
          gradeText: cleanGrade,
          sectionName: section == '-' ? '' : section,
        ),
      );
    }
    return out;
  }

  static String _cleanGradeText(String raw) {
    final t = raw.trim();
    if (t.isEmpty || t == '-' || t == '–' || t == '—') return '';
    final lower = t.toLowerCase();
    if (lower.contains('not graded') || lower.contains('belum dinilai') || lower.contains('no grade')) {
      return '';
    }
    return t;
  }

  /// Inspects `/mod/quiz/view.php?id=<cmid>` HTML to detect whether the student already
  /// finished an attempt — supports BOTH Moodle 4.4+ vertical Attempt cards
  /// (`Your attempts -> Attempt 1 -> <th>Status</th><td>Finished</td>`) AND classic
  /// horizontal `table.quizattemptsummary`, even when the lecturer hides marks/grades.
  static ({bool isFinished, String gradeText, String statusLabel}) parseQuizViewAttemptStatus(String htmlContent) {
    final doc = html_parser.parse(htmlContent);
    var finished = false;
    var gradeText = '';
    var statusLabel = 'Belum dikerjakan';

    final scope = doc.querySelector('#region-main') ?? doc.body ?? doc;

    // 1. Moodle 4.4+ vertical Attempt summary tables (`<th>Status</th><td>Finished</td>`, `<th>Completed</th><td>...</td>`)
    for (final table in scope.querySelectorAll('table')) {
      for (final row in table.querySelectorAll('tr')) {
        final th = _cleanText(row.querySelector('th')?.text ?? '').toLowerCase();
        final td = _cleanText(row.querySelector('td')?.text ?? '');
        if (th.isNotEmpty && td.isNotEmpty) {
          final lowerTd = td.toLowerCase();
          if ((th == 'status' || th == 'state' || th.contains('keadaan') || th.contains('status')) &&
              !lowerTd.contains('in progress') &&
              !lowerTd.contains('sedang berlangsung') &&
              !lowerTd.contains('never submitted') &&
              (lowerTd.contains('finished') ||
                  lowerTd.contains('selesai') ||
                  lowerTd.contains('submitted') ||
                  lowerTd.contains('dikumpulkan') ||
                  lowerTd.contains('diserahkan') ||
                  lowerTd.contains('diajukan') ||
                  lowerTd.contains('completed'))) {
            finished = true;
            statusLabel = 'Selesai dikerjakan';
          } else if ((th == 'completed' || th.contains('selesai pada') || th.contains('diselesaikan')) &&
              td != '-' &&
              !lowerTd.contains('not yet') &&
              !lowerTd.contains('belum')) {
            finished = true;
            statusLabel = 'Selesai dikerjakan';
          } else if ((th.contains('grade') || th.contains('nilai') || th.contains('marks')) && gradeText.isEmpty) {
            final clean = _cleanGradeText(td);
            if (clean.isNotEmpty && RegExp(r'\d').hasMatch(clean)) {
              gradeText = clean;
              finished = true;
              statusLabel = 'Selesai ($clean)';
            }
          }
        }
      }
    }

    // 2. Classic Moodle 3.x / 4.0 horizontal `table.quizattemptsummary`
    if (!finished) {
      final summaryTable = scope.querySelector('table.quizattemptsummary, .quizattemptsummary table');
      if (summaryTable != null) {
        final rows = summaryTable.querySelectorAll('tbody tr').isNotEmpty
            ? summaryTable.querySelectorAll('tbody tr')
            : summaryTable.querySelectorAll('tr');
        for (final row in rows) {
          final cells = row.querySelectorAll('td');
          if (cells.isEmpty) continue;
          final rowText = _cleanText(row.text).toLowerCase();
          final hasFinishedState = rowText.contains('finished') ||
              rowText.contains('selesai') ||
              rowText.contains('submitted') ||
              rowText.contains('dikumpulkan') ||
              rowText.contains('diserahkan') ||
              rowText.contains('diajukan') ||
              (!rowText.contains('never submitted') && row.querySelector('a[href*="review.php?attempt="]') != null);
          if (hasFinishedState && !rowText.contains('in progress') && !rowText.contains('sedang berlangsung')) {
            finished = true;
            statusLabel = 'Selesai dikerjakan';
          }
          for (final td in cells) {
            final txt = _cleanText(td.text);
            if (RegExp(r'^\d+(?:[.,]\d+)?(?:\s*/\s*\d+(?:[.,]\d+)?)?$').hasMatch(txt)) {
              if (gradeText.isEmpty && !txt.contains(':') && txt.length <= 16) {
                if (txt.contains('.') || txt.contains(',') || txt.contains('/')) {
                  gradeText = txt;
                }
              }
            }
          }
        }
      }
    }

    // 3. Fallback: review.php link, "Your attempts" / "Attempt 1" + Finished, or final grade banner
    if (!finished) {
      if (scope.querySelector('a[href*="review.php?attempt="]') != null) {
        finished = true;
        statusLabel = 'Selesai dikerjakan';
      } else {
        final regionText = _cleanText(scope.text ?? '');
        final gradeMatch = RegExp(
          r'(?:final grade for this quiz is|highest grade is|nilai akhir anda[^0-9]*|nilai tertinggi[^0-9]*)\s*([0-9]+(?:[.,][0-9]+)?(?:\s*/\s*[0-9]+(?:[.,][0-9]+)?)?)',
          caseSensitive: false,
        ).firstMatch(regionText);
        if (gradeMatch != null) {
          finished = true;
          gradeText = gradeMatch.group(1)!.trim();
          statusLabel = 'Selesai ($gradeText)';
        } else if (RegExp(r'(?:your attempts|percobaan anda|usaha anda).*?attempt\s*1.*?(?:status\s+finished|status\s+selesai)', caseSensitive: false)
            .hasMatch(regionText)) {
          finished = true;
          statusLabel = 'Selesai dikerjakan';
        }
      }
    }

    return (isFinished: finished, gradeText: gradeText, statusLabel: statusLabel);
  }

  /// Parses English & Indonesian Moodle dates such as:
  /// "Wednesday, 30 December 2026, 11:55 PM" or "Rabu, 30 Desember 2026, 23:55"
  static int? parseMoodleDueDateEpoch(String raw) {
    if (raw.trim().isEmpty) return null;
    const months = {
      'january': 1, 'januari': 1, 'jan': 1,
      'february': 2, 'februari': 2, 'feb': 2,
      'march': 3, 'maret': 3, 'mar': 3,
      'april': 4, 'apr': 4,
      'may': 5, 'mei': 5,
      'june': 6, 'juni': 6, 'jun': 6,
      'july': 7, 'juli': 7, 'jul': 7,
      'august': 8, 'agustus': 8, 'agu': 8, 'aug': 8,
      'september': 9, 'sep': 9, 'sept': 9,
      'october': 10, 'oktober': 10, 'okt': 10, 'oct': 10,
      'november': 11, 'nov': 11,
      'december': 12, 'desember': 12, 'des': 12, 'dec': 12,
    };

    final m = RegExp(
      r'(\d{1,2})\s+([A-Za-z]+)\s+(\d{4})(?:[,\s]+(\d{1,2})[:.](\d{2})(?:\s*(AM|PM))?)?',
      caseSensitive: false,
    ).firstMatch(raw);
    if (m == null) return null;

    final day = int.tryParse(m.group(1)!);
    final month = months[m.group(2)!.toLowerCase()];
    final year = int.tryParse(m.group(3)!);
    if (day == null || month == null || year == null) return null;

    var hour = int.tryParse(m.group(4) ?? '') ?? 23;
    final minute = int.tryParse(m.group(5) ?? '') ?? 59;
    final ampm = (m.group(6) ?? '').toUpperCase();
    if (ampm == 'PM' && hour < 12) hour += 12;
    if (ampm == 'AM' && hour == 12) hour = 0;

    return DateTime(year, month, day, hour, minute).millisecondsSinceEpoch ~/ 1000;
  }

  Future<List<EldiruAssignment>> _fetchTimelineActionEvents() async {
    if (_sesskey.isEmpty) return const [];
    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final fromSec = nowSec - (30 * 86400);
    final ajaxUri = Uri.parse(
      '$baseUrl/lib/ajax/service.php?sesskey=$_sesskey&info=core_calendar_get_action_events_by_timesort',
    );
    final payload = [
      {
        'index': 0,
        'methodname': 'core_calendar_get_action_events_by_timesort',
        'args': {
          'limitnum': 50,
          'timesortfrom': fromSec,
          'limittononsuspendedevents': true,
        },
      }
    ];
    final resp = await _client
        .post(
          ajaxUri,
          headers: {..._headers(), 'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 12));
    if (resp.statusCode != 200) return const [];
    final decoded = jsonDecode(resp.body);
    if (decoded is! List || decoded.isEmpty || decoded[0]['error'] == true) return const [];
    final rawEvents = (decoded[0]['data']?['events'] as List?) ?? const [];
    return parseTimelineEventsJson(rawEvents, nowEpochSec: nowSec);
  }

  static List<EldiruAssignment> parseTimelineEventsJson(List<dynamic> rawEvents, {int? nowEpochSec}) {
    final now = nowEpochSec ?? (DateTime.now().millisecondsSinceEpoch ~/ 1000);
    final out = <EldiruAssignment>[];
    var idx = 0;

    for (final raw in rawEvents) {
      if (raw is! Map) continue;
      final url = (raw['url'] ?? raw['action']?['url'] ?? '').toString().trim();
      if (url.isEmpty || EldiruSafetyGuards.isGroupSelectionActivity(url)) continue;
      if (!url.contains('/mod/assign/') && !url.contains('/mod/quiz/')) continue;

      final title = _cleanText((raw['activityname'] ?? raw['name'] ?? '').toString());
      if (title.isEmpty) continue;

      final courseName = _cleanText((raw['course']?['fullname'] ?? '').toString());
      final timesort = raw['timesort'] is int ? raw['timesort'] as int : int.tryParse('${raw['timesort'] ?? ''}');
      final overdue = raw['overdue'] == true || (timesort != null && timesort < now);
      final diffSec = timesort != null ? (timesort - now) : null;
      final urgentH3 = !overdue && diffSec != null && diffSec >= 0 && diffSec <= 72 * 3600;
      final formattedTime = _cleanText((raw['formattedtime'] ?? '').toString().replaceAll(RegExp(r'<[^>]+>'), ' '));

      idx += 1;
      out.add(
        EldiruAssignment(
          id: 'tl_${raw['id'] ?? idx}',
          title: title,
          courseName: courseName,
          url: Uri.parse(baseUrl).resolve(url).toString(),
          dueDateText: formattedTime.isNotEmpty ? formattedTime : _formatEpochIndo(timesort),
          dueEpochSec: timesort,
          isUrgentH3: urgentH3,
          isOverdue: overdue,
          statusText: url.contains('/mod/quiz/') ? 'Kuis' : 'Tugas',
        ),
      );
    }
    return out;
  }

  /// Extracts ALL assignments & quizzes from a course page along with Moodle completion state (Selesai vs Berlangsung).
  static List<EldiruAssignment> parseCourseTasksFromHtml(EldiruCourse course, String htmlContent) {
    final doc = html_parser.parse(htmlContent);
    var secEls = doc.querySelectorAll('li.section');
    if (secEls.isEmpty) secEls = doc.querySelectorAll('div.section');

    final out = <EldiruAssignment>[];
    final seen = <String>{};
    var idx = 0;

    void inspectActivity(dynamic act, String secName) {
      final cls = (act.className ?? '').toString();
      final linkEl = act.querySelector('a.aalink[href], .activityname a[href], a[href*="/mod/"]');
      final rawHref = (linkEl?.attributes['href'] ?? '').toString();
      if (rawHref.isEmpty) return;
      final absUrl = Uri.parse(course.url).resolve(rawHref).toString();
      if (EldiruSafetyGuards.isGroupSelectionActivity('$cls $absUrl')) return;
      final isAssign = absUrl.contains('/mod/assign/view.php') || cls.contains('modtype_assign');
      final isQuiz = absUrl.contains('/mod/quiz/view.php') || cls.contains('modtype_quiz');
      if (!isAssign && !isQuiz) return;

      final norm = _normalizeActivityUrl(absUrl);
      if (seen.contains(norm)) return;
      seen.add(norm);

      final titleNode = (act.querySelector('.instancename') ?? linkEl)?.clone(true);
      titleNode?.querySelectorAll('.accesshide, .sr-only').forEach((n) => n.remove());
      final title = _cleanText((titleNode?.text ?? '').toString());
      if (title.isEmpty) return;

      final completionEl = act.querySelector('.activity-information, .completion-info, .automatic-completion-conditions, .actions');
      final completionHtml = ((completionEl?.outerHtml ?? act.outerHtml) ?? '').toString().toLowerCase();
      final completionText = _cleanText(
        (act.querySelector('.activity-information, .completion-info, .automatic-completion-conditions')?.text ?? '').toString(),
      ).toLowerCase();
      final isExplicitlyNotDone = completionText.contains('mark as done') ||
          completionText.contains('tandai selesai') ||
          completionText.contains('to do') ||
          completionText.contains('belum selesai') ||
          completionText.contains('not completed');
      final isCompleted = !isExplicitlyNotDone &&
          (completionHtml.contains('btn-success') ||
              completionHtml.contains('badge-success') ||
              completionHtml.contains('completion-auto-y') ||
              completionHtml.contains('completion-manual-y') ||
              completionHtml.contains('data-toggletype="manual:undo"') ||
              completionHtml.contains('alt="completed') ||
              completionText == 'done' ||
              completionText == 'selesai' ||
              RegExp(r'^(?:done|selesai|completed)(?:\s*:|\s|$)').hasMatch(completionText));

      final datesText = _cleanText(
        (act.querySelector('.activity-dates, [data-region="activity-dates"]')?.text ?? '').toString(),
      );
      var dueText = '';
      if (datesText.isNotEmpty) {
        final dueMatch = RegExp(r'(?:Due|Closes|Batas waktu|Ditutup)\s*:\s*([^•\n]+)', caseSensitive: false).firstMatch(datesText);
        dueText = dueMatch != null ? dueMatch.group(1)!.trim() : datesText;
      }

      idx += 1;
      out.add(
        EldiruAssignment(
          id: 'crs_${course.id}_$idx',
          title: title,
          courseName: course.name,
          url: absUrl,
          dueDateText: dueText,
          isCompleted: isCompleted,
          statusText: isQuiz ? 'Kuis' : 'Tugas',
          sectionName: secName,
        ),
      );
    }

    for (var s = 0; s < secEls.length; s += 1) {
      final sec = secEls[s];
      final nameEl = sec.querySelector('h3.sectionname, h4.sectionname, .sectionname');
      final secName = _cleanText(nameEl?.text ?? '');
      for (final act in sec.querySelectorAll('li.activity')) {
        inspectActivity(act, secName);
      }
    }

    // Fallback for Moodle themes with flat activity lists outside li.section
    if (out.isEmpty) {
      for (final act in doc.querySelectorAll('li.activity')) {
        inspectActivity(act, '');
      }
    }
    return out;
  }

  static String _normalizeActivityUrl(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri == null) return raw;
    final id = uri.queryParameters['id'];
    if (id != null && id.isNotEmpty) {
      return '${uri.path}?id=$id';
    }
    return uri.path;
  }

  static String _formatEpochIndo(int? epochSec) {
    if (epochSec == null || epochSec <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(epochSec * 1000);
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}, $hh:$mm';
  }

  /// Fetches upcoming assignments & deadlines (H-3 tracker from /eldiru-academic-engine).
  Future<List<EldiruAssignment>> fetchUpcomingAssignments() async {
    final uri = Uri.parse('$baseUrl/calendar/view.php?view=upcoming');
    final resp = await _authenticatedGet(uri, timeout: const Duration(seconds: 20));
    if (resp.statusCode != 200) {
      throw Exception('Gagal memuat daftar tugas mendatang (HTTP ${resp.statusCode}).');
    }
    if (_looksLikeLoginPage(resp.body)) {
      throw Exception('Sesi Eldiru habis. Silakan login ulang.');
    }
    return parseUpcomingAssignmentsFromHtml(resp.body);
  }

  static List<EldiruAssignment> parseUpcomingAssignmentsFromHtml(String htmlContent) {
    final doc = html_parser.parse(htmlContent);
    final events = doc.querySelectorAll('.event[data-type="event"], .card.rounded, div.event');
    final seenUrls = <String>{};
    final out = <EldiruAssignment>[];
    var idx = 0;

    for (final ev in events) {
      final linkEl = ev.querySelector('a[href*="/mod/assign/view.php"], a[href*="/mod/quiz/view.php"], .card-footer a[href*="/mod/"]');
      final rawHref = linkEl?.attributes['href'] ?? '';
      if (rawHref.isEmpty) continue;
      final absUrl = Uri.parse(baseUrl).resolve(rawHref).toString();
      if (seenUrls.contains(absUrl)) continue;
      if (EldiruSafetyGuards.isGroupSelectionActivity(absUrl)) continue;

      final titleEl = ev.querySelector('h3.name, .card-header h3, .name') ?? linkEl;
      final title = _cleanText(titleEl?.text ?? '');
      if (title.isEmpty) continue;

      final courseEl = ev.querySelector('a[href*="/course/view.php"]');
      final courseName = _cleanText(courseEl?.text ?? '');

      final dateEl = ev.querySelector('.date, .col-11 a[href*="calendar/view.php"], .row .col-11');
      final dueDateText = _cleanText(dateEl?.text ?? '');
      final lowerDue = dueDateText.toLowerCase();
      final isUrgentH3 = lowerDue.contains('today') ||
          lowerDue.contains('tomorrow') ||
          lowerDue.contains('hari ini') ||
          lowerDue.contains('besok') ||
          lowerDue.contains('hours') ||
          lowerDue.contains('jam');

      seenUrls.add(absUrl);
      idx += 1;
      out.add(
        EldiruAssignment(
          id: 'assign_$idx',
          title: title,
          courseName: courseName,
          url: absUrl,
          dueDateText: dueDateText,
          isUrgentH3: isUrgentH3,
          statusText: absUrl.contains('/mod/quiz/') ? 'Kuis' : 'Tugas',
        ),
      );
    }

    // Fallback scan if Moodle theme uses simple anchor cards
    if (out.isEmpty) {
      for (final a in doc.querySelectorAll('a[href*="/mod/assign/view.php"]')) {
        final rawHref = a.attributes['href'] ?? '';
        if (rawHref.isEmpty) continue;
        final absUrl = Uri.parse(baseUrl).resolve(rawHref).toString();
        if (seenUrls.contains(absUrl)) continue;
        final title = _cleanText(a.text);
        if (title.isEmpty) continue;
        seenUrls.add(absUrl);
        idx += 1;
        out.add(
          EldiruAssignment(
            id: 'assign_$idx',
            title: title,
            courseName: '',
            url: absUrl,
            statusText: 'Tugas',
          ),
        );
      }
    }

    return out;
  }

  /// Fetches full assignment instructions, attachments, and Submission Immutability Guard status.
  Future<EldiruAssignmentDetail> fetchAssignmentDetail(String assignmentUrl, {String courseName = ''}) async {
    EldiruSafetyGuards.assertSafeReadUrl(assignmentUrl, label: 'Detail Tugas');
    final resp = await _authenticatedGet(Uri.parse(assignmentUrl), timeout: const Duration(seconds: 20));
    if (resp.statusCode != 200) {
      throw Exception('Gagal membuka detail tugas (HTTP ${resp.statusCode}).');
    }
    if (_looksLikeLoginPage(resp.body)) {
      throw Exception('Sesi Eldiru habis. Silakan login ulang.');
    }
    return parseAssignmentDetailFromHtml(assignmentUrl, resp.body, courseName: courseName);
  }

  static EldiruAssignmentDetail parseAssignmentDetailFromHtml(
    String assignmentUrl,
    String htmlContent, {
    String courseName = '',
  }) {
    final doc = html_parser.parse(htmlContent);
    final title = _cleanText(
      doc.querySelector('#region-main h2, .page-header-headings h1, h1')?.text ?? 'Detail Tugas Eldiru',
    );
    final detectedCourse = courseName.isNotEmpty
        ? courseName
        : _cleanText(doc.querySelector('.breadcrumb a[href*="/course/view.php"], .page-header-headings h1')?.text ?? '');

    final introEl = doc.querySelector('.activity-description, #intro, .box.generalbox.boxaligncenter');
    final instructions = _cleanText(introEl?.text ?? '');

    final attachments = <EldiruAssignmentAttachment>[];
    final seenAtt = <String>{};
    for (final a in doc.querySelectorAll('#intro a[href*="pluginfile.php"], .fileuploadsubmission a[href*="pluginfile.php"], .activity-description a[href*="pluginfile.php"]')) {
      final href = a.attributes['href'] ?? '';
      if (href.isEmpty) continue;
      final absUrl = Uri.parse(assignmentUrl).resolve(href).toString();
      if (seenAtt.contains(absUrl)) continue;
      seenAtt.add(absUrl);
      final name = _cleanText(a.text);
      attachments.add(EldiruAssignmentAttachment(name: name.isNotEmpty ? name : 'Lampiran Tugas', url: absUrl));
    }

    var submissionStatus = '';
    var gradingStatus = '';
    var dueDate = '';
    var timeRemaining = '';
    final submittedFiles = <String>[];

    for (final row in doc.querySelectorAll('table.generaltable tr, .submissionstatustable tr')) {
      final th = _cleanText(row.querySelector('th')?.text ?? '').toLowerCase();
      final td = _cleanText(row.querySelector('td')?.text ?? '');
      if (th.isEmpty || td.isEmpty) continue;
      if (th.contains('submission status') || th.contains('status pengumpulan')) {
        submissionStatus = td;
      } else if (th.contains('grading status') || th.contains('status penilaian')) {
        gradingStatus = td;
      } else if (th.contains('due date') || th.contains('batas waktu') || th.contains('jatuh tempo')) {
        dueDate = td;
      } else if (th.contains('time remaining') || th.contains('waktu tersisa')) {
        timeRemaining = td;
      } else if (th.contains('file submissions') || th.contains('pengumpulan berkas')) {
        for (final a in row.querySelectorAll('td a[href*="pluginfile.php"]')) {
          final fn = _cleanText(a.text);
          if (fn.isNotEmpty) submittedFiles.add(fn);
        }
      }
    }

    final isImmutable = EldiruSafetyGuards.isSubmittedStatus(submissionStatus) || submittedFiles.isNotEmpty;

    return EldiruAssignmentDetail(
      title: title,
      url: assignmentUrl,
      courseName: detectedCourse,
      instructions: instructions,
      submissionStatus: submissionStatus.isNotEmpty ? submissionStatus : 'Belum ada data status',
      gradingStatus: gradingStatus,
      dueDate: dueDate,
      timeRemaining: timeRemaining,
      submittedFiles: submittedFiles,
      attachments: attachments,
      isImmutableSubmitted: isImmutable,
    );
  }

  Future<CourseContextFile> downloadMaterialAsContext(EldiruMaterialItem item) async {
    EldiruSafetyGuards.assertSafeReadUrl(item.url, label: item.title);
    if (EldiruSafetyGuards.isForbiddenForMaterialFetch('${item.url} ${item.title}')) {
      throw const GroupSelectionGuardError('Aktivitas ini dilindungi Safety Guard dan tidak dapat diunduh.');
    }

    if (item.kind == 'page') {
      final resp = await _authenticatedGet(Uri.parse(item.url), timeout: const Duration(seconds: 20));
      final doc = html_parser.parse(resp.body);
      final main = doc.querySelector('#region-main .generalbox, #region-main');
      final text = _cleanText(main?.text ?? '');
      if (text.isEmpty) throw Exception('Halaman "${item.title}" tidak berisi teks.');
      return CourseContextFile(
        id: 'eldiru_${DateTime.now().millisecondsSinceEpoch}',
        name: '${item.title}.txt',
        mimeType: 'text/plain',
        size: utf8.encode(text).length,
        textContent: text,
      );
    }

    var resp = await _authenticatedGet(Uri.parse(item.url), timeout: const Duration(seconds: 35));
    var contentType = (resp.headers['content-type'] ?? '').toLowerCase();
    var finalUrl = resp.request?.url.toString() ?? item.url;

    if (contentType.contains('text/html')) {
      final doc = html_parser.parse(resp.body);
      final link = doc.querySelector('.resourceworkaround a[href*="pluginfile.php"]') ??
          doc.querySelector('#region-main a[href*="pluginfile.php"]') ??
          doc.querySelector('a[href*="pluginfile.php"]');
      final href = link?.attributes['href'];
      if (href == null || href.isEmpty) {
        throw Exception('Tautan unduhan pluginfile.php tidak ditemukan pada "${item.title}".');
      }
      final resolved = Uri.parse(finalUrl).resolve(href);
      resp = await _authenticatedGet(resolved, timeout: const Duration(seconds: 40));
      contentType = (resp.headers['content-type'] ?? '').toLowerCase();
      finalUrl = resolved.toString();
    }

    final bytes = resp.bodyBytes;
    if (bytes.length > 20 * 1024 * 1024) {
      throw Exception('Ukuran file "${item.title}" melebihi batas 20 MB.');
    }

    final filename = _extractFilename(resp.headers['content-disposition'], finalUrl, item.title, contentType);
    final ext = filename.contains('.') ? filename.split('.').last.toLowerCase() : '';
    var extractedText = '';
    if (ext == 'pptx' || ext == 'docx') {
      extractedText = extractOfficeTextFromZipBytes(bytes, ext);
    } else if (contentType.startsWith('text/')) {
      extractedText = utf8.decode(bytes, allowMalformed: true);
    }

    return CourseContextFile(
      id: 'eldiru_${DateTime.now().millisecondsSinceEpoch}_${item.id}',
      name: filename,
      mimeType: contentType.split(';').first.trim().isNotEmpty
          ? contentType.split(';').first.trim()
          : 'application/octet-stream',
      size: bytes.length,
      textContent: extractedText,
      base64Data: base64Encode(bytes),
    );
  }

  static String extractOfficeTextFromZipBytes(Uint8List bytes, String ext) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final buffer = StringBuffer();

      if (ext == 'pptx') {
        final slideFiles = archive.files
            .where((f) => f.isFile && RegExp(r'^ppt/slides/slide\d+\.xml$', caseSensitive: false).hasMatch(f.name))
            .toList()
          ..sort((a, b) => _extractNumber(a.name).compareTo(_extractNumber(b.name)));

        for (final f in slideFiles) {
          final xml = utf8.decode(f.content as List<int>, allowMalformed: true);
          final text = _stripXmlTags(xml);
          if (text.isNotEmpty) {
            buffer.writeln('[Slide ${_extractNumber(f.name)}]');
            buffer.writeln(text);
            buffer.writeln();
          }
        }
      } else if (ext == 'docx') {
        final docFile = archive.files.where((f) => f.isFile && f.name.toLowerCase() == 'word/document.xml');
        for (final f in docFile) {
          final xml = utf8.decode(f.content as List<int>, allowMalformed: true);
          buffer.writeln(_stripXmlTags(xml));
        }
      }
      return buffer.toString().trim();
    } catch (_) {
      return '';
    }
  }

  static int _extractNumber(String name) {
    final m = RegExp(r'(\d+)').firstMatch(name);
    return m != null ? int.tryParse(m.group(1)!) ?? 0 : 0;
  }

  static String _stripXmlTags(String xml) {
    return xml
        .replaceAll(RegExp(r'</(?:a:p|w:p|p)>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }

  static String _extractFilename(String? cdHeader, String finalUrl, String fallbackTitle, String contentType) {
    if (cdHeader != null && cdHeader.isNotEmpty) {
      final star = RegExp(r"filename\*\s*=\s*(?:UTF-8''|utf-8'')([^;]+)", caseSensitive: false).firstMatch(cdHeader);
      if (star != null) return Uri.decodeComponent(star.group(1)!.trim().replaceAll('"', ''));
      final quoted = RegExp(r'filename\s*=\s*"([^"]+)"', caseSensitive: false).firstMatch(cdHeader);
      if (quoted != null) return quoted.group(1)!.trim();
    }
    final seg = Uri.tryParse(finalUrl)?.pathSegments.last ?? '';
    if (seg.isNotEmpty && seg != 'view.php' && seg != 'pluginfile.php') {
      return Uri.decodeComponent(seg);
    }
    var ext = '';
    if (contentType.contains('pdf')) ext = '.pdf';
    if (contentType.contains('presentation')) ext = '.pptx';
    if (contentType.contains('wordprocessingml')) ext = '.docx';
    return '$fallbackTitle$ext';
  }

  static String _inferBadge(String kind, String title, String url, String iconSrc) {
    if (kind == 'folder') return 'FLDR';
    if (kind == 'page') return 'PAGE';
    if (kind == 'assignment') return 'TUGAS';
    if (kind == 'quiz') return 'KUIS';
    final p = '$title $url $iconSrc'.toLowerCase();
    if (p.contains('pptx') || p.contains('powerpoint')) return 'PPTX';
    if (p.contains('pdf')) return 'PDF';
    if (p.contains('docx') || p.contains('word')) return 'DOCX';
    return 'FILE';
  }

  static String _cleanText(String raw) => raw.replaceAll(RegExp(r'\s+'), ' ').trim();

  static bool _looksLikeLoginPage(String body) {
    final lower = body.toLowerCase();
    return (lower.contains('login/index.php') || lower.contains('kori.unsoed.ac.id/login')) &&
        !body.contains('Log out') &&
        !body.contains('Keluar');
  }
}
