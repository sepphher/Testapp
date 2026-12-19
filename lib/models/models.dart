class Book {
  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.pages,
    required this.coverColor,
    this.img = '',
    this.version = 0,
    this.coverColor2 = 0xFF8FCC1A,
    this.coverPattern = 0,
    this.icon = '',
  });

  final int id;
  final String title;
  final String author;
  final int pages;
  final int coverColor;
  final String img;
  final int version;
  final int coverColor2;
  final int coverPattern;
  final String icon;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'pages': pages,
        'coverColor': coverColor,
        'img': img,
        'version': version,
        'coverColor2': coverColor2,
        'coverPattern': coverPattern,
        'icon': icon,
      };

  factory Book.fromJson(Map<String, dynamic> j) => Book(
        id: j['id'] as int,
        title: (j['title'] ?? '') as String,
        author: (j['author'] ?? '') as String,
        pages: (j['pages'] ?? 0) as int,
        coverColor: (j['coverColor'] ?? 0xFFC62828) as int,
        img: (j['img'] ?? '') as String,
        version: (j['version'] ?? 0) as int,
        coverColor2: (j['coverColor2'] ?? 0xFF8FCC1A) as int,
        coverPattern: (j['coverPattern'] ?? 0) as int,
        icon: (j['icon'] ?? '') as String,
      );
}

class AppUser {
  const AppUser({required this.name, required this.phone});

  final String name;
  final String phone;
}
