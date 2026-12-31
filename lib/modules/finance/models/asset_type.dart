/// Asset form dropdown ke liye available asset types.
class AssetType {
  final String value;
  final String label;

  const AssetType({required this.value, required this.label});

  static const List<AssetType> options = [
    AssetType(value: 'Property', label: 'Property'),
    AssetType(value: 'Vehicles', label: 'Vehicles'),
    AssetType(value: 'Gold', label: 'Gold'),
    AssetType(value: 'Jewellery', label: 'Jewellery'),
    AssetType(value: 'Electronics', label: 'Electronics'),
    AssetType(value: 'Investments', label: 'Investments'),
    AssetType(value: 'Livestock', label: 'Livestock'),
    AssetType(value: 'Business', label: 'Business'),
  ];
}
