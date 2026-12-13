import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/security/eldiru_safety_guards.dart';
import '../core/theme/app_colors.dart';
import '../models/eldiru_models.dart';
import '../services/ai_orchestrator_service.dart';
import '../services/eldiru_portal_service.dart';
import '../services/eldiru_skill_bridge.dart';
import '../widgets/eldiru_dashboard_view.dart';
import '../widgets/eldiru_split_nav_bar.dart';
import '../widgets/emil_design_primitives.dart';
import '../widgets/gemini_chat_view.dart';
import '../widgets/live_ai_status_card.dart';
import 'login_screen.dart';

class HomeShell extends StatefulWidget {
  final bool enableWebViews;
  final bool startAuthenticated;

  const HomeShell({
    super.key,
    this.enableWebViews = true,
    this.startAuthenticated = false,
  });

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  static const String _androidChromeUa =
      'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36';
  static const String _iosSafariAppName = 'Version/18.0 Mobile/15E148 Safari/604.1';
  static const String _headlessNoKeyboardUserScript = r'''
(function() {
  try {
    window.__ELDIRU_DISABLE_KEYBOARD__ = true;
    var origFocus = HTMLElement.prototype.focus;
    HTMLElement.prototype.focus = function() {
      try {
        var tag = (this.tagName || '').toUpperCase();
        var editable = tag === 'INPUT' || tag === 'TEXTAREA' || this.isContentEditable || (this.getAttribute && this.getAttribute('contenteditable') === 'true');
        if (editable) return;
      } catch (_) {}
      if (origFocus) return origFocus.apply(this, arguments);
    };
    var applyInputModeNone = function(root) {
      try {
        var els = (root || document).querySelectorAll('textarea, input:not([type="file"]), [contenteditable="true"]');
        for (var i = 0; i < els.length; i++) {
          if (els[i].getAttribute('inputmode') !== 'none') {
            els[i].setAttribute('inputmode', 'none');
          }
        }
      } catch (_) {}
    };
    if (typeof MutationObserver !== 'undefined') {
      new MutationObserver(function() { applyInputModeNone(document); }).observe(
        document.documentElement || document,
        { childList: true, subtree: true }
      );
    }
    if (document.readyState !== 'loading') applyInputModeNone(document);
    else document.addEventListener('DOMContentLoaded', function() { applyInputModeNone(document); });
  } catch (_) {}
})();
''';
  static const String _aiKeepAliveUserScript = r'''
(function() {
  if (!/gemini\.google\.com|antigravity\.google\.com/i.test(location.hostname || '')) return;
  try {
    Object.defineProperty(document, 'hidden', { get: function() { return false; }, configurable: true });
    Object.defineProperty(document, 'webkitHidden', { get: function() { return false; }, configurable: true });
    Object.defineProperty(document, 'visibilityState', { get: function() { return 'visible'; }, configurable: true });
    Object.defineProperty(document, 'webkitVisibilityState', { get: function() { return 'visible'; }, configurable: true });
    Object.defineProperty(document, 'hasFocus', { value: function() { return true; }, configurable: true });
    if (!window.__eldiruPendingRafQueue) {
      var nativeRaf = typeof window.requestAnimationFrame === 'function' ? window.requestAnimationFrame.bind(window) : null;
      var nativeCancel = typeof window.cancelAnimationFrame === 'function' ? window.cancelAnimationFrame.bind(window) : null;
      var pending = new Map();
      var nextRafId = 1000;
      window.__eldiruFlushFrames = function() {
        var entries = Array.from(pending.entries());
        if (entries.length === 0) return 0;
        var now = typeof performance !== 'undefined' && performance.now ? performance.now() : Date.now();
        var ran = 0;
        for (var i = 0; i < entries.length; i += 1) {
          var id = entries[i][0];
          var entry = entries[i][1];
          if (!pending.has(id)) continue;
          pending.delete(id);
          if (entry.timerId) clearTimeout(entry.timerId);
          if (entry.nativeId && nativeCancel) { try { nativeCancel(entry.nativeId); } catch (_) {} }
          ran += 1;
          try { entry.cb(now); } catch (_) {}
        }
        return ran;
      };
      window.__eldiruPendingRafQueue = pending;
      window.requestAnimationFrame = function(cb) {
        var id = ++nextRafId;
        var entry = { cb: cb, timerId: null, nativeId: null };
        var fire = function() {
          if (!pending.has(id)) return;
          pending.delete(id);
          if (entry.timerId) clearTimeout(entry.timerId);
          if (entry.nativeId && nativeCancel) { try { nativeCancel(entry.nativeId); } catch (_) {} }
          var now = typeof performance !== 'undefined' && performance.now ? performance.now() : Date.now();
          try { cb(now); } catch (_) {}
        };
        pending.set(id, entry);
        if (nativeRaf) { try { entry.nativeId = nativeRaf(fire); } catch (_) {} }
        entry.timerId = setTimeout(fire, 24);
        return id;
      };
      window.cancelAnimationFrame = function(id) {
        var entry = pending.get(id);
        if (!entry) return;
        pending.delete(id);
        if (entry.timerId) clearTimeout(entry.timerId);
        if (entry.nativeId && nativeCancel) { try { nativeCancel(entry.nativeId); } catch (_) {} }
      };
    }
  } catch (_) {}
})();
''';

  InAppWebViewSettings _buildPlatformWebViewSettings({
    bool keepAliveInBackground = false,
    bool useShouldOverrideUrlLoading = false,
  }) {
    final isIos = !kIsWeb && Platform.isIOS;
    final isAndroid = !kIsWeb && Platform.isAndroid;
    return InAppWebViewSettings(
      userAgent: isIos ? '' : _androidChromeUa,
      applicationNameForUserAgent: isIos ? _iosSafariAppName : '',
      useShouldOverrideUrlLoading: useShouldOverrideUrlLoading,
      javaScriptEnabled: true,
      incognito: false,
      cacheEnabled: true,
      databaseEnabled: true,
      domStorageEnabled: true,
      thirdPartyCookiesEnabled: true,
      sharedCookiesEnabled: true,
      clearCache: false,
      clearSessionCache: false,
      allowsInlineMediaPlayback: true,
      offscreenPreRaster: isAndroid && keepAliveInBackground,
      rendererPriorityPolicy: (isAndroid && keepAliveInBackground)
          ? RendererPriorityPolicy(
              rendererRequestedPriority: RendererPriority.RENDERER_PRIORITY_IMPORTANT,
              waivedWhenNotVisible: false,
            )
          : null,
    );
  }
  static const String _agyRemoteUrl = 'https://antigravity.google.com/remote';
  static const String _kLegacyGeminiCookiesKey = 'eldiru_gemini_web_cookies_v1';
  static const String _kGeminiCookieMigratedKey = 'eldiru_gemini_cookie_native_v2';
  static const String _kChatHistoryKey = 'eldiru_gemini_chat_history_v1';

  final EldiruPortalService _portalService = EldiruPortalService();
  final AiOrchestratorService _aiService = AiOrchestratorService();

  int _tabIndex = 0; // 0 = Beranda Native, 1 = 1:1 Native Gemini Chat (background Gemini Web + Auto-Tool), 2 = Web Eldiru, 3 = AI & Konteks
  int _aiWebSurface = 0; // 0 = Gemini Web, 1 = Antigravity Remote
  bool _showRawAiWebOverlay = false;
  bool _geminiWebLoggedIn = false;
  bool _userDismissedGeminiLogin = false;
  String? _programmaticAiUrl;
  bool _authenticated = false;
  bool _checkingAutoLogin = true;
  bool _isEldiruFullscreen = false;
  String _studentName = '';

  // 1:1 Native Gemini Chat + Persistent History + Invisible Auto-Tool state
  final TextEditingController _chatPromptCtrl = TextEditingController();
  List<SavedChatSession> _chatHistory = [];
  String _activeChatId = '';
  List<AcademicChatMessage> _chatMessages = [];
  bool _chatRunning = false;
  bool _chatAbortRequested = false;
  String _chatLiveStatus = '';
  List<String> _liveToolSteps = [];

  // On-device Eldiru Skill Bridge state (for raw web overlay mode)
  bool _eldiruSkillAutoWatch = false;
  String? _activeSkillToolBanner;

  // Background headless Gemini WebView (lives in native keyWindow outside Flutter's PlatformView compositor
  // so it NEVER causes iOS Impeller flicker or blank WebView bugs, while staying awake across ALL tabs!)
  HeadlessInAppWebView? _geminiHeadlessWeb;
  InAppWebViewController? _eldiruWebCtrl;
  InAppWebViewController? _geminiHeadlessCtrl;
  InAppWebViewController? _aiOverlayCtrl;
  bool _eldiruWebActivated = false;
  double _eldiruLoadProgress = 0;
  String? _eldiruWebError;

  InAppWebViewController? get _activeAiWebCtrl {
    if (_showRawAiWebOverlay && _aiOverlayCtrl != null) {
      return _aiOverlayCtrl;
    }
    return _geminiHeadlessCtrl ?? _aiOverlayCtrl;
  }
  String get _activeAiWebLabel => _aiWebSurface == 1 ? 'Antigravity Remote' : 'Gemini Web';
  String _currentEldiruUrl = 'https://eldiru.unsoed.ac.id/my/';
  String _lastSafeEldiruUrl = 'https://eldiru.unsoed.ac.id/my/';
  bool _silentReloginInProgress = false;
  DateTime? _lastSilentReloginAt;
  bool _isQuizPage = false;
  String _detectedQuizTitle = '';
  int _detectedQuizQuestions = 0;

  // Academic engine state (/eldiru-academic-engine)
  List<EldiruCourse> _courses = const [];
  List<EldiruAssignment> _upcomingAssignments = const [];
  EldiruCourseDetails? _selectedCourseDetails;
  EldiruAssignmentDetail? _selectedAssignmentDetail;
  bool _loadingCourses = false;
  bool _loadingCourseDetail = false;
  bool _loadingAssignmentDetail = false;
  String? _academicNotice;

  // AI & Context state
  AiConfig _aiConfig = const AiConfig();
  final List<CourseContextFile> _contextFiles = [];
  String _lastAnswersJson = '';

  AiLiveState _aiLive = const AiLiveState();
  Timer? _elapsedTicker;
  Completer<String>? _pendingGeminiWebCompleter;
  String _activeGeminiSolveId = '';
  bool _geminiSolveAborted = false;

  // Form controllers
  final _geminiApiKeyCtrl = TextEditingController();
  final _geminiApiModelCtrl = TextEditingController();
  final _extraNotesCtrl = TextEditingController();

  String _parserUtilsJs = '';
  String _geminiMobileBridgeJs = '';

  @override
  void initState() {
    super.initState();
    _authenticated = widget.startAuthenticated;
    _checkingAutoLogin = !widget.startAuthenticated;
    _portalService.onSessionRefreshed = (res) {
      unawaited(_injectEldiruCookiesToWebView(res.eldiruCookies));
    };
    _bootstrap();
  }

  @override
  void dispose() {
    _elapsedTicker?.cancel();
    _chatPromptCtrl.dispose();
    _geminiApiKeyCtrl.dispose();
    _geminiApiModelCtrl.dispose();
    _extraNotesCtrl.dispose();
    unawaited(_disposeHeadlessGeminiWeb());
    super.dispose();
  }

  Future<void> _disposeHeadlessGeminiWeb() async {
    final h = _geminiHeadlessWeb;
    _geminiHeadlessWeb = null;
    _geminiHeadlessCtrl = null;
    if (h != null) {
      try {
        await h.dispose();
      } catch (_) {}
    }
  }

  Future<void> _ensureHeadlessGeminiWeb() async {
    if (!widget.enableWebViews || kIsWeb || _aiConfig.provider == AiProviderType.geminiApi) return;
    if (_geminiHeadlessWeb != null) return;

    final headless = HeadlessInAppWebView(
      initialSize: const Size(390, 800),
      initialUrlRequest: URLRequest(url: WebUri(_aiConfig.geminiWebUrl)),
      initialSettings: _buildPlatformWebViewSettings(
        keepAliveInBackground: true,
        useShouldOverrideUrlLoading: true,
      ),
      initialUserScripts: UnmodifiableListView<UserScript>([
        UserScript(
          source: _aiKeepAliveUserScript,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: false,
        ),
        UserScript(
          source: _headlessNoKeyboardUserScript,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
          forMainFrameOnly: false,
        ),
      ]),
      shouldOverrideUrlLoading: (ctrl, nav) => _handleAiShouldOverrideUrlLoading(ctrl, nav, isGeminiSurface: true),
      onWebViewCreated: (ctrl) {
        _geminiHeadlessCtrl = ctrl;
        _registerAiJsHandlers(ctrl);
      },
      onWebContentProcessDidTerminate: (ctrl) {
        unawaited(ctrl.reload());
      },
      onLoadStop: (ctrl, _) async {
        await _onAiWebLoadStop(ctrl, isGeminiSurface: true);
      },
    );
    _geminiHeadlessWeb = headless;
    try {
      await headless.run();
    } catch (_) {}
  }

  void _syncHeadlessGeminiSession() {
    if (!widget.enableWebViews || kIsWeb) return;
    if (_geminiHeadlessWeb == null) {
      unawaited(_ensureHeadlessGeminiWeb());
    } else {
      unawaited(_geminiHeadlessCtrl?.loadUrl(urlRequest: URLRequest(url: WebUri(_aiConfig.geminiWebUrl))));
    }
  }

  void _openWebEldiruTab({String? url, bool? fullscreen}) {
    final targetUrl = (url != null && url.isNotEmpty) ? url : _currentEldiruUrl;
    final wasActivated = _eldiruWebActivated;
    setState(() {
      _tabIndex = 2;
      _eldiruWebActivated = true;
      _currentEldiruUrl = targetUrl;
      if (fullscreen != null) _isEldiruFullscreen = fullscreen;
    });
    if (wasActivated && url != null && url.isNotEmpty) {
      unawaited(_eldiruWebCtrl?.loadUrl(urlRequest: URLRequest(url: WebUri(targetUrl))));
    }
  }

