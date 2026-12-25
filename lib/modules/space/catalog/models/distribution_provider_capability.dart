/// Describes which distribution workflows a provider supports in Catalog.
enum DistributionProviderRole {
  releaseDestination,
  discovery,
  audioRecognition,
  distributor,
}

/// Describes what a distribution or discovery provider supports in Catalog.
/// Capability flags guide UI availability; they do not imply an API integration exists.
class DistributionProviderCapability {
  const DistributionProviderCapability({
    required this.role,
    required this.label,
    required this.description,
    required this.canReceiveReleaseDelivery,
    required this.directApiStatus,
  });

  final DistributionProviderRole role;
  final String label;
  final String description;
  final bool canReceiveReleaseDelivery;
  final String directApiStatus;

  bool get canUseDistributorRoute =>
      role == DistributionProviderRole.releaseDestination;

  static DistributionProviderCapability store({
    required String name,
    required String platformType,
  }) {
    final normalized = name.trim().toLowerCase();
    if (normalized == 'shazam') {
      return const DistributionProviderCapability(
        role: DistributionProviderRole.discovery,
        label: 'Music Discovery',
        description: 'Discovery service; not a standard release-delivery destination.',
        canReceiveReleaseDelivery: false,
        directApiStatus: 'No public release-delivery API verified',
      );
    }
    if (normalized == 'acrcloud') {
      return const DistributionProviderCapability(
        role: DistributionProviderRole.audioRecognition,
        label: 'Audio Recognition',
        description: 'Audio fingerprinting and recognition service, not a music store.',
        canReceiveReleaseDelivery: false,
        directApiStatus: 'Recognition API only; delivery API not verified',
      );
    }

    final typeLabel = switch (platformType) {
      'streaming' => 'Streaming Service',
      'download_store' => 'Download Store',
      'video_platform' => 'Video Platform',
      _ => 'Platform',
    };
    return DistributionProviderCapability(
      role: DistributionProviderRole.releaseDestination,
      label: typeLabel,
      description: 'Release destination. Delivery depends on provider-approved access or a supported distributor.',
      canReceiveReleaseDelivery: true,
      directApiStatus: 'Provider API / partner access must be verified',
    );
  }

  static const distributor = DistributionProviderCapability(
    role: DistributionProviderRole.distributor,
    label: 'Distributor / Aggregator',
    description: 'Can deliver releases to supported stores through its distribution network.',
    canReceiveReleaseDelivery: true,
    directApiStatus: 'Aggregator API and account permissions must be verified',
  );
}
