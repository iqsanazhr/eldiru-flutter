enum AiProviderType {
  agyCloud,
  geminiWeb,
  geminiApi,
}

extension AiProviderTypeExt on AiProviderType {
  String get id {
    switch (this) {
      case AiProviderType.agyCloud:
        return 'agy_cloud';
      case AiProviderType.geminiWeb:
        return 'gemini_web';
      case AiProviderType.geminiApi:
        return 'gemini_api';
    }
  }

  String get label {
    switch (this) {
      case AiProviderType.agyCloud:
        return 'AGY Cloud';
      case AiProviderType.geminiWeb:
        return 'Gemini Web';
      case AiProviderType.geminiApi:
        return 'Gemini API';
    }
  }

  static AiProviderType fromId(String? raw) {
    switch (raw) {
      case 'agy_cloud':
        return AiProviderType.agyCloud;
      case 'gemini_api':
        return AiProviderType.geminiApi;
      default:
        return AiProviderType.geminiWeb;
    }
  }
}

class EldiruCourse {
  final String id;
  final String name;
  final String shortName;
  final String url;

  const EldiruCourse({
    required this.id,
    required this.name,
    this.shortName = '',
    required this.url,
  });
}

class EldiruMaterialItem {
  final String id;
  final String title;
  final String kind; // resource | folder | page | file | assignment | choicegroup
  final String badge; // PDF | PPTX | DOCX | FLDR | PAGE | FILE | TUGAS | GRUP
  final String url;
  final String sectionName;
  final bool isGroupSelectionGuarded;
  final String? dueDate;
  final String? submissionStatus;

  const EldiruMaterialItem({
    required this.id,
    required this.title,
    required this.kind,
    required this.badge,
    required this.url,
    required this.sectionName,
    this.isGroupSelectionGuarded = false,
    this.dueDate,
    this.submissionStatus,
  });

  bool get isDownloadableContext =>
      !isGroupSelectionGuarded &&
      (kind == 'resource' || kind == 'folder' || kind == 'page' || kind == 'file');
}

class EldiruSection {
  final String id;
  final String name;
  final List<EldiruMaterialItem> items;

  const EldiruSection({
    required this.id,
    required this.name,
    required this.items,
  });
}

class EldiruCourseDetails {
  final EldiruCourse course;
  final List<EldiruSection> sections;

  const EldiruCourseDetails({
    required this.course,
    required this.sections,
  });

  List<EldiruMaterialItem> get allDownloadableMaterials => sections
      .expand((s) => s.items)
      .where((m) => m.isDownloadableContext)
      .toList();

  List<EldiruMaterialItem> get allAssignments =>
      sections.expand((s) => s.items).where((m) => m.kind == 'assignment').toList();
}

enum TaskLifecycleStatus {
  ongoing,
  urgent,
  completed,
  overdue,
}

extension TaskLifecycleStatusExt on TaskLifecycleStatus {
  String get label {
    switch (this) {
      case TaskLifecycleStatus.urgent:
        return 'Tenggat H-3';
      case TaskLifecycleStatus.ongoing:
        return 'Berlangsung';
      case TaskLifecycleStatus.completed:
        return 'Selesai';
      case TaskLifecycleStatus.overdue:
        return 'Terlewat';
    }
  }
}

class EldiruAssignment {
  final String id;
  final String title;
  final String courseName;
  final String url;
  final String dueDateText;
  final int? dueEpochSec;
  final bool isUrgentH3;
  final bool isCompleted;
  final bool isOverdue;
  final String statusText; // 'Tugas' | 'Kuis'
  final String submissionStatus;
  final String gradeText;
  final String sectionName;

  const EldiruAssignment({
    required this.id,
    required this.title,
    required this.courseName,
    required this.url,
    this.dueDateText = '',
    this.dueEpochSec,
    this.isUrgentH3 = false,
    this.isCompleted = false,
    this.isOverdue = false,
    this.statusText = 'Tugas',
    this.submissionStatus = '',
    this.gradeText = '',
    this.sectionName = '',
  });

