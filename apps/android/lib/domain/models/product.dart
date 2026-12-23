class Product {
  const Product({
    required this.id,
    required this.name,
    required this.sellingPriceMinor,
    this.costPriceMinor,
    this.category,
    this.barcode,
  });

  final String id;
  final String name;
  final int sellingPriceMinor;
  final int? costPriceMinor;
  final String? category;

  /// The code printed on the pack (EAN, UPC or the shop's own); a barcode
  /// scanner types it into the counter search.
  final String? barcode;

  @override
  bool operator ==(Object other) =>
      other is Product &&
      other.id == id &&
      other.name == name &&
      other.sellingPriceMinor == sellingPriceMinor &&
      other.costPriceMinor == costPriceMinor &&
      other.category == category &&
      other.barcode == barcode;

  @override
  int get hashCode =>
      Object.hash(id, name, sellingPriceMinor, costPriceMinor, category, barcode);
}
