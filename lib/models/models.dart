class Book {
  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.pages,
    required this.coverColor,
    this.img = '',
    this.version = 0,
  });

  final int id;
  final String title;
  final String author;
  final int pages;
  final int coverColor;
  final String img;
  final int version;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'pages': pages,
        'coverColor': coverColor,
        'img': img,
        'version': version,
      };

  factory Book.fromJson(Map<String, dynamic> j) => Book(
        id: j['id'] as int,
        title: (j['title'] ?? '') as String,
        author: (j['author'] ?? '') as String,
        pages: (j['pages'] ?? 0) as int,
        coverColor: (j['coverColor'] ?? 0xFFC62828) as int,
        img: (j['img'] ?? '') as String,
        version: (j['version'] ?? 0) as int,
      );
}

class AppUser {
  const AppUser({required this.name, required this.phone});

  final String name;
  final String phone;
}