  TaskLifecycleStatus get lifecycleStatus {
    if (isCompleted) return TaskLifecycleStatus.completed;
    if (isOverdue) return TaskLifecycleStatus.overdue;
    if (isUrgentH3) return TaskLifecycleStatus.urgent;
    return TaskLifecycleStatus.ongoing;
  }

  bool get isQuiz => statusText.toLowerCase() == 'kuis' || url.contains('/mod/quiz/');

  EldiruAssignment copyWith({
    String? title,
    String? courseName,
    String? dueDateText,
    int? dueEpochSec,
    bool? isUrgentH3,
    bool? isCompleted,
    bool? isOverdue,
    String? statusText,
    String? submissionStatus,
    String? gradeText,
    String? sectionName,
  }) {
    return EldiruAssignment(
      id: id,
      title: title ?? this.title,
      courseName: courseName ?? this.courseName,
      url: url,
      dueDateText: dueDateText ?? this.dueDateText,
      dueEpochSec: dueEpochSec ?? this.dueEpochSec,
      isUrgentH3: isUrgentH3 ?? this.isUrgentH3,
      isCompleted: isCompleted ?? this.isCompleted,
      isOverdue: isOverdue ?? this.isOverdue,
      statusText: statusText ?? this.statusText,
      submissionStatus: submissionStatus ?? this.submissionStatus,
      gradeText: gradeText ?? this.gradeText,
      sectionName: sectionName ?? this.sectionName,
    );
  }
}

class EldiruAssignmentAttachment {
  final String name;
  final String url;

  const EldiruAssignmentAttachment({required this.name, required this.url});
}

class EldiruAssignmentDetail {
  final String title;
  final String url;
  final String courseName;
  final String instructions;
  final String submissionStatus;
  final String gradingStatus;
  final String dueDate;
  final String timeRemaining;
  final List<String> submittedFiles;
  final List<EldiruAssignmentAttachment> attachments;
  final bool isImmutableSubmitted;

  const EldiruAssignmentDetail({
    required this.title,
    required this.url,
    this.courseName = '',
    this.instructions = '',
    this.submissionStatus = '',
    this.gradingStatus = '',
    this.dueDate = '',
    this.timeRemaining = '',
    this.submittedFiles = const [],
    this.attachments = const [],
    this.isImmutableSubmitted = false,
  });
}

class AcademicChatMessage {
  final bool isUser;
  final String text;
  final String badge;
  final List<String> toolSteps;
  final DateTime timestamp;

