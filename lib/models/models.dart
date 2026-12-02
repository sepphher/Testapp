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
}

class AppUser {
  const AppUser({required this.name, required this.phone});

  final String name;
  final String phone;
}