  Future<void> _bootstrap() async {
    if (widget.enableWebViews) {
      unawaited(
        Future.wait([
          rootBundle.loadString('assets/js/parser-utils.js').then((s) => _parserUtilsJs = s),
          rootBundle.loadString('assets/js/gemini-web-mobile-bridge.js').then((s) => _geminiMobileBridgeJs = s),
        ]).catchError((_) => <String>[]),
      );
      await _cleanupLegacyCorruptedGeminiCookiesOnce();
    }

    final rawCfg = await _aiService.loadConfig();
    final cfg = rawCfg.provider == AiProviderType.agyCloud
        ? rawCfg.copyWith(provider: AiProviderType.geminiWeb)
        : rawCfg;
    await _loadChatHistory();
    if (!mounted) return;
    setState(() {
      _aiConfig = cfg;
      _geminiApiKeyCtrl.text = cfg.geminiApiKey;
      _geminiApiModelCtrl.text = cfg.geminiApiModel;
    });
    if (_authenticated) {
      unawaited(_ensureHeadlessGeminiWeb());
    }

    if (!_authenticated) {
      final saved = await _portalService.loadSavedCredentials();
      if (saved.remember && saved.username.isNotEmpty && saved.password.isNotEmpty && widget.enableWebViews) {
        final res = await _portalService.loginWithSsoKori(
          username: saved.username,
          password: saved.password,
          remember: true,
        );
        if (mounted && res.ok) {
          await _handleNativeLoginSuccess(res);
          return;
        }
      }
      if (mounted) setState(() => _checkingAutoLogin = false);
    }
  }

  Future<void> _injectEldiruCookiesToWebView(Map<String, String> cookies) async {
    if (!widget.enableWebViews || kIsWeb || cookies.isEmpty) return;
    try {
      final cm = CookieManager.instance();
      final uri = WebUri('https://eldiru.unsoed.ac.id');
      for (final entry in cookies.entries) {
        await cm.setCookie(
          url: uri,
          name: entry.key,
          value: entry.value,
          domain: 'eldiru.unsoed.ac.id',
          path: '/',
          isSecure: true,
        );
      }
    } catch (_) {}
  }

  /// One-time migration: removes any manually re-injected Google cookies written by v1
  /// (re-writing __Host-/__Secure-/SameSite=None cookies via setCookie triggers Google's
  /// "Enable third-party cookies" screen). Android WebView & iOS WKWebView persist Google
  /// cookies natively to disk automatically when incognito=false & thirdPartyCookiesEnabled=true.
  Future<void> _cleanupLegacyCorruptedGeminiCookiesOnce() async {
    if (!widget.enableWebViews || kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final migrated = prefs.getBool(_kGeminiCookieMigratedKey) ?? false;
      final hadLegacy = prefs.containsKey(_kLegacyGeminiCookiesKey);
      if (migrated && !hadLegacy) return;

      if (hadLegacy) {
        await prefs.remove(_kLegacyGeminiCookiesKey);
        final cm = CookieManager.instance();
        for (final origin in const [
          'https://gemini.google.com',
          'https://accounts.google.com',
          'https://www.google.com',
        ]) {
          await cm.deleteCookies(url: WebUri(origin)).catchError((_) => false);
        }
      }
      await prefs.setBool(_kGeminiCookieMigratedKey, true);
    } catch (_) {}
  }

  Future<String> _checkGeminiWebAuthStatus({
    bool autoRedirectIfNotLoggedIn = true,
    InAppWebViewController? ctrlOverride,
  }) async {
    if (!widget.enableWebViews || kIsWeb || _aiConfig.provider == AiProviderType.geminiApi) return 'skipped';
    final ctrl = ctrlOverride ??
        (_showRawAiWebOverlay && _aiWebSurface == 0 ? _aiOverlayCtrl : null) ??
        _geminiHeadlessCtrl;
    if (ctrl == null) return 'skipped';
    try {
      if (_geminiMobileBridgeJs.isEmpty) {
        _geminiMobileBridgeJs = await rootBundle.loadString('assets/js/gemini-web-mobile-bridge.js');
      }
      if (_geminiMobileBridgeJs.isNotEmpty) {
        await ctrl.evaluateJavascript(source: _geminiMobileBridgeJs);
      }
      final raw = await ctrl.evaluateJavascript(
        source: 'JSON.stringify(window.__eldiruGeminiAuthStatus ? window.__eldiruGeminiAuthStatus() : null)',
      );
      if (raw is! String || raw.isEmpty || raw == 'null') return 'unverified';
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final isLoggedIn = data['loggedIn'] == true;
      final reason = (data['reason'] ?? 'unverified').toString();
      if (!mounted) return reason;

      if (isLoggedIn) {
        final wasOverlayLogin = _showRawAiWebOverlay && _aiWebSurface == 0 && !_geminiWebLoggedIn;
        setState(() {
          _geminiWebLoggedIn = true;
          _userDismissedGeminiLogin = false;
          if (wasOverlayLogin) _showRawAiWebOverlay = false;
        });
        if (wasOverlayLogin) {
          _syncHeadlessGeminiSession();
          _showSnack('Akun Google Gemini Web terhubung!');
        }
      } else {
        setState(() {
          _geminiWebLoggedIn = false;
          if (autoRedirectIfNotLoggedIn && !_userDismissedGeminiLogin && _tabIndex == 1) {
            _aiWebSurface = 0;
            _showRawAiWebOverlay = true;
          }
        });
      }
      return reason;
    } catch (_) {
      return 'error';
    }
  }

  Future<void> _resetGeminiWebSession() async {
    if (!widget.enableWebViews || kIsWeb) return;
    try {
      if (mounted) {
        setState(() {
          _geminiWebLoggedIn = false;
          _userDismissedGeminiLogin = false;
        });
      }
      final cm = CookieManager.instance();
      for (final origin in const [
        'https://gemini.google.com',
        'https://antigravity.google.com',
        'https://accounts.google.com',
        'https://www.google.com',
      ]) {
        await cm.deleteCookies(url: WebUri(origin)).catchError((_) => false);
      }
      final targetOverlayUrl = _aiWebSurface == 1 ? _agyRemoteUrl : _aiConfig.geminiWebUrl;
      await _aiOverlayCtrl?.loadUrl(urlRequest: URLRequest(url: WebUri(targetOverlayUrl)));
      await _geminiHeadlessCtrl?.loadUrl(urlRequest: URLRequest(url: WebUri(_aiConfig.geminiWebUrl)));
      _showSnack('Cookie Gemini & Antigravity Remote dibersihkan. Silakan login ulang akun Google.');
    } catch (_) {}
  }

  Future<void> _handleNativeLoginSuccess(EldiruLoginResult res) async {
    await _injectEldiruCookiesToWebView(res.eldiruCookies);
    if (!mounted) return;
    setState(() {
      _authenticated = true;
      _checkingAutoLogin = false;
      _studentName = res.displayName;
    });
    unawaited(_ensureHeadlessGeminiWeb());
    _loadAcademicOverview();
  }

  Future<void> _handleLogout() async {
    await _portalService.logout(clearSaved: false);
    if (widget.enableWebViews && !kIsWeb) {
      await CookieManager.instance().deleteCookies(url: WebUri('https://eldiru.unsoed.ac.id')).catchError((_) => false);
    }
    if (!mounted) return;
    setState(() {
      _authenticated = false;
      _studentName = '';
      _courses = const [];
      _upcomingAssignments = const [];
      _selectedCourseDetails = null;
      _selectedAssignmentDetail = null;
      _activeSkillToolBanner = null;
    });
  }

