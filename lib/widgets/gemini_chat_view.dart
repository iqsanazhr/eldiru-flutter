import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/eldiru_models.dart';
import 'emil_design_primitives.dart';

/// Pixel-faithful 1:1 Google Gemini Mobile App Chat UI powered invisibly in the background
/// by persistent Gemini Web (zero API key, zero PC!) or Gemini API + Automatic On-Device
/// Eldiru Skill Tool-Calling (zero raw JSON ever shown to the user!).
class GeminiChatView extends StatefulWidget {
  final String studentName;
  final int coursesCount;
  final int ongoingCount;
  final int urgentCount;
  final List<CourseContextFile> contextFiles;
  final List<AcademicChatMessage> messages;
  final List<SavedChatSession> chatHistory;
  final String activeSessionId;
  final TextEditingController promptController;
  final bool isRunning;
  final String liveStatusText;
  final List<String> liveToolSteps;
  final AiProviderType activeProvider;
  final String activeProviderLabel;

  final ValueChanged<String> onSendPrompt;
  final VoidCallback onAbort;
  final VoidCallback onAttachFile;
  final ValueChanged<String> onRemoveContextFile;
  final VoidCallback onNewChat;
  final ValueChanged<String> onSelectChatSession;
  final ValueChanged<String> onDeleteChatSession;
  final VoidCallback onOpenProviderSettings;
  final VoidCallback onOpenGeminiLoginWeb;
  final VoidCallback onOpenAgyRemoteWeb;
  final VoidCallback onLogout;
  final ValueChanged<String> onCopyText;
  final ValueChanged<String> onOpenUrl;

  const GeminiChatView({
    super.key,
    required this.studentName,
    required this.coursesCount,
    required this.ongoingCount,
    required this.urgentCount,
    required this.contextFiles,
    required this.messages,
    required this.chatHistory,
    required this.activeSessionId,
    required this.promptController,
    required this.isRunning,
    required this.liveStatusText,
    required this.liveToolSteps,
    required this.activeProvider,
    required this.activeProviderLabel,
    required this.onSendPrompt,
    required this.onAbort,
    required this.onAttachFile,
    required this.onRemoveContextFile,
    required this.onNewChat,
    required this.onSelectChatSession,
    required this.onDeleteChatSession,
    required this.onOpenProviderSettings,
    required this.onOpenGeminiLoginWeb,
    required this.onOpenAgyRemoteWeb,
    required this.onLogout,
    required this.onCopyText,
    required this.onOpenUrl,
  });

  @override
  State<GeminiChatView> createState() => _GeminiChatViewState();
}

class _GeminiChatViewState extends State<GeminiChatView> with SingleTickerProviderStateMixin {
  final ScrollController _scrollCtrl = ScrollController();
  late final AnimationController _sparkleCtrl;
  bool _hasInput = false;
  bool _drawerOpen = false;
  bool _showScrollToBottom = false;
  final Set<int> _expandedToolMessages = {};

