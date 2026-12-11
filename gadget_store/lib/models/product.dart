/// "mobile-accessories" -> "Mobile accessories"
String categoryLabelOf(String slug) {
  if (slug.isEmpty) return slug;
  final text = slug.replaceAll('-', ' ');
  return text[0].toUpperCase() + text.substring(1);
}

class Product {
  final int id;
  final String title;
  final double price;
  final String description;
  final String category;
  final String imageUrl; // main picture (list, grid, cart)
  final List<String> images; // gallery for the carousel
  final double rating;
  final int reviewCount;
  final int stock;
  final String brand;

  const Product({
    required this.id,
    required this.title,
    required this.price,
    required this.description,
    required this.category,
    required this.imageUrl,
    required this.images,
    required this.rating,
    required this.reviewCount,
    required this.stock,
    required this.brand,
  });

  String get image => imageUrl;
  String get priceLabel => '\$${price.toStringAsFixed(2)}';
  String get categoryLabel => categoryLabelOf(category);

  factory Product.fromJson(Map<String, dynamic> json) {
    final thumb = (json['thumbnail'] as String?) ??
        (json['imageUrl'] as String?) ??
        '';
    final rawImages = json['images'];
    final images = rawImages is List
        ? rawImages.whereType<String>().toList()
        : <String>[];
    final rating = json['rating'];
    final reviews = json['reviews'];
    return Product(
      id: (json['id'] as num).toInt(),
      title: (json['title'] as String?) ?? 'Untitled',
      // num.toDouble() safely handles both int and double from JSON
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      description: (json['description'] as String?) ?? '',
      category: (json['category'] as String?) ?? '',
      imageUrl: thumb,
      images: images.isEmpty && thumb.isNotEmpty ? [thumb] : images,
      rating: rating is num ? rating.toDouble() : 0.0,
      // API sends a list of reviews; our own saved copy stores the count.
      reviewCount: reviews is List
          ? reviews.length
          : (json['reviewCount'] as num?)?.toInt() ?? 0,
      stock: (json['stock'] as num?)?.toInt() ?? 0,
      brand: (json['brand'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'price': price,
    'description': description,
    'category': category,
    'thumbnail': imageUrl,
    'images': images,
    'rating': rating,
    'reviewCount': reviewCount,
    'stock': stock,
    'brand': brand,
  };
}