  AcademicChatMessage({
    required this.isUser,
    required this.text,
    this.badge = '',
    this.toolSteps = const [],
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'isUser': isUser,
        'text': text,
        'badge': badge,
        'toolSteps': toolSteps,
        'timestamp': timestamp.millisecondsSinceEpoch,
      };

  factory AcademicChatMessage.fromJson(Map<String, dynamic> json) {
    return AcademicChatMessage(
      isUser: json['isUser'] == true,
      text: (json['text'] ?? '').toString(),
      badge: (json['badge'] ?? '').toString(),
      toolSteps: ((json['toolSteps'] as List?) ?? const []).map((e) => e.toString()).toList(),
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        json['timestamp'] is int ? json['timestamp'] as int : DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }
}

class SavedChatSession {
  final String id;
  final String title;
  final List<AcademicChatMessage> messages;
  final DateTime updatedAt;

  const SavedChatSession({
    required this.id,
    required this.title,
    required this.messages,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'messages': messages.map((m) => m.toJson()).toList(),
        'updatedAt': updatedAt.millisecondsSinceEpoch,
      };

  factory SavedChatSession.fromJson(Map<String, dynamic> json) {
    return SavedChatSession(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Chat Baru').toString(),
      messages: ((json['messages'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => AcademicChatMessage.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        json['updatedAt'] is int ? json['updatedAt'] as int : DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }
}

class CourseContextFile {
  final String id;
  final String name;
  final String mimeType;
  final int size;
  final String textContent;
  final String base64Data;

  const CourseContextFile({
    required this.id,
    required this.name,
    required this.mimeType,
    required this.size,
    this.textContent = '',
    this.base64Data = '',
  });

  String get ext {
    final dot = name.lastIndexOf('.');
    return dot == -1 ? 'FILE' : name.substring(dot + 1).toUpperCase();
  }
}

class AgyModelInfo {
  final String id;
  final String name;

  const AgyModelInfo({required this.id, required this.name});

  factory AgyModelInfo.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] ?? '').toString().trim();
    final name = (json['name'] ?? id).toString().trim();
    return AgyModelInfo(id: id, name: name.isEmpty ? id : name);
  }
}

class AgyModelTier {
  final String id;
  final String label;
  final String name;
  final int rank;

  const AgyModelTier({
    required this.id,
    required this.label,
    required this.name,
    required this.rank,
  });
}

class AgyModelFamily {
  final String key;
  final String familyName;
  final String vendor; // gemini | claude | orchestrator | other
  final bool isEffortFamily;
  final List<AgyModelTier> tiers;

  const AgyModelFamily({
    required this.key,
    required this.familyName,
    required this.vendor,
    required this.isEffortFamily,
    required this.tiers,
  });
}

class AiConfig {
  final AiProviderType provider;
  final String agyCloudUrl;
  final String agyCloudToken;
  final String agyModel;
  final bool agyUseRemoteAgent;
  final String geminiApiKey;
  final String geminiApiModel;
  final String geminiWebUrl;
  final bool autoFillAfterSolve;
  final bool multiPageQuizAll;

  const AiConfig({
    this.provider = AiProviderType.geminiWeb,
    this.agyCloudUrl = 'http://127.0.0.1:48321',
    this.agyCloudToken = '',
    this.agyModel = 'gemini-4-neon-medium',
    this.agyUseRemoteAgent = false,
    this.geminiApiKey = '',
    this.geminiApiModel = 'gemini-2.5-flash',
    this.geminiWebUrl = 'https://gemini.google.com/app',
    this.autoFillAfterSolve = true,
    this.multiPageQuizAll = true,
  });

  AiConfig copyWith({
    AiProviderType? provider,
    String? agyCloudUrl,
    String? agyCloudToken,
    String? agyModel,
    bool? agyUseRemoteAgent,
    String? geminiApiKey,
    String? geminiApiModel,
    String? geminiWebUrl,
    bool? autoFillAfterSolve,
    bool? multiPageQuizAll,
  }) {
    return AiConfig(
      provider: provider ?? this.provider,
      agyCloudUrl: agyCloudUrl ?? this.agyCloudUrl,
      agyCloudToken: agyCloudToken ?? this.agyCloudToken,
      agyModel: agyModel ?? this.agyModel,
      agyUseRemoteAgent: agyUseRemoteAgent ?? this.agyUseRemoteAgent,
      geminiApiKey: geminiApiKey ?? this.geminiApiKey,
      geminiApiModel: geminiApiModel ?? this.geminiApiModel,
      geminiWebUrl: geminiWebUrl ?? this.geminiWebUrl,
      autoFillAfterSolve: autoFillAfterSolve ?? this.autoFillAfterSolve,
      multiPageQuizAll: multiPageQuizAll ?? this.multiPageQuizAll,
    );
  }
}

class AiLiveState {
  final bool running;
  final String statusText;
  final String providerLabel;
  final String model;
  final int? pid;
  final String conversationId;
  final int elapsedSeconds;
  final List<String> logs;
  final String? error;

  const AiLiveState({
    this.running = false,
    this.statusText = '',
    this.providerLabel = 'AGY Cloud',
    this.model = '',
    this.pid,
    this.conversationId = '',
    this.elapsedSeconds = 0,
    this.logs = const [],
    this.error,
  });

  AiLiveState copyWith({
    bool? running,
    String? statusText,
    String? providerLabel,
    String? model,
    int? pid,
    String? conversationId,
    int? elapsedSeconds,
    List<String>? logs,
    String? error,
    bool clearError = false,
  }) {
    return AiLiveState(
      running: running ?? this.running,
      statusText: statusText ?? this.statusText,
      providerLabel: providerLabel ?? this.providerLabel,
      model: model ?? this.model,
      pid: pid ?? this.pid,
      conversationId: conversationId ?? this.conversationId,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      logs: logs ?? this.logs,
      error: clearError ? null : (error ?? this.error),
    );
  }
}
