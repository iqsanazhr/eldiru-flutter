/// Absolute Safety Guards ported from /eldiru-academic-engine.
/// Enforces:
/// 1. Group Selection Guard (never enter, pick, change, or leave Moodle groups).
/// 2. Submission Immutability Guard (never touch/modify submitted assignments).
/// 3. Quiz No-Submit Guard (never trigger Finish attempt / final quiz submit).
class GroupSelectionGuardError implements Exception {
  final String message;
  const GroupSelectionGuardError(this.message);
  @override
  String toString() => 'GroupSelectionGuardError: $message';
}

class SubmissionGuardError implements Exception {
  final String message;
  const SubmissionGuardError(this.message);
  @override
  String toString() => 'SubmissionGuardError: $message';
}

class QuizNoSubmitGuardError implements Exception {
  final String message;
  const QuizNoSubmitGuardError(this.message);
  @override
  String toString() => 'QuizNoSubmitGuardError: $message';
}

class EldiruSafetyGuards {
  EldiruSafetyGuards._();

  static final RegExp _groupSelectionRe = RegExp(
    r'(?:mod/choicegroup|mod/choice\b|mod/groupselect|choicegroup|groupselect|pemilihan\s+kelompok|pilih\s+kelompok|action=(?:delchoice|save|leave))',
    caseSensitive: false,
  );

  static final RegExp _forbiddenMaterialRe = RegExp(
    r'(?:mod/choicegroup|mod/choice\b|mod/groupselect|mod/assign\b|mod/quiz\b|mod/attendance|choicegroup|groupselect|pemilihan\s+kelompok|pilih\s+kelompok|action=(?:delchoice|save|leave))',
    caseSensitive: false,
  );

  static final RegExp _quizFinishRe = RegExp(
    r'(?:finishattempt=1|mod/quiz/summary\.php.*finish|selesaikan\s+usaha|submit\s+all\s+and\s+finish|kumpulkan\s+semua\s+dan\s+selesai)',
    caseSensitive: false,
  );

  static bool isGroupSelectionActivity(String textOrUrl) {
    return _groupSelectionRe.hasMatch(textOrUrl);
  }

  static bool isForbiddenForMaterialFetch(String textOrUrl) {
    return _forbiddenMaterialRe.hasMatch(textOrUrl);
  }

  static bool isSubmittedStatus(String statusText) {
    final lower = statusText.toLowerCase();
    if (lower.contains('belum') ||
        lower.contains('tidak ada pengajuan') ||
        lower.contains('tidak ada pengumpulan') ||
        lower.contains('tidak ada kiriman') ||
        lower.contains('not submitted') ||
        lower.contains('no attempt') ||
        lower.contains('no submission') ||
        lower.contains('draft')) {
      return false;
    }
    return lower.contains('submitted') ||
        lower.contains('dikumpulkan') ||
        lower.contains('terkumpul') ||
        lower.contains('diserahkan') ||
        lower.contains('diajukan') ||
        lower.contains('dikirim') ||
        lower.contains('graded') ||
        lower.contains('dinilai');
  }

  static bool isQuizFinishAction(String urlOrAction) {
    return _quizFinishRe.hasMatch(urlOrAction);
  }

  static void assertSafeReadUrl(String url, {String label = ''}) {
    final probe = '$url $label';
    if (isGroupSelectionActivity(probe)) {
      throw const GroupSelectionGuardError(
        'DITOLAK OLEH GROUP SELECTION GUARD: AI dilarang keras memasuki, memilih, atau keluar dari modul pemilihan kelompok.',
      );
    }
  }

  static void assertSubmissionMutable(String statusText) {
    if (isSubmittedStatus(statusText)) {
      throw SubmissionGuardError(
        'DITOLAK OLEH SUBMISSION GUARD: Tugas sudah berstatus "$statusText" (READ-ONLY) dan tidak boleh diubah.',
      );
    }
  }

  static void assertNotQuizFinish(String urlOrAction) {
    if (isQuizFinishAction(urlOrAction)) {
      throw const QuizNoSubmitGuardError(
        'DITOLAK OLEH NO-SUBMIT GUARD: Aplikasi tidak pernah menekan tombol Finish attempt / kirim akhir kuis secara otomatis.',
      );
    }
  }
}