  Future<void> _persistConfig(AiConfig next) async {
    setState(() => _aiConfig = next);
    await _aiService.saveConfig(next);
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppColors.errInk : AppColors.ink,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  // ==================== ELDIRU WEBVIEW & QWEAZ MOD ====================

  Future<void> _syncCookiesFromEldiruWebView(WebUri? url) async {
    if (url == null || !url.toString().contains('eldiru.unsoed.ac.id')) return;
    try {
      final cookies = await CookieManager.instance().getCookies(url: url);
      if (cookies.isEmpty) return;
      final header = cookies.map((c) => '${c.name}=${c.value}').join('; ');
      _portalService.setCookieHeader(header);
    } catch (_) {}
  }

  /// Automatically refreshes expired MoodleSession cookies using locally saved
  /// SSO credentials whenever the Eldiru WebView redirects back to Kori/Login.
  Future<void> _handleWebViewSessionExpired(InAppWebViewController ctrl) async {
    if (_silentReloginInProgress) return;
    final now = DateTime.now();
    if (_lastSilentReloginAt != null && now.difference(_lastSilentReloginAt!) < const Duration(seconds: 12)) {
      return;
    }

    _silentReloginInProgress = true;
    _lastSilentReloginAt = now;
    _showSnack('Cookie Eldiru habis — auto-login SSO di latar belakang...');

    try {
      final res = await _portalService.reloginFromSavedCredentials();
      if (!mounted) return;
      if (res.ok) {
        await _injectEldiruCookiesToWebView(res.eldiruCookies);
        if (!mounted) return;
        setState(() {
          if (res.displayName.isNotEmpty) _studentName = res.displayName;
        });
        final target = _lastSafeEldiruUrl.isNotEmpty ? _lastSafeEldiruUrl : 'https://eldiru.unsoed.ac.id/my/';
        await ctrl.loadUrl(urlRequest: URLRequest(url: WebUri(target)));
        _showSnack('Sesi Eldiru berhasil diperbarui otomatis.');
      } else {
        setState(() {
          _authenticated = false;
          _isEldiruFullscreen = false;
        });
        _showSnack(res.error ?? 'Sesi Eldiru habis. Silakan login kembali.', isError: true);
      }
    } finally {
      _silentReloginInProgress = false;
    }
  }

  Future<void> _detectQuizInEldiruWebView() async {
    if (_eldiruWebCtrl == null || _parserUtilsJs.isEmpty) return;
    try {
      await _eldiruWebCtrl!.evaluateJavascript(source: _parserUtilsJs);
      final raw = await _eldiruWebCtrl!.evaluateJavascript(
        source: 'JSON.stringify(window.EldiruUtils ? window.EldiruUtils.discoverQuizPages(document, location.href) : null)',
      );
      if (raw is String && raw.isNotEmpty && raw != 'null') {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        if (!mounted) return;
        setState(() {
          _isQuizPage = data['isQuizPage'] == true;
          _detectedQuizTitle = (data['quizTitle'] ?? '').toString();
          _detectedQuizQuestions =
              (data['totalNavQuestions'] as int?) ?? (data['currentPageQuestionCount'] as int?) ?? 0;
        });
      }
    } catch (_) {}
  }

  Future<({String markdown, String quizTitle, int totalQuestions, int totalPages, bool isSequential})>
      _captureQuizFromWebView({required bool allPages}) async {
    if (_eldiruWebCtrl == null) {
      throw Exception('Portal Eldiru WebView belum siap.');
    }
    await _eldiruWebCtrl!.evaluateJavascript(source: _parserUtilsJs);
    final asyncRes = await _eldiruWebCtrl!.callAsyncJavaScript(
      arguments: {'allPages': allPages},
      functionBody: r'''
        if (!window.EldiruUtils) return { error: 'Parser Eldiru belum dimuat.' };
        const disc = window.EldiruUtils.discoverQuizPages(document, location.href);
        const notify = (txt) => {
          try {
            window.flutter_inappwebview?.callHandler('onQuizProgress', { statusText: txt });
          } catch (_) {}
        };
        const pages = Array.isArray(disc.pages) ? disc.pages.slice().sort((a, b) => a.pageIndex - b.pageIndex) : [];
        const byQno = new Map();
        const addQuestions = (qs) => {
          for (const q of qs || []) {
            const key = String(q.qno || '').trim() || `idx_${byQno.size + 1}`;
            if (!byQno.has(key)) byQno.set(key, q);
          }
        };

        let scannedPages = 0;
        if (!allPages || pages.length <= 1) {
          const curIdx = pages.find((p) => p.isCurrent)?.pageIndex ?? 0;
          addQuestions(window.EldiruUtils.extractQuestionsFromDocument(document, location.href, curIdx));
          scannedPages = 1;
        } else {
          for (let i = 0; i < pages.length; i += 1) {
            const p = pages[i];
            notify(`Memindai soal halaman ${i + 1}/${pages.length}...`);
            if (p.isCurrent || !p.url) {
              addQuestions(window.EldiruUtils.extractQuestionsFromDocument(document, location.href, p.pageIndex));
              scannedPages += 1;
            } else {
              try {
                const resp = await fetch(p.url, { credentials: 'include' });
                if (resp.ok) {
                  const html = await resp.text();
                  const parsedDoc = new DOMParser().parseFromString(html, 'text/html');
                  addQuestions(window.EldiruUtils.extractQuestionsFromDocument(parsedDoc, p.url, p.pageIndex));
                  scannedPages += 1;
                }
              } catch (_) {}
              await new Promise((r) => setTimeout(r, 70));
            }
          }
        }

        const allQuestions = Array.from(byQno.values()).sort((a, b) => {
          const na = Number(a.qno);
          const nb = Number(b.qno);
          if (Number.isFinite(na) && Number.isFinite(nb)) return na - nb;
          return String(a.qno || '').localeCompare(String(b.qno || ''));
        });

        const markdown = window.EldiruUtils.formatAsMarkdown({
          meta: {
            quizTitle: disc.quizTitle || 'Quiz Eldiru',
            courseName: disc.courseName || '',
            mode: disc.mode || 'attempt'
          },
          questions: allQuestions,
          scannedAt: new Date().toLocaleString('id-ID')
        }, { includeInputPrompt: true });

        return {
          markdown,
          quizTitle: disc.quizTitle || 'Quiz Eldiru',
          totalQuestions: allQuestions.length,
          totalPages: scannedPages,
          isSequential: Boolean(disc.isSequential)
        };
      ''',
    );
    if (asyncRes?.error != null && asyncRes!.error!.isNotEmpty) {
      throw Exception('Gagal memindai kuis: ${asyncRes.error}');
    }
    final map = asyncRes?.value is Map ? Map<String, dynamic>.from(asyncRes!.value as Map) : <String, dynamic>{};
    if (map['error'] != null) {
      throw Exception(map['error'].toString());
    }
    final md = (map['markdown'] ?? '').toString().trim();
    if (md.isEmpty) {
      throw Exception('Tidak ditemukan soal pada halaman Eldiru saat ini.');
    }
    return (
      markdown: md,
      quizTitle: (map['quizTitle'] ?? 'Quiz Eldiru').toString(),
      totalQuestions: (map['totalQuestions'] as num?)?.toInt() ?? 0,
      totalPages: (map['totalPages'] as num?)?.toInt() ?? 1,
      isSequential: map['isSequential'] == true,
    );
  }

  Future<({int filledCount, int filledPages, int totalPages})> _autoFillAnswersInEldiruWebView(
    Map<String, dynamic> answers, {
    required bool allPages,
  }) async {
    if (_eldiruWebCtrl == null) return (filledCount: 0, filledPages: 0, totalPages: 0);
    // Enforce Quiz No-Submit Guard: NEVER finish/submit attempt!
    EldiruSafetyGuards.assertNotQuizFinish(_currentEldiruUrl);
    await _eldiruWebCtrl!.evaluateJavascript(source: _parserUtilsJs);

    final asyncRes = await _eldiruWebCtrl!.callAsyncJavaScript(
      arguments: {'answers': answers, 'allPages': allPages},
      functionBody: r'''
        if (!window.EldiruUtils) return { filledCount: 0, filledPages: 0, totalPages: 0, reloadNeeded: false };
        const disc = window.EldiruUtils.discoverQuizPages(document, location.href);
        const notify = (txt) => {
          try {
            window.flutter_inappwebview?.callHandler('onQuizProgress', { statusText: txt });
          } catch (_) {}
        };

        // Serialize Moodle #responseform safely into FormData — NEVER sends finishattempt!
        const savePageFormSafely = async (pageDoc, pageUrl, pageIdx) => {
          const form =
            pageDoc.querySelector('#responseform') ||
            pageDoc.querySelector('form[action*="processattempt.php"]');
          if (!form) return false;
          const rawAction = form.getAttribute('action') || '';
          const actionUrl = rawAction ? new URL(rawAction, pageUrl || location.href).href : '';
          if (!actionUrl || /finishattempt/i.test(actionUrl)) return false;

          const fd = new FormData();
          let thisPageVal = String(Number.isInteger(pageIdx) && pageIdx >= 0 ? pageIdx : 0);
          const elements = Array.from(form.querySelectorAll('input, select, textarea'));
          for (const el of elements) {
            if (el.disabled) continue;
            const name = el.getAttribute('name') || el.name || '';
            if (!name) continue;
            const lowerName = name.toLowerCase();
            // ABSOLUTE QUIZ NO-SUBMIT GUARD: never include finish/submit triggers!
            if (lowerName === 'finishattempt' || lowerName === 'next' || lowerName === 'previous') continue;
            const tag = el.tagName.toLowerCase();
            if (tag === 'input') {
              const type = String(el.getAttribute('type') || el.type || 'text').toLowerCase();
              if (type === 'submit' || type === 'button' || type === 'image' || type === 'reset' || type === 'file') {
                continue;
              }
              if (type === 'radio' || type === 'checkbox') {
                if (!el.checked) continue;
                fd.append(name, el.value ?? 'on');
                continue;
              }
              if (lowerName === 'thispage') {
                thisPageVal = String(el.value ?? thisPageVal);
                fd.append(name, thisPageVal);
                continue;
              }
              if (lowerName === 'nextpage' || lowerName === 'timeup') {
                continue; // Force safe values below
              }
              fd.append(name, el.value ?? '');
            } else if (tag === 'select') {
              const opts = Array.from(el.options || el.querySelectorAll('option'));
              for (const o of opts) {
                if (o.selected) fd.append(name, o.value ?? '');
              }
            } else if (tag === 'textarea') {
              fd.append(name, el.value ?? '');
            }
          }
          // Force safe in-attempt navigation target (never -1 / finish!)
          fd.set('nextpage', thisPageVal);
          fd.set('timeup', '0');

          const resp = await fetch(actionUrl, {
            method: 'POST',
            credentials: 'include',
            body: fd
          });
          return resp.ok || resp.redirected;
        };

        const pages = Array.isArray(disc.pages) ? disc.pages.slice().sort((a, b) => a.pageIndex - b.pageIndex) : [];
        if (!allPages || pages.length <= 1) {
          const res = window.EldiruUtils.fillQuestionsOnDocument(document, answers);
          return {
            filledCount: (res.filled || []).length,
            filledPages: (res.filled || []).length > 0 ? 1 : 0,
            totalPages: 1,
            reloadNeeded: false
          };
        }

        const filledSet = new Set();
        let filledPages = 0;
        let savedAnyRemote = false;

        for (let i = 0; i < pages.length; i += 1) {
          const p = pages[i];
          notify(`Mengisi & menyimpan halaman ${i + 1}/${pages.length}...`);
          if (p.isCurrent || !p.url) {
            const res = window.EldiruUtils.fillQuestionsOnDocument(document, answers);
            const curFilled = res.filled || [];
            for (const qno of curFilled) filledSet.add(String(qno));
            if (curFilled.length > 0) {
              filledPages += 1;
              try {
                const ok = await savePageFormSafely(document, location.href, p.pageIndex);
                if (ok) savedAnyRemote = true;
              } catch (_) {}
            }
          } else {
            try {
              const resp = await fetch(p.url, { credentials: 'include' });
              if (!resp.ok) continue;
              const html = await resp.text();
              const pageDoc = new DOMParser().parseFromString(html, 'text/html');
              const res = window.EldiruUtils.fillQuestionsOnDocument(pageDoc, answers);
              const pageFilled = res.filled || [];
              if (pageFilled.length > 0) {
                const saved = await savePageFormSafely(pageDoc, p.url, p.pageIndex);
                if (saved) {
                  savedAnyRemote = true;
                  filledPages += 1;
                  for (const qno of pageFilled) filledSet.add(String(qno));
                }
              }
            } catch (_) {}
            await new Promise((r) => setTimeout(r, 85));
          }
        }

        return {
          filledCount: filledSet.size,
          filledPages,
          totalPages: pages.length,
          reloadNeeded: savedAnyRemote
        };
      ''',
    );

    final map = asyncRes?.value is Map ? Map<String, dynamic>.from(asyncRes!.value as Map) : <String, dynamic>{};
    final filledCount = (map['filledCount'] as num?)?.toInt() ?? 0;
    final filledPages = (map['filledPages'] as num?)?.toInt() ?? 0;
    final totalPages = (map['totalPages'] as num?)?.toInt() ?? 1;
    final reloadNeeded = map['reloadNeeded'] == true;

    if (reloadNeeded && filledCount > 0) {
      await _eldiruWebCtrl?.reload();
    }
    return (filledCount: filledCount, filledPages: filledPages, totalPages: totalPages);
  }

  Future<void> _recordQuizRunInGeminiHistory({
    required String quizTitle,
    required int totalQuestions,
    required int totalPages,
    required Map<String, dynamic> answers,
    required String rawReply,
    required String cleanJson,
    required int filledCount,
    required int filledPages,
    required bool autoFilled,
  }) async {
    final safeTitle = quizTitle.trim().isNotEmpty ? quizTitle.trim() : 'Quiz Eldiru';
    final ctxSummary = _contextFiles.isEmpty
        ? ''
        : ' • Lampiran: ${_contextFiles.map((f) => f.name).join(', ')}';
    final userMsg = AcademicChatMessage(
      isUser: true,
      text: '⚡ Mode Simple — $safeTitle ($totalQuestions soal, $totalPages halaman$ctxSummary)',
    );

    final buf = StringBuffer();
    buf.writeln('### Hasil Mode Simple: $safeTitle');
    buf.writeln();
    buf.writeln('- **Total soal dipindai:** $totalQuestions soal ($totalPages halaman)');
    buf.writeln('- **Jawaban AI ditemukan:** ${answers.length} nomor');
    if (autoFilled) {
      buf.writeln('- **Otomatis diisi ke Eldiru:** $filledCount nomor ($filledPages halaman) — *berhenti aman sebelum Finish attempt*');
    }
    buf.writeln();
    if (answers.isNotEmpty) {
      buf.writeln('**Ringkasan Jawaban:**');
      final sortedKeys = answers.keys.toList()
        ..sort((a, b) {
          final na = int.tryParse(a);
          final nb = int.tryParse(b);
          if (na != null && nb != null) return na.compareTo(nb);
          return a.compareTo(b);
        });
      for (final k in sortedKeys) {
        final v = answers[k];
        final formattedVal = v is List
            ? v.map((e) => '`$e`').join(', ')
            : v is Map
                ? jsonEncode(v)
                : '**$v**';
        buf.writeln('$k. $formattedVal');
      }
      buf.writeln();
      buf.writeln('```json');
      buf.writeln(cleanJson);
      buf.writeln('```');
    } else {
      buf.writeln(rawReply);
    }

    final steps = <String>[
      'Pindai $totalQuestions Soal ($totalPages Halaman)',
      if (autoFilled && filledCount > 0) 'Auto-Isi $filledCount Jawaban ke Eldiru',
    ];

    final assistantMsg = AcademicChatMessage(
      isUser: false,
      text: buf.toString().trim(),
      badge: 'Mode Simple • ${_aiConfig.provider.label}',
      toolSteps: steps,
    );

    final sessionId = 'quiz_${DateTime.now().millisecondsSinceEpoch}';
    final sessionTitle = safeTitle.length > 38 ? '⚡ ${safeTitle.substring(0, 38)}...' : '⚡ $safeTitle';
    final session = SavedChatSession(
      id: sessionId,
      title: sessionTitle,
      messages: [userMsg, assistantMsg],
      updatedAt: DateTime.now(),
    );

    final nextHistory = [session, ..._chatHistory].take(25).toList();
    if (mounted) {
      setState(() {
        _chatHistory = nextHistory;
        _activeChatId = sessionId;
        _chatMessages = [userMsg, assistantMsg];
      });
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kChatHistoryKey, jsonEncode(nextHistory.map((s) => s.toJson()).toList()));
    } catch (_) {}
  }

  // ==================== UNIFIED AI RUNNER (3 PROVIDERS) ====================

