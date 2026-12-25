/// Voice profile metadata, including sample location and recorded consent scope.
/// Consent fields travel with the profile so conversion workflows can enforce eligibility.
class AiVoiceProfile {
  const AiVoiceProfile({
    required this.id, required this.displayName, required this.ownerName,
    required this.samplePath, required this.consentGranted, required this.consentScope,
    required this.createdAt, required this.updatedAt, this.profileType = 'custom',
    this.category = 'Custom voice', this.voiceDescription = '', this.languageTags = '', this.styleTags = '',
  });
  final String id, displayName, ownerName, samplePath, consentScope, profileType;
  final String category, voiceDescription, languageTags, styleTags;
  final bool consentGranted;
  final DateTime createdAt, updatedAt;
  bool get isBuiltIn => profileType == 'built_in';

  factory AiVoiceProfile.fromMap(Map<String, Object?> map) => AiVoiceProfile(
    id: map['id'] as String, displayName: map['display_name'] as String,
    ownerName: map['owner_name'] as String? ?? 'Original AI profile',
    samplePath: map['sample_path'] as String? ?? '',
    consentGranted: (map['consent_granted'] as int? ?? 0) == 1,
    consentScope: map['consent_scope'] as String? ?? '',
    createdAt: DateTime.parse(map['created_at'] as String),
    updatedAt: DateTime.parse(map['updated_at'] as String),
    profileType: map['profile_type'] as String? ?? 'custom',
    category: map['category'] as String? ?? 'Custom voice',
    voiceDescription: map['voice_description'] as String? ?? '',
    languageTags: map['language_tags'] as String? ?? '',
    styleTags: map['style_tags'] as String? ?? '',
  );
}