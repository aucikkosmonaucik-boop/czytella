class InpostSelectedPoint {
  final String name;
  final String addressLine;
  final String locationDescription;

  const InpostSelectedPoint({
    required this.name,
    required this.addressLine,
    this.locationDescription = '',
  });
}