  void _startElapsedTicker() {
    _elapsedTicker?.cancel();
    final startedAt = DateTime.now();
    _elapsedTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || !_aiLive.running) {
        _elapsedTicker?.cancel();
        return;
      }
      setState(() {
        _aiLive = _aiLive.copyWith(elapsedSeconds: DateTime.now().difference(startedAt).inSeconds);
      });
    });
  }

  void _pushAiLog(String msg) {
    final sec = _aiLive.elapsedSeconds;
    final mm = (sec ~/ 60).toString().padLeft(2, '0');
    final ss = (sec % 60).toString().padLeft(2, '0');
    final line = '[$mm:$ss] $msg';
    final next = List<String>.from(_aiLive.logs);
    if (next.isEmpty || !next.last.endsWith('] $msg')) {
      next.add(line);
      if (next.length > 6) next.removeAt(0);
    }
    setState(() => _aiLive = _aiLive.copyWith(logs: next));
  }

  Future<void> _runModeSimple({bool autoFill = true}) async {
    if (_aiLive.running) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (!_isQuizPage) {
      _showSnack('Masuk ke halaman pengerjaan kuis (attempt.php) terlebih dahulu untuk memakai Mode Simple.');
      return;
    }
    try {
      final allPages = _aiConfig.multiPageQuizAll;
      final modelLabel = _aiConfig.provider == AiProviderType.agyCloud
          ? _aiConfig.agyModel
          : _aiConfig.provider == AiProviderType.geminiApi
              ? _aiConfig.geminiApiModel
              : 'Gemini Web';

      setState(() {
        _aiLive = AiLiveState(
          running: true,
          statusText: allPages ? 'Memindai semua halaman kuis...' : 'Memindai halaman kuis saat ini...',
          providerLabel: _aiConfig.provider.label,
          model: modelLabel,
          elapsedSeconds: 0,
          logs: const [],
        );
      });
      _startElapsedTicker();
      _pushAiLog(
        allPages
            ? 'Mode Multi-Halaman aktif — memindai seluruh halaman kuis...'
            : 'Mode 1 Halaman — memindai soal di halaman saat ini...',
      );

      final scanned = await _captureQuizFromWebView(allPages: allPages);
      if (scanned.isSequential && allPages) {
        _pushAiLog('Kuis memakai mode Sequential (halaman berikutnya terkunci Moodle).');
      }
      _pushAiLog('Berhasil memindai ${scanned.totalQuestions} soal dari ${scanned.totalPages} halaman.');

      final prompt = AiOrchestratorService.buildStrictQuizPrompt(
        quizMarkdown: scanned.markdown,
        contextFiles: _contextFiles,
        extraNotes: _extraNotesCtrl.text,
      );

      if (mounted) {
        setState(() {
          _aiLive = _aiLive.copyWith(
            statusText: 'Mengirim ${scanned.totalQuestions} soal ke ${_aiConfig.provider.label}...',
          );
        });
      }
      _pushAiLog('Mengirim ke ${_aiConfig.provider.label} (${_contextFiles.length} file konteks).');

      String rawReply;
      if (_aiConfig.provider == AiProviderType.agyCloud) {
        rawReply = await _aiService.solveWithAgyCloudStream(
          prompt: prompt,
          cfg: _aiConfig,
          contextFiles: _contextFiles,
          onEvent: ({pid, conversationId, statusText, logLine}) {
            if (!mounted) return;
            setState(() {
              _aiLive = _aiLive.copyWith(
                pid: pid ?? _aiLive.pid,
                conversationId: (conversationId != null && conversationId.isNotEmpty)
                    ? conversationId
                    : _aiLive.conversationId,
                statusText: (statusText != null && statusText.isNotEmpty) ? statusText : _aiLive.statusText,
              );
            });
            if (logLine != null && logLine.isNotEmpty) _pushAiLog(logLine);
          },
        );
      } else if (_aiConfig.provider == AiProviderType.geminiApi) {
        _pushAiLog('Menghubungi Gemini API (${_aiConfig.geminiApiModel})...');
        rawReply = await _aiService.solveWithGeminiApi(
          prompt: prompt,
          cfg: _aiConfig,
          contextFiles: _contextFiles,
        );
      } else {
        rawReply = await _solveWithGeminiWebView(prompt, startNewChat: true);
      }

      final answers = AiOrchestratorService.parseStrictAnswersJson(rawReply);
      final cleanJson = answers.isNotEmpty ? const JsonEncoder.withIndent('  ').convert({'answers': answers}) : rawReply;
      setState(() => _lastAnswersJson = cleanJson);

      var filledCount = 0;
      var filledPages = 0;
      if (autoFill && answers.isNotEmpty) {
        if (mounted) {
          setState(() {
            _aiLive = _aiLive.copyWith(
              statusText: allPages
                  ? 'Mengisi & menyimpan jawaban ke semua halaman...'
                  : 'Mengisi jawaban ke halaman saat ini...',
            );
          });
        }
        final fillRes = await _autoFillAnswersInEldiruWebView(answers, allPages: allPages);
        filledCount = fillRes.filledCount;
        filledPages = fillRes.filledPages;
      }

      await _recordQuizRunInGeminiHistory(
        quizTitle: scanned.quizTitle,
        totalQuestions: scanned.totalQuestions,
        totalPages: scanned.totalPages,
        answers: answers,
        rawReply: rawReply,
        cleanJson: cleanJson,
        filledCount: filledCount,
        filledPages: filledPages,
        autoFilled: autoFill,
      );

      _elapsedTicker?.cancel();
      if (!mounted) return;
      setState(() {
        _aiLive = _aiLive.copyWith(running: false, clearError: true);
      });
      _showSnack(
        autoFill && filledCount > 0
            ? 'Selesai! $filledCount jawaban ($filledPages halaman) diisi & tersimpan di riwayat Gemini Chat.'
            : 'Selesai! ${answers.length} jawaban tersimpan di riwayat Gemini Chat.',
      );
    } catch (e) {
      _elapsedTicker?.cancel();
      if (!mounted) return;
      setState(() {
        _aiLive = _aiLive.copyWith(running: false, error: e.toString().replaceFirst('Exception: ', ''));
      });
    }
  }

  Future<String> _solveWithGeminiWebView(
    String prompt, {
    List<CourseContextFile>? extraAttachments,
    bool startNewChat = false,
  }) async {
    if (_geminiHeadlessWeb == null && widget.enableWebViews && !kIsWeb) {
      await _ensureHeadlessGeminiWeb();
    }
    final ctrl = _activeAiWebCtrl;
    if (ctrl == null) {
      throw Exception('Sesi $_activeAiWebLabel belum siap. Ketuk menu ⋮ → Login Web Gemini untuk masuk akun Google.');
    }
    if (_geminiMobileBridgeJs.isEmpty) {
      _geminiMobileBridgeJs = await rootBundle.loadString('assets/js/gemini-web-mobile-bridge.js');
    }
    await ctrl.evaluateJavascript(source: _geminiMobileBridgeJs);

    final solveId = 'gm_${DateTime.now().millisecondsSinceEpoch}';
    _activeGeminiSolveId = solveId;
    _geminiSolveAborted = false;
    _pendingGeminiWebCompleter = Completer<String>();

    final filesToAttach = extraAttachments ?? _contextFiles;
    final payloadMap = {
      'solveId': solveId,
      'prompt': prompt,
      'attachments': filesToAttach
          .where((f) => f.base64Data.isNotEmpty)
          .map((f) => {'name': f.name, 'mimeType': f.mimeType, 'base64Data': f.base64Data})
          .toList(),
    };

    void updateStatus(String txt) {
      if (!mounted || txt.isEmpty) return;
      setState(() {
        _aiLive = _aiLive.copyWith(statusText: txt);
        if (_chatRunning) _chatLiveStatus = txt;
      });
      _pushAiLog(txt);
    }

    updateStatus('Menyiapkan $_activeAiWebLabel...');

    // Optional: ensure a clean brand-new chat thread (e.g. Mode Simple) so old chat history/PDFs never bleed over
    if (startNewChat && _aiConfig.provider == AiProviderType.geminiWeb) {
      var rawState = await ctrl.evaluateJavascript(
        source: 'JSON.stringify(window.__eldiruGeminiChatState ? window.__eldiruGeminiChatState() : null)',
      );
      Map<String, dynamic> chatState = (rawState is String && rawState.isNotEmpty && rawState != 'null')
          ? Map<String, dynamic>.from(jsonDecode(rawState) as Map)
          : <String, dynamic>{};

      if (chatState['isFreshEmpty'] != true && chatState['needsLogin'] != true) {
        updateStatus('Membuka chat baru di Gemini Web...');
        final clickRaw = await ctrl.evaluateJavascript(
          source: 'JSON.stringify(window.__eldiruGeminiClickNewChat ? window.__eldiruGeminiClickNewChat() : null)',
        );
        final clickedSpa = clickRaw is String && clickRaw.contains('"clicked":true');
        var becameFresh = false;
        if (clickedSpa) {
          final spaDeadline = DateTime.now().add(const Duration(milliseconds: 1400));
          while (DateTime.now().isBefore(spaDeadline)) {
            await Future<void>.delayed(const Duration(milliseconds: 240));
            if (_geminiSolveAborted || _chatAbortRequested) {
              throw Exception('Proses $_activeAiWebLabel dibatalkan.');
            }
            rawState = await ctrl.evaluateJavascript(
              source: 'JSON.stringify(window.__eldiruGeminiChatState ? window.__eldiruGeminiChatState() : null)',
            );
            if (rawState is String && rawState.isNotEmpty && rawState != 'null') {
              chatState = Map<String, dynamic>.from(jsonDecode(rawState) as Map);
              if (chatState['isFreshEmpty'] == true) {
                becameFresh = true;
                break;
              }
            }
          }
        }
        if (!becameFresh) {
          final targetNewUrl = _aiConfig.geminiWebUrl;
          _programmaticAiUrl = targetNewUrl;
          await ctrl.loadUrl(urlRequest: URLRequest(url: WebUri(targetNewUrl)));
          final reloadDeadline = DateTime.now().add(const Duration(seconds: 12));
          while (DateTime.now().isBefore(reloadDeadline)) {
            await Future<void>.delayed(const Duration(milliseconds: 280));
            if (_geminiSolveAborted || _chatAbortRequested) {
              throw Exception('Proses $_activeAiWebLabel dibatalkan.');
            }
            await ctrl.evaluateJavascript(source: _geminiMobileBridgeJs);
            rawState = await ctrl.evaluateJavascript(
              source: 'JSON.stringify(window.__eldiruGeminiChatState ? window.__eldiruGeminiChatState() : null)',
            );
            if (rawState is String && rawState.isNotEmpty && rawState != 'null') {
              chatState = Map<String, dynamic>.from(jsonDecode(rawState) as Map);
              if (chatState['needsLogin'] == true || chatState['isFreshEmpty'] == true) {
                break;
              }
            }
          }
        }
      }
    }

    // Phase 1: Dart-driven editor readiness + atomic injection (never relies on throttled JS setTimeout!)
    var editorReady = false;
    final initDeadline = DateTime.now().add(const Duration(seconds: 16));
    while (DateTime.now().isBefore(initDeadline)) {
      if (_geminiSolveAborted || _chatAbortRequested) {
        throw Exception('Proses $_activeAiWebLabel dibatalkan.');
      }
      final res = await ctrl.callAsyncJavaScript(
        arguments: {'payload': payloadMap},
        functionBody: 'return window.__eldiruGeminiInitSolve ? await window.__eldiruGeminiInitSolve(payload) : null;',
      );
      if (res?.value == null) {
        await ctrl.evaluateJavascript(source: _geminiMobileBridgeJs);
        await Future<void>.delayed(const Duration(milliseconds: 260));
        continue;
      }
      final map = res?.value is Map ? Map<String, dynamic>.from(res!.value as Map) : <String, dynamic>{};
      if (map['needsLogin'] == true) {
        if (mounted) {
          setState(() {
            _isEldiruFullscreen = false;
            _tabIndex = 1;
            _geminiWebLoggedIn = false;
            _userDismissedGeminiLogin = false;
            _aiWebSurface = 0;
            _showRawAiWebOverlay = true;
          });
        }
        throw Exception((map['error'] ?? 'Akun Google di Gemini Web belum login.').toString());
      }
      if (map['editorReady'] == true) {
        editorReady = true;
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 260));
    }

    if (!editorReady) {
      throw Exception('Kotak input Gemini Web tidak ditemukan. Pastikan sudah login Google di tab Gemini.');
    }

    // Phase 2: Dart 280ms IPC heartbeat — wakes WebView every tick, confirms prompt actually left draft box, and reads reply!
    final overallDeadline = DateTime.now().add(const Duration(seconds: 210));
    var lastStatus = '';
    while (DateTime.now().isBefore(overallDeadline)) {
      if (_geminiSolveAborted || _chatAbortRequested) {
        throw Exception('Proses $_activeAiWebLabel dibatalkan.');
      }
      if (_pendingGeminiWebCompleter != null && _pendingGeminiWebCompleter!.isCompleted) {
        return _pendingGeminiWebCompleter!.future;
      }

      final rawStep = await ctrl.evaluateJavascript(
        source: 'JSON.stringify(window.__eldiruGeminiStep ? window.__eldiruGeminiStep(${jsonEncode(solveId)}) : null)',
      );
      if (rawStep is String && rawStep.isNotEmpty && rawStep != 'null') {
        final step = jsonDecode(rawStep) as Map<String, dynamic>;
        final phase = (step['phase'] ?? '').toString();
        final statusText = (step['statusText'] ?? '').toString();
        if (statusText.isNotEmpty && statusText != lastStatus) {
          lastStatus = statusText;
          updateStatus(statusText);
        }
        if (phase == 'done') {
          final text = (step['text'] ?? '').toString().trim();
          if (text.isEmpty) {
            throw Exception('Gemini Web selesai tetapi jawaban kosong.');
          }
          if (_pendingGeminiWebCompleter != null && !_pendingGeminiWebCompleter!.isCompleted) {
            _pendingGeminiWebCompleter!.complete(text);
          }
          return text;
        }
        if (phase == 'error') {
          throw Exception((step['error'] ?? 'Gagal menjalankan $_activeAiWebLabel.').toString());
        }
      }

      await Future<void>.delayed(const Duration(milliseconds: 280));
    }

    throw Exception('Timeout menunggu jawaban $_activeAiWebLabel.');
  }

  void _abortAiRun() {
    _chatAbortRequested = true;
    _geminiSolveAborted = true;
    _elapsedTicker?.cancel();
    if (_pendingGeminiWebCompleter != null && !_pendingGeminiWebCompleter!.isCompleted) {
      _geminiHeadlessCtrl?.evaluateJavascript(source: 'window.__eldiruGeminiAbort && window.__eldiruGeminiAbort();');
      _aiOverlayCtrl?.evaluateJavascript(source: 'window.__eldiruGeminiAbort && window.__eldiruGeminiAbort();');
      _pendingGeminiWebCompleter!.completeError(Exception('Proses $_activeAiWebLabel dibatalkan.'));
    }
    setState(() {
      _chatRunning = false;
      _chatLiveStatus = '';
      _aiLive = _aiLive.copyWith(running: false, error: 'Proses AI dibatalkan oleh pengguna.');
    });
  }

  // ==================== ACADEMIC ENGINE & CONTEXT ====================

  Future<void> _loadAcademicOverview() async {
    setState(() {
      _loadingCourses = true;
      _academicNotice = null;
    });
    try {
      final courses = await _portalService.fetchEnrolledCourses();
      if (!mounted) return;
      setState(() {
        _courses = courses;
        _selectedCourseDetails = null;
      });
      final allTasks = await _portalService.fetchAllAcademicTasks(courses).catchError((_) => <EldiruAssignment>[]);
      if (!mounted) return;
      setState(() {
        _upcomingAssignments = allTasks;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _academicNotice = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loadingCourses = false);
    }
  }

  Future<void> _openAssignmentDetail(String url, {String courseName = ''}) async {
    setState(() {
      _tabIndex = 0;
      _loadingAssignmentDetail = true;
      _academicNotice = null;
    });
    try {
      final detail = await _portalService.fetchAssignmentDetail(url, courseName: courseName);
      if (!mounted) return;
      setState(() {
        _selectedAssignmentDetail = detail;
        if (detail.isImmutableSubmitted) {
          _upcomingAssignments = _upcomingAssignments
              .map((t) => t.url == url ? t.copyWith(isCompleted: true, isOverdue: false) : t)
              .toList();
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _academicNotice = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loadingAssignmentDetail = false);
    }
  }

  // ==================== 1:1 NATIVE GEMINI CHAT + INVISIBLE ELDIRU TOOL LOOP ====================

  Future<void> _loadChatHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kChatHistoryKey);
      if (raw == null || raw.isEmpty) return;
      final list = jsonDecode(raw);
      if (list is! List) return;
      final loaded = list
          .whereType<Map>()
          .map((m) => SavedChatSession.fromJson(Map<String, dynamic>.from(m)))
          .toList();
      if (!mounted) return;
      setState(() {
        _chatHistory = loaded;
        if (loaded.isNotEmpty && _activeChatId.isEmpty) {
          _activeChatId = loaded.first.id;
          _chatMessages = List<AcademicChatMessage>.from(loaded.first.messages);
        }
      });
    } catch (_) {}
  }

  Future<void> _saveCurrentChatToHistory() async {
    if (_chatMessages.isEmpty) return;
    final id = _activeChatId.isNotEmpty ? _activeChatId : 'chat_${DateTime.now().millisecondsSinceEpoch}';
    _activeChatId = id;
    final firstUser = _chatMessages.firstWhere(
      (m) => m.isUser,
      orElse: () => _chatMessages.first,
    );
    final rawTitle = firstUser.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    final title = rawTitle.length > 42 ? '${rawTitle.substring(0, 42)}...' : (rawTitle.isEmpty ? 'Chat Baru' : rawTitle);
    final session = SavedChatSession(
      id: id,
      title: title,
      messages: List<AcademicChatMessage>.from(_chatMessages),
      updatedAt: DateTime.now(),
    );
    final next = [session, ..._chatHistory.where((s) => s.id != id)].take(25).toList();
    if (mounted) setState(() => _chatHistory = next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kChatHistoryKey, jsonEncode(next.map((s) => s.toJson()).toList()));
    } catch (_) {}
  }

  void _startNewNativeChat() {
    setState(() {
      _activeChatId = 'chat_${DateTime.now().millisecondsSinceEpoch}';
      _chatMessages = [];
      _liveToolSteps = [];
      _chatLiveStatus = '';
    });
  }

  void _selectSavedChat(String sessionId) {
    final found = _chatHistory.where((s) => s.id == sessionId).toList();
    if (found.isEmpty) return;
    setState(() {
      _activeChatId = found.first.id;
      _chatMessages = List<AcademicChatMessage>.from(found.first.messages);
    });
  }

  Future<void> _deleteSavedChat(String sessionId) async {
    final next = _chatHistory.where((s) => s.id != sessionId).toList();
    setState(() {
      _chatHistory = next;
      if (_activeChatId == sessionId) {
        _activeChatId = next.isNotEmpty ? next.first.id : '';
        _chatMessages = next.isNotEmpty ? List<AcademicChatMessage>.from(next.first.messages) : [];
      }
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kChatHistoryKey, jsonEncode(next.map((s) => s.toJson()).toList()));
    } catch (_) {}
  }

  Future<void> _runNativeGeminiChat(
    String userVisiblePrompt, {
    String? customEnginePrompt,
    List<CourseContextFile> attachments = const [],
  }) async {
    final cleanUserPrompt = userVisiblePrompt.trim();
    if (cleanUserPrompt.isEmpty || _chatRunning) return;

    _chatPromptCtrl.clear();
    _chatAbortRequested = false;

    final historyBefore = List<AcademicChatMessage>.from(_chatMessages);
    setState(() {
      _tabIndex = 1;
      _showRawAiWebOverlay = false;
      _chatRunning = true;
      _liveToolSteps = [];
      _chatLiveStatus = 'Menghubungkan ke ${_aiConfig.provider.label}...';
      _chatMessages.add(AcademicChatMessage(isUser: true, text: cleanUserPrompt));
    });
    unawaited(_saveCurrentChatToHistory());

    try {
      var turnPrompt = EldiruSkillBridge.buildInvisibleAgentPrompt(
        userRequest: customEnginePrompt ?? cleanUserPrompt,
        studentName: _studentName,
        courses: _courses,
        tasks: _upcomingAssignments,
        recentHistory: historyBefore,
        contextFiles: attachments.isNotEmpty ? attachments : _contextFiles,
        extraNotes: _extraNotesCtrl.text,
      );

      final executedTools = <String>[];
      String finalAnswer = '';

      // Up to 4 silent on-device Eldiru tool-calling turns (ZERO raw JSON shown to user!)
      for (var step = 0; step < 4; step += 1) {
        if (_chatAbortRequested) throw Exception('Proses dibatalkan.');

        final rawReply = _aiConfig.provider == AiProviderType.geminiApi
            ? await _aiService.solveWithGeminiApi(
                prompt: turnPrompt,
                cfg: _aiConfig,
                contextFiles: step == 0 ? (attachments.isNotEmpty ? attachments : _contextFiles) : const [],
                forceJson: false,
              )
            : await _solveWithGeminiWebView(
                turnPrompt,
                extraAttachments: step == 0 ? (attachments.isNotEmpty ? attachments : _contextFiles) : const [],
              );

        if (_chatAbortRequested) throw Exception('Proses dibatalkan.');

        final toolCall = EldiruSkillBridge.parseToolCallFromText(rawReply);
        if (toolCall == null || step == 3) {
          finalAnswer = rawReply
              .replaceAll(RegExp(r'```(?:eldiru-tool|json)?\s*\{[\s\S]*?"eldiru_tool"[\s\S]*?\}\s*```', caseSensitive: false), '')
              .trim();
          break;
        }

        final label = EldiruSkillBridge.friendlyToolLabel(toolCall.tool);
        if (mounted) {
          setState(() {
            _chatLiveStatus = 'Mengakses Eldiru: $label...';
          });
        }

        final toolResultPrompt = await EldiruSkillBridge.executeToolCall(
          tool: toolCall.tool,
          args: toolCall.args,
          portalService: _portalService,
          cachedCourses: _courses,
          cachedTasks: _upcomingAssignments,
        );
        executedTools.add(label);
        if (mounted) {
          setState(() {
            _liveToolSteps = List<String>.from(executedTools);
            _chatLiveStatus = 'Menyusun jawaban dari data Eldiru...';
          });
        }
        turnPrompt = toolResultPrompt;
      }

      if (!mounted) return;
      setState(() {
        _chatRunning = false;
        _chatLiveStatus = '';
        _liveToolSteps = [];
        _chatMessages.add(
          AcademicChatMessage(
            isUser: false,
            text: finalAnswer.isNotEmpty ? finalAnswer : 'Maaf, Gemini tidak mengembalikan jawaban. Coba tanyakan kembali.',
            badge: _aiConfig.provider.label,
            toolSteps: executedTools,
          ),
        );
      });
      await _saveCurrentChatToHistory();
    } catch (e) {
      if (!mounted) return;
      final errMsg = e.toString().replaceFirst('Exception: ', '');
      setState(() {
        _chatRunning = false;
        _chatLiveStatus = '';
        _liveToolSteps = [];
      });
      final needsLogin = errMsg.toLowerCase().contains('login') ||
          errMsg.toLowerCase().contains('kotak input') ||
          errMsg.toLowerCase().contains('respons baru');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errMsg),
          backgroundColor: AppColors.errInk,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          action: needsLogin
              ? SnackBarAction(
                  label: 'Login Google',
                  textColor: Colors.white,
                  onPressed: () => setState(() {
                    _aiWebSurface = 0;
                    _showRawAiWebOverlay = true;
                  }),
                )
              : null,
        ),
      );
    }
  }

  Future<void> _sendToRealGeminiWeb(
    String prompt, {
    List<CourseContextFile> attachments = const [],
    bool switchToGeminiTab = true,
  }) async {
    if (switchToGeminiTab && mounted) {
      setState(() => _tabIndex = 1);
    }
    final ctrl = _activeAiWebCtrl;
    if (ctrl == null) {
      _showSnack('Tab $_activeAiWebLabel belum siap. Tunggu halaman selesai dimuat.', isError: true);
      return;
    }
    try {
      if (_geminiMobileBridgeJs.isNotEmpty) {
        await ctrl.evaluateJavascript(source: _geminiMobileBridgeJs);
      }
      await ctrl.evaluateJavascript(
        source: 'window.__eldiruSkillSetAutoWatch && window.__eldiruSkillSetAutoWatch(${_eldiruSkillAutoWatch ? "true" : "false"});',
      );
      final payloadJson = jsonEncode({
        'prompt': prompt,
        'attachments': attachments
            .where((f) => f.base64Data.isNotEmpty)
            .map((f) => {'name': f.name, 'mimeType': f.mimeType, 'base64Data': f.base64Data})
            .toList(),
        'autoSend': true,
      });
      await ctrl.evaluateJavascript(source: 'window.__eldiruGeminiSendMessage($payloadJson);');
    } catch (e) {
      _showSnack('Gagal mengirim ke $_activeAiWebLabel: ${e.toString().replaceFirst('Exception: ', '')}', isError: true);
    }
  }

  Future<void> _handleEldiruSkillToolCall(String tool, Map<String, dynamic> args) async {
    if (!_showRawAiWebOverlay || !mounted) return;
    setState(() => _activeSkillToolBanner = 'Eldiru Skill → $tool...');
    try {
      final resultMessage = await EldiruSkillBridge.executeToolCall(
        tool: tool,
        args: args,
        portalService: _portalService,
        cachedCourses: _courses,
        cachedTasks: _upcomingAssignments,
      );
      if (!mounted) return;
      await _sendToRealGeminiWeb(resultMessage, switchToGeminiTab: false);
    } catch (e) {
      _showSnack('Eldiru Skill error: ${e.toString().replaceFirst('Exception: ', '')}', isError: true);
    } finally {
      if (mounted) setState(() => _activeSkillToolBanner = null);
    }
  }

  Future<void> _analyzeAssignmentInGeminiWeb(EldiruAssignmentDetail detail) async {
    final fullPrompt = EldiruSkillBridge.buildAssignmentHandoffPrompt(detail);
    await _runNativeGeminiChat(
      'Bedah dan bantu kerjakan tugas: ${detail.title}',
      customEnginePrompt: fullPrompt,
      attachments: _contextFiles,
    );
  }

  Future<void> _summarizeMaterialWithAi(EldiruMaterialItem item) async {
    try {
      _showSnack('Mengunduh "${item.title}" untuk diringkas Gemini...');
      final ctxFile = await _portalService.downloadMaterialAsContext(item);
      if (!mounted) return;
      setState(() {
        _contextFiles.removeWhere((f) => f.name == ctxFile.name);
        _contextFiles.add(ctxFile);
      });
      final fullPrompt = EldiruSkillBridge.buildMaterialHandoffPrompt(item, ctxFile);
      await _runNativeGeminiChat(
        'Ringkas dan jelaskan materi: ${item.title}',
        customEnginePrompt: fullPrompt,
        attachments: [ctxFile],
      );
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  Future<void> _openCourse(EldiruCourse course) async {
    setState(() {
      _loadingCourseDetail = true;
      _academicNotice = null;
    });
    try {
      final details = await _portalService.fetchCourseDetails(course);
      if (!mounted) return;
      setState(() => _selectedCourseDetails = details);
    } catch (e) {
      if (!mounted) return;
      setState(() => _academicNotice = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _loadingCourseDetail = false);
    }
  }

  Future<void> _attachEldiruMaterialToContext(EldiruMaterialItem item) async {
    try {
      EldiruSafetyGuards.assertSafeReadUrl(item.url, label: item.title);
      _showSnack('Mengunduh "${item.title}" ke konteks AI...');
      final ctxFile = await _portalService.downloadMaterialAsContext(item);
      if (!mounted) return;
      setState(() {
        _contextFiles.removeWhere((f) => f.name == ctxFile.name);
        _contextFiles.add(ctxFile);
      });
      _showSnack('"${ctxFile.name}" ditambahkan ke + Konteks Materi!');
    } catch (e) {
      _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
    }
  }

  Future<void> _openEldiruMaterialContextPicker() async {
    if (_courses.isEmpty && _portalService.hasSession && !_loadingCourses) {
      unawaited(_loadAcademicOverview());
    }

    EldiruCourse? pickedCourse;
    EldiruCourseDetails? loadedDetails;
    bool loadingDetail = false;
    String? detailError;
    final downloadingUrls = <String>{};

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            Future<void> selectCourse(EldiruCourse c) async {
              setSheetState(() {
                pickedCourse = c;
                loadedDetails = null;
                detailError = null;
                loadingDetail = true;
              });
              try {
                final details = await _portalService.fetchCourseDetails(c);
                if (!ctx.mounted) return;
                setSheetState(() {
                  loadedDetails = details;
                  loadingDetail = false;
                });
              } catch (e) {
                if (!ctx.mounted) return;
                setSheetState(() {
                  detailError = e.toString().replaceFirst('Exception: ', '');
                  loadingDetail = false;
                });
              }
            }

            final allDownloadable = <(String sectionTitle, EldiruMaterialItem item)>[];
            if (loadedDetails != null) {
              for (final sec in loadedDetails!.sections) {
                for (final item in sec.items) {
                  if (item.isDownloadableContext && !item.isGroupSelectionGuarded) {
                    allDownloadable.add((sec.name, item));
                  }
                }
              }
            }

            return Material(
              color: Colors.white,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.74),
                    child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 38,
                          height: 4,
                          decoration: BoxDecoration(
                            color: AppColors.ink.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          if (pickedCourse != null) ...[
                            IconButton(
                              tooltip: 'Kembali ke Daftar Mata Kuliah',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setSheetState(() {
                                pickedCourse = null;
                                loadedDetails = null;
                                detailError = null;
                              }),
                              icon: const Icon(Icons.arrow_back_rounded, size: 20, color: AppColors.blueTop),
                            ),
                            const SizedBox(width: 2),
                          ] else ...[
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: AppColors.blueSoft,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: const Icon(Icons.school_rounded, color: AppColors.blueTop, size: 18),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  pickedCourse == null ? 'Pilih Materi dari Eldiru' : pickedCourse!.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink),
                                ),
                                Text(
                                  pickedCourse == null
                                      ? 'Pilih mata kuliah lalu ketuk file materi untuk ditambahkan ke konteks AI'
                                      : '${_contextFiles.length} file konteks aktif',
                                  style: const TextStyle(fontSize: 11.5, color: AppColors.inkMuted),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Tutup',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => Navigator.pop(ctx),
                            icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.inkMuted),
                          ),
                        ],
                      ),
                      const Divider(height: 18),
                      if (pickedCourse == null) ...[
                        if (_courses.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 28),
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.menu_book_outlined, size: 32, color: AppColors.inkMuted),
                                  const SizedBox(height: 8),
                                  Text(
                                    _loadingCourses
                                        ? 'Memuat daftar mata kuliah Eldiru...'
                                        : 'Daftar mata kuliah belum termuat.',
                                    style: const TextStyle(fontSize: 13, color: AppColors.inkMuted),
                                  ),
                                  if (!_loadingCourses) ...[
                                    const SizedBox(height: 10),
                                    FilledButton.tonalIcon(
                                      onPressed: () async {
                                        await _loadAcademicOverview();
                                        if (ctx.mounted) setSheetState(() {});
                                      },
                                      icon: const Icon(Icons.refresh_rounded, size: 16),
                                      label: const Text('Muat Mata Kuliah'),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          )
                        else
                          Flexible(
                            child: ListView.separated(
                              shrinkWrap: true,
                              itemCount: _courses.length,
                              separatorBuilder: (_, __) => Divider(height: 1, color: AppColors.ink.withOpacity(0.06)),
                              itemBuilder: (_, idx) {
                                final c = _courses[idx];
                                return ListTile(
                                  dense: true,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                  leading: CircleAvatar(
                                    radius: 17,
                                    backgroundColor: AppColors.blueSoft,
                                    child: Text(
                                      c.name.isNotEmpty ? c.name[0].toUpperCase() : 'M',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.blueTop,
                                      ),
                                    ),
                                  ),
                                  title: Text(
                                    c.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.ink),
                                  ),
                                  trailing: const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.inkMuted),
                                  onTap: () => selectCourse(c),
                                );
                              },
                            ),
                          ),
                      ] else if (loadingDetail) ...[
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 34),
                          child: Center(child: CircularProgressIndicator()),
                        ),
                      ] else if (detailError != null) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: Column(
                            children: [
                              Text(detailError!, style: const TextStyle(fontSize: 12.5, color: AppColors.warnInk)),
                              const SizedBox(height: 10),
                              FilledButton.tonal(
                                onPressed: () => selectCourse(pickedCourse!),
                                child: const Text('Coba Lagi'),
                              ),
                            ],
                          ),
                        ),
                      ] else if (allDownloadable.isEmpty) ...[
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 28),
                          child: Center(
                            child: Text(
                              'Tidak ada file materi (PDF/PPTX/DOCX/Halaman) pada mata kuliah ini.',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 13, color: AppColors.inkMuted),
                            ),
                          ),
                        ),
                      ] else ...[
                        Flexible(
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: allDownloadable.length,
                            separatorBuilder: (_, __) => Divider(height: 1, color: AppColors.ink.withOpacity(0.06)),
                            itemBuilder: (_, idx) {
                              final (sectionTitle, item) = allDownloadable[idx];
                              final isDownloading = downloadingUrls.contains(item.url);
                              final alreadyAdded = _contextFiles.any(
                                (f) => f.name.toLowerCase().contains(item.title.toLowerCase()),
                              );
                              return ListTile(
                                dense: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                leading: Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: alreadyAdded ? const Color(0xFFE6F4EA) : AppColors.blueSoft,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    alreadyAdded ? Icons.check_rounded : Icons.description_outlined,
                                    size: 18,
                                    color: alreadyAdded ? const Color(0xFF137333) : AppColors.blueTop,
                                  ),
                                ),
                                title: Text(
                                  item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.ink),
                                ),
                                subtitle: Text(
                                  '$sectionTitle • ${item.badge}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11, color: AppColors.inkMuted),
                                ),
                                trailing: isDownloading
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : Icon(
                                        alreadyAdded ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded,
                                        size: 20,
                                        color: alreadyAdded ? const Color(0xFF137333) : AppColors.blueTop,
                                      ),
                                onTap: isDownloading
                                    ? null
                                    : () async {
                                        setSheetState(() => downloadingUrls.add(item.url));
                                        await _attachEldiruMaterialToContext(item);
                                        if (ctx.mounted) {
                                          setSheetState(() => downloadingUrls.remove(item.url));
                                        }
                                      },
                              );
                            },
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            );
          },
        );
      },
    );
  }

  Future<void> _pickLocalContextFiles() async {
    final res = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'pptx', 'docx', 'txt', 'md', 'png', 'jpg', 'jpeg'],
    );
    if (res == null || res.files.isEmpty) return;

    for (final pf in res.files) {
      final bytes = pf.bytes ?? (pf.path != null ? await File(pf.path!).readAsBytes() : null);
      if (bytes == null) continue;
      final ext = (pf.extension ?? '').toLowerCase();
      var text = '';
      if (ext == 'pptx' || ext == 'docx') {
        text = EldiruPortalService.extractOfficeTextFromZipBytes(bytes, ext);
      } else if (ext == 'txt' || ext == 'md') {
        text = utf8.decode(bytes, allowMalformed: true);
      }
      final mime = ext == 'pdf'
          ? 'application/pdf'
          : ext == 'png'
              ? 'image/png'
              : (ext == 'jpg' || ext == 'jpeg')
                  ? 'image/jpeg'
                  : ext == 'pptx'
                      ? 'application/vnd.openxmlformats-officedocument.presentationml.presentation'
                      : 'application/octet-stream';
      setState(() {
        _contextFiles.add(
          CourseContextFile(
            id: 'local_${DateTime.now().millisecondsSinceEpoch}_${pf.name}',
            name: pf.name,
            mimeType: mime,
            size: bytes.length,
            textContent: text,
            base64Data: base64Encode(bytes),
          ),
        );
      });
    }
    _showSnack('${res.files.length} file materi ditambahkan ke konteks.');
  }

  // ==================== BUILD UI ====================

  @override
  Widget build(BuildContext context) {
    if (_checkingAutoLogin) {
      return Scaffold(
        backgroundColor: AppColors.bgCanvas,
        body: Container(
          decoration: const BoxDecoration(gradient: AppColors.atmosphericHeader),
          child: const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(color: Colors.white),
                SizedBox(height: 14),
                Text(
                  'Menyambungkan sesi SSO Eldiru...',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (!_authenticated) {
      return EldiruLoginScreen(
        portalService: _portalService,
        onLoginSuccess: _handleNativeLoginSuccess,
      );
    }

    final isGeminiFullscreenTab = _tabIndex == 1 && !_isEldiruFullscreen;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isGeminiFullscreenTab || _isEldiruFullscreen ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: (isGeminiFullscreenTab || _isEldiruFullscreen) ? Colors.white : AppColors.bgCanvas,
        extendBody: true,
        body: Stack(
          children: [
            if (!_isEldiruFullscreen && !isGeminiFullscreenTab)
              Container(
                height: 255,
                decoration: const BoxDecoration(gradient: AppColors.atmosphericHeader),
              ),
            SafeArea(
              bottom: false,
              child: Column(
                children: [
                  if (!_isEldiruFullscreen && !isGeminiFullscreenTab && _tabIndex != 0) _buildTopHeader(),
                  Expanded(
                    child: IndexedStack(
                      index: _isEldiruFullscreen ? 2 : _tabIndex,
                      children: [
                        _buildNativeDashboardTab(),
                        _buildRealGeminiWebTab(),
                        _buildPortalWebViewTab(fullscreen: _isEldiruFullscreen),
                        _buildAiSettingsTab(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (!_isEldiruFullscreen && (_aiLive.running || _aiLive.error != null))
              Positioned(
                top: MediaQuery.of(context).padding.top + ((_tabIndex == 0 || isGeminiFullscreenTab) ? 8 : 50),
                left: 14,
                right: 14,
                child: RepaintBoundary(
                  child: LiveAiStatusCard(state: _aiLive, onAbort: _abortAiRun),
                ),
              ),
            if (_isEldiruFullscreen)
              Positioned(
                top: MediaQuery.of(context).padding.top + 6,
                right: 6,
                child: Tooltip(
                  message: 'Keluar Fullscreen',
                  child: EmilPressableScale(
                    pressedScale: 0.90,
                    onTap: () => setState(() => _isEldiruFullscreen = false),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: AppColors.inkDark.withOpacity(0.62),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white.withOpacity(0.28), width: 0.7),
                      ),
                      child: const Icon(Icons.fullscreen_exit_rounded, size: 16, color: Colors.white),
                    ),
                  ),
                ),
              ),
          ],
        ),
        bottomNavigationBar: _isEldiruFullscreen
            ? null
            : RepaintBoundary(
                child: EldiruSplitNavBar(
          currentIndex: _tabIndex,
          isBusy: _aiLive.running,
          primaryIcon: (_tabIndex == 2 && _isQuizPage)
              ? Icons.bolt_rounded
              : (_tabIndex == 1 ? Icons.auto_awesome_rounded : Icons.fullscreen_rounded),
          primaryTooltip: (_tabIndex == 2 && _isQuizPage)
              ? 'Mode Simple 1-Klik${_detectedQuizTitle.isNotEmpty ? ': $_detectedQuizTitle' : ''}${_detectedQuizQuestions > 0 ? ' ($_detectedQuizQuestions soal)' : ''}'
              : (_tabIndex == 1
                  ? 'Buka Eldiru Skill Bridge (Hubungkan Gemini ke Eldiru)'
                  : 'Buka Web Eldiru Fullscreen (Cookies Sama)'),
          onTabSelected: (i) {
            if (i == 2) {
              _openWebEldiruTab();
              return;
            }
            setState(() {
              _tabIndex = i;
              if (i == 1 &&
                  widget.enableWebViews &&
                  !kIsWeb &&
                  _aiConfig.provider != AiProviderType.geminiApi &&
                  !_geminiWebLoggedIn &&
                  !_userDismissedGeminiLogin) {
                _aiWebSurface = 0;
                _showRawAiWebOverlay = true;
              }
            });
            if (i == 0 && _courses.isEmpty && _portalService.hasSession) {
              _loadAcademicOverview();
            } else if (i == 1) {
              unawaited(_checkGeminiWebAuthStatus(autoRedirectIfNotLoggedIn: true));
            }
          },
          onPrimaryActionTap: () {
            if (_tabIndex == 2 && _isQuizPage) {
              _runModeSimple(autoFill: _aiConfig.autoFillAfterSolve);
            } else if (_tabIndex == 1) {
              _openEldiruSkillSheet();
            } else {
              _openWebEldiruTab(fullscreen: true);
            }
          },
          onFullscreenToggle: () {
            _openWebEldiruTab(fullscreen: !_isEldiruFullscreen);
          },
        ),
              ),
      ),
    );
  }

  Widget _buildTopHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (_tabIndex == 2) ...[
            _buildTopCircleIcon(
              tooltip: 'Muat Ulang Web Eldiru',
              onTap: () => _eldiruWebCtrl?.reload(),
              child: const Icon(Icons.refresh_rounded, size: 17, color: Colors.white),
            ),
            const SizedBox(width: 8),
            _buildTopCircleIcon(
              tooltip: 'Fullscreen Web Eldiru',
              onTap: () => setState(() => _isEldiruFullscreen = true),
              child: const Icon(Icons.fullscreen_rounded, size: 18, color: Colors.white),
            ),
            const SizedBox(width: 8),
          ],
          _buildTopCircleIcon(
            tooltip: 'Provider AI: ${_aiConfig.provider.label}',
            onTap: () => setState(() => _tabIndex = 3),
            child: _buildActiveProviderIcon(_aiConfig.provider),
          ),
          const SizedBox(width: 8),
          _buildTopCircleIcon(
            tooltip: 'Keluar / Ganti Akun SSO',
            onTap: _handleLogout,
            child: const Icon(Icons.logout_rounded, size: 17, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _buildTopCircleIcon({
    required String tooltip,
    required VoidCallback onTap,
    required Widget child,
  }) {
    return Tooltip(
      message: tooltip,
      child: EmilPressableScale(
        pressedScale: 0.92,
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.18),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withOpacity(0.28), width: 0.8),
          ),
          child: Center(child: child),
        ),
      ),
    );
  }

  Widget _buildActiveProviderIcon(AiProviderType provider) {
    switch (provider) {
      case AiProviderType.geminiWeb:
        return CustomPaint(
          size: const Size.square(17),
          painter: _WhiteGeminiSparklePainter(),
        );
      case AiProviderType.agyCloud:
        return CustomPaint(
          size: const Size.square(18),
          painter: _WhiteAntigravityIconPainter(),
        );
      case AiProviderType.geminiApi:
        return const Icon(Icons.api_rounded, size: 18, color: Colors.white);
    }
  }

  Widget _buildPortalWebViewTab({bool fullscreen = false}) {
    // Hindari ClipRRect membungkus UIKitView/PlatformView (InAppWebView): di iOS,
    // FlutterClippingMaskView + animasi overlay memicu kedip hitam saat repaint.
    // Inset atas/bawah sebesar radius menjaga WebView berada pada area persegi
    // murni di dalam kartu putih bersudut membulat tanpa mask clipping native.
    final radius = fullscreen ? 0.0 : 16.0;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return Padding(
      padding: fullscreen ? EdgeInsets.zero : EdgeInsets.fromLTRB(12, 0, 12, 92 + bottomInset),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(radius),
          boxShadow: fullscreen ? const [] : AppColors.copilotCardShadow,
        ),
        child: Column(
          children: [
            if (!fullscreen) SizedBox(height: radius),
            Expanded(
              child: Stack(
                children: [
              if (widget.enableWebViews && !kIsWeb && _eldiruWebActivated)
                InAppWebView(
                  key: const ValueKey('eldiru_portal_webview'),
                  initialUrlRequest: URLRequest(url: WebUri(_currentEldiruUrl)),
                  initialSettings: _buildPlatformWebViewSettings(
                    keepAliveInBackground: false,
                    useShouldOverrideUrlLoading: false,
                  ),
                  onWebContentProcessDidTerminate: (ctrl) {
                    unawaited(ctrl.reload());
                  },
                  onWebViewCreated: (ctrl) {
                    _eldiruWebCtrl = ctrl;
                    ctrl.addJavaScriptHandler(
                      handlerName: 'onQuizProgress',
                      callback: (args) {
                        if (args.isNotEmpty && args.first is Map) {
                          final map = Map<String, dynamic>.from(args.first as Map);
                          final txt = (map['statusText'] ?? '').toString();
                          if (txt.isNotEmpty && mounted) {
                            setState(() => _aiLive = _aiLive.copyWith(statusText: txt));
                            _pushAiLog(txt);
                          }
                        }
                      },
                    );
                  },
                  onLoadStart: (_, url) {
                    if (!mounted) return;
                    setState(() {
                      _eldiruLoadProgress = 0.12;
                      _eldiruWebError = null;
                    });
                  },
                  onProgressChanged: (_, progress) {
                    if (!mounted) return;
                    setState(() => _eldiruLoadProgress = (progress / 100.0).clamp(0.0, 1.0));
                  },
                  onReceivedError: (_, request, error) {
                    if (request.isForMainFrame == true && mounted) {
                      setState(() => _eldiruWebError = error.description);
                    }
                  },
                  onLoadStop: (ctrl, url) async {
                    final urlStr = url?.toString() ?? '';
                    if (mounted) {
                      setState(() {
                        _eldiruLoadProgress = 1.0;
                        if (urlStr.isNotEmpty) _currentEldiruUrl = urlStr;
                      });
                    }
                    if (EldiruPortalService.isLoginRedirectUrl(urlStr)) {
                      await _handleWebViewSessionExpired(ctrl);
                      return;
                    }
                    if (urlStr.contains('eldiru.unsoed.ac.id') && !urlStr.contains('login')) {
                      _lastSafeEldiruUrl = urlStr;
                    }
                    await _syncCookiesFromEldiruWebView(url);
                    await _detectQuizInEldiruWebView();
                  },
                )
              else
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Portal Eldiru WebView (eldiru.unsoed.ac.id)\nAktif otomatis di perangkat Android & iOS.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.inkMuted, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              if (widget.enableWebViews && !kIsWeb && _eldiruWebActivated && _eldiruLoadProgress > 0 && _eldiruLoadProgress < 0.99)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: LinearProgressIndicator(
                    value: _eldiruLoadProgress,
                    minHeight: 3,
                    color: AppColors.bluePrimary,
                    backgroundColor: AppColors.blueSoft,
                  ),
                ),
              if (widget.enableWebViews && !kIsWeb && _eldiruWebError != null)
                Positioned.fill(
                  child: Container(
                    color: Colors.white,
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.wifi_off_rounded, size: 38, color: AppColors.inkMuted),
                        const SizedBox(height: 12),
                        const Text(
                          'Halaman Web Eldiru gagal dimuat',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _eldiruWebError!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12, color: AppColors.inkMuted),
                        ),
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: () {
                            setState(() {
                              _eldiruWebError = null;
                              _eldiruLoadProgress = 0.1;
                            });
                            _eldiruWebCtrl?.loadUrl(urlRequest: URLRequest(url: WebUri(_currentEldiruUrl)));
                          },
                          icon: const Icon(Icons.refresh_rounded, size: 17),
                          label: const Text('Muat Ulang Eldiru'),
                        ),
                      ],
                    ),
                  ),
                ),
                ],
              ),
            ),
            if (!fullscreen) SizedBox(height: radius),
          ],
        ),
      ),
    );
  }

  Widget _buildNativeDashboardTab() {
    return EldiruDashboardView(
      studentName: _studentName,
      courses: _courses,
      tasks: _upcomingAssignments,
      contextFileCount: _contextFiles.length,
      selectedCourseDetails: _selectedCourseDetails,
      selectedAssignmentDetail: _selectedAssignmentDetail,
      loadingOverview: _loadingCourses,
      loadingCourseDetail: _loadingCourseDetail,
      loadingAssignmentDetail: _loadingAssignmentDetail,
      aiRunning: _aiLive.running,
      notice: _academicNotice,
      heroActions: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildTopCircleIcon(
            tooltip: 'Provider AI: ${_aiConfig.provider.label}',
            onTap: () => setState(() => _tabIndex = 3),
            child: _buildActiveProviderIcon(_aiConfig.provider),
          ),
          const SizedBox(width: 8),
          _buildTopCircleIcon(
            tooltip: 'Keluar / Ganti Akun SSO',
            onTap: _handleLogout,
            child: const Icon(Icons.logout_rounded, size: 17, color: Colors.white),
          ),
        ],
      ),
      onRefresh: _loadAcademicOverview,
      onOpenFullscreenWeb: () => _openWebEldiruTab(fullscreen: true),
      onOpenContextTab: () {
        setState(() => _tabIndex = 3);
      },
      onOpenCourse: _openCourse,
      onCloseCourseDetail: () => setState(() => _selectedCourseDetails = null),
      onTapTask: (task) {
        if (task.url.contains('/mod/assign/')) {
          _openAssignmentDetail(task.url, courseName: task.courseName);
        } else {
          _openWebEldiruTab(url: task.url);
        }
      },
      onOpenAssignmentByUrl: (url, courseName) => _openAssignmentDetail(url, courseName: courseName),
      onCloseAssignmentDetail: () => setState(() => _selectedAssignmentDetail = null),
      onAnalyzeAssignmentWithAi: _analyzeAssignmentInGeminiWeb,
      onOpenUrlInWebEldiru: (url) => _openWebEldiruTab(url: url),
      onAttachMaterialToContext: _attachEldiruMaterialToContext,
      onSummarizeMaterialWithAi: _summarizeMaterialWithAi,
    );
  }

  /// Tab 1: Shows clean 1:1 Native Google Gemini Chat (zero PlatformViews!), OR when the user
  /// opens Google Login / Antigravity Remote, renders a single visible overlay WebView.
  Widget _buildRealGeminiWebTab() {
    if (_showRawAiWebOverlay) {
      return _buildRawAiWebOverlayView();
    }
    final ongoingCount = _upcomingAssignments.where((t) => !t.isCompleted).length;
    final urgentCount = _upcomingAssignments.where((t) => !t.isCompleted && (t.isUrgentH3 || t.isOverdue)).length;

    return GeminiChatView(
      studentName: _studentName,
      coursesCount: _courses.length,
      ongoingCount: ongoingCount,
      urgentCount: urgentCount,
      contextFiles: _contextFiles,
      messages: _chatMessages,
      chatHistory: _chatHistory,
      activeSessionId: _activeChatId,
      promptController: _chatPromptCtrl,
      isRunning: _chatRunning,
      liveStatusText: _chatLiveStatus,
      liveToolSteps: _liveToolSteps,
      activeProvider: _aiConfig.provider,
      activeProviderLabel: _aiConfig.provider.label,
      onSendPrompt: (text) => _runNativeGeminiChat(text),
      onAbort: _abortAiRun,
      onAttachFile: _pickLocalContextFiles,
      onRemoveContextFile: (id) => setState(() => _contextFiles.removeWhere((f) => f.id == id)),
      onNewChat: _startNewNativeChat,
      onSelectChatSession: _selectSavedChat,
      onDeleteChatSession: _deleteSavedChat,
      onOpenProviderSettings: () => setState(() => _tabIndex = 3),
      onOpenGeminiLoginWeb: () => setState(() {
        _aiWebSurface = 0;
        _showRawAiWebOverlay = true;
      }),
      onOpenAgyRemoteWeb: () => setState(() {
        _aiWebSurface = 1;
        _showRawAiWebOverlay = true;
      }),
      onLogout: _handleLogout,
      onCopyText: (txt) {
        if (txt.isNotEmpty) _showSnack('Disalin ke clipboard.');
      },
      onOpenUrl: (url) {
        if (EldiruSafetyGuards.isGroupSelectionActivity(url)) {
          _showSnack(
            'Modul pemilihan kelompok dilindungi Group Selection Guard — buka manual lewat Web Eldiru.',
            isError: true,
          );
          _openWebEldiruTab(url: url);
          return;
        }
        if (url.contains('eldiru.unsoed.ac.id')) {
          _openWebEldiruTab(url: url);
        } else {
          Clipboard.setData(ClipboardData(text: url));
          _showSnack('Tautan disalin: $url');
        }
      },
    );
  }

  Widget _buildRawAiWebOverlayView() {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final isGemini = _aiWebSurface == 0;
    final url = isGemini ? _aiConfig.geminiWebUrl : _agyRemoteUrl;
    final placeholderText = isGemini
        ? 'Gemini Web Engine (gemini.google.com/app)\nLogin sekali akun Google di sini — lalu kembali ke Chat Gemini 1:1.'
        : 'Antigravity Remote Cloud (antigravity.google.com/remote)\nRemote Conversations langsung di Cloud Google dengan akun Google yang sama.';

    return Container(
      color: Colors.white,
      child: Column(
        children: [
          Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: AppColors.ink.withOpacity(0.08), width: 0.7)),
            ),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Kembali ke Chat',
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    setState(() {
                      _userDismissedGeminiLogin = true;
                      _showRawAiWebOverlay = false;
                      _aiOverlayCtrl = null;
                    });
                    _syncHeadlessGeminiSession();
                  },
                  icon: const Icon(Icons.arrow_back_rounded, size: 20, color: AppColors.blueTop),
                ),
                const Spacer(),
                IconButton(
                  tooltip: isGemini ? 'Buka AGY Remote' : 'Buka Gemini Web',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _aiWebSurface = isGemini ? 1 : 0),
                  icon: Icon(
                    isGemini ? Icons.cloud_outlined : Icons.auto_awesome_rounded,
                    size: 20,
                    color: AppColors.blueTop,
                  ),
                ),
                IconButton(
                  tooltip: 'Reset Cookie & Muat Ulang',
                  visualDensity: VisualDensity.compact,
                  onPressed: _resetGeminiWebSession,
                  icon: const Icon(Icons.refresh_rounded, size: 20, color: AppColors.inkMuted),
                ),
              ],
            ),
          ),
          if (_activeSkillToolBanner != null)
            Container(
              margin: const EdgeInsets.fromLTRB(14, 6, 14, 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.inkDark.withOpacity(0.92),
                borderRadius: BorderRadius.circular(999),
                boxShadow: AppColors.copilotCardShadow,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _activeSkillToolBanner!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: 84 + bottomInset),
              child: !widget.enableWebViews || kIsWeb
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          placeholderText,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.inkMuted, fontWeight: FontWeight.w600),
                        ),
                      ),
                    )
                  : InAppWebView(
                      key: ValueKey('ai_overlay_surface_$_aiWebSurface'),
                      initialUrlRequest: URLRequest(url: WebUri(url)),
                      initialSettings: _buildPlatformWebViewSettings(
                        keepAliveInBackground: false,
                        useShouldOverrideUrlLoading: true,
                      ),
                      initialUserScripts: UnmodifiableListView<UserScript>([
                        UserScript(
                          source: _aiKeepAliveUserScript,
                          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
                          forMainFrameOnly: false,
                        ),
                      ]),
                      shouldOverrideUrlLoading: (ctrl, nav) =>
                          _handleAiShouldOverrideUrlLoading(ctrl, nav, isGeminiSurface: isGemini),
                      onWebViewCreated: (ctrl) {
                        _aiOverlayCtrl = ctrl;
                        _registerAiJsHandlers(ctrl);
                      },
                      onWebContentProcessDidTerminate: (ctrl) => unawaited(ctrl.reload()),
                      onLoadStop: (ctrl, _) => _onAiWebLoadStop(ctrl, isGeminiSurface: isGemini),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Future<NavigationActionPolicy?> _handleAiShouldOverrideUrlLoading(
    InAppWebViewController ctrl,
    NavigationAction navigationAction, {
    required bool isGeminiSurface,
  }) async {
    final uri = navigationAction.request.url;
    if (uri == null) return NavigationActionPolicy.ALLOW;
    final urlStr = uri.toString();
    final scheme = uri.scheme.toLowerCase();
    final host = uri.host.toLowerCase();

    // 1. Block custom app-opening schemes (googlegemini://, googleapp://, gemini://, itms-apps://, intent://)
    //    and App Store / Play Store redirects so iOS NEVER kicks the user out to the native Gemini app!
    final isWebScheme = scheme == 'http' || scheme == 'https' || scheme == 'about' || scheme == 'blob' || scheme == 'data';
    final isStoreOrAppBounce = host.contains('apps.apple.com') ||
        host.contains('itunes.apple.com') ||
        host.contains('play.google.com') ||
        host == 'goo.gle' ||
        host.endsWith('.app.goo.gl');
    if (!isWebScheme || isStoreOrAppBounce) {
      if (isGeminiSurface) {
        final fallback = _aiConfig.geminiWebUrl;
        _programmaticAiUrl = fallback;
        unawaited(ctrl.loadUrl(urlRequest: URLRequest(url: WebUri(fallback))));
      }
      return NavigationActionPolicy.CANCEL;
    }

    // 2. On iOS WKWebView, Universal Links (e.g., accounts.google.com -> https://gemini.google.com/app)
    //    launch the installed native Gemini iPhone app if allowed directly.
    //    Cancelling once and loading via programmatic ctrl.loadUrl() keeps it 100% inside WKWebView!
    if (!kIsWeb &&
        Platform.isIOS &&
        isGeminiSurface &&
        navigationAction.isForMainFrame &&
        (navigationAction.request.method ?? 'GET').toUpperCase() == 'GET' &&
        (host == 'gemini.google.com' || host.endsWith('.gemini.google.com'))) {
      if (_programmaticAiUrl == urlStr) {
        _programmaticAiUrl = null;
        return NavigationActionPolicy.ALLOW;
      }
      _programmaticAiUrl = urlStr;
      unawaited(
        ctrl.loadUrl(
          urlRequest: URLRequest(
            url: uri,
            headers: navigationAction.request.headers,
          ),
        ),
      );
      return NavigationActionPolicy.CANCEL;
    }

    return NavigationActionPolicy.ALLOW;
  }

  void _registerAiJsHandlers(InAppWebViewController ctrl) {
    ctrl.addJavaScriptHandler(
      handlerName: 'onGeminiProgress',
      callback: (args) {
        if (args.isNotEmpty && args.first is Map) {
          final map = Map<String, dynamic>.from(args.first as Map);
          final txt = (map['statusText'] ?? '').toString();
          if (txt.isNotEmpty && mounted) {
            setState(() {
              _aiLive = _aiLive.copyWith(statusText: txt);
              if (_chatRunning) _chatLiveStatus = txt;
            });
            _pushAiLog(txt);
          }
        }
      },
    );
    ctrl.addJavaScriptHandler(
      handlerName: 'onGeminiDone',
      callback: (args) {
        if (args.isNotEmpty && args.first is Map) {
          final map = Map<String, dynamic>.from(args.first as Map);
          if (map['solveId'] == _activeGeminiSolveId &&
              _pendingGeminiWebCompleter != null &&
              !_pendingGeminiWebCompleter!.isCompleted) {
            _pendingGeminiWebCompleter!.complete((map['text'] ?? '').toString());
          }
        }
      },
    );
    ctrl.addJavaScriptHandler(
      handlerName: 'onGeminiError',
      callback: (args) {
        if (args.isNotEmpty && args.first is Map) {
          final map = Map<String, dynamic>.from(args.first as Map);
          if (map['solveId'] == _activeGeminiSolveId &&
              _pendingGeminiWebCompleter != null &&
              !_pendingGeminiWebCompleter!.isCompleted) {
            _pendingGeminiWebCompleter!.completeError(
              Exception((map['error'] ?? 'AI Web gagal.').toString()),
            );
          }
        }
      },
    );
    ctrl.addJavaScriptHandler(
      handlerName: 'onEldiruSkillToolCall',
      callback: (args) {
        if (args.isNotEmpty && args.first is Map) {
          final map = Map<String, dynamic>.from(args.first as Map);
          final tool = (map['tool'] ?? '').toString();
          final toolArgs = map['args'] is Map
              ? Map<String, dynamic>.from(map['args'] as Map)
              : <String, dynamic>{};
          if (tool.isNotEmpty) {
            unawaited(_handleEldiruSkillToolCall(tool, toolArgs));
          }
        }
      },
    );
  }

  Future<void> _onAiWebLoadStop(InAppWebViewController ctrl, {required bool isGeminiSurface}) async {
    if (_geminiMobileBridgeJs.isEmpty) {
      _geminiMobileBridgeJs = await rootBundle.loadString('assets/js/gemini-web-mobile-bridge.js');
    }
    if (_geminiMobileBridgeJs.isNotEmpty) {
      await ctrl.evaluateJavascript(source: _geminiMobileBridgeJs);
      await ctrl.evaluateJavascript(
        source:
            'window.__eldiruSkillSetAutoWatch && window.__eldiruSkillSetAutoWatch(${_eldiruSkillAutoWatch ? "true" : "false"});',
      );
    }
    if (isGeminiSurface) {
      for (final waitMs in const [450, 1200, 1800]) {
        await Future<void>.delayed(Duration(milliseconds: waitMs));
        if (!mounted) return;
        final reason = await _checkGeminiWebAuthStatus(
          autoRedirectIfNotLoggedIn: _tabIndex == 1 && !_showRawAiWebOverlay,
          ctrlOverride: ctrl,
        );
        if (reason != 'unverified' || _geminiWebLoggedIn) break;
      }
    }
  }

  void _openEldiruSkillSheet() {
    final ongoingTasks = _upcomingAssignments.where((t) => !t.isCompleted).toList();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Material(
              color: Colors.white,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.72),
                    child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 38,
                            height: 4,
                            decoration: BoxDecoration(
                              color: AppColors.ink.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: AppColors.blueSoft,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(Icons.auto_awesome_rounded, color: AppColors.blueTop, size: 19),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Eldiru Skill Bridge (On-Device)',
                                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink),
                                  ),
                                  Text(
                                    '${_courses.length} matkul • ${ongoingTasks.length} tugas berlangsung • tanpa PC',
                                    style: const TextStyle(fontSize: 11.5, color: AppColors.inkMuted),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Reset Cookie & Muat Ulang Gemini',
                              onPressed: () {
                                Navigator.pop(ctx);
                                _resetGeminiWebSession();
                              },
                              icon: const Icon(Icons.refresh_rounded, size: 19, color: AppColors.inkMuted),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SegmentedButton<int>(
                          segments: const [
                            ButtonSegment(
                              value: 0,
                              icon: Icon(Icons.auto_awesome_rounded, size: 15),
                              label: Text('Gemini Web'),
                            ),
                            ButtonSegment(
                              value: 1,
                              icon: Icon(Icons.cloud_outlined, size: 15),
                              label: Text('AGY Remote'),
                            ),
                          ],
                          selected: {_aiWebSurface},
                          onSelectionChanged: (s) {
                            setState(() => _aiWebSurface = s.first);
                            setSheetState(() {});
                          },
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppColors.bgCanvas,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.ink.withOpacity(0.07)),
                          ),
                          child: SwitchListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            activeColor: AppColors.bluePrimary,
                            title: const Text(
                              'Auto-Tool Eldiru (Gemini baca Eldiru otomatis)',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.ink),
                            ),
                            subtitle: const Text(
                              'Mengeksekusi blok {"eldiru_tool": ...} langsung di HP Anda',
                              style: TextStyle(fontSize: 11, color: AppColors.inkMuted),
                            ),
                            value: _eldiruSkillAutoWatch,
                            onChanged: (v) {
                              setState(() => _eldiruSkillAutoWatch = v);
                              setSheetState(() {});
                              final js =
                                  'window.__eldiruSkillSetAutoWatch && window.__eldiruSkillSetAutoWatch(${v ? "true" : "false"});';
                              _geminiHeadlessCtrl?.evaluateJavascript(source: js);
                              _aiOverlayCtrl?.evaluateJavascript(source: js);
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                        EmilPressableScale(
                          onTap: () {
                            Navigator.pop(ctx);
                            setState(() {
                              _aiWebSurface = 0;
                              _showRawAiWebOverlay = true;
                            });
                          },
                          child: Container(
                            height: 46,
                            width: double.infinity,
                            decoration: BoxDecoration(
                              gradient: AppColors.primaryButtonGradient,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.login_rounded, color: Colors.white, size: 18),
                                SizedBox(width: 6),
                                Text(
                                  'Buka Login Web Gemini / AGY Remote',
                                  style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  final prompt = EldiruSkillBridge.buildTasksOverviewPrompt(_upcomingAssignments);
                                  _runNativeGeminiChat(
                                    'Urutkan prioritas seluruh tugas & kuis Eldiru saya minggu ini',
                                    customEnginePrompt: prompt,
                                  );
                                },
                                icon: const Icon(Icons.assignment_outlined, size: 16),
                                label: const Text('Prioritas Tugas', style: TextStyle(fontSize: 12)),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  Navigator.pop(ctx);
                                  await _pickLocalContextFiles();
                                  if (_contextFiles.isNotEmpty) {
                                    await _runNativeGeminiChat(
                                      'Pelajari dan ringkas file materi: ${_contextFiles.last.name}',
                                      attachments: [_contextFiles.last],
                                    );
                                  }
                                },
                                icon: const Icon(Icons.attach_file_rounded, size: 16),
                                label: const Text('Lampirkan File', style: TextStyle(fontSize: 12)),
                              ),
                            ),
                          ],
                        ),
                        if (ongoingTasks.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          const Text(
                            'BEDAH TUGAS LANGSUNG KE GEMINI',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: AppColors.inkMuted),
                          ),
                          const SizedBox(height: 6),
                          ...ongoingTasks.take(6).map(
                            (t) => ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                radius: 16,
                                backgroundColor: t.isUrgentH3 || t.isOverdue ? AppColors.warnBg : AppColors.blueSoft,
                                child: Icon(
                                  t.isQuiz ? Icons.quiz_outlined : Icons.assignment_outlined,
                                  size: 16,
                                  color: t.isUrgentH3 || t.isOverdue ? AppColors.warnInk : AppColors.blueTop,
                                ),
                              ),
                              title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                              subtitle: Text(
                                [if (t.courseName.isNotEmpty) t.courseName, if (t.dueDateText.isNotEmpty) t.dueDateText].join(' • '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11, color: AppColors.inkMuted),
                              ),
                              trailing: const Icon(Icons.send_rounded, size: 16, color: AppColors.bluePrimary),
                              onTap: () async {
                                Navigator.pop(ctx);
                                if (t.url.contains('/mod/assign/')) {
                                  _showSnack('Mengambil instruksi "${t.title}"...');
                                  try {
                                    final detail = await _portalService.fetchAssignmentDetail(t.url, courseName: t.courseName);
                                    await _analyzeAssignmentInGeminiWeb(detail);
                                  } catch (e) {
                                    _showSnack(e.toString().replaceFirst('Exception: ', ''), isError: true);
                                  }
                                } else {
                                  await _runNativeGeminiChat(
                                    'Bantu persiapan materi dan latihan soal untuk kuis ${t.title} (${t.courseName})',
                                  );
                                }
                              },
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            );
          },
        );
      },
    );
  }

  Widget _buildAiSettingsTab() {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return ListView(
      padding: EdgeInsets.fromLTRB(14, 0, 14, 104 + bottomInset),
      children: [
        _buildCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Koneksi AI Langsung',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink),
              ),
              const SizedBox(height: 10),
              SegmentedButton<AiProviderType>(
                segments: const [
                  ButtonSegment(
                    value: AiProviderType.geminiWeb,
                    icon: Icon(Icons.auto_awesome_rounded, size: 16),
                    label: Text('Gemini Web'),
                  ),
                  ButtonSegment(
                    value: AiProviderType.geminiApi,
                    icon: Icon(Icons.api_rounded, size: 16),
                    label: Text('Gemini API'),
                  ),
                ],
                selected: {
                  _aiConfig.provider == AiProviderType.geminiApi
                      ? AiProviderType.geminiApi
                      : AiProviderType.geminiWeb,
                },
                onSelectionChanged: (s) => _persistConfig(_aiConfig.copyWith(provider: s.first)),
              ),
              const SizedBox(height: 14),
              if (_aiConfig.provider != AiProviderType.geminiApi) ...[
                const Text(
                  'Memanfaatkan sesi akun Google native di Tab Gemini (Gemini Web & Antigravity Remote Cloud) langsung di HP — 100% tanpa API key dan tanpa PC.',
                  style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () => setState(() {
                        _aiWebSurface = 0;
                        _showRawAiWebOverlay = true;
                        _tabIndex = 1;
                      }),
                      icon: const Icon(Icons.auto_awesome_rounded, size: 17),
                      label: const Text('Login Web Gemini'),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => setState(() {
                        _aiWebSurface = 1;
                        _showRawAiWebOverlay = true;
                        _tabIndex = 1;
                      }),
                      icon: const Icon(Icons.cloud_outlined, size: 17),
                      label: const Text('Buka Antigravity Remote'),
                    ),
                  ],
                ),
              ] else ...[
                TextField(
                  controller: _geminiApiKeyCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Gemini API Key (Google AI Studio)',
                    hintText: 'AIzaSy...',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => _persistConfig(_aiConfig.copyWith(geminiApiKey: v)),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _geminiApiModelCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Model Gemini API',
                    hintText: 'gemini-2.5-flash',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => _persistConfig(_aiConfig.copyWith(geminiApiModel: v)),
                ),
              ],
              const Divider(height: 20),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Mode Petir (⚡): Ambil & isi semua halaman kuis',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Aktif = pindai seluruh halaman & isi semua nomor soal. Nonaktif = halaman saat ini saja.',
                  style: TextStyle(fontSize: 11, color: AppColors.inkMuted),
                ),
                value: _aiConfig.multiPageQuizAll,
                onChanged: (v) => _persistConfig(_aiConfig.copyWith(multiPageQuizAll: v)),
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Otomatis isi jawaban ke Eldiru (stop sebelum Finish)', style: TextStyle(fontSize: 12.5)),
                value: _aiConfig.autoFillAfterSolve,
                onChanged: (v) => _persistConfig(_aiConfig.copyWith(autoFillAfterSolve: v)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _buildCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    '+ Konteks Materi Course',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink),
                  ),
                  Text(
                    '${_contextFiles.length} file',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.blueTop),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: _pickLocalContextFiles,
                    icon: const Icon(Icons.upload_file_rounded, size: 17),
                    label: const Text('+ Upload File HP'),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.blueTop),
                    onPressed: _openEldiruMaterialContextPicker,
                    icon: const Icon(Icons.school_rounded, size: 17),
                    label: const Text('Ambil dari Eldiru'),
                  ),
                  if (_contextFiles.isNotEmpty)
                    TextButton(
                      onPressed: () => setState(() => _contextFiles.clear()),
                      child: const Text('Bersihkan'),
                    ),
                ],
              ),
              if (_contextFiles.isNotEmpty) ...[
                const SizedBox(height: 10),
                ..._contextFiles.map(
                  (f) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.blueTop,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(f.ext, style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.w800)),
                    ),
                    title: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                    trailing: IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => setState(() => _contextFiles.removeWhere((x) => x.id == f.id)),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _extraNotesCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Catatan / Instruksi Tambahan',
                  hintText: 'Tempel ringkasan materi dosen atau rumus penting...',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        if (_lastAnswersJson.isNotEmpty) ...[
          const SizedBox(height: 12),
          _buildCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Hasil JSON Terakhir', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                SelectableText(
                  _lastAnswersJson,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCard({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.ink.withOpacity(0.08)),
        boxShadow: AppColors.copilotCardShadow,
      ),
      child: child,
    );
  }
}

class _WhiteGeminiSparklePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h / 2;
    final path = Path()
      ..moveTo(cx, 0)
      ..quadraticBezierTo(cx, cy, w, cy)
      ..quadraticBezierTo(cx, cy, cx, h)
      ..quadraticBezierTo(cx, cy, 0, cy)
      ..quadraticBezierTo(cx, cy, cx, 0)
      ..close();
    canvas.drawPath(path, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _WhiteAntigravityIconPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Antigravity stylized arch/A silhouette + floating apex spark
    final arch = Path()
      ..moveTo(w * 0.16, h * 0.84)
      ..quadraticBezierTo(w * 0.50, h * 0.04, w * 0.84, h * 0.84);
    canvas.drawPath(arch, stroke);

    final bridge = Path()
      ..moveTo(w * 0.31, h * 0.62)
      ..quadraticBezierTo(w * 0.50, h * 0.50, w * 0.69, h * 0.62);
    canvas.drawPath(bridge, stroke);

    canvas.drawCircle(Offset(w * 0.50, h * 0.22), 1.6, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
