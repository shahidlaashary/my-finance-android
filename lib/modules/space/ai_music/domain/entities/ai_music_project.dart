/// Saved AI Music generation project, including prompt, style and output metadata.
/// Audio output is referenced by path; project records do not embed media bytes.
class AiMusicProject {
  const AiMusicProject({
    required this.id, required this.title, required this.prompt, required this.lyrics,
    required this.genre, required this.language, required this.mood, required this.status,
    required this.createdAt, required this.updatedAt, this.voiceProfileId,
    this.modelKey = 'acestep-v15-turbo', this.targetDurationSeconds = 180, this.instrumental = false,
    this.vocalGender = 'any', this.weirdness = 0.35, this.styleInfluence = 0.65,
    this.excludedStyles = '', this.structureJson = '[]', this.audioPath,
  });
  final String id, title, prompt, lyrics, genre, language, mood, status;
  final String? voiceProfileId;
  final String? audioPath;
  final String modelKey, vocalGender, excludedStyles, structureJson;
  final int targetDurationSeconds;
  final bool instrumental;
  final double weirdness, styleInfluence;
  final DateTime createdAt, updatedAt;

  factory AiMusicProject.fromMap(Map<String, Object?> map) => AiMusicProject(
    id: map['id'] as String, title: map['title'] as String, prompt: map['prompt'] as String,
    lyrics: map['lyrics'] as String, genre: map['genre'] as String, language: map['language'] as String,
    mood: map['mood'] as String, status: map['status'] as String,
    voiceProfileId: map['voice_profile_id'] as String?, audioPath: map['audio_path'] as String?, modelKey: map['model_key'] as String? ?? 'acestep-v15-turbo',
    targetDurationSeconds: map['target_duration_seconds'] as int? ?? 180,
    instrumental: (map['instrumental'] as int? ?? 0) == 1,
    vocalGender: map['vocal_gender'] as String? ?? 'any',
    weirdness: (map['weirdness'] as num?)?.toDouble() ?? 0.35,
    styleInfluence: (map['style_influence'] as num?)?.toDouble() ?? 0.65,
    excludedStyles: map['excluded_styles'] as String? ?? '',
    structureJson: map['structure_json'] as String? ?? '[]',
    createdAt: DateTime.parse(map['created_at'] as String),
    updatedAt: DateTime.parse(map['updated_at'] as String),
  );
}