  @override
  void initState() {
    super.initState();
    _sparkleCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1700),
    )..repeat();
    _hasInput = widget.promptController.text.trim().isNotEmpty;
    widget.promptController.addListener(_onTextChanged);
    _scrollCtrl.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(covariant GeminiChatView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.messages.length != oldWidget.messages.length ||
        widget.isRunning != oldWidget.isRunning ||
        widget.liveToolSteps.length != oldWidget.liveToolSteps.length) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    }
  }

  @override
  void dispose() {
    widget.promptController.removeListener(_onTextChanged);
    _scrollCtrl.removeListener(_onScroll);
    _scrollCtrl.dispose();
    _sparkleCtrl.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    final next = widget.promptController.text.trim().isNotEmpty;
    if (next != _hasInput && mounted) {
      setState(() => _hasInput = next);
    }
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    final distFromBottom = _scrollCtrl.position.maxScrollExtent - _scrollCtrl.offset;
    final show = distFromBottom > 140;
    if (show != _showScrollToBottom && mounted) {
      setState(() => _showScrollToBottom = show);
    }
  }

  void _scrollToBottom() {
    if (!_scrollCtrl.hasClients) return;
    _scrollCtrl.animateTo(
      _scrollCtrl.position.maxScrollExtent,
      duration: const Duration(milliseconds: 240),
      curve: EmilCurves.easeOut,
    );
  }

  String get _firstName {
    final raw = widget.studentName.trim();
    if (raw.isEmpty) return 'Mahasiswa';
    final clean = raw.contains('.') ? raw.split('.').first : raw.split(' ').first;
    if (clean.isEmpty) return 'Mahasiswa';
    return clean[0].toUpperCase() + clean.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      child: Stack(
        children: [
          Column(
            children: [
              // 1:1 Google Gemini Mobile Top App Bar
              _buildGeminiTopBar(),

              // Main Chat Feed or Empty Welcome Screen
              Expanded(
                child: Stack(
                  children: [
                    widget.messages.isEmpty && !widget.isRunning
                        ? _buildGeminiEmptyState()
                        : ListView.builder(
                            controller: _scrollCtrl,
                            physics: const BouncingScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
                            itemCount: widget.messages.length + (widget.isRunning ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (index == widget.messages.length) {
                                return _buildThinkingRow();
                              }
                              final msg = widget.messages[index];
                              return msg.isUser
                                  ? _buildUserBubble(msg)
                                  : _buildGeminiReply(msg, index);
                            },
                          ),
                    if (_showScrollToBottom)
                      Positioned(
                        bottom: 10,
                        left: 0,
                        right: 0,
                        child: Center(
                          child: EmilPressableScale(
                            pressedScale: 0.92,
                            onTap: _scrollToBottom,
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                border: Border.all(color: const Color(0xFFE3E8EF)),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.10),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: const Icon(Icons.arrow_downward_rounded, size: 18, color: Color(0xFF1F1F1F)),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // Context File Strip (only when PDF/PPTX/images are attached)
              if (widget.contextFiles.isNotEmpty) _buildContextStrip(),

              // 1:1 Floating White "Ask Gemini" Capsule Composer (respects iPhone Home Indicator + Split Nav Bar!)
              Builder(
                builder: (context) {
                  final mq = MediaQuery.of(context);
                  final keyboardOpen = mq.viewInsets.bottom > 20;
                  final bottomClearance = keyboardOpen ? 6.0 : (94.0 + mq.padding.bottom);
                  return Padding(
                    padding: EdgeInsets.only(bottom: bottomClearance),
                    child: _buildGeminiComposer(),
                  );
                },
              ),
            ],
          ),

          // Dim Backdrop when 1:1 Gemini Slide Drawer is open
          if (_drawerOpen)
            Positioned.fill(
              child: GestureDetector(
                onTap: () => setState(() => _drawerOpen = false),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  color: Colors.black.withOpacity(0.28),
                ),
              ),
            ),

          // 1:1 Google Gemini Mobile Slide-Over Drawer (matches Screenshot 2)
          AnimatedPositioned(
            duration: const Duration(milliseconds: 220),
            curve: EmilCurves.iosDrawer,
            top: 0,
            bottom: 0,
            left: _drawerOpen ? 0 : -310,
            width: 296,
            child: _buildGeminiSlideDrawer(),
          ),
        ],
      ),
    );
  }

  /// 1:1 Top Bar: `=` (2-line hamburger) | `Gemini Eldiru ⌄` | `✎` New Chat | `⋮` Menu
  Widget _buildGeminiTopBar() {
    final modelBadge = widget.activeProvider == AiProviderType.geminiApi ? 'API' : 'Eldiru';
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 8, 4),
      child: Row(
        children: [
          Tooltip(
            message: 'Menu Gemini',
            child: IconButton(
              onPressed: () => setState(() => _drawerOpen = true),
              icon: CustomPaint(
                size: const Size(20, 14),
                painter: _TwoLineHamburgerPainter(),
              ),
            ),
          ),
          const SizedBox(width: 2),
          EmilPressableScale(
            pressedScale: 0.96,
            onTap: widget.onOpenProviderSettings,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Gemini',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF1F1F1F),
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  modelBadge,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w400,
                    color: Color(0xFF5F6368),
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(width: 2),
                const Icon(Icons.keyboard_arrow_down_rounded, size: 19, color: Color(0xFF5F6368)),
              ],
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Chat Baru',
            onPressed: widget.isRunning ? null : widget.onNewChat,
            icon: const Icon(Icons.edit_square, size: 20, color: Color(0xFF1F1F1F)),
          ),
          PopupMenuButton<String>(
            tooltip: 'Opsi Gemini',
            icon: const Icon(Icons.more_vert_rounded, size: 21, color: Color(0xFF1F1F1F)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            onSelected: (val) {
              if (val == 'login_web') {
                widget.onOpenGeminiLoginWeb();
              } else if (val == 'agy_remote') {
                widget.onOpenAgyRemoteWeb();
              } else if (val == 'settings') {
                widget.onOpenProviderSettings();
              } else if (val == 'logout') {
                widget.onLogout();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'login_web',
                child: Row(
                  children: [
                    Icon(Icons.login_rounded, size: 18, color: Color(0xFF1F1F1F)),
                    SizedBox(width: 10),
                    Text('Login / Cek Web Gemini'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'agy_remote',
                child: Row(
                  children: [
                    Icon(Icons.cloud_outlined, size: 18, color: Color(0xFF1F1F1F)),
                    SizedBox(width: 10),
                    Text('Buka Antigravity Remote'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'settings',
                child: Row(
                  children: [
                    Icon(Icons.tune_rounded, size: 18, color: Color(0xFF1F1F1F)),
                    SizedBox(width: 10),
                    Text('Pengaturan AI & Konteks'),
                  ],
                ),
              ),
              PopupMenuDivider(),
              PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout_rounded, size: 18, color: Color(0xFFC6381E)),
                    SizedBox(width: 10),
                    Text('Keluar Akun SSO', style: TextStyle(color: Color(0xFFC6381E))),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 1:1 Google Gemini Mobile Slide-Over Drawer (matches Screenshot 2)
  Widget _buildGeminiSlideDrawer() {
    return Material(
      color: Colors.white,
      elevation: 16,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 96),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Drawer Top Row: Sparkle + Gemini + Close
              Row(
                children: [
                  const SizedBox(width: 4),
                  const _GeminiSparkleIcon(size: 22),
                  const SizedBox(width: 10),
                  const Text(
                    'Gemini',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF1F1F1F),
                      letterSpacing: -0.3,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Tutup menu',
                    onPressed: () => setState(() => _drawerOpen = false),
                    icon: const Icon(Icons.close_rounded, size: 21, color: Color(0xFF5F6368)),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // 1:1 "New chat" Pill Button
              EmilPressableScale(
                pressedScale: 0.97,
                onTap: () {
                  setState(() => _drawerOpen = false);
                  widget.onNewChat();
                },
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0F4F9),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.edit_square, size: 18, color: Color(0xFF1F1F1F)),
                      SizedBox(width: 12),
                      Text(
                        'New chat',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF1F1F1F)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Eldiru Academic Shortcuts (styled like Gemini's Library / Images / Students items)
              _buildDrawerNavItem(
                icon: Icons.assignment_outlined,
                label: 'Tugas Berlangsung',
                trailing: widget.ongoingCount > 0 ? '${widget.ongoingCount}' : null,
                onTap: () {
                  setState(() => _drawerOpen = false);
                  widget.onSendPrompt(
                    'Cek semua tugas dan kuis Eldiru saya yang masih berlangsung (belum dikerjakan), lalu urutkan prioritasnya.',
                  );
                },
              ),
              _buildDrawerNavItem(
                icon: Icons.schedule_rounded,
                label: 'Tenggat Terdekat',
                trailing: widget.urgentCount > 0 ? '${widget.urgentCount}' : null,
                onTap: () {
                  setState(() => _drawerOpen = false);
                  widget.onSendPrompt('Cek semua tugas dengan tenggat paling mendesak atau terlewat di Eldiru saya.');
                },
              ),
              _buildDrawerNavItem(
                icon: Icons.school_outlined,
                label: 'Mata Kuliah Aktif',
                trailing: '${widget.coursesCount}',
                onTap: () {
                  setState(() => _drawerOpen = false);
                  widget.onSendPrompt('Tampilkan daftar semua mata kuliah aktif saya di Eldiru.');
                },
              ),
              _buildDrawerNavItem(
                icon: Icons.open_in_browser_rounded,
                label: 'Login Web Gemini',
                onTap: () {
                  setState(() => _drawerOpen = false);
                  widget.onOpenGeminiLoginWeb();
                },
              ),
              _buildDrawerNavItem(
                icon: Icons.cloud_outlined,
                label: 'Antigravity Remote',
                onTap: () {
                  setState(() => _drawerOpen = false);
                  widget.onOpenAgyRemoteWeb();
                },
              ),

              const Padding(
                padding: EdgeInsets.fromLTRB(10, 14, 10, 6),
                child: Text(
                  'Recent',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF5F6368)),
                ),
              ),

              // Saved Chat History
              Expanded(
                child: widget.chatHistory.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Text(
                          'Belum ada riwayat percakapan.',
                          style: TextStyle(fontSize: 12.5, color: Color(0xFF747775)),
                        ),
                      )
                    : ListView.builder(
                        padding: EdgeInsets.zero,
                        itemCount: widget.chatHistory.length,
                        itemBuilder: (context, idx) {
                          final session = widget.chatHistory[idx];
                          final isCurrent = session.id == widget.activeSessionId;
                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () {
                              setState(() => _drawerOpen = false);
                              widget.onSelectChatSession(session.id);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: isCurrent ? const Color(0xFFE9EEF6) : Colors.transparent,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.chat_bubble_outline_rounded, size: 15, color: Color(0xFF5F6368)),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      session.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w400,
                                        color: const Color(0xFF1F1F1F),
                                      ),
                                    ),
                                  ),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(999),
                                    onTap: () => widget.onDeleteChatSession(session.id),
                                    child: const Padding(
                                      padding: EdgeInsets.all(4),
                                      child: Icon(Icons.close_rounded, size: 14, color: Color(0xFF747775)),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),

              const Divider(height: 16, thickness: 0.6, color: Color(0xFFE3E8EF)),

              // Bottom Profile Strip (1:1 Screenshot 2: Avatar + Name + Pro/Eldiru + Settings Gear)
              Row(
                children: [
                  CircleAvatar(
                    radius: 17,
                    backgroundColor: const Color(0xFF1F1F1F),
                    child: Text(
                      _firstName.isNotEmpty ? _firstName[0] : 'M',
                      style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _firstName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Color(0xFF1F1F1F)),
                        ),
                        Text(
                          'Eldiru AI • ${widget.activeProviderLabel}',
                          style: const TextStyle(fontSize: 11, color: Color(0xFF5F6368)),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Pengaturan',
                    onPressed: () {
                      setState(() => _drawerOpen = false);
                      widget.onOpenProviderSettings();
                    },
                    icon: const Icon(Icons.settings_outlined, size: 20, color: Color(0xFF444746)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDrawerNavItem({
    required IconData icon,
    required String label,
    String? trailing,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Row(
          children: [
            Icon(icon, size: 19, color: const Color(0xFF444746)),
            const SizedBox(width: 13),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: Color(0xFF1F1F1F)),
              ),
            ),
            if (trailing != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F4F9),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  trailing,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF444746)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildGeminiEmptyState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _GeminiSparkleIcon(size: 32),
            const SizedBox(height: 14),
            ShaderMask(
              shaderCallback: (bounds) => const LinearGradient(
                colors: [Color(0xFF4285F4), Color(0xFF9B72CB), Color(0xFFD96570)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ).createShader(bounds),
              child: Text(
                'Halo, $_firstName',
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                  letterSpacing: -0.7,
                  height: 1.15,
                ),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Mau bahas tugas atau materi Eldiru apa hari ini?',
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w400,
                color: Color(0xFF747775),
                letterSpacing: -0.3,
                height: 1.28,
              ),
            ),
            const SizedBox(height: 22),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildSuggestionPill(
                  icon: Icons.assignment_outlined,
                  iconColor: const Color(0xFF1A73E8),
                  label: 'Cek tugas belum dikerjakan',
                  onTap: () => widget.onSendPrompt(
                    'Cek seluruh tugas dan kuis Eldiru saya yang belum dikerjakan beserta prioritas pengerjaannya.',
                  ),
                ),
                _buildSuggestionPill(
                  icon: Icons.summarize_outlined,
                  iconColor: const Color(0xFF7B61FF),
                  label: 'Ringkas materi konteks',
                  onTap: () => widget.onSendPrompt(
                    'Ringkas seluruh materi kuliah yang sedang terlampir di konteks beserta poin pentingnya.',
                  ),
                ),
                _buildSuggestionPill(
                  icon: Icons.school_outlined,
                  iconColor: const Color(0xFF0F9D58),
                  label: 'Lihat daftar mata kuliah',
                  onTap: () => widget.onSendPrompt(
                    'Tampilkan daftar mata kuliah aktif saya di Eldiru dan tugas di masing-masing mata kuliah.',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuggestionPill({
    required IconData icon,
    required Color iconColor,
    required String label,
    required VoidCallback onTap,
  }) {
    return EmilPressableScale(
      pressedScale: 0.96,
      onTap: widget.isRunning ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFF0F4F9),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: iconColor),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Color(0xFF1F1F1F),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUserBubble(AcademicChatMessage msg) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.80),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: const BoxDecoration(
              color: Color(0xFFF0F4F9),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(24),
                topRight: Radius.circular(24),
                bottomLeft: Radius.circular(24),
                bottomRight: Radius.circular(6),
              ),
            ),
            child: SelectableText(
              msg.text,
              style: const TextStyle(
                fontSize: 15,
                color: Color(0xFF1F1F1F),
                height: 1.45,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGeminiReply(AcademicChatMessage msg, int idx) {
    final isExpanded = _expandedToolMessages.contains(idx);
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Sleek Collapsible Eldiru Tool Activity Pill (hides ALL raw JSON!)
          if (msg.toolSteps.isNotEmpty) ...[
            EmilPressableScale(
              pressedScale: 0.98,
              onTap: () {
                setState(() {
                  if (isExpanded) {
                    _expandedToolMessages.remove(idx);
                  } else {
                    _expandedToolMessages.add(idx);
                  }
                });
              },
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F8FD),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFDCE6F7), width: 0.8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.check_circle_rounded, size: 14, color: Color(0xFF1A73E8)),
                        const SizedBox(width: 6),
                        Text(
                          'Eldiru diakses (${msg.toolSteps.length} langkah)',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1A73E8),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          isExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                          size: 16,
                          color: const Color(0xFF5F6368),
                        ),
                      ],
                    ),
                    if (isExpanded) ...[
                      const SizedBox(height: 6),
                      ...msg.toolSteps.map(
                        (s) => Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            '• $s',
                            style: const TextStyle(fontSize: 11.5, color: Color(0xFF5F6368)),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],

          // Clean Editorial Gemini Body (1:1 Screenshot 2 — structured paragraphs, bullets, code pills, & clickable links)
          _GeminiRichText(
            text: msg.text,
            onOpenUrl: widget.onOpenUrl,
            onCopyCode: widget.onCopyText,
          ),

          const SizedBox(height: 10),

          // 1:1 Gemini Response Action Row (👍 👎 ❐ ↻)
          Row(
            children: [
              _GeminiActionIcon(
                icon: Icons.thumb_up_off_alt_rounded,
                tooltip: 'Bagus',
                onTap: () => widget.onCopyText(''),
              ),
              const SizedBox(width: 6),
              _GeminiActionIcon(
                icon: Icons.thumb_down_off_alt_rounded,
                tooltip: 'Kurang tepat',
                onTap: () {},
              ),
              const SizedBox(width: 6),
              _GeminiActionIcon(
                icon: Icons.copy_outlined,
                tooltip: 'Salin',
                onTap: () {
                  Clipboard.setData(ClipboardData(text: msg.text));
                  widget.onCopyText(msg.text);
                },
              ),
              const SizedBox(width: 6),
              _GeminiActionIcon(
                icon: Icons.refresh_rounded,
                tooltip: 'Tanya ulang',
                onTap: widget.isRunning
                    ? null
                    : () {
                        final lastUser = widget.messages.lastWhere(
                          (m) => m.isUser,
                          orElse: () => AcademicChatMessage(isUser: true, text: 'Jelaskan ulang lebih ringkas.'),
                        );
                        widget.onSendPrompt(lastUser.text);
                      },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildThinkingRow() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedBuilder(
            animation: _sparkleCtrl,
            builder: (context, child) => Transform.rotate(
              angle: _sparkleCtrl.value * 6.28318,
              child: child,
            ),
            child: const _GeminiSparkleIcon(size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.liveStatusText.isNotEmpty ? widget.liveStatusText : 'Just a sec...',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF4285F4),
                  ),
                ),
                if (widget.liveToolSteps.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: widget.liveToolSteps
                        .map(
                          (step) => Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0F4F9),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '✓ $step',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF444746)),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],
                const SizedBox(height: 10),
                _buildShimmerLine(widthFactor: 0.90),
                const SizedBox(height: 7),
                _buildShimmerLine(widthFactor: 0.72),
                const SizedBox(height: 7),
                _buildShimmerLine(widthFactor: 0.48),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildShimmerLine({required double widthFactor}) {
    return FractionallySizedBox(
      widthFactor: widthFactor,
      child: AnimatedBuilder(
        animation: _sparkleCtrl,
        builder: (context, _) {
          final t = _sparkleCtrl.value;
          return Container(
            height: 10,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              gradient: LinearGradient(
                colors: const [Color(0xFFF0F4F9), Color(0xFFD3E3FD), Color(0xFFF0F4F9)],
                stops: [
                  (t - 0.3).clamp(0.0, 1.0),
                  t.clamp(0.0, 1.0),
                  (t + 0.3).clamp(0.0, 1.0),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildContextStrip() {
    return SizedBox(
      height: 36,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: widget.contextFiles.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (context, idx) {
          final f = widget.contextFiles[idx];
          return Chip(
            visualDensity: VisualDensity.compact,
            backgroundColor: const Color(0xFFF0F4F9),
            side: BorderSide.none,
            label: Text(
              f.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF1F1F1F)),
            ),
            deleteIcon: const Icon(Icons.close_rounded, size: 14),
            onDeleted: () => widget.onRemoveContextFile(f.id),
          );
        },
      ),
    );
  }

  /// 1:1 Floating Pure-White "Ask Gemini" Capsule (matches Screenshot 1)
  Widget _buildGeminiComposer() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 5, 8, 5),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: const Color(0xFFE3E8EF), width: 0.9),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            IconButton(
              tooltip: 'Lampirkan PDF / PPTX / Gambar',
              onPressed: widget.isRunning ? null : widget.onAttachFile,
              icon: const Icon(Icons.add_rounded, size: 24, color: Color(0xFF1F1F1F)),
            ),
            Expanded(
              child: TextField(
                controller: widget.promptController,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (v) {
                  if (!widget.isRunning && v.trim().isNotEmpty) {
                    widget.onSendPrompt(v);
                  }
                },
                style: const TextStyle(fontSize: 15.5, color: Color(0xFF1F1F1F)),
                decoration: const InputDecoration(
                  hintText: 'Ask Gemini',
                  hintStyle: TextStyle(fontSize: 15.5, color: Color(0xFF747775)),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 12),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: widget.isRunning
                  ? IconButton.filled(
                      tooltip: 'Hentikan',
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFF1F1F1F),
                        foregroundColor: Colors.white,
                        minimumSize: const Size(38, 38),
                      ),
                      onPressed: widget.onAbort,
                      icon: const Icon(Icons.stop_rounded, size: 19),
                    )
                  : _hasInput
                      ? IconButton.filled(
                          tooltip: 'Kirim',
                          style: IconButton.styleFrom(
                            backgroundColor: const Color(0xFF1A73E8),
                            foregroundColor: Colors.white,
                            minimumSize: const Size(38, 38),
                          ),
                          onPressed: () => widget.onSendPrompt(widget.promptController.text),
                          icon: const Icon(Icons.arrow_upward_rounded, size: 20),
                        )
                      : IconButton(
                          tooltip: 'Cek tugas Eldiru sekarang',
                          onPressed: () => widget.onSendPrompt(
                            'Cek tugas dan kuis Eldiru saya yang belum dikerjakan dan berikan prioritasnya.',
                          ),
                          icon: const _GeminiSparkleIcon(size: 20),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GeminiActionIcon extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  const _GeminiActionIcon({
    required this.icon,
    required this.tooltip,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icon, size: 18, color: const Color(0xFF444746)),
        ),
      ),
    );
  }
}

/// 1:1 Google Gemini editorial Markdown renderer:
/// - Clean paragraph spacing, headings, hanging-indent bullet/numbered lists,
/// - Fenced code cards with Copy button, rounded inline `code` pills,
/// - Bold/italic, AND clickable `[label](url)` & bare URL links!
class _GeminiRichText extends StatelessWidget {
  final String text;
  final ValueChanged<String> onOpenUrl;
  final ValueChanged<String> onCopyCode;

  const _GeminiRichText({
    required this.text,
    required this.onOpenUrl,
    required this.onCopyCode,
  });

  @override
  Widget build(BuildContext context) {
    final blocks = _parseBlocks(text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < blocks.length; i += 1) ...[
          blocks[i],
          if (i < blocks.length - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }

  List<Widget> _parseBlocks(String raw) {
    final widgets = <Widget>[];
    final lines = raw.replaceAll('\r\n', '\n').split('\n');
    var i = 0;

    while (i < lines.length) {
      final line = lines[i];
      final trimmed = line.trim();

      if (trimmed.isEmpty) {
        i += 1;
        continue;
      }

      // 1. Fenced code block ```lang ... ```
      if (trimmed.startsWith('```')) {
        final lang = trimmed.substring(3).trim();
        final buf = <String>[];
        i += 1;
        while (i < lines.length && !lines[i].trim().startsWith('```')) {
          buf.add(lines[i]);
          i += 1;
        }
        if (i < lines.length) i += 1;
        widgets.add(_buildCodeBlock(lang, buf.join('\n')));
        continue;
      }

      // 2. Horizontal divider
      if (RegExp(r'^[-*_]{3,}$').hasMatch(trimmed)) {
        widgets.add(const Divider(height: 12, thickness: 0.7, color: Color(0xFFE3E8EF)));
        i += 1;
        continue;
      }

      // 3. Heading (# / ## / ###)
      final headingMatch = RegExp(r'^(#{1,3})\s+(.+)$').firstMatch(trimmed);
      if (headingMatch != null) {
        final level = headingMatch.group(1)!.length;
        final headingText = headingMatch.group(2)!.trim();
        widgets.add(
          SelectableText.rich(
            TextSpan(
              style: TextStyle(
                fontSize: level == 1 ? 18 : (level == 2 ? 16.5 : 15.5),
                fontWeight: FontWeight.w700,
                color: const Color(0xFF1F1F1F),
                height: 1.4,
              ),
              children: _parseInline(headingText),
            ),
          ),
        );
        i += 1;
        continue;
      }

      // 4. Bulleted or numbered list block (proper hanging indent like Google Gemini!)
      if (RegExp(r'^\s*(?:[-*•◦○]|\d+\.)\s+').hasMatch(line)) {
        final listRows = <Widget>[];
        while (i < lines.length) {
          final l = lines[i];
          final bm = RegExp(r'^(\s*)(?:([-*•◦○])|(\d+\.))\s+(.+)$').firstMatch(l);
          if (bm == null) break;
          final indentSpaces = bm.group(1)!.length;
          final orderedNum = bm.group(3);
          final body = bm.group(4)!.trim();
          final isNested = indentSpaces >= 2;
          listRows.add(
            Padding(
              padding: EdgeInsets.only(left: isNested ? 20 : 6, bottom: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: orderedNum != null ? 24 : 20,
                    child: orderedNum != null
                        ? Text(
                            orderedNum,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF1F1F1F),
                              height: 1.55,
                            ),
                          )
                        : Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Container(
                              width: 5.5,
                              height: 5.5,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isNested ? Colors.transparent : const Color(0xFF1F1F1F),
                                border: Border.all(color: const Color(0xFF1F1F1F), width: 1.3),
                              ),
                            ),
                          ),
                  ),
                  Expanded(
                    child: SelectableText.rich(
                      TextSpan(
                        style: const TextStyle(
                          fontSize: 15,
                          color: Color(0xFF1F1F1F),
                          height: 1.55,
                        ),
                        children: _parseInline(body),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
          i += 1;
        }
        widgets.add(Column(crossAxisAlignment: CrossAxisAlignment.start, children: listRows));
        continue;
      }

      // 5. Blockquote (> ...)
      if (trimmed.startsWith('>')) {
        final quoteLines = <String>[];
        while (i < lines.length && lines[i].trim().startsWith('>')) {
          quoteLines.add(lines[i].trim().replaceFirst(RegExp(r'^>\s?'), ''));
          i += 1;
        }
        widgets.add(
          Container(
            padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
            decoration: const BoxDecoration(
              border: Border(left: BorderSide(color: Color(0xFF1A73E8), width: 3)),
              color: Color(0xFFF8FAFD),
            ),
            child: SelectableText.rich(
              TextSpan(
                style: const TextStyle(fontSize: 14.5, color: Color(0xFF444746), height: 1.5),
                children: _parseInline(quoteLines.join('\n')),
              ),
            ),
          ),
        );
        continue;
      }

      // 6. Standard paragraph (join consecutive non-special lines)
      final paraLines = <String>[trimmed];
      i += 1;
      while (i < lines.length) {
        final next = lines[i];
        final nt = next.trim();
        if (nt.isEmpty ||
            nt.startsWith('```') ||
            nt.startsWith('>') ||
            RegExp(r'^#{1,3}\s+').hasMatch(nt) ||
            RegExp(r'^\s*(?:[-*•◦○]|\d+\.)\s+').hasMatch(next)) {
          break;
        }
        paraLines.add(nt);
        i += 1;
      }
      widgets.add(
        SelectableText.rich(
          TextSpan(
            style: const TextStyle(
              fontSize: 15,
              color: Color(0xFF1F1F1F),
              height: 1.58,
            ),
            children: _parseInline(paraLines.join('\n')),
          ),
        ),
      );
    }

    return widgets;
  }

  Widget _buildCodeBlock(String lang, String code) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFFF0F4F9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE1E6EE), width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 4),
            child: Row(
              children: [
                Text(
                  lang.isNotEmpty ? lang : 'Code',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF5F6368)),
                ),
                const Spacer(),
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: code));
                    onCopyCode(code);
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.copy_outlined, size: 14, color: Color(0xFF444746)),
                        SizedBox(width: 4),
                        Text('Salin', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF444746))),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, thickness: 0.6, color: Color(0xFFE1E6EE)),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(14),
            child: SelectableText(
              code,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 12.5,
                color: Color(0xFF1F1F1F),
                height: 1.48,
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<InlineSpan> _parseInline(String line, {bool bold = false}) {
    final out = <InlineSpan>[];
    final tokenRe = RegExp(
      r'(\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)|\*\*[^*]+\*\*|`[^`]+`|\*[^*\n]+\*|https?:\/\/[^\s)]+)',
    );
    var cursor = 0;

    for (final m in tokenRe.allMatches(line)) {
      if (m.start > cursor) {
        out.add(TextSpan(
          text: line.substring(cursor, m.start),
          style: bold ? const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF1F1F1F)) : null,
        ));
      }
      final tok = m.group(0)!;

      // Markdown link [label](https://...)
      if (m.group(2) != null && m.group(3) != null) {
        final rawLabel = m.group(2)!.replaceAll('**', '').replaceAll('`', '').trim();
        final url = m.group(3)!.trim();
        out.add(_buildClickableLinkSpan(rawLabel.isEmpty ? url : rawLabel, url, bold: bold));
      } else if (tok.startsWith('http://') || tok.startsWith('https://')) {
        var cleanUrl = tok;
        var trailing = '';
        while (cleanUrl.isNotEmpty && '.,;:!?'.contains(cleanUrl[cleanUrl.length - 1])) {
          trailing = cleanUrl[cleanUrl.length - 1] + trailing;
          cleanUrl = cleanUrl.substring(0, cleanUrl.length - 1);
        }
        final shortLabel = cleanUrl.contains('eldiru.unsoed.ac.id') ? 'Buka di Eldiru' : _shortenUrlLabel(cleanUrl);
        out.add(_buildClickableLinkSpan(shortLabel, cleanUrl, bold: bold));
        if (trailing.isNotEmpty) {
          out.add(TextSpan(text: trailing));
        }
      } else if (tok.startsWith('**') && tok.endsWith('**')) {
        final inner = tok.substring(2, tok.length - 2);
        if (inner.contains('](') || inner.contains('http://') || inner.contains('https://') || inner.contains('`')) {
          out.addAll(_parseInline(inner, bold: true));
        } else {
          out.add(TextSpan(
            text: inner,
            style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF1F1F1F)),
          ));
        }
      } else if (tok.startsWith('`') && tok.endsWith('`')) {
        out.add(
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F4F9),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                tok.substring(1, tok.length - 1),
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  color: Color(0xFF1F1F1F),
                ),
              ),
            ),
          ),
        );
      } else if (tok.startsWith('*') && tok.endsWith('*') && tok.length > 2) {
        out.add(TextSpan(
          text: tok.substring(1, tok.length - 1),
          style: TextStyle(
            fontStyle: FontStyle.italic,
            fontWeight: bold ? FontWeight.w700 : null,
          ),
        ));
      } else {
        out.add(TextSpan(text: tok));
      }
      cursor = m.end;
    }

    if (cursor < line.length) {
      out.add(TextSpan(
        text: line.substring(cursor),
        style: bold ? const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF1F1F1F)) : null,
      ));
    }
    return out;
  }

  String _shortenUrlLabel(String url) {
    if (url.length <= 42) return url;
    final uri = Uri.tryParse(url);
    if (uri != null && uri.host.isNotEmpty) {
      final path = uri.path.length > 18 ? '${uri.path.substring(0, 18)}…' : uri.path;
      return '${uri.host}$path';
    }
    return '${url.substring(0, 39)}…';
  }

  InlineSpan _buildClickableLinkSpan(String label, String url, {bool bold = false}) {
    final displayLabel = label.length > 48 ? '${label.substring(0, 45)}…' : label;
    return WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: GestureDetector(
        onTap: () => onOpenUrl(url),
        child: Container(
          padding: const EdgeInsets.only(bottom: 1),
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: Color(0xFF1A73E8), width: 1.2),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                displayLabel,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                  color: const Color(0xFF1A73E8),
                  height: 1.35,
                ),
              ),
              const SizedBox(width: 3),
              const Icon(Icons.open_in_new_rounded, size: 13, color: Color(0xFF1A73E8)),
            ],
          ),
        ),
      ),
    );
  }
}

class _TwoLineHamburgerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF1F1F1F)
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, size.height * 0.28), Offset(size.width, size.height * 0.28), paint);
    canvas.drawLine(Offset(0, size.height * 0.72), Offset(size.width, size.height * 0.72), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _GeminiSparkleIcon extends StatelessWidget {
  final double size;

  const _GeminiSparkleIcon({required this.size});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _GeminiSparklePainter(),
    );
  }
}

class _GeminiSparklePainter extends CustomPainter {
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

    final paint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF4285F4), Color(0xFF9B72CB), Color(0xFFD96570)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(Rect.fromLTWH(0, 0, w, h));

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
