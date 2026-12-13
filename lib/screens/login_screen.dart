import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../services/eldiru_portal_service.dart';

/// Native KasKu Atmospheric × Royal Cobalt login screen for Eldiru SSO Unsoed.
/// Authenticates directly via CAS (like /eldiru-academic-engine) without exposing
/// the raw Kori portal web page, then syncs MoodleSession cookies into the app.
class EldiruLoginScreen extends StatefulWidget {
  final EldiruPortalService portalService;
  final ValueChanged<EldiruLoginResult> onLoginSuccess;

  const EldiruLoginScreen({
    super.key,
    required this.portalService,
    required this.onLoginSuccess,
  });

  @override
  State<EldiruLoginScreen> createState() => _EldiruLoginScreenState();
}

class _EldiruLoginScreenState extends State<EldiruLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();

  bool _remember = true;
  bool _obscurePassword = true;
  bool _submitting = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSaved() async {
    final saved = await widget.portalService.loadSavedCredentials();
    if (!mounted) return;
    setState(() {
      _userCtrl.text = saved.username;
      _passCtrl.text = saved.password;
      _remember = saved.remember;
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _submitting = true;
      _errorMsg = null;
    });

    final res = await widget.portalService.loginWithSsoKori(
      username: _userCtrl.text.trim(),
      password: _passCtrl.text,
      remember: _remember,
    );

    if (!mounted) return;
    setState(() => _submitting = false);

    if (res.ok) {
      widget.onLoginSuccess(res);
    } else {
      setState(() => _errorMsg = res.error ?? 'Gagal login ke Eldiru.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgCanvas,
      body: Stack(
        children: [
          Container(
            height: 290,
            decoration: const BoxDecoration(gradient: AppColors.atmosphericHeader),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Brand Hero
                      Column(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.18),
                              borderRadius: BorderRadius.circular(22),
                              border: Border.all(color: Colors.white.withOpacity(0.32)),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Image.asset('assets/images/icon128.png', width: 64, height: 64),
                            ),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'EldiruKu AI',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: -0.4,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Masuk dengan akun SSO Unsoed Anda',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withOpacity(0.88),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // Ceramic White Login Card
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: AppColors.ink.withOpacity(0.08)),
                          boxShadow: AppColors.copilotCardShadow,
                        ),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'Login SSO Eldiru',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Otomatis menyinkronkan sesi ke Portal Kuis & Eldiru Academic Engine tanpa perlu buka halaman Kori.',
                                style: TextStyle(fontSize: 12, color: AppColors.inkMuted, height: 1.4),
                              ),
                              const SizedBox(height: 18),

                              const Text(
                                'EMAIL SSO UNSOED',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.4,
                                  color: AppColors.inkMuted,
                                ),
                              ),
                              const SizedBox(height: 6),
                              TextFormField(
                                controller: _userCtrl,
                                keyboardType: TextInputType.emailAddress,
                                textInputAction: TextInputAction.next,
                                decoration: InputDecoration(
                                  hintText: 'nama@mhs.unsoed.ac.id',
                                  prefixIcon: const Icon(Icons.alternate_email_rounded, size: 19),
                                  filled: true,
                                  fillColor: AppColors.bgCanvas,
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                                  isDense: true,
                                ),
                                validator: (v) {
                                  final val = (v ?? '').trim();
                                  if (val.isEmpty) return 'Masukkan email SSO Unsoed Anda.';
                                  if (!val.contains('@')) return 'Sertakan domain @mhs.unsoed.ac.id / @unsoed.ac.id.';
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),

                              const Text(
                                'PASSWORD',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.4,
                                  color: AppColors.inkMuted,
                                ),
                              ),
                              const SizedBox(height: 6),
                              TextFormField(
                                controller: _passCtrl,
                                obscureText: _obscurePassword,
                                textInputAction: TextInputAction.done,
                                onFieldSubmitted: (_) => _submit(),
                                decoration: InputDecoration(
                                  hintText: 'Password SSO Kori',
                                  prefixIcon: const Icon(Icons.lock_outline_rounded, size: 19),
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                      size: 19,
                                    ),
                                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                                  ),
                                  filled: true,
                                  fillColor: AppColors.bgCanvas,
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(13)),
                                  isDense: true,
                                ),
                                validator: (v) => (v == null || v.isEmpty) ? 'Password tidak boleh kosong.' : null,
                              ),
                              const SizedBox(height: 8),

                              CheckboxListTile(
                                value: _remember,
                                onChanged: (v) => setState(() => _remember = v ?? true),
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                controlAffinity: ListTileControlAffinity.leading,
                                activeColor: AppColors.bluePrimary,
                                title: const Text(
                                  'Simpan akun lokal untuk auto-login',
                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.ink),
                                ),
                              ),

                              if (_errorMsg != null) ...[
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: AppColors.errBg,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: AppColors.errBorder),
                                  ),
                                  child: Text(
                                    _errorMsg!,
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.errInk),
                                  ),
                                ),
                              ],

                              const SizedBox(height: 14),
                              DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: AppColors.primaryButtonGradient,
                                  borderRadius: BorderRadius.circular(14),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.blueTop.withOpacity(0.28),
                                      blurRadius: 14,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.transparent,
                                    shadowColor: Colors.transparent,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size.fromHeight(48),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                  ),
                                  onPressed: _submitting ? null : _submit,
                                  child: _submitting
                                      ? const Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.2),
                                            ),
                                            SizedBox(width: 10),
                                            Text('Menghubungkan SSO Kori...', style: TextStyle(fontWeight: FontWeight.w700)),
                                          ],
                                        )
                                      : const Text(
                                          'Masuk ke Eldiru',
                                          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
                                        ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Kredensial hanya disimpan lokal di perangkat Anda untuk autentikasi langsung ke kori.unsoed.ac.id & eldiru.unsoed.ac.id.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 11, color: AppColors.inkMuted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